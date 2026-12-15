package server

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"math/rand/v2"
	"net"
	"net/http"
	"net/url"
	"os"
	"os/exec"
	"path/filepath"
	"regexp"
	"runtime"
	"strings"
	"sync"
	"time"
	"unicode/utf8"

	"github.com/rs/zerolog/log"
	"github.com/snakex21/devspace-go/internal/config"
	"github.com/snakex21/devspace-go/internal/locales"
	"github.com/snakex21/devspace-go/internal/procutil"
)

const (
	// cloudflaredConnectTimeout bounds the wait for the quick tunnel URL and
	// for cloudflared's first "Registered tunnel connection" line.
	cloudflaredConnectTimeout = 60 * time.Second
	// pinggyConnectTimeout bounds the wait for pinggy's URL. ssh runs with
	// BatchMode, so it never waits for a password or host-key prompt.
	pinggyConnectTimeout   = 30 * time.Second
	cloudflaredMaxAttempts = 2
	tunnelProbeInterval    = 500 * time.Millisecond
	tunnelProbeMaxInterval = 5 * time.Second
	maxTunnelLogLine       = 64 * 1024
)

// tunnelReadyTimeout bounds the end-to-end check (an MCP initialize through
// the public URL) after a tunnel is announced. A slow check never stops a
// connected tunnel. A variable so tests can shorten it.
var tunnelReadyTimeout = 90 * time.Second

var (
	cloudflaredURLPattern = regexp.MustCompile(`https://[a-zA-Z0-9-]+\.trycloudflare\.com\b`)
	// Tunnel hosts have at least two labels before pinggy.<tld>, for example
	// abc.a.pinggy.link or rnxyz-1-2-3-4.a.free.pinggy.link. This also keeps
	// banner links such as https://dashboard.pinggy.io from being taken as the
	// tunnel URL.
	pinggyURLPattern = regexp.MustCompile(`https://[a-zA-Z0-9-]+(\.[a-zA-Z0-9-]+)+\.pinggy\.(link|online|io|xyz)\b`)
	// cloudflared prints this once an edge connection is up. The quick
	// tunnel URL is printed before that, when nothing is connected yet.
	cloudflaredConnectedPattern = regexp.MustCompile(`Registered tunnel connection`)
	// cloudflared prints one of these when an edge connection drops (network
	// loss, sleep, a Wi-Fi switch). It reconnects by itself and keeps the
	// same address, so the tunnel is not restarted.
	cloudflaredDroppedPattern = regexp.MustCompile(`(?i)Unregistered tunnel connection|Connection terminated|Serve tunnel error|failed to serve tunnel connection|Retrying connection in`)
	connIndexPattern          = regexp.MustCompile(`connIndex=(\d+)`)
)

// tunnelProcess owns a child until Wait finishes, including on startup failure.
// err is read only after done closes.
type tunnelProcess struct {
	url      string
	provider string
	// verify checks url end to end (an MCP initialize through /mcp);
	// verified records a passed check. Neither ever stops the tunnel.
	verify   func(context.Context) error
	verified bool
	// permanent marks a named tunnel: its address never changes, and a
	// failed check means it is misconfigured, so the next tunnel is tried.
	permanent bool
	done      chan struct{}
	cancel    context.CancelFunc
	err       error
}

func (p *tunnelProcess) stop() {
	if p.cancel != nil {
		p.cancel()
	}
	if p.done != nil {
		<-p.done
	}
}

type tunnelProvider func(context.Context, string) (*tunnelProcess, error)

// tunnelStarter launches one tunnel. It returns errNoTunnelProvider when no
// tunnel program is installed, so the supervisor does not retry forever.
type tunnelStarter func(context.Context, string) (*tunnelProcess, error)

var errNoTunnelProvider = errors.New("no tunnel program (cloudflared or ssh) found")

// errProgramMissing marks a provider whose program is not installed.
var errProgramMissing = errors.New("tunnel program not installed")

func (s *Server) startTunnel(ctx context.Context, origin string) (*tunnelProcess, error) {
	return s.startTunnelChain(ctx, origin, s.tunnelProviders(origin))
}

// tunnelProviders lists the tunnels to try, in order: the permanent address
// (a Cloudflare named tunnel, only when the user set one up), a cloudflared
// quick tunnel (twice) and pinggy. config.Tunnel can pick a single one.
func (s *Server) tunnelProviders(origin string) []namedProvider {
	quick := namedProvider{name: "cloudflared", label: "cloudflared", attempts: cloudflaredMaxAttempts, start: s.startCloudflared}
	pinggy := namedProvider{name: "pinggy", label: "pinggy", attempts: 1, start: s.startPinggy}
	var named *namedProvider
	if s.cfg != nil {
		tunnel, err := s.cfg.LoadNamedTunnel()
		switch {
		case err != nil:
			s.console.logf("permanent address not used: %v", err)
			fmt.Printf("! %s\n", locales.T("tunnel.named_invalid", config.NamedTunnelFile))
		case tunnel.Configured():
			named = &namedProvider{name: "named", label: "cloudflared (" + tunnel.Hostname + ")", attempts: 1, start: s.startNamedCloudflared(tunnel)}
		}
	}
	mode := ""
	if s.cfg != nil {
		mode = s.cfg.TunnelProvider()
	}
	switch mode {
	case "pinggy":
		return []namedProvider{pinggy}
	case "quick":
		return []namedProvider{quick}
	case "named":
		if named != nil {
			return []namedProvider{*named}
		}
	}
	if named != nil {
		return []namedProvider{*named, quick, pinggy}
	}
	return []namedProvider{quick, pinggy}
}

type namedProvider struct {
	name     string // "named", "cloudflared" or "pinggy"
	label    string // shown in the console lines
	attempts int
	start    tunnelProvider
}

// startTunnelWithProviders tries cloudflared (twice) and then pinggy; a nil
// provider is skipped. A provider returns (nil, nil) when its program is not
// installed. Every attempt gets a "starting" line and, when it fails, one
// short line with the reason in plain words; the details go to the log.
func (s *Server) startTunnelWithProviders(ctx context.Context, origin string, cloudflared, pinggy tunnelProvider) (*tunnelProcess, error) {
	var providers []namedProvider
	if cloudflared != nil {
		providers = append(providers, namedProvider{"cloudflared", "cloudflared", cloudflaredMaxAttempts, cloudflared})
	}
	if pinggy != nil {
		providers = append(providers, namedProvider{"pinggy", "pinggy", 1, pinggy})
	}
	return s.startTunnelChain(ctx, origin, providers)
}

// startTunnelChain tries providers in order, each up to its attempts.
func (s *Server) startTunnelChain(ctx context.Context, origin string, providers []namedProvider) (*tunnelProcess, error) {
	var lastErr error
	installed := false
	for i, provider := range providers {
		for attempt := 1; attempt <= provider.attempts; attempt++ {
			if ctx.Err() != nil {
				return nil, ctx.Err()
			}
			if provider.attempts > 1 {
				fmt.Println(locales.T("tunnel.starting_attempt", provider.label, attempt, provider.attempts))
			} else {
				fmt.Println(locales.T("tunnel.starting", provider.label))
			}
			tunnel, err := provider.start(ctx, origin)
			if ctx.Err() != nil {
				if tunnel != nil {
					tunnel.stop()
				}
				return nil, ctx.Err()
			}
			switch {
			case err == nil && tunnel == nil:
				err = errProgramMissing
			case err == nil:
				installed = true
				tunnel.provider = provider.name
				if err = s.announceTunnel(ctx, tunnel); err == nil {
					return tunnel, nil
				}
				// The address never appeared in DNS, or a permanent address
				// does not answer: nobody can use this tunnel, try the next.
				tunnel.stop()
				if ctx.Err() != nil {
					return nil, ctx.Err()
				}
			default:
				installed = true
			}
			lastErr = err
			s.console.logf("%s attempt %d failed: %v", provider.name, attempt, err)
			log.Debug().Err(err).Str("provider", provider.name).Msg("tunnel startup failed")
			reason := tunnelFailureReason(provider.name, origin, err)
			if provider.attempts > 1 {
				fmt.Println(locales.T("tunnel.attempt_failed", attempt, reason))
			} else {
				fmt.Println(locales.T("tunnel.start_failed", provider.label, reason))
			}
			if errors.Is(err, errProgramMissing) {
				break
			}
		}
		if i+1 < len(providers) {
			fmt.Println(locales.T("tunnel.switching", providers[i+1].label))
		}
	}
	if ctx.Err() != nil {
		return nil, ctx.Err()
	}
	if !installed {
		return nil, errNoTunnelProvider
	}
	return nil, lastErr
}

// tunnelStartError describes a tunnel program that did not connect. output
// keeps its last lines so the reason can be told in plain words.
type tunnelStartError struct {
	kind   string // "exited", "no_url" or "no_connection"
	after  time.Duration
	output []string
	err    error
}

func (e *tunnelStartError) Error() string {
	switch e.kind {
	case "no_url":
		return fmt.Sprintf("no public URL after %s", e.after)
	case "no_connection":
		return fmt.Sprintf("no tunnel connection after %s", e.after)
	}
	if e.err == nil {
		return "tunnel program exited before it was connected"
	}
	return fmt.Sprintf("tunnel program exited: %v", e.err)
}

func (e *tunnelStartError) Unwrap() error { return e.err }

var (
	// No internet, no DNS, or the server's port is blocked.
	tunnelOfflinePattern = regexp.MustCompile(`(?i)no such host|could not resolve hostname|network is unreachable|no route to host|i/o timeout|connection timed out|operation timed out|connection refused|connectex|actively refused`)
	// The trycloudflare.com API did not hand out a tunnel (for example
	// "failed to parse quick Tunnel ID: invalid UUID length: 0").
	quickTunnelRefusedPattern = regexp.MustCompile(`(?i)quick tunnel`)
	// The SSH server dropped the connection before the handshake: the
	// network blocks SSH on port 443, or pinggy limits connections.
	sshClosedPattern = regexp.MustCompile(`(?i)kex_exchange_identification|connection closed by|connection reset`)
	sshDeniedPattern = regexp.MustCompile(`(?i)permission denied|remote port forwarding failed`)
	// cloudflared rejects a wrong or revoked named tunnel token.
	namedTokenPattern = regexp.MustCompile(`(?i)token|unauthori[sz]ed`)
)

// tunnelFailureReason turns a startup error into a short translated reason.
func tunnelFailureReason(provider, origin string, err error) string {
	var startErr *tunnelStartError
	switch {
	case errors.Is(err, errAddressNotAnswering):
		return locales.T("tunnel.reason.named_check", origin)
	case errors.Is(err, errProgramMissing):
		if provider == "pinggy" {
			return locales.T("tunnel.reason.ssh_missing")
		}
		return locales.T("tunnel.reason.not_found", "cloudflared")
	case errors.Is(err, errAddressNeverActive):
		return locales.T("tunnel.reason.not_in_dns", seconds(tunnelReadyTimeout))
	case errors.As(err, &startErr):
		switch startErr.kind {
		case "no_url":
			return locales.T("tunnel.reason.no_url", seconds(startErr.after))
		case "no_connection":
			return locales.T("tunnel.reason.no_connection", seconds(startErr.after))
		}
		output := strings.Join(startErr.output, "\n")
		switch {
		case tunnelOfflinePattern.MatchString(output):
			return locales.T("tunnel.reason.offline")
		case provider == "named" && namedTokenPattern.MatchString(output):
			return locales.T("tunnel.reason.token_invalid")
		case provider == "cloudflared" && quickTunnelRefusedPattern.MatchString(output):
			return locales.T("tunnel.reason.no_address")
		case provider == "pinggy" && sshClosedPattern.MatchString(output):
			return locales.T("tunnel.reason.pinggy_closed")
		case provider == "pinggy" && sshDeniedPattern.MatchString(output):
			return locales.T("tunnel.reason.pinggy_denied")
		}
	}
	program := provider
	switch provider {
	case "pinggy":
		program = "ssh"
	case "named":
		program = "cloudflared"
	}
	return locales.T("tunnel.reason.crashed", program, tunnelLogName)
}

func seconds(d time.Duration) int {
	return int(d.Round(time.Second) / time.Second)
}

// errAddressNeverActive reports a tunnel whose public host name the DNS
// still does not know after tunnelReadyTimeout. Cloudflare's edge then
// answers "Error 1016: Origin DNS error", so the tunnel is useless even
// though cloudflared registered a connection.
var errAddressNeverActive = errors.New("the public address never appeared in DNS")

// errAddressNotAnswering reports a permanent address (named tunnel) whose
// end-to-end check failed, usually because its public hostname in the
// Cloudflare dashboard points to another local address or port.
var errAddressNotAnswering = errors.New("the permanent address does not reach this server")

// stdoutIsTerminal reports whether a line can be rewritten in place with \r.
func stdoutIsTerminal() bool {
	info, err := os.Stdout.Stat()
	return err == nil && info.Mode()&os.ModeCharDevice != 0
}

// announceTunnel prints "connected" and "waiting for the address" (with the
// elapsed seconds on the same line in a console), waits until the public URL
// really works (its host name is in DNS and an MCP initialize through it
// reaches this server) and then prints the box, so the address is not pasted
// into ChatGPT before it can be resolved. If the check still fails after
// tunnelReadyTimeout for another reason (for example a firewall on this
// computer), the box is printed anyway and the tunnel stays up. Only a host
// name that DNS still does not know is an error.
func (s *Server) announceTunnel(ctx context.Context, tunnel *tunnelProcess) error {
	if tunnel.verify != nil && tunnel.done != nil {
		fmt.Println(locales.T("tunnel.connected"))
		waiting := locales.T("tunnel.waiting")
		total := seconds(tunnelReadyTimeout)
		live := stdoutIsTerminal()
		if live {
			fmt.Printf("%s %d/%d s", waiting, 0, total)
		} else {
			fmt.Println(waiting)
		}
		started := time.Now()
		ticker := time.NewTicker(time.Second)
		checkCtx, cancel := context.WithTimeout(ctx, tunnelReadyTimeout)
		result := make(chan error, 1)
		go func() { result <- tunnel.verify(checkCtx) }()
		var err error
		exited := false
	wait:
		for {
			select {
			case err = <-result:
				break wait
			case <-tunnel.done:
				cancel()
				<-result
				exited = true
				break wait
			case <-ticker.C:
				if live {
					fmt.Printf("\r%s %d/%d s", waiting, min(seconds(time.Since(started)), total), total)
				}
			}
		}
		ticker.Stop()
		cancel()
		if live {
			fmt.Println()
		}
		if exited {
			s.console.logf("tunnel exited before the check through %s/mcp passed", tunnel.url)
			return nil
		}
		if ctx.Err() != nil {
			return nil
		}
		var dnsErr *net.DNSError
		switch {
		case err == nil:
			tunnel.verified = true
			s.console.logf("check passed: the MCP server answers through %s/mcp", tunnel.url)
		case errors.As(err, &dnsErr) && dnsErr.IsNotFound:
			s.console.logf("%s is still unknown to DNS after %s: %v", tunnel.url, tunnelReadyTimeout, err)
			return fmt.Errorf("%w: %s", errAddressNeverActive, tunnel.url)
		case tunnel.permanent:
			s.console.logf("check through %s/mcp did not pass in %s: %v", tunnel.url, tunnelReadyTimeout, err)
			return fmt.Errorf("%w: %v", errAddressNotAnswering, err)
		default:
			s.console.logf("check through %s/mcp did not pass in %s (the tunnel stays up): %v", tunnel.url, tunnelReadyTimeout, err)
			fmt.Printf("! %s\n", locales.T("tunnel.check_failed", tunnelLogName))
		}
	}
	changed := s.lastTunnelURL != "" && s.lastTunnelURL != tunnel.url
	s.lastTunnelURL = tunnel.url
	printTunnelURL(tunnel.url, changed, tunnel.permanent)
	return nil
}

// backoffPolicy spaces out tunnel restarts: exponential growth from base up
// to max, with "equal jitter" (a random delay in [d/2, d]) so that many
// instances do not retry in lockstep. A tunnel that stayed up for at least
// resetAfter counts as healthy, and the next failure starts from base again.
type backoffPolicy struct {
	base       time.Duration
	max        time.Duration
	resetAfter time.Duration
}

// max is one minute so the tunnel comes back soon after the internet does
// (after sleep, a Wi-Fi switch, or starting offline).
var defaultTunnelBackoff = backoffPolicy{base: 5 * time.Second, max: time.Minute, resetAfter: 2 * time.Minute}

func (p backoffPolicy) delay(attempt int, random func(int64) int64) time.Duration {
	d := p.base
	for i := 0; i < attempt && d < p.max; i++ {
		d *= 2
	}
	if d > p.max {
		d = p.max
	}
	half := d / 2
	if half <= 0 {
		return d
	}
	return half + time.Duration(random(int64(half)+1))
}

// superviseTunnel keeps a public tunnel running until ctx is canceled. When
// the tunnel process exits (network loss, sleep/hibernation, a crash of the
// tunnel program) it is restarted with backoff. A restarted Quick Tunnel gets
// a new URL, which is printed in a new box.
func superviseTunnel(ctx context.Context, origin string, start tunnelStarter, policy backoffPolicy, console *tunnelConsole) {
	attempt := 0
	for {
		tunnel, err := start(ctx, origin)
		if ctx.Err() != nil {
			if tunnel != nil {
				tunnel.stop()
			}
			return
		}
		if errors.Is(err, errNoTunnelProvider) {
			console.logf("no tunnel program found; server is available locally only")
			fmt.Printf("! %s\n", locales.T("tunnel.local_only"))
			return
		}
		exited := false
		if tunnel != nil {
			startedAt := time.Now()
			select {
			case <-ctx.Done():
				tunnel.stop()
				return
			case <-tunnel.done:
				tunnel.stop()
				exited = true
				log.Warn().Err(tunnel.err).Msg("tunnel exited; public URL is no longer active; server remains available locally")
			}
			if time.Since(startedAt) >= policy.resetAfter {
				attempt = 0
			}
		}
		delay := policy.delay(attempt, rand.Int64N)
		attempt++
		if exited {
			fmt.Printf("! %s\n", locales.T("tunnel.exited", roundDelay(delay)))
		} else {
			// No tunnel could start (no internet, after sleep, a refused
			// address): say when the next round begins, never exit.
			fmt.Printf("! %s\n", locales.T("tunnel.all_failed", roundDelay(delay)))
		}
		console.logf("restarting tunnel in %s (attempt %d)", roundDelay(delay), attempt)
		timer := time.NewTimer(delay)
		select {
		case <-ctx.Done():
			timer.Stop()
			return
		case <-timer.C:
		}
	}
}

func roundDelay(d time.Duration) time.Duration {
	if d >= time.Second {
		return d.Round(time.Second)
	}
	return d.Round(time.Millisecond)
}

func (s *Server) startCloudflared(ctx context.Context, origin string) (*tunnelProcess, error) {
	executable := findCloudflaredExecutable()
	if executable == "" {
		return nil, nil
	}
	console := s.console
	console.logf("cloudflared: %s", executable)
	return startTunnelProcess(ctx, tunnelSpec{
		command: func(ctx context.Context) *exec.Cmd {
			return exec.CommandContext(ctx, executable, "tunnel", "--no-autoupdate", "--url", origin)
		},
		urlPattern:       cloudflaredURLPattern,
		connectedPattern: cloudflaredConnectedPattern,
		droppedPattern:   cloudflaredDroppedPattern,
		connectTimeout:   cloudflaredConnectTimeout,
		probe:            waitForTunnelHealth,
		output:           console.raw("cloudflared"),
	})
}

// startNamedCloudflared runs the user's Cloudflare named tunnel. The token
// is passed in the environment (TUNNEL_TOKEN), so it is not visible in the
// process list, and it is never logged. Its public hostname and the local
// service behind it are set in the Cloudflare dashboard.
func (s *Server) startNamedCloudflared(named config.NamedTunnel) tunnelProvider {
	return func(ctx context.Context, origin string) (*tunnelProcess, error) {
		executable := findCloudflaredExecutable()
		if executable == "" {
			return nil, nil
		}
		s.console.logf("cloudflared (permanent address %s): %s", named.Hostname, executable)
		tunnel, err := startTunnelProcess(ctx, namedTunnelSpec(executable, named, s.console))
		if tunnel != nil {
			tunnel.permanent = true
		}
		return tunnel, err
	}
}

// namedTunnelSpec runs "cloudflared tunnel run" for a named tunnel. The token
// goes in the environment only, and is masked in the program's output before
// it reaches the log or the screen (cloudflared may echo its settings). The
// address is the configured hostname.
func namedTunnelSpec(executable string, named config.NamedTunnel, console *tunnelConsole) tunnelSpec {
	raw := console.raw("cloudflared")
	return tunnelSpec{
		command: func(ctx context.Context) *exec.Cmd {
			cmd := exec.CommandContext(ctx, executable, "tunnel", "--no-autoupdate", "run")
			cmd.Env = append(os.Environ(), "TUNNEL_TOKEN="+named.Token)
			return cmd
		},
		fixedURL:         named.URL(),
		connectedPattern: cloudflaredConnectedPattern,
		droppedPattern:   cloudflaredDroppedPattern,
		connectTimeout:   cloudflaredConnectTimeout,
		probe:            waitForTunnelHealth,
		output: func(line string) {
			raw(strings.ReplaceAll(line, named.Token, "[token hidden]"))
		},
	}
}

func (s *Server) startPinggy(ctx context.Context, origin string) (*tunnelProcess, error) {
	executable, err := exec.LookPath("ssh")
	if err != nil {
		return nil, nil
	}
	originURL, err := url.Parse(origin)
	if err != nil {
		return nil, err
	}
	// Forward to the actual bound address, including an ephemeral port or IPv6.
	target := "0:" + net.JoinHostPort(originURL.Hostname(), originURL.Port())
	console := s.console
	console.logf("ssh: %s", executable)
	return startTunnelProcess(ctx, tunnelSpec{
		command: func(ctx context.Context) *exec.Cmd {
			// -T: no terminal, so pinggy prints plain URL lines instead of a
			// full-screen UI. BatchMode: never wait for a password, passphrase
			// or host-key answer (stdin is not a terminal either).
			return exec.CommandContext(ctx, executable, "-T", "-p", "443",
				"-o", "StrictHostKeyChecking=accept-new",
				"-o", "BatchMode=yes",
				"-o", "ExitOnForwardFailure=yes",
				"-o", "ConnectTimeout=10",
				"-o", "ServerAliveInterval=30", "-o", "ServerAliveCountMax=3",
				"-R", target, "a.pinggy.io")
		},
		urlPattern:     pinggyURLPattern,
		connectTimeout: pinggyConnectTimeout,
		probe:          waitForTunnelHealth,
		output:         console.raw("pinggy"),
	})
}

// tunnelSpec describes how one tunnel program is started and recognized.
type tunnelSpec struct {
	command func(context.Context) *exec.Cmd
	// urlPattern finds the public URL in the program's output.
	urlPattern *regexp.Regexp
	// fixedURL is the known address of a named tunnel; urlPattern is then
	// not used.
	fixedURL string
	// connectedPattern marks an established tunnel. nil: the URL line
	// itself means connected (pinggy prints it only once forwarding works).
	connectedPattern *regexp.Regexp
	// droppedPattern marks a lost connection the program repairs by itself
	// (see connectionWatch). nil: the program exits when it loses its link.
	droppedPattern *regexp.Regexp
	// connectTimeout bounds the wait for the URL and the connection. A
	// program that is not connected by then is stopped.
	connectTimeout time.Duration
	// probe checks the public URL end to end; it runs after the tunnel is
	// announced (see announceTunnel) and never stops it.
	probe  func(context.Context, string) error
	output func(string)
}

// startTunnelProcess continuously drains both output streams. A URL only
// means it was allocated; the tunnel must also report a connection, and is
// returned as soon as it does. The end-to-end check (verify) runs later and
// never stops a connected tunnel, which may be slow or blocked on this
// computer, for example by a cached NXDOMAIN for the brand-new host name.
func startTunnelProcess(parent context.Context, spec tunnelSpec) (*tunnelProcess, error) {
	ctx, cancel := context.WithCancel(parent)
	p := &tunnelProcess{cancel: cancel, done: make(chan struct{})}
	urls := make(chan string, 1)
	connected := make(chan struct{})
	var connectedOnce sync.Once
	tail := &outputTail{}
	watch := &connectionWatch{dropped: spec.droppedPattern, connected: spec.connectedPattern}
	// stdout and stderr are drained by separate goroutines.
	onLine := func(line string) {
		tail.add(line)
		if spec.urlPattern != nil {
			if match := spec.urlPattern.FindString(line); match != "" {
				select {
				case urls <- match:
				default:
				}
			}
		}
		if spec.connectedPattern != nil && spec.connectedPattern.MatchString(line) {
			connectedOnce.Do(func() { close(connected) })
		}
		watch.line(line)
		if spec.output != nil {
			spec.output(line)
		}
	}
	cmd := spec.command(ctx)
	// Let os/exec own and drain the pipes through Wait, instead of abandoning
	// StdoutPipe/StderrPipe readers as soon as the first URL is found.
	cmd.Stdout = &tunnelOutput{onLine: onLine}
	cmd.Stderr = &tunnelOutput{onLine: onLine}
	cmd.WaitDelay = 2 * time.Second
	// The tunnel must never outlive this process: an orphaned tunnel would keep
	// publishing the port (and a later instance on it) under the old URL.
	// The job object / parent-death signal also covers crashes and hard kills.
	tree := procutil.Prepare(cmd, true)
	if err := tree.Start(); err != nil {
		cancel()
		return nil, err
	}
	go func() { p.err = cmd.Wait(); tree.Release(); close(p.done) }()
	keep := false
	defer func() {
		if !keep {
			p.stop()
		}
	}()
	exitError := func() error {
		return &tunnelStartError{kind: "exited", output: tail.lines(), err: p.err}
	}
	connectCtx, connectCancel := context.WithTimeout(ctx, spec.connectTimeout)
	defer connectCancel()
	if spec.fixedURL != "" {
		urls <- spec.fixedURL
	}
	select {
	case p.url = <-urls:
	case <-p.done:
		return nil, exitError()
	case <-connectCtx.Done():
		if err := parent.Err(); err != nil {
			return nil, err
		}
		return nil, &tunnelStartError{kind: "no_url", after: spec.connectTimeout, output: tail.lines()}
	}
	if spec.connectedPattern != nil {
		select {
		case <-connected:
		case <-p.done:
			return nil, exitError()
		case <-connectCtx.Done():
			if err := parent.Err(); err != nil {
				return nil, err
			}
			return nil, &tunnelStartError{kind: "no_connection", after: spec.connectTimeout, output: tail.lines()}
		}
	}
	// Give process exit/cancellation precedence over a buffered stale URL.
	select {
	case <-p.done:
		return nil, exitError()
	default:
	}
	if err := parent.Err(); err != nil {
		return nil, err
	}
	publicURL, probe := p.url, spec.probe
	if probe != nil {
		p.verify = func(ctx context.Context) error { return probe(ctx, publicURL) }
	}
	watch.start()
	keep = true
	return p, nil
}

// outputTail keeps the last lines of a tunnel program's output, so a failed
// start can be explained in plain words.
type outputTail struct {
	mu   sync.Mutex
	tail []string
}

const outputTailLines = 12

func (t *outputTail) add(line string) {
	t.mu.Lock()
	defer t.mu.Unlock()
	if len(t.tail) == outputTailLines {
		t.tail = append(t.tail[:0], t.tail[1:]...)
	}
	t.tail = append(t.tail, line)
}

func (t *outputTail) lines() []string {
	t.mu.Lock()
	defer t.mu.Unlock()
	return append([]string(nil), t.tail...)
}

// connectionWatch follows a connected tunnel's edge connections. When the
// last one drops (a short network loss, sleep, a Wi-Fi switch) it prints one
// "reconnecting" line, and one "reconnected, same address" line once a
// connection is registered again. The tunnel itself is left alone: the
// program reconnects by itself and keeps its address. If it gives up and
// exits, the supervisor restarts it.
type connectionWatch struct {
	dropped, connected *regexp.Regexp
	mu                 sync.Mutex
	active             bool
	conns              map[string]bool
	down               bool
}

func (w *connectionWatch) start() {
	if w.dropped == nil {
		return
	}
	w.mu.Lock()
	defer w.mu.Unlock()
	w.active = true
	if w.conns == nil {
		w.conns = map[string]bool{}
	}
}

func (w *connectionWatch) line(line string) {
	if w.dropped == nil || w.connected == nil {
		return
	}
	w.mu.Lock()
	defer w.mu.Unlock()
	if w.conns == nil {
		w.conns = map[string]bool{}
	}
	index := ""
	if match := connIndexPattern.FindStringSubmatch(line); match != nil {
		index = match[1]
	}
	switch {
	case w.connected.MatchString(line):
		w.conns[index] = true
		if w.active && w.down {
			w.down = false
			fmt.Println(locales.T("tunnel.reconnected"))
		}
	case w.dropped.MatchString(line):
		if index == "" {
			clear(w.conns)
		} else {
			delete(w.conns, index)
		}
		if w.active && !w.down && len(w.conns) == 0 {
			w.down = true
			fmt.Printf("! %s\n", locales.T("tunnel.reconnecting"))
		}
	}
}

// A bounded line collector keeps draining even if a child writes an oversized
// line. Each output stream has its own writer, called serially by os/exec.
type tunnelOutput struct {
	line      []byte
	oversized bool
	onLine    func(string)
}

func (w *tunnelOutput) Write(p []byte) (int, error) {
	n := len(p)
	for len(p) > 0 {
		end := bytes.IndexByte(p, '\n')
		chunk := p
		if end >= 0 {
			chunk = p[:end]
		}
		if !w.oversized {
			if len(w.line)+len(chunk) > maxTunnelLogLine {
				w.oversized = true
				w.line = w.line[:0]
			} else {
				w.line = append(w.line, chunk...)
			}
		}
		if end < 0 {
			break
		}
		if !w.oversized {
			w.onLine(strings.TrimSuffix(string(w.line), "\r"))
		}
		w.line = w.line[:0]
		w.oversized = false
		p = p[end+1:]
	}
	return n, nil
}

// mcpInitializeProbe is the first request ChatGPT sends to the connector URL.
const mcpInitializeProbe = `{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"devspace-tunnel-check","version":"1"}}}`

// waitForTunnelHealth checks the public URL the way ChatGPT will use it: an
// MCP initialize POST to /mcp.
//
// A brand-new quick tunnel host name does not exist in DNS for a while after
// cloudflared registers. Asking a recursive resolver (the system's, the
// ISP's, 1.1.1.1) in that window makes it cache "no such host" for that
// name, so the check could keep failing and, worse, a resolver ChatGPT
// shares could too. Quick tunnel names are therefore resolved only at the
// zone's authoritative name servers, which never cache, and the check then
// connects to the address they return (TLS still verifies the certificate
// for the host name).
func waitForTunnelHealth(ctx context.Context, publicURL string) error {
	transport := http.DefaultTransport.(*http.Transport).Clone()
	transport.Proxy = nil
	transport.DialContext = tunnelDialer(lookupAuthoritative)
	client := &http.Client{
		Timeout:   15 * time.Second,
		Transport: transport,
		// A login/error-page redirect is not proof that this origin is reachable.
		CheckRedirect: func(*http.Request, []*http.Request) error { return http.ErrUseLastResponse },
	}
	defer client.CloseIdleConnections()
	return waitForTunnelHealthWithClient(ctx, publicURL, client, tunnelProbeInterval)
}

func waitForTunnelHealthWithClient(ctx context.Context, publicURL string, client *http.Client, interval time.Duration) error {
	var lastErr error
	delay := interval
	for {
		err := probeMCPEndpoint(ctx, client, publicURL+"/mcp")
		if err == nil {
			return nil
		}
		lastErr = err
		timer := time.NewTimer(delay)
		select {
		case <-ctx.Done():
			timer.Stop()
			return fmt.Errorf("%w (last check: %w)", ctx.Err(), lastErr)
		case <-timer.C:
		}
		if delay *= 2; delay > tunnelProbeMaxInterval {
			delay = tunnelProbeMaxInterval
		}
	}
}

func probeMCPEndpoint(ctx context.Context, client *http.Client, endpoint string) error {
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, endpoint, strings.NewReader(mcpInitializeProbe))
	if err != nil {
		return err
	}
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("Accept", "application/json, text/event-stream")
	req.Header.Set("Cache-Control", "no-cache")
	response, err := client.Do(req)
	if err != nil {
		return err
	}
	defer response.Body.Close()
	body, _ := io.ReadAll(io.LimitReader(response.Body, 256*1024))
	if response.StatusCode != http.StatusOK {
		return fmt.Errorf("POST /mcp: HTTP %d", response.StatusCode)
	}
	// JSON responses are configured; accept an SSE-framed reply as well.
	if text := strings.TrimSpace(string(body)); strings.HasPrefix(text, "event:") || strings.HasPrefix(text, "data:") {
		for _, line := range strings.Split(text, "\n") {
			if data, ok := strings.CutPrefix(strings.TrimSpace(line), "data:"); ok {
				body = []byte(data)
				break
			}
		}
	}
	var reply struct {
		Result struct {
			ServerInfo struct {
				Name string `json:"name"`
			} `json:"serverInfo"`
		} `json:"result"`
	}
	if err := json.Unmarshal(body, &reply); err != nil {
		return fmt.Errorf("POST /mcp: not an MCP reply (HTTP %d)", response.StatusCode)
	}
	if reply.Result.ServerInfo.Name != "devspace-go" {
		return fmt.Errorf("POST /mcp: answered by %q, not devspace-go", reply.Result.ServerInfo.Name)
	}
	return nil
}

const quickTunnelZone = "trycloudflare.com"

// tunnelDialer resolves quick tunnel host names (*.trycloudflare.com) with
// lookup and connects to the result; every other host is dialed normally.
func tunnelDialer(lookup func(context.Context, string) ([]string, error)) func(context.Context, string, string) (net.Conn, error) {
	dialer := &net.Dialer{Timeout: 10 * time.Second, KeepAlive: 30 * time.Second}
	return func(ctx context.Context, network, address string) (net.Conn, error) {
		host, port, err := net.SplitHostPort(address)
		if err != nil || !strings.HasSuffix(strings.ToLower(host), "."+quickTunnelZone) {
			return dialer.DialContext(ctx, network, address)
		}
		addresses, err := lookup(ctx, host)
		if err != nil {
			return nil, err
		}
		if len(addresses) == 0 {
			return nil, fmt.Errorf("lookup %s: no addresses", host)
		}
		var lastErr error
		for _, ip := range addresses {
			conn, dialErr := dialer.DialContext(ctx, network, net.JoinHostPort(ip, port))
			if dialErr == nil {
				return conn, nil
			}
			lastErr = dialErr
		}
		return nil, lastErr
	}
}

// authoritativeServers returns host:53 of the quick tunnel zone's name
// servers. The zone itself (not the new host name) is looked up through the
// system resolver; it always exists, so nothing negative is cached.
var authoritativeServers = func(ctx context.Context) ([]string, error) {
	records, err := net.DefaultResolver.LookupNS(ctx, quickTunnelZone)
	if err != nil {
		return nil, err
	}
	servers := make([]string, 0, len(records))
	for _, record := range records {
		servers = append(servers, net.JoinHostPort(strings.TrimSuffix(record.Host, "."), "53"))
	}
	if len(servers) == 0 {
		return nil, fmt.Errorf("no name servers for %s", quickTunnelZone)
	}
	return servers, nil
}

// lookupAuthoritative resolves host with Go's own DNS client at the zone's
// authoritative servers, bypassing every caching resolver.
func lookupAuthoritative(ctx context.Context, host string) ([]string, error) {
	servers, err := authoritativeServers(ctx)
	if err != nil {
		return nil, err
	}
	var lastErr error
	for _, server := range servers {
		resolver := &net.Resolver{
			PreferGo: true,
			Dial: func(ctx context.Context, network, _ string) (net.Conn, error) {
				dialer := net.Dialer{Timeout: 3 * time.Second}
				return dialer.DialContext(ctx, network, server)
			},
		}
		lookupCtx, cancel := context.WithTimeout(ctx, 5*time.Second)
		addresses, err := resolver.LookupHost(lookupCtx, host+".")
		cancel()
		if err == nil && len(addresses) > 0 {
			return addresses, nil
		}
		lastErr = err
	}
	return nil, lastErr
}

func findCloudflaredExecutable() string {
	names := []string{"cloudflared"}
	if runtime.GOOS == "windows" {
		names = []string{"cloudflared.exe", "cloudflared"}
	}
	var dirs []string

	if exePath, err := os.Executable(); err == nil {
		exeDir := filepath.Dir(exePath)
		for dir := exeDir; dir != ""; dir = filepath.Dir(dir) {
			dirs = append(dirs, filepath.Join(dir, "tools"), dir)
			parent := filepath.Dir(dir)
			if parent == dir {
				break
			}
		}
	}
	if wd, err := os.Getwd(); err == nil {
		dirs = append(dirs, filepath.Join(wd, "tools"), wd)
	}

	seen := map[string]bool{}
	for _, dir := range dirs {
		cleanDir := filepath.Clean(dir)
		if seen[cleanDir] {
			continue
		}
		seen[cleanDir] = true
		for _, name := range names {
			candidate := filepath.Join(cleanDir, name)
			if info, err := os.Stat(candidate); err == nil && !info.IsDir() && (runtime.GOOS == "windows" || info.Mode().Perm()&0111 != 0) {
				return candidate
			}
		}
	}

	for _, name := range names {
		if path, err := exec.LookPath(name); err == nil {
			return path
		}
	}
	return ""
}

// printTunnelURL prints the box as it looked before 0f39108. Cloudflare
// Quick Tunnels do not support SSE, so the /sse lines are left out for them.
//
// changed puts "the address changed: paste the new one" on top, after a
// restarted tunnel got a new address.
// permanent adds a line saying the address stays the same.
func printTunnelURL(url string, changed, permanent bool) {
	mcpURL := url + "/mcp"
	sseURL := url + "/sse"
	supportsSSE := !strings.HasSuffix(strings.TrimPrefix(url, "https://"), ".trycloudflare.com")
	// No emoji: the Windows console fonts draw them as empty squares.
	lines := []string{locales.T("tunnel.active"), mcpURL}
	if changed {
		lines = append([]string{locales.T("tunnel.address_changed"), ""}, lines...)
	}
	if permanent {
		lines = append(lines, locales.T("tunnel.permanent"))
	}
	if supportsSSE {
		lines = append(lines, sseURL)
	}
	lines = append(lines, "", locales.T("tunnel.paste_chatgpt"), mcpURL)
	if supportsSSE {
		lines = append(lines, locales.T("tunnel.try_sse"))
	}
	width := 54
	for _, line := range lines {
		if lineWidth := utf8.RuneCountInString(line); lineWidth > width {
			width = lineWidth
		}
	}

	fmt.Println()
	fmt.Printf("╔%s╗\n", strings.Repeat("═", width+4))
	for _, line := range lines {
		padding := strings.Repeat(" ", width-utf8.RuneCountInString(line))
		fmt.Printf("║  %s%s  ║\n", line, padding)
	}
	fmt.Printf("╚%s╝\n", strings.Repeat("═", width+4))
	fmt.Println()
}
