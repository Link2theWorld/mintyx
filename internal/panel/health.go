package panel

import (
	"context"
	"encoding/json"
	"net/http"
	"os"
	"sync"
	"time"

	"github.com/Link2theWorld/mintyx/internal/hosthealth"
	"github.com/Link2theWorld/mintyx/internal/notify"
)

const (
	settingHealthState = "health.state"
	// healthCheckEvery is how often the host alerts look at the server. Two checks in a row
	// confirm a change, so mail goes out 5 to 10 minutes after a disk fills up.
	healthCheckEvery = 5 * time.Minute
)

// healthRecord is the host alerts' persisted state plus why their last mail failed.
type healthRecord struct {
	hosthealth.AlertState
	AlertError string `json:"alertError,omitempty"`
}

func (r healthRecord) empty() bool {
	return r.LastCheckAt.IsZero() && len(r.Items) == 0 && len(r.Unsent) == 0 && r.AlertError == ""
}

// healthState holds the host alerts' record. It is read from the store once and kept in memory
// from then on, because a full disk may refuse to store it: an alert that went out must not go
// out again because its record could not be saved.
type healthState struct {
	// round admits one check at a time.
	round sync.Mutex

	mu     sync.Mutex
	loaded bool
	rec    healthRecord
	// unsaved: storing rec failed, so the store may still hold an older record.
	unsaved bool
}

type hostHealthDTO struct {
	hosthealth.Report
	// AlertError is why the last host alert mail failed, while host alerts are on.
	AlertError string `json:"alertError,omitempty"`
}

// getHostHealth answers with whatever readings it can take, always with 200: a reading it cannot
// take, such as memory in a container that hides it, is left out.
func (s *Server) getHostHealth(w http.ResponseWriter, r *http.Request) {
	out := hostHealthDTO{Report: s.hostHealth.Read()}
	if cfg, _, err := s.loadReachConfig(r.Context()); err == nil && hostAlertsOn(cfg) {
		if rec, _, err := s.loadHealthRecord(r.Context()); err == nil {
			out.AlertError = rec.AlertError
		}
	}
	writeJSON(w, http.StatusOK, out)
}

// hostAlertsOn: host alerts mail only when they are turned on and there is a server to mail through.
func hostAlertsOn(cfg reachConfigDTO) bool {
	return cfg.HostAlerts && cfg.SMTP.Host != ""
}

// loadHealthRecord returns the host alerts' record, reading it from the store the first time, and
// whether storing its latest version failed.
func (s *Server) loadHealthRecord(ctx context.Context) (rec healthRecord, unsaved bool, err error) {
	s.health.mu.Lock()
	defer s.health.mu.Unlock()
	if !s.health.loaded {
		raw, found, err := s.st.GetSetting(ctx, settingHealthState)
		if err != nil {
			return healthRecord{}, false, err
		}
		if found {
			if err := json.Unmarshal([]byte(raw), &s.health.rec); err != nil {
				// Losing it costs at most one alert again, or a recovery mail missed.
				s.log.Warn("panel: stored host health state unreadable, starting over", "err", err)
				s.health.rec = healthRecord{}
			}
		}
		s.health.loaded = true
	}
	return s.health.rec, s.health.unsaved, nil
}

// saveHealthRecord makes rec the record, then stores it. The record in memory stands even when
// storing fails: the next check stores it again.
func (s *Server) saveHealthRecord(ctx context.Context, rec healthRecord) error {
	raw, err := json.Marshal(rec)
	if err != nil {
		return err
	}
	s.health.mu.Lock()
	s.health.rec, s.health.loaded = rec, true
	s.health.mu.Unlock()

	s.mu.Lock()
	err = s.st.SetSetting(context.WithoutCancel(ctx), settingHealthState, string(raw))
	s.mu.Unlock()

	s.health.mu.Lock()
	s.health.unsaved = err != nil
	s.health.mu.Unlock()
	return err
}

// forgetHostAlerts drops what earlier checks saw, as a check does with host alerts off. Saving
// them off does it at once: turned back on before the next check, alerts start afresh rather
// than stay silent about a disk they had already mailed about.
func (s *Server) forgetHostAlerts(ctx context.Context) {
	s.health.round.Lock()
	defer s.health.round.Unlock()
	rec, unsaved, err := s.loadHealthRecord(ctx)
	if err == nil && (!rec.empty() || unsaved) {
		err = s.saveHealthRecord(ctx, healthRecord{})
	}
	if err != nil {
		// The next check with host alerts off forgets them instead.
		s.log.Warn("panel: host alert state not cleared", "err", err)
	}
}

// serverName names this server in host alert mail, for an owner with several: the public host
// its lines use, else its hostname.
func (s *Server) serverName(ctx context.Context) string {
	if h, _, err := s.st.GetSetting(ctx, settingPublicHost); err == nil && h != "" {
		return h
	}
	if h, err := os.Hostname(); err == nil && h != "" {
		return h
	}
	return "Mintyx"
}

// HealthRunner checks the server every healthCheckEvery while host alerts are on, and mails
// when a disk or the memory runs out, or recovers. It wakes more often than it checks, so
// alerts turned on take effect within one wake-up.
type HealthRunner struct {
	s    *Server
	wake time.Duration

	mu     sync.Mutex
	cancel context.CancelFunc
	done   chan struct{}
}

func (s *Server) NewHealthRunner(wake time.Duration) *HealthRunner {
	return &HealthRunner{s: s, wake: wake}
}

// Tick checks the server if host alerts are on and the last check is healthCheckEvery old, and
// mails what the check confirms; ran reports whether it checked. With host alerts off it
// forgets what earlier checks saw.
//
// A check counts as due from half a wake-up before healthCheckEvery is up. Each check reads the
// clock a moment after its wake-up, at times a little sooner than the last check did; held to the
// full healthCheckEvery, about every other check would wait for one more wake-up.
func (r *HealthRunner) Tick(ctx context.Context) (ran bool, err error) {
	s := r.s
	s.health.round.Lock()
	defer s.health.round.Unlock()
	cfg, password, err := s.loadReachConfig(ctx)
	if err != nil {
		return false, err
	}
	rec, unsaved, err := s.loadHealthRecord(ctx)
	if err != nil {
		return false, err
	}
	if !hostAlertsOn(cfg) {
		// Turned back on later, alerts start afresh rather than mail a recovery from long ago.
		if rec.empty() && !unsaved {
			return false, nil
		}
		return false, s.saveHealthRecord(ctx, healthRecord{})
	}
	now := s.now()
	if since := now.Sub(rec.LastCheckAt); !rec.LastCheckAt.IsZero() && since >= 0 && since < healthCheckEvery-r.wake/2 {
		return false, nil
	}

	rec.AlertState = rec.AlertState.Apply(s.hostHealth.Read(), now)
	if len(rec.Unsent) > 0 {
		subject, body := hosthealth.AlertMail(rec.Unsent, s.serverName(ctx))
		msg := notify.Message{From: cfg.SMTP.From, To: cfg.SMTP.To, Subject: subject, Body: body}
		switch err := notify.Send(ctx, cfg.SMTP.server(password), msg); {
		case err == nil:
			rec.Unsent, rec.AlertError = nil, ""
		case ctx.Err() == nil:
			// Unsent stays, so the next check sends the same mail again.
			rec.AlertError = err.Error()
			s.log.Warn("panel: host alert mail failed", "err", err)
		}
	}
	return true, s.saveHealthRecord(ctx, rec)
}

// Start runs Tick every wake until Stop or ctx is done. Starting twice is a no-op.
func (r *HealthRunner) Start(ctx context.Context) {
	r.mu.Lock()
	defer r.mu.Unlock()
	if r.cancel != nil {
		return
	}
	ctx, r.cancel = context.WithCancel(ctx)
	r.done = make(chan struct{})
	go func(done chan struct{}) {
		defer close(done)
		t := time.NewTicker(r.wake)
		defer t.Stop()
		for {
			select {
			case <-ctx.Done():
				return
			case <-t.C:
				if _, err := r.Tick(ctx); err != nil && ctx.Err() == nil {
					r.s.log.Warn("panel: host health tick", "err", err)
				}
			}
		}
	}(r.done)
}

// Stop cancels the loop and waits for an in-flight check to finish.
func (r *HealthRunner) Stop() {
	r.mu.Lock()
	cancel, done := r.cancel, r.done
	r.cancel, r.done = nil, nil
	r.mu.Unlock()
	if cancel != nil {
		cancel()
		<-done
	}
}
