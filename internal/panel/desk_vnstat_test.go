package panel

import (
	"context"
	"fmt"
	"io"
	"net/http"
	"testing"
	"time"
)

func TestVnstatWindow(t *testing.T) {
	now := time.Now()
	y, m, d := now.Date()
	f, _, c := deskFixture(t, func(context.Context, io.Reader, string, ...string) ([]byte, []byte, error) {
		return fmt.Appendf(nil, `{"vnstatversion":"2.13","jsonversion":"2","interfaces":[{"name":"eth0","traffic":{"total":{"rx":7,"tx":8},"hour":[],"day":[{"id":1,"date":{"year":%d,"month":%d,"day":%d},"rx":5,"tx":6}],"month":[]}}]}`, y, m, d), nil, nil
	})
	w := f.do("GET", "/api/vnstat", nil, withCookie(c))
	expectStatus(t, w, http.StatusOK)
	// The day starts at midnight on the server's clock, zone and all.
	want := fmt.Sprintf(`{"supported":true,"reason":"","installed":true,"running":true,"interfaces":[{"name":"eth0","rx":7,"tx":8,"hours":[],"days":[{"at":%q,"rx":5,"tx":6}],"months":[]}]}`+"\n",
		time.Date(y, m, d, 0, 0, 0, 0, time.Local).Format(time.RFC3339))
	if got := w.Body.String(); got != want {
		t.Fatalf("got  %s\nwant %s", got, want)
	}
}
