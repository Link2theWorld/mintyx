package main

import (
	"context"
	"errors"
	"flag"
	"fmt"
	"io"
	"io/fs"
	"net"
	"net/netip"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"time"

	"github.com/Link2theWorld/mintyx/internal/app"
	"github.com/Link2theWorld/mintyx/internal/engine"
	"github.com/Link2theWorld/mintyx/internal/importxui"
	"github.com/Link2theWorld/mintyx/internal/model"
	"github.com/Link2theWorld/mintyx/internal/store"
)

// importXUI is `mintyx import-3xui`: it moves lines, visitors, exits and rules from a 3x-ui
// database into an empty panel, keeping proxy credentials so devices can still connect.
// Without -apply it only prints what it would write.
func importXUI(args []string) error {
	set := flag.NewFlagSet("import-3xui", flag.ExitOnError)
	dbPath := set.String("db", "/etc/x-ui/x-ui.db", "the 3x-ui database to read; it is opened read-only")
	dataDir := set.String("data", "data", "the panel's data directory (the deployer uses /var/lib/mintyx)")
	apply := set.Bool("apply", false, "write the import into the panel; without it nothing is written")
	xrayBin := set.String("xray", "", "check the resulting config with this Xray binary before writing (default: none)")
	set.Usage = func() {
		fmt.Fprintln(set.Output(), "Usage: mintyx import-3xui [-db FILE] [-data DIR] [-xray FILE] [-apply]")
		fmt.Fprintln(set.Output(), "Reads a 3x-ui database and prints the lines, visitors, exits and rules it would make, and what it")
		fmt.Fprintln(set.Output(), "cannot carry over. With -apply it writes them into a panel that has none yet.")
		set.PrintDefaults()
	}
	_ = set.Parse(args)
	if set.NArg() > 0 {
		return fmt.Errorf("import-3xui: unexpected argument %q", set.Arg(0))
	}
	ctx := context.Background()
	now := time.Now().UTC()
	plan, err := importxui.Load(ctx, *dbPath, importxui.Options{Keys: app.Keys{}, Now: now, Resolve: func(ctx context.Context, host string) ([]netip.Addr, error) {
		return net.DefaultResolver.LookupNetIP(ctx, "ip", host)
	}})
	if err != nil {
		return err
	}
	printPlan(os.Stdout, plan)

	cfg, err := plan.Config(10085)
	if err != nil {
		return fmt.Errorf("the imported lines would not make a working Xray config: %w", err)
	}
	if *xrayBin != "" {
		if err := engine.Validate(ctx, *xrayBin, nil, cfg); err != nil {
			return fmt.Errorf("Xray rejects the imported config: %w", err)
		}
		fmt.Println("\nXray accepts the resulting config.")
	}
	if !*apply {
		fmt.Println("\nNothing was written. Run again with -apply to write this into the panel.")
		return nil
	}

	path := filepath.Join(*dataDir, "mintyx.db")
	if _, err := os.Stat(*dataDir); errors.Is(err, fs.ErrNotExist) {
		return fmt.Errorf("there is no directory %s; pass -data with the panel's data directory", *dataDir)
	} else if errors.Is(err, fs.ErrPermission) {
		return fmt.Errorf("%w; run it as root, for example with sudo", err)
	}
	st, err := store.Open(path)
	if err != nil {
		return err
	}
	defer st.Close()
	if empty, err := importxui.Empty(ctx, st); err != nil {
		return err
	} else if !empty {
		return importxui.ErrNotEmpty
	}
	backup := fmt.Sprintf("%s.before-import-%s", path, now.Format("20060102-150405"))
	if err := st.Backup(ctx, backup); err != nil {
		return fmt.Errorf("copying the panel database before the import: %w", err)
	}
	if err := importxui.Apply(ctx, st, plan, now); err != nil {
		return err
	}
	fmt.Printf("\nWritten. The panel database as it was before is at %s.\n", backup)
	fmt.Println("Stop 3x-ui so its ports are free, then restart Mintyx to start serving the import:")
	fmt.Println("  systemctl stop x-ui && systemctl restart mintyx")
	return nil
}

func printPlan(w io.Writer, p *importxui.Plan) {
	fmt.Fprintf(w, "Lines (%d):\n", len(p.Lines))
	for _, l := range p.Lines {
		state := ""
		if !l.Enabled {
			state = ", off"
		}
		if l.Listen != "" {
			state = ", listening on " + l.Listen + state
		}
		fmt.Fprintf(w, "  %s: %s on %d/%s%s%s\n", l.Name, l.Protocol, l.Port, l.Network(), lineDetail(l), state)
	}
	exitName, lineName, clientName := map[int64]string{}, map[int64]string{}, map[int64]string{}
	for _, e := range p.Exits {
		exitName[e.ID] = e.Name
	}
	for _, l := range p.Lines {
		lineName[l.ID] = l.Name
	}
	for _, c := range p.Clients {
		clientName[c.ID] = c.Name
	}
	names := func(ids []int64, of map[int64]string) string {
		var out []string
		for _, id := range ids {
			out = append(out, of[id])
		}
		return strings.Join(out, ", ")
	}
	fmt.Fprintf(w, "\nVisitors (%d; %d keep their subscription ID as the token in /sub/ links):\n", len(p.Clients), p.SubTokensKept)
	for _, c := range p.Clients {
		var d []string
		if c.HY2Secret != "" {
			d = append(d, "own Hysteria2 password")
		}
		if c.LineIDs != nil {
			d = append(d, "only on "+names(c.LineIDs, lineName))
		}
		if c.QuotaBytes > 0 {
			d = append(d, "quota "+sizeText(c.QuotaBytes))
		}
		if c.ExpiresAt != nil {
			d = append(d, "expires "+c.ExpiresAt.Format("2006-01-02"))
		}
		if used := c.UsedUp + c.UsedDown; used > 0 {
			d = append(d, "used "+sizeText(used))
		}
		if c.Disabled == model.DisabledManual {
			d = append(d, "off")
		}
		fmt.Fprintf(w, "  %s: UUID %s…%s\n", c.Name, c.Secret[:8], joinDetail(d))
	}
	fmt.Fprintf(w, "\nExits (%d):\n", len(p.Exits))
	for _, e := range p.Exits {
		to := ""
		if e.NextID != 0 {
			to = ", then through " + exitName[e.NextID]
		}
		where := e.Params.Host
		if e.Params.Port != 0 {
			where = net.JoinHostPort(e.Params.Host, fmt.Sprint(e.Params.Port))
		}
		fmt.Fprintf(w, "  %s: %s %s%s\n", e.Name, e.Params.Protocol, where, to)
	}
	fmt.Fprintf(w, "\nRules (%d), in order:\n", len(p.Rules))
	for i, r := range p.Rules {
		var cond []string
		if r.ClientIDs != nil {
			cond = append(cond, "visitors "+names(r.ClientIDs, clientName))
		}
		if r.LineIDs != nil {
			cond = append(cond, "lines "+names(r.LineIDs, lineName))
		}
		for _, l := range [][]string{r.Domains, r.IPs, r.Protocols, r.Sources} {
			if len(l) > 0 {
				cond = append(cond, strings.Join(l, " "))
			}
		}
		if r.Network != "" {
			cond = append(cond, r.Network)
		}
		to := string(r.Action)
		if r.Action == model.RuleExit {
			to = "exit " + exitName[r.ExitID]
		}
		fmt.Fprintf(w, "  %d. %s → %s\n", i+1, strings.Join(cond, ", "), to)
	}
	fallback := "straight out"
	if p.FallbackExitID != 0 {
		fallback = "exit " + exitName[p.FallbackExitID]
	}
	fmt.Fprintf(w, "  Everything else: %s\n", fallback)
	if len(p.Notes) > 0 {
		fmt.Fprintf(w, "\nNot carried over, or not as it was (%d):\n", len(p.Notes))
		for _, n := range p.Notes {
			fmt.Fprintf(w, "  - %s: %s\n", n.Where, n.What)
		}
	}
}

func lineDetail(l model.Line) string {
	switch {
	case l.Reality != nil:
		return fmt.Sprintf(", %d server names, %d short IDs, target %s", len(l.Reality.ServerNames), len(l.Reality.ShortIDs), l.Reality.Target)
	case l.XHTTP != nil:
		return fmt.Sprintf(", %s%s, %s", l.XHTTP.Domain, l.XHTTP.Path, l.XHTTP.Security)
	case l.Hysteria2 != nil:
		obfs := ""
		if l.Hysteria2.ObfsPassword != "" {
			obfs = ", salamander"
		}
		return ", " + l.Hysteria2.Domain + obfs
	case l.Forward != nil:
		return ", to " + net.JoinHostPort(l.Forward.Host, strconv.Itoa(l.Forward.Port))
	}
	return ""
}

func joinDetail(d []string) string {
	if len(d) == 0 {
		return ""
	}
	return ", " + strings.Join(d, ", ")
}

// sizeText writes a byte count in GiB, or MiB below one GiB.
func sizeText(n int64) string {
	if n >= 1<<30 {
		return fmt.Sprintf("%.1f GiB", float64(n)/(1<<30))
	}
	return fmt.Sprintf("%.1f MiB", float64(n)/(1<<20))
}
