package main

import (
	"context"
	"encoding/json"
	"errors"
	"flag"
	"fmt"
	"io"
	"io/fs"
	"os"
	"path/filepath"
	"regexp"

	"github.com/Link2theWorld/mintyx/internal/model"
	"github.com/Link2theWorld/mintyx/internal/panel"
	"github.com/Link2theWorld/mintyx/internal/store"
)

var sha256Hex = regexp.MustCompile(`^[0-9a-fA-F]{64}$`)

// tokenCmd is `mintyx token <action>`: `create` or `revoke`.
func tokenCmd(args []string, stdout, stderr io.Writer) error {
	if len(args) == 0 || args[0] == "-h" || args[0] == "--help" || args[0] == "help" {
		fmt.Fprintln(stderr, "Usage: mintyx token create [-data DIR] [-name NAME] [-scope read|write] [-json]")
		fmt.Fprintln(stderr, "       mintyx token revoke [-data DIR] (-id ID | -sha256 HEX)")
		fmt.Fprintln(stderr, "Creates or revokes an API token directly in the panel database; a new token is printed once.")
		fmt.Fprintln(stderr, "A created token is a pairing token, for pairing a device such as Myntra; see `mintyx token create -h`.")
		if len(args) == 0 {
			return errors.New("token: missing subcommand (expected \"create\" or \"revoke\")")
		}
		return nil
	}
	switch args[0] {
	case "create":
		return tokenCreate(args[1:], stdout, stderr)
	case "revoke":
		return tokenRevoke(args[1:], stdout, stderr)
	default:
		return fmt.Errorf("token: unknown subcommand %q (expected \"create\" or \"revoke\")", args[0])
	}
}

type cliTokenOut struct {
	ID    int64            `json:"id"`
	Name  string           `json:"name"`
	Scope model.TokenScope `json:"scope"`
	Token string           `json:"token"`
}

func tokenCreate(args []string, stdout, stderr io.Writer) error {
	set := flag.NewFlagSet("token create", flag.ContinueOnError)
	set.SetOutput(stderr)
	dataDir := set.String("data", "data", "the panel's data directory (the deployer uses /var/lib/mintyx)")
	name := set.String("name", "Myntra", "name for the API token (a number is appended if already taken)")
	scope := set.String("scope", string(model.TokenWrite), `token scope: "read" or "write"`)
	asJSON := set.Bool("json", false, "print the created token as one line of JSON")
	set.Usage = func() {
		fmt.Fprintln(set.Output(), "Usage: mintyx token create [-data DIR] [-name NAME] [-scope read|write] [-json]")
		fmt.Fprintln(set.Output(), "Creates a pairing token directly in the panel database without needing the admin password.")
		fmt.Fprintln(set.Output(), "A device can exchange a pairing token for login keys that manage the whole panel, its tokens,")
		fmt.Fprintln(set.Output(), "two-step sign-in and login keys included, so it is for pairing a device such as Myntra.")
		fmt.Fprintln(set.Output(), "Make tokens for scripts in the panel instead, under Settings > API tokens.")
		set.PrintDefaults()
	}
	if err := set.Parse(args); err != nil {
		if errors.Is(err, flag.ErrHelp) {
			return nil
		}
		return err
	}
	if set.NArg() > 0 {
		return fmt.Errorf("token create: unexpected argument %q", set.Arg(0))
	}
	st, err := openPanelStore(*dataDir)
	if err != nil {
		return err
	}
	defer st.Close()

	t, secret, err := panel.CreateAPIToken(context.Background(), st, *name, model.TokenScope(*scope))
	if err != nil {
		return err
	}
	if *asJSON {
		data, err := json.Marshal(cliTokenOut{ID: t.ID, Name: t.Name, Scope: t.Scope, Token: secret})
		if err != nil {
			return err
		}
		_, err = stdout.Write(append(data, '\n'))
		return err
	}
	_, err = fmt.Fprintf(stdout, "id: %d\nname: %s\nscope: %s\ntoken: %s\n", t.ID, t.Name, t.Scope, secret)
	return err
}

// openPanelStore opens the panel database in dataDir without creating one: opening a missing
// file would create an empty database.
func openPanelStore(dataDir string) (*store.Store, error) {
	path := filepath.Join(dataDir, "mintyx.db")
	if _, err := os.Stat(path); errors.Is(err, fs.ErrNotExist) {
		return nil, fmt.Errorf("there is no panel database at %s; pass -data with the panel's data directory", path)
	} else if errors.Is(err, fs.ErrPermission) {
		return nil, fmt.Errorf("%w; run it as root, for example with sudo", err)
	} else if err != nil {
		return nil, err
	}
	return store.Open(path)
}

func tokenRevoke(args []string, stdout, stderr io.Writer) error {
	set := flag.NewFlagSet("token revoke", flag.ContinueOnError)
	set.SetOutput(stderr)
	dataDir := set.String("data", "data", "the panel's data directory (the deployer uses /var/lib/mintyx)")
	id := set.Int64("id", 0, "id of the API token to revoke, as `token create` printed it")
	sum := set.String("sha256", "", "instead of -id, the hex SHA-256 of the token to revoke (how mintyx-deploy names an earlier pairing's token)")
	set.Usage = func() {
		fmt.Fprintln(set.Output(), "Usage: mintyx token revoke [-data DIR] (-id ID | -sha256 HEX)")
		fmt.Fprintln(set.Output(), "Revokes an API token directly in the panel database without needing the admin password.")
		set.PrintDefaults()
	}
	if err := set.Parse(args); err != nil {
		if errors.Is(err, flag.ErrHelp) {
			return nil
		}
		return err
	}
	if set.NArg() > 0 {
		return fmt.Errorf("token revoke: unexpected argument %q", set.Arg(0))
	}
	switch {
	case *id > 0 && *sum != "":
		return errors.New("token revoke: pass -id or -sha256, not both")
	case *sum != "" && !sha256Hex.MatchString(*sum):
		return errors.New("token revoke: -sha256 must be 64 hexadecimal digits")
	case *id <= 0 && *sum == "":
		return errors.New("token revoke: -id or -sha256 is required")
	}
	st, err := openPanelStore(*dataDir)
	if err != nil {
		return err
	}
	defer st.Close()

	var name string
	if *sum != "" {
		name, err = panel.RevokeAPITokenByHash(context.Background(), st, *sum)
	} else {
		name, err = panel.RevokeAPIToken(context.Background(), st, *id)
	}
	if err != nil {
		return err
	}
	_, err = fmt.Fprintf(stdout, "revoked: %s\n", name)
	return err
}
