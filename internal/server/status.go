package server

import (
	"fmt"
	"path/filepath"
	"sync"
	"time"

	"github.com/snakex21/devspace-go/internal/locales"
)

// StatusKind names a step of the server and its tunnel, for the console.
type StatusKind int

const (
	// StatusListening: the local server accepts requests at URL.
	StatusListening StatusKind = iota
	// StatusTunnelOff: --no-tunnel; local only.
	StatusTunnelOff
	// StatusStarting: a tunnel program starts (Provider, Label, Attempt of
	// Attempts).
	StatusStarting
	// StatusAttemptFailed: that attempt failed for Reason (ReasonKey).
	StatusAttemptFailed
	// StatusSwitching: the next provider (Label) is tried.
	StatusSwitching
	// StatusConnected: the tunnel program reports a connection.
	StatusConnected
	// StatusWaiting: waiting up to Total seconds for the address to work.
	StatusWaiting
	// StatusWaitDone ends StatusWaiting.
	StatusWaitDone
	// StatusActive: the public address URL (without /mcp) works.
	StatusActive
	// StatusCheckFailed: the address did not answer the check, but the
	// tunnel stays up and is shown anyway.
	StatusCheckFailed
	// StatusReconnecting / StatusReconnected: a short network drop.
	StatusReconnecting
	StatusReconnected
	// StatusExited: the tunnel program stopped; restart after Delay.
	StatusExited
	// StatusAllFailed: no tunnel works; next round after Delay.
	StatusAllFailed
	// StatusLocalOnly: no tunnel program is installed.
	StatusLocalOnly
	// StatusNamedInvalid: the permanent address file cannot be used.
	StatusNamedInvalid
	// StatusError: an error from the server log (Reason).
	StatusError
)

// StatusEvent is one step shown on the console.
type StatusEvent struct {
	Kind      StatusKind
	Time      time.Time
	Provider  string // "named", "cloudflared" or "pinggy"
	Label     string // shown name, e.g. "cloudflared (devspace.example.com)"
	Attempt   int
	Attempts  int
	ReasonKey string // e.g. "no_address", see tunnelFailure
	Reason    string // translated reason
	URL       string
	Permanent bool
	Changed   bool
	Total     int // seconds, for StatusWaiting
	Delay     time.Duration
}

// Observer receives the server's tunnel and listener status. The default
// prints it as plain lines (see plainStatus).
type Observer interface {
	Status(StatusEvent)
}

// SetObserver replaces the plain console lines, e.g. with a full-screen
// view. Call it before Start.
func (s *Server) SetObserver(o Observer) { s.observer = o }

func (s *Server) status(e StatusEvent) { observerOr(s.observer).Status(stamp(e)) }

// RestartTunnel stops the current tunnel (or its attempts) and starts a new
// round at once. It does nothing when the tunnel is off.
func (s *Server) RestartTunnel() {
	select {
	case s.restartTunnel <- struct{}{}:
	default:
	}
}

// LogPath is the server's log file (<stateDir>/logs/devspace.log).
func (s *Server) LogPath() string {
	if s.cfg == nil || s.cfg.StateDir == "" {
		return ""
	}
	return filepath.Join(s.cfg.StateDir, "logs", tunnelLogName)
}

func observerOr(o Observer) Observer {
	if o == nil {
		return defaultPlainStatus
	}
	return o
}

func stamp(e StatusEvent) StatusEvent {
	if e.Time.IsZero() {
		e.Time = time.Now()
	}
	return e
}

var defaultPlainStatus = &plainStatus{}

// plainStatus prints the status as short lines in the user's language and
// the address in a box, as the console always did. In a console the waiting
// line counts the seconds in place.
type plainStatus struct {
	mu       sync.Mutex
	stopTick chan struct{}
	tickDone chan struct{}
}

func (p *plainStatus) Status(e StatusEvent) {
	p.mu.Lock()
	defer p.mu.Unlock()
	if e.Kind != StatusWaiting {
		p.endWaitLocked()
	}
	switch e.Kind {
	case StatusStarting:
		if e.Attempts > 1 {
			fmt.Println(locales.T("tunnel.starting_attempt", e.Label, e.Attempt, e.Attempts))
		} else {
			fmt.Println(locales.T("tunnel.starting", e.Label))
		}
	case StatusAttemptFailed:
		if e.Attempts > 1 {
			fmt.Println(locales.T("tunnel.attempt_failed", e.Attempt, e.Reason))
		} else {
			fmt.Println(locales.T("tunnel.start_failed", e.Label, e.Reason))
		}
	case StatusSwitching:
		fmt.Println(locales.T("tunnel.switching", e.Label))
	case StatusConnected:
		fmt.Println(locales.T("tunnel.connected"))
	case StatusWaiting:
		waiting := locales.T("tunnel.waiting")
		if !stdoutIsTerminal() {
			fmt.Println(waiting)
			return
		}
		fmt.Printf("%s %d/%d s", waiting, 0, e.Total)
		stop, done := make(chan struct{}), make(chan struct{})
		p.stopTick, p.tickDone = stop, done
		go func() {
			defer close(done)
			ticker := time.NewTicker(time.Second)
			defer ticker.Stop()
			started := time.Now()
			for {
				select {
				case <-stop:
					fmt.Println()
					return
				case <-ticker.C:
					fmt.Printf("\r%s %d/%d s", waiting, min(seconds(time.Since(started)), e.Total), e.Total)
				}
			}
		}()
	case StatusActive:
		printTunnelURL(e.URL, e.Changed, e.Permanent)
	case StatusCheckFailed:
		fmt.Printf("! %s\n", locales.T("tunnel.check_failed", tunnelLogName))
	case StatusReconnecting:
		fmt.Printf("! %s\n", locales.T("tunnel.reconnecting"))
	case StatusReconnected:
		fmt.Println(locales.T("tunnel.reconnected"))
	case StatusExited:
		fmt.Printf("! %s\n", locales.T("tunnel.exited", roundDelay(e.Delay)))
	case StatusAllFailed:
		fmt.Printf("! %s\n", locales.T("tunnel.all_failed", roundDelay(e.Delay)))
	case StatusLocalOnly:
		fmt.Printf("! %s\n", locales.T("tunnel.local_only"))
	case StatusNamedInvalid:
		fmt.Printf("! %s\n", locales.T("tunnel.named_invalid", e.Reason))
	}
}

func (p *plainStatus) endWaitLocked() {
	if p.stopTick == nil {
		return
	}
	close(p.stopTick)
	<-p.tickDone
	p.stopTick, p.tickDone = nil, nil
}
