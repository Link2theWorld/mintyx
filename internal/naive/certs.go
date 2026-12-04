package naive

import (
	"crypto/sha256"
	"encoding/hex"
	"fmt"
	"os"
	"sort"

	"github.com/Link2theWorld/mintyx/internal/model"
)

// Certificates fingerprints the certificate and key files of the enabled Naive lines. Caddy
// reads them only when it loads its config, unlike Xray, which rereads its own, so a
// certificate renewed in place shows up here and nowhere in the config. A file that cannot be
// read counts as its error, so it changing back is noticed too.
func Certificates(lines []model.Line) string {
	var naive []model.Line
	for _, l := range lines {
		if l.Enabled && l.Protocol == model.Naive && l.Naive != nil {
			naive = append(naive, l)
		}
	}
	if len(naive) == 0 {
		return ""
	}
	sort.Slice(naive, func(i, j int) bool { return naive[i].ID < naive[j].ID })
	h := sha256.New()
	for _, l := range naive {
		for _, path := range []string{l.Naive.CertFile, l.Naive.KeyFile} {
			fmt.Fprintf(h, "%d %q ", l.ID, path)
			data, err := os.ReadFile(path)
			if err != nil {
				fmt.Fprintf(h, "error %v\n", err)
				continue
			}
			sum := sha256.Sum256(data)
			fmt.Fprintf(h, "%x\n", sum)
		}
	}
	return hex.EncodeToString(h.Sum(nil))
}
