// Command caddy-naive is Caddy with the forwardproxy plugin from NaiveProxy's project, the
// server side of Naive lines. build.sh builds it; see README.md for what goes in and why.
package main

import (
	caddycmd "github.com/caddyserver/caddy/v2/cmd"

	_ "github.com/caddyserver/caddy/v2/modules/standard"
	_ "github.com/caddyserver/forwardproxy"
)

func main() { caddycmd.Main() }
