package panel

import (
	"errors"
	"net/http"

	"github.com/Link2theWorld/mintyx/internal/hostapps"
)

// codeTool is a program on the server that ran and failed; the message is what it printed.
const codeTool = "tool"

// writeToolFail answers for the desktop's windows; what is not an error of a tool goes on to
// writeFail.
func (s *Server) writeToolFail(w http.ResponseWriter, err error) {
	var inv *hostapps.InvalidError
	var te *hostapps.ToolError
	switch {
	case errors.Is(err, hostapps.ErrUnknownApp), errors.Is(err, hostapps.ErrUnknownVerb):
		writeErr(w, http.StatusNotFound, codeNotFound, "not found", "")
	case errors.Is(err, hostapps.ErrUnsupported):
		writeErr(w, http.StatusConflict, codeConflict, "apps cannot be managed on this server", "host")
	case errors.Is(err, hostapps.ErrBusy):
		writeErr(w, http.StatusConflict, codeConflict, "another job is still running", "job")
	case errors.Is(err, hostapps.ErrState):
		writeErr(w, http.StatusConflict, codeConflict, "not in a state that allows this", "state")
	case errors.As(err, &inv):
		writeErr(w, http.StatusBadRequest, codeInvalid, inv.Msg, inv.Field)
	case errors.As(err, &te):
		writeErr(w, http.StatusBadGateway, codeTool, te.Error(), "")
	default:
		s.writeFail(w, err)
	}
}
