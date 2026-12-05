package panel

import "github.com/Link2theWorld/mintyx/internal/model"

// CheckLine checks a line made outside a request, such as by mintyx import-3xui, as the API
// checks one, and fills in what the API fills in: a REALITY line given its private key gets the
// public key that goes with it. Whether the port is free, and whether this server has the listen
// address, is for the store and the host to say.
func CheckLine(l model.Line, keys KeyGen) (model.Line, error) {
	s := &Server{keys: keys}
	d := lineToDTO(l)
	if l.Reality != nil {
		d.Reality.PrivateKey = l.Reality.PrivateKey
		d.Reality.PublicKey = ""
	}
	checked, err := s.buildLine(d, nil)
	checked.ID = l.ID
	return checked, err
}

// CheckRule checks a rule made outside a request as the API checks one, and returns it the way
// the API would save it. Its visitors, lines and exit are not looked up.
func CheckRule(r model.Rule) (model.Rule, error) {
	enabled := r.Enabled
	in := ruleInput{Name: r.Name, Enabled: &enabled, ClientIDs: r.ClientIDs, LineIDs: r.LineIDs, Domains: r.Domains,
		IPs: r.IPs, Network: r.Network, Protocols: r.Protocols, Sources: r.Sources, Action: r.Action}
	if r.ExitID != 0 {
		id := r.ExitID
		in.ExitID = &id
	}
	return in.rule(model.Rule{})
}
