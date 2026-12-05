package share

import (
	"encoding/base64"
	"errors"
	"strings"
	"testing"

	"github.com/Link2theWorld/mintyx/internal/model"
)

// A Naive line a REALITY line hands connections to is dialled on the REALITY line's port.
func TestFrontedNaiveLine(t *testing.T) {
	front := realityLine()
	front.Reality.TargetLineID = 9
	front.Reality.ServerNames = []string{"n.example.com"}
	n := naiveLine()
	n.Port = 18443
	lines := []model.Line{front, n}

	got, err := Fronted(lines, n)
	if err != nil || got.Port != 443 {
		t.Fatalf("Fronted = port %d, %v; want the REALITY line's 443", got.Port, err)
	}
	if got, _ := Fronted(lines, front); got.Port != 443 || got.Reality != front.Reality {
		t.Fatal("Fronted changed a line that is not a fronted Naive line")
	}
	body, _, err := Render(FormatLinks, lines, nil, testClient(), "203.0.113.7")
	if err != nil {
		t.Fatal(err)
	}
	raw, _ := base64.StdEncoding.DecodeString(string(body))
	if !strings.Contains(string(raw), "@n.example.com:443#Naive") {
		t.Fatalf("links subscription = %q, want the Naive line on 443", raw)
	}

	// With the REALITY line off, nothing reaches the Naive line.
	lines[0].Enabled = false
	if _, err := Fronted(lines, n); !errors.Is(err, ErrFrontOff) {
		t.Fatalf("Fronted with the REALITY line off = %v", err)
	}
	om := Omitted(FormatLinks, lines, "203.0.113.7")
	if len(om) != 1 || om[0].LineID != 9 || !strings.Contains(om[0].Reason, "switched off") {
		t.Fatalf("Omitted = %+v", om)
	}
}
