package share

import (
	"errors"

	"github.com/Link2theWorld/mintyx/internal/model"
)

// ErrFrontOff is Fronted's error for a Naive line whose REALITY lines are all switched off.
var ErrFrontOff = errors.New("it is reached through a REALITY line that is switched off")

// Fronted returns line as its visitors dial it, among this server's lines. A Naive line a
// REALITY line hands connections to listens on loopback, so its visitors dial the REALITY
// line's port, under the Naive line's own domain, and reach it on the addresses the REALITY
// line listens on. Every other line is returned as it is.
func Fronted(lines []model.Line, line model.Line) (model.Line, error) {
	if line.Protocol != model.Naive || len(model.Fronts(lines, line.ID)) == 0 {
		return line, nil
	}
	f, ok := model.Front(lines, line.ID)
	if !ok {
		return line, ErrFrontOff
	}
	line.Port, line.Listen = f.Port, f.Listen
	return line, nil
}
