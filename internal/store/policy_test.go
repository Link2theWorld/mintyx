package store

import (
	"context"
	"reflect"
	"testing"

	"github.com/Link2theWorld/mintyx/internal/model"
)

func TestTrafficPolicyDefaultsUntilSaved(t *testing.T) {
	s := openTest(t)
	ctx := context.Background()
	got, err := s.TrafficPolicy(ctx)
	if err != nil {
		t.Fatal(err)
	}
	if !reflect.DeepEqual(got, model.DefaultTrafficPolicy()) {
		t.Fatalf("fresh store: got %+v, want the default", got)
	}

	// Everything off must stay off: a saved false is not "unset".
	off := model.TrafficPolicy{DNSServers: []string{"8.8.8.8"}}
	if err := s.SetTrafficPolicy(ctx, off); err != nil {
		t.Fatal(err)
	}
	if got, err = s.TrafficPolicy(ctx); err != nil {
		t.Fatal(err)
	}
	if !reflect.DeepEqual(got, off) {
		t.Fatalf("got %+v, want %+v", got, off)
	}

	if err := s.SetTrafficPolicy(ctx, model.TrafficPolicy{BlockIPv6: true}); err != nil {
		t.Fatal(err)
	}
	if got, err = s.TrafficPolicy(ctx); err != nil {
		t.Fatal(err)
	}
	if want := (model.TrafficPolicy{BlockIPv6: true, DNSServers: []string{}}); !reflect.DeepEqual(got, want) {
		t.Fatalf("got %+v, want %+v", got, want)
	}
}
