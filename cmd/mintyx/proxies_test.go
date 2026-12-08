package main

import (
	"net/netip"
	"slices"
	"testing"
)

func TestParseProxies(t *testing.T) {
	got, err := parseProxies(" 10.0.0.0/8, 192.0.2.10 ,::1,")
	if err != nil {
		t.Fatal(err)
	}
	want := []netip.Prefix{netip.MustParsePrefix("10.0.0.0/8"), netip.MustParsePrefix("192.0.2.10/32"), netip.MustParsePrefix("::1/128")}
	if !slices.Equal(got, want) {
		t.Fatalf("parseProxies = %v, want %v", got, want)
	}
	if got, err := parseProxies(""); err != nil || got != nil {
		t.Fatalf("parseProxies(\"\") = %v, %v; want none", got, err)
	}
	if _, err := parseProxies("proxy.example"); err == nil {
		t.Fatal("a host name was taken for a proxy address")
	}
}
