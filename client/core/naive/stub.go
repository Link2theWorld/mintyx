//go:build !with_naive

package naive

import (
	"errors"

	"github.com/metacubex/mihomo/adapter/outbound"
)

// Built says whether this core can dial a naive node.
const Built = false

func newAdapter(Option) (outbound.ProxyAdapter, error) {
	return nil, errors.New("naive is not built into this core: build it with the with_naive tag")
}
