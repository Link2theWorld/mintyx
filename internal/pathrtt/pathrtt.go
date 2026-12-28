// Package pathrtt keeps what a website can time about a connection in step with how far away its
// visitor is, on a server that is the last of a chain. The website talks TCP to this server's kernel,
// which answers within milliseconds, and TLS to the visitor, who is much further off; and it can make
// the kernel answer whenever it likes. A program in the kernel, bpf/pathrtt.bpf.c, holds back what the
// kernel says until the visitor could have said it. Which connections, and by how much, it learns from
// a mark that Mintyx's build of Xray puts on them (build/xray).
//
// What a visitor sends goes out without delay: it is late already by as much as they are away.
package pathrtt

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"maps"
	"slices"
	"sync"
	"time"
)

// Counts is what the program has done since it was put on.
type Counts struct {
	// Conns is the connections it kept in step, Held the packets it held back for that.
	Conns, Held uint64
	// Reacked is the packets that acknowledged less than the kernel would have; Repeats what the
	// kernel sent again, and Spared how much of that the website turned out to have.
	Reacked, Repeats, Spared uint64
	// Answered is how many of the connections it has seen anything come in for.
	Answered uint64
}

func (c *Counts) add(o Counts) {
	c.Conns += o.Conns
	c.Held += o.Held
	c.Reacked += o.Reacked
	c.Repeats += o.Repeats
	c.Spared += o.Spared
	c.Answered += o.Answered
}

// ErrUnsupported is a system the program cannot run on.
var ErrUnsupported = errors.New("this takes Linux 6.1 or later")

// ErrInterface is a way to the websites the program cannot be put on.
var ErrInterface = errors.New("websites are reached through an interface that is no Ethernet")

// ErrConflict is somebody else's doing on the interface that leaves the program no room, or nothing
// to go by.
var ErrConflict = errors.New("something else on this server is in the way")

// unanswered is how many connections without an answer that it saw say that it sees none.
const unanswered = 20

// patience is how many times in a row the program is put back at once after somebody took it away.
const patience = 10

// Status is whether the program is at work.
type Status struct {
	// Wanted is whether a line needs it.
	Wanted bool
	// On is the network interfaces it is on.
	On []string
	// Err is what keeps it from working, or from working for every website; nil if nothing does.
	Err error
	Counts
}

// program is the kernel's part, on one interface.
type program interface {
	Counts() (Counts, error)
	// Intact is false once somebody has taken any of it away.
	Intact() bool
	// Tidy takes off it what somebody has added.
	Tidy()
	Close() error
}

// Keeper has the program on this server's ways to the websites while it is wanted.
type Keeper struct {
	Logger *slog.Logger
	// ways names the interfaces websites are reached through. With an error it may still name some.
	ways   func() ([]string, error)
	attach func(name string) (program, error)
	// sweep takes away what one that did not get to Close has left.
	sweep func()
	// changes says, until done, whenever somebody has done something to the network interfaces; it
	// is closed when it no longer can, and nil where it never could.
	changes func(done <-chan struct{}) <-chan struct{}

	mu     sync.Mutex
	swept  bool
	wanted bool
	on     map[string]program
	err    error
}

// NewKeeper returns a Keeper that has nothing on yet.
func NewKeeper(logger *slog.Logger) *Keeper {
	return &Keeper{Logger: logger, ways: waysOut, attach: attach, sweep: sweep, changes: changes, on: map[string]program{}}
}

// Want puts the program on, or takes it off. What keeps it from working is in Status: a line works
// without it, as it would without the switch.
func (k *Keeper) Want(on bool) {
	k.mu.Lock()
	defer k.mu.Unlock()
	k.wanted = on
	k.settle()
}

// Check puts right what has changed since: an interface that was taken down and made anew, a default
// route that leads elsewhere, somebody clearing what was on it.
func (k *Keeper) Check() {
	k.mu.Lock()
	defer k.mu.Unlock()
	if k.wanted {
		k.settle()
	}
}

// restore puts what is on back to how it was, and reports whether any of it was gone. Not again, it
// takes off the rest of that instead, with which nothing would get to the websites. What could not be
// put on is left to Check: trying makes changes, too.
func (k *Keeper) restore(again bool) (gone bool) {
	k.mu.Lock()
	defer k.mu.Unlock()
	for _, name := range slices.Collect(maps.Keys(k.on)) {
		if p := k.on[name]; p.Intact() {
			p.Tidy()
			continue
		}
		gone = true
		if !again {
			k.off(name)
			k.note(fmt.Errorf("%w: it keeps taking the program off %s", ErrConflict, name))
		}
	}
	if gone && again {
		k.settle()
	}
	return gone
}

// Watch checks once a minute until ctx is done, and puts back at once what somebody took away: without
// its queue nothing gets to the websites. While the network is starting, or restarting, that takes
// more than one try: at first, and after something was gone, it checks a second later, then two, four
// and so on up to the minute. With somebody who takes it away every time, once a minute has to do:
// each time costs the interface what it is about to send.
func (k *Keeper) Watch(ctx context.Context) {
	changes := k.changes(ctx.Done())
	pause := time.Second
	next := time.NewTimer(pause)
	defer next.Stop()
	times, calm := 0, true // that it was gone, and whether it has not been since the last check
	for {
		select {
		case <-ctx.Done():
			return
		case <-next.C:
			k.Check()
			if changes == nil {
				changes = k.changes(ctx.Done())
			}
			if calm && pause == time.Minute {
				times = 0
			}
			calm = true
			pause = min(2*pause, time.Minute)
			next.Reset(pause)
		case _, ok := <-changes:
			if !ok {
				changes = nil
				continue
			}
			if k.restore(times < patience) {
				calm = false
				pause = time.Second
				if times++; times > patience {
					pause = time.Minute
				}
				next.Reset(pause)
			}
			time.Sleep(time.Second) // they may come one after another
		}
	}
}

// off takes the program off an interface it is on. Callers hold k.mu.
func (k *Keeper) off(name string) {
	p := k.on[name]
	delete(k.on, name)
	if err := p.Close(); err != nil && k.Logger != nil {
		k.Logger.Warn("visitors' distance: could not take everything off", "interface", name, "error", err)
	}
}

// note keeps what is wrong, nil if nothing is. Callers hold k.mu.
func (k *Keeper) note(err error) {
	if err != nil && k.Logger != nil && (k.err == nil || k.err.Error() != err.Error()) {
		k.Logger.Warn("visitors' distance: websites are not shown it, or not all of them", "error", err)
	}
	k.err = err
}

// settle makes what is on what should be. Callers hold k.mu.
func (k *Keeper) settle() {
	if !k.swept {
		k.sweep()
		k.swept = true
	}
	var names []string
	var errs []error
	if k.wanted {
		var err error
		if names, err = k.ways(); err != nil {
			errs = append(errs, err)
		}
	}
	for _, name := range slices.Sorted(maps.Keys(k.on)) {
		p := k.on[name]
		// With no way there at all, the one there was may well come back.
		if (slices.Contains(names, name) || k.wanted && len(names) == 0) && p.Intact() {
			p.Tidy()
			continue
		}
		k.off(name)
	}
	for _, name := range names {
		if k.on[name] != nil {
			continue
		}
		p, err := k.attach(name)
		if err != nil {
			errs = append(errs, err)
			continue
		}
		k.on[name] = p
		if k.Logger != nil {
			k.Logger.Info("visitors' distance: websites are shown it", "interface", name)
		}
	}
	k.note(errors.Join(errs...))
}

// Status is how it is going.
func (k *Keeper) Status() Status {
	k.mu.Lock()
	defer k.mu.Unlock()
	s := Status{Wanted: k.wanted, On: slices.Sorted(maps.Keys(k.on)), Err: k.err}
	for _, name := range s.On {
		c, err := k.on[name].Counts()
		if err != nil {
			continue
		}
		s.Counts.add(c)
		if c.Conns >= unanswered && c.Answered == 0 {
			s.Err = errors.Join(s.Err, fmt.Errorf("%w: nothing that comes in by %s gets to the program", ErrConflict, name))
		}
	}
	return s
}
