package pathrtt

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"os"
	"slices"
	"strings"
	"sync/atomic"
	"testing"
	"testing/synctest"
	"time"
)

type fakeProgram struct {
	gone, closed bool
	conns, heard uint64
	tidied       int
}

func (p *fakeProgram) Counts() (Counts, error) { return Counts{Conns: p.conns, Answered: p.heard}, nil }
func (p *fakeProgram) Intact() bool            { return !p.gone }
func (p *fakeProgram) Tidy()                   { p.tidied++ }
func (p *fakeProgram) Close() error            { p.closed = true; return nil }

func TestKeeper(t *testing.T) {
	var ways []string
	var waysErr, attachErr error
	var swept int
	made := map[string][]*fakeProgram{}
	k := &Keeper{
		ways: func() ([]string, error) { return ways, waysErr },
		attach: func(name string) (program, error) {
			if attachErr != nil {
				return nil, attachErr
			}
			p := &fakeProgram{conns: 2}
			made[name] = append(made[name], p)
			return p, nil
		},
		sweep: func() { swept++ },
		on:    map[string]program{},
	}
	ways = []string{"eth0"}
	on := func(want ...string) {
		t.Helper()
		if got := k.Status().On; !slices.Equal(got, want) {
			t.Fatalf("on %v, want %v", got, want)
		}
	}

	k.Check()
	if swept != 0 {
		t.Error("a check did something before anybody asked for the program")
	}
	k.Want(false)
	on()
	if swept != 1 {
		t.Errorf("swept %d times", swept)
	}

	k.Want(true)
	k.Want(true)
	k.Check()
	on("eth0")
	if len(made["eth0"]) != 1 || swept != 1 {
		t.Errorf("attached %d times, swept %d times", len(made["eth0"]), swept)
	}

	// The default route now leads elsewhere.
	ways = []string{"eth0", "eth1"}
	k.Check()
	on("eth0", "eth1")
	if s := k.Status(); s.Conns != 4 || s.Err != nil || !s.Wanted {
		t.Errorf("status %+v", s)
	}
	made["eth1"][0].conns = 40 // and nothing that comes in by it gets to the program
	if err := k.Status().Err; !errors.Is(err, ErrConflict) || !strings.Contains(err.Error(), "eth1") {
		t.Errorf("40 connections and no answer: %v", err)
	}
	made["eth1"][0].heard = 1
	if err := k.Status().Err; err != nil {
		t.Errorf("40 connections and an answer: %v", err)
	}
	ways = []string{"eth1"}
	k.Check()
	on("eth1")
	if !made["eth0"][0].closed {
		t.Error("the program on the old interface was not closed")
	}

	// Somebody clears what was on the interface, and for a while it cannot be put back.
	made["eth1"][0].gone = true
	attachErr = errors.New("no")
	k.Check()
	on()
	if err := k.Status().Err; err == nil || !made["eth1"][0].closed {
		t.Errorf("error %v", err)
	}
	attachErr = nil
	k.Check()
	on("eth1")
	if err := k.Status().Err; err != nil {
		t.Errorf("still %v", err)
	}

	// One family's websites are reached by an interface that will not do.
	waysErr = ErrInterface
	k.Check()
	on("eth1")
	if err := k.Status().Err; !errors.Is(err, ErrInterface) {
		t.Errorf("error %v", err)
	}

	// The default route is gone for a moment, and with it what tells which interface it is.
	ways, waysErr = nil, errors.New("no way")
	k.Check()
	on("eth1")
	if made["eth1"][1].closed || k.Status().Err == nil {
		t.Errorf("without a default route: closed %v, error %v", made["eth1"][1].closed, k.Status().Err)
	}

	k.Want(false)
	on()
	if s := k.Status(); s.Wanted || !made["eth1"][1].closed {
		t.Errorf("status %+v", s)
	}
}

// What somebody takes away is back before the next check. What cannot be put back is tried again soon,
// but not again and again.
func TestWatch(t *testing.T) {
	tries := make(chan *fakeProgram, 1000)
	var refuse atomic.Bool
	var changed chan struct{}
	k := &Keeper{
		ways: func() ([]string, error) { return []string{"eth0"}, nil },
		attach: func(string) (program, error) {
			p := &fakeProgram{}
			tries <- p
			if refuse.Load() {
				return nil, errors.New("no")
			}
			return p, nil
		},
		sweep:   func() {},
		changes: func(<-chan struct{}) <-chan struct{} { return changed },
		on:      map[string]program{},
	}
	synctest.Test(t, func(t *testing.T) {
		ctx, cancel := context.WithCancel(t.Context())
		changed = make(chan struct{})
		refuse.Store(true) // the network is not up yet
		k.Want(true)
		<-tries
		go k.Watch(ctx)
		time.Sleep(4 * time.Second)
		if len(tries) != 2 {
			t.Errorf("%d tries within 4 seconds of the start", len(tries))
		}
		refuse.Store(false)
		time.Sleep(4 * time.Second)
		<-tries
		<-tries
		first := <-tries
		if on := k.Status().On; len(on) != 1 {
			t.Fatalf("on %v once it could be", on)
		}
		state := func() fakeProgram {
			k.mu.Lock()
			defer k.mu.Unlock()
			return *first
		}
		time.Sleep(3 * time.Minute)
		was := state().tidied
		changed <- struct{}{}
		synctest.Wait()
		if n := state().tidied - was; len(tries) != 0 || n != 1 {
			t.Errorf("nothing was missing: put on again %d times, tidied %d times", len(tries), n)
		}
		time.Sleep(2 * time.Second)
		k.mu.Lock()
		first.gone = true
		k.mu.Unlock()
		refuse.Store(true)
		changed <- struct{}{}
		synctest.Wait()
		if len(tries) != 1 || !state().closed {
			t.Fatalf("%d tries, closed %v", len(tries), state().closed)
		}
		<-tries
		go func() {
			for ctx.Err() == nil { // what the attempts that fail do
				select {
				case changed <- struct{}{}:
				case <-ctx.Done():
				}
				time.Sleep(100 * time.Millisecond)
			}
		}()
		time.Sleep(10 * time.Minute)
		if n := len(tries); n < 10 || n > 16 {
			t.Errorf("tried %d times in ten minutes what had just failed", n)
		}
		for len(tries) > 0 {
			<-tries
		}
		refuse.Store(false)
		time.Sleep(time.Minute + 2*time.Second)
		if len(tries) != 1 || len(k.Status().On) != 1 {
			t.Errorf("%d tries within the minute, on %v", len(tries), k.Status().On)
		}
		cancel()
		time.Sleep(2 * time.Second)
		synctest.Wait()
	})
}

// Somebody who takes it away every time is not fought: each time costs the interface what it is about
// to send.
func TestWatchGivesWay(t *testing.T) {
	var changed chan struct{}
	var theirs atomic.Bool
	tries := 0
	k := &Keeper{
		ways: func() ([]string, error) { return []string{"eth0"}, nil },
		attach: func(string) (program, error) {
			tries++
			p := &fakeProgram{}
			if theirs.Load() {
				p.gone = true
				select {
				case changed <- struct{}{}:
				default:
				}
			}
			return p, nil
		},
		sweep:   func() {},
		changes: func(<-chan struct{}) <-chan struct{} { return changed },
		on:      map[string]program{},
	}
	synctest.Test(t, func(t *testing.T) {
		ctx, cancel := context.WithCancel(t.Context())
		changed = make(chan struct{}, 1)
		k.Want(true)
		go k.Watch(ctx)
		time.Sleep(5 * time.Minute)
		theirs.Store(true)
		k.mu.Lock()
		k.on["eth0"].(*fakeProgram).gone = true
		tries = 0
		k.mu.Unlock()
		changed <- struct{}{}
		time.Sleep(time.Hour)
		k.mu.Lock()
		if tries < 50 || tries > 80 {
			t.Errorf("put on %d times within the hour somebody took it off each time", tries)
		}
		tries = 0
		k.mu.Unlock()
		if s := k.Status(); len(s.On) != 0 || !errors.Is(s.Err, ErrConflict) {
			t.Errorf("meanwhile: %+v", s)
		}

		theirs.Store(false)
		time.Sleep(5 * time.Minute)
		if s := k.Status(); tries != 1 || len(s.On) != 1 || s.Err != nil {
			t.Errorf("once they had stopped: put on %d times, %+v", tries, s)
		}
		k.mu.Lock()
		k.on["eth0"].(*fakeProgram).gone = true
		k.mu.Unlock()
		changed <- struct{}{}
		time.Sleep(100 * time.Millisecond)
		if s := k.Status(); tries != 2 || len(s.On) != 1 {
			t.Errorf("taken off once more: put on %d times, %+v", tries, s)
		}
		cancel()
		time.Sleep(2 * time.Second)
		synctest.Wait()
	})
}

// The compiled program is kept beside its source, so that building Mintyx takes no compiler for it.
func TestProgramIsOfItsSource(t *testing.T) {
	src, err := os.ReadFile("bpf/pathrtt.bpf.c")
	if err != nil {
		t.Fatal(err)
	}
	noted, err := os.ReadFile("bpf/SOURCE")
	if err != nil {
		t.Fatal(err)
	}
	sum := sha256.Sum256(src)
	if got := hex.EncodeToString(sum[:]); got != strings.TrimSpace(string(noted)) {
		t.Errorf("bpf/pathrtt.bpf.c has changed since bpf/pathrtt.bpf.o was compiled from it: run BPF=1 lab/run.sh")
	}
}
