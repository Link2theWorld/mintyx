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

	"github.com/Link2theWorld/mintyx/internal/model"
	"github.com/Link2theWorld/mintyx/internal/panel"
	"github.com/Link2theWorld/mintyx/internal/store"
)

// tokenCmd is `mintyx token <action>`, currently supporting `create`.
func tokenCmd(args []string, stdout, stderr io.Writer) error {
	if len(args) == 0 || args[0] == "-h" || args[0] == "--help" || args[0] == "help" {
		fmt.Fprintln(stderr, "Usage: mintyx token create [-data DIR] [-name NAME] [-scope read|write] [-json]")
		fmt.Fprintln(stderr, "Creates an API token directly in the panel database; the token is printed once.")
		if len(args) == 0 {
			return errors.New("token: missing subcommand (expected \"create\")")
		}
		return nil
	}
	switch args[0] {
	case "create":
		return tokenCreate(args[1:], stdout, stderr)
	default:
		return fmt.Errorf("token: unknown subcommand %q (expected \"create\")", args[0])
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
		fmt.Fprintln(set.Output(), "Creates an API token directly in the panel database without needing the admin password.")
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
	path := filepath.Join(*dataDir, "mintyx.db")
	// Opening a missing file would create an empty database, so look first.
	if _, err := os.Stat(path); errors.Is(err, fs.ErrNotExist) {
		return fmt.Errorf("there is no panel database at %s; pass -data with the panel's data directory", path)
	} else if errors.Is(err, fs.ErrPermission) {
		return fmt.Errorf("%w; run it as root, for example with sudo", err)
	} else if err != nil {
		return err
	}
	st, err := store.Open(path)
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
