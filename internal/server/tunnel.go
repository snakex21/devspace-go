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

	"github.com/rs/zerolog/log"
	"github.com/snakex21/devspace-go/internal/locales"
	"github.com/snakex21/devspace-go/internal/procutil"
)

const (
	// cloudflaredConnectTimeout bounds the wait for the quick tunnel URL and
	// for cloudflared's first "Registered tunnel connection" line.
	cloudflaredConnectTimeout = 60 * time.Second
	// pinggyConnectTimeout bounds the wait for pinggy's URL. ssh runs with
	// BatchMode, so it never waits for a password or host-key prompt.
	pinggyConnectTimeout = 30 * time.Second
	// tunnelReadyTimeout is how long a connected tunnel is checked end to end
	// (an MCP initialize through the public URL) before it is announced
	// anyway as connected but not yet verified. A slow check never stops a
	// connected tunnel.
	tunnelReadyTimeout = 90 * time.Second
	// tunnelBackgroundCheck bounds the background check that keeps running
	// after an unverified tunnel has been announced.
	tunnelBackgroundCheck  = 10 * time.Minute
	cloudflaredMaxAttempts = 2
	tunnelProbeInterval    = 500 * time.Millisecond
	tunnelProbeMaxInterval = 5 * time.Second
	maxTunnelLogLine       = 64 * 1024
)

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
)

// tunnelProcess owns a child until Wait finishes, including on startup failure.
// err is read only after done closes.
type tunnelProcess struct {
	url      string
	provider string
	// verified reports that an MCP initialize through url succeeded. A
	// connected but unverified tunnel is kept; verify re-runs the check.
	verified bool
	probeErr error
	verify   func(context.Context) error
	done     chan struct{}
	cancel   context.CancelFunc
	err      error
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

func (s *Server) startTunnel(ctx context.Context, origin string) (*tunnelProcess, error) {
	return s.startTunnelWithProviders(ctx, origin, s.startCloudflared, s.startPinggy)
}

type namedProvider struct {
	name  string
	start tunnelProvider
}

// startTunnelWithProviders tries cloudflared (twice) and then pinggy. A
// provider returns (nil, nil) when its program is not installed.
func (s *Server) startTunnelWithProviders(ctx context.Context, origin string, cloudflared, pinggy tunnelProvider) (*tunnelProcess, error) {
	console := s.console
	providers := []namedProvider{}
	for attempt := 0; attempt < cloudflaredMaxAttempts; attempt++ {
		providers = append(providers, namedProvider{"cloudflared", cloudflared})
	}
	providers = append(providers, namedProvider{"pinggy", pinggy})
	missing := map[string]bool{}
	failed := false
	var lastErr error
	for _, provider := range providers {
		if ctx.Err() != nil {
			return nil, ctx.Err()
		}
		if missing[provider.name] {
			continue
		}
		if provider.name == "pinggy" && failed {
			console.status(markWarn, locales.T("tunnel.fallback", provider.name))
		} else {
			console.status(markWork, locales.T("tunnel.starting", provider.name))
		}
		tunnel, err := provider.start(ctx, origin)
		if err == nil && tunnel != nil {
			if ctx.Err() != nil {
				tunnel.stop()
				return nil, ctx.Err()
			}
			tunnel.provider = provider.name
			s.announceTunnel(ctx, tunnel)
			return tunnel, nil
		}
		if err == nil {
			missing[provider.name] = true
			console.status(markWarn, locales.T("tunnel.missing", provider.name))
			continue
		}
		lastErr = err
		failed = true
		if ctx.Err() == nil {
			console.status(markFail, locales.T("tunnel.failed", provider.name, err))
		}
	}
	if ctx.Err() != nil {
		return nil, ctx.Err()
	}
	if lastErr == nil {
		return nil, errNoTunnelProvider
	}
	return nil, lastErr
}

// announceTunnel prints the result and the text to paste into ChatGPT. An
// unverified tunnel is announced too (it is connected; only this computer's
// check through it has not passed yet) and checked again in the background.
func (s *Server) announceTunnel(ctx context.Context, tunnel *tunnelProcess) {
	console := s.console
	if tunnel.verified {
		console.status(markOK, locales.T("tunnel.ready"))
	} else {
		if tunnel.probeErr != nil {
			console.logf("readiness check did not pass: %v", tunnel.probeErr)
		}
		console.status(markWarn, locales.T("tunnel.unverified"))
	}
	if tunnel.provider == "cloudflared" {
		console.status(markInfo, locales.T("tunnel.quick_warning"))
	}
	console.print(tunnelBanner(tunnel.url))
	if tunnel.verified || tunnel.verify == nil || tunnel.done == nil {
		return
	}
	checkCtx, cancel := context.WithTimeout(ctx, tunnelBackgroundCheck)
	go func() {
		select {
		case <-tunnel.done:
		case <-checkCtx.Done():
		}
		cancel()
	}()
	go func() {
		defer cancel()
		err := tunnel.verify(checkCtx)
		if err == nil {
			console.status(markOK, locales.T("tunnel.ready"))
			return
		}
		console.logf("background readiness check stopped: %v", err)
	}()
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

var defaultTunnelBackoff = backoffPolicy{base: 5 * time.Second, max: 5 * time.Minute, resetAfter: 2 * time.Minute}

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
// a new URL, which is printed in a new banner.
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
			console.status(markFail, locales.T("tunnel.no_program"))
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
				console.logf("tunnel exited: %v", tunnel.err)
			}
			if time.Since(startedAt) >= policy.resetAfter {
				attempt = 0
			}
		}
		delay := policy.delay(attempt, rand.Int64N)
		attempt++
		if exited {
			console.status(markFail, locales.T("tunnel.exited", roundDelay(delay)))
		} else {
			console.status(markFail, locales.T("tunnel.none", roundDelay(delay)))
		}
		log.Debug().Dur("retry_in", delay).Int("attempt", attempt).Msg("restarting tunnel")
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
		connectTimeout:   cloudflaredConnectTimeout,
		readyTimeout:     tunnelReadyTimeout,
		probe:            waitForTunnelHealth,
		output:           console.raw("cloudflared"),
		onConnected: func(string) {
			console.status(markWork, locales.T("tunnel.connected"))
		},
	})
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
		readyTimeout:   tunnelReadyTimeout,
		probe:          waitForTunnelHealth,
		output:         console.raw("pinggy"),
		onConnected: func(string) {
			console.status(markWork, locales.T("tunnel.connected"))
		},
	})
}

// tunnelSpec describes how one tunnel program is started and recognized.
type tunnelSpec struct {
	command func(context.Context) *exec.Cmd
	// urlPattern finds the public URL in the program's output.
	urlPattern *regexp.Regexp
	// connectedPattern marks an established tunnel. nil: the URL line
	// itself means connected (pinggy prints it only once forwarding works).
	connectedPattern *regexp.Regexp
	// connectTimeout bounds the wait for the URL and the connection. A
	// program that is not connected by then is stopped.
	connectTimeout time.Duration
	// readyTimeout bounds the end-to-end check of a connected tunnel. When it
	// passes without success the tunnel is kept and returned unverified.
	readyTimeout time.Duration
	probe        func(context.Context, string) error
	output       func(string)
	onConnected  func(string)
}

// startTunnelProcess continuously drains both output streams. A URL only
// means it was allocated; the tunnel must also report a connection. It is
// then checked end to end; a connected tunnel is never stopped because that
// check is slow or blocked on this computer (for example by a cached
// NXDOMAIN for the brand-new host name).
func startTunnelProcess(parent context.Context, spec tunnelSpec) (*tunnelProcess, error) {
	ctx, cancel := context.WithCancel(parent)
	p := &tunnelProcess{cancel: cancel, done: make(chan struct{})}
	urls := make(chan string, 1)
	connected := make(chan struct{})
	var connectedOnce sync.Once
	// stdout and stderr are drained by separate goroutines.
	onLine := func(line string) {
		if match := spec.urlPattern.FindString(line); match != "" {
			select {
			case urls <- match:
			default:
			}
		}
		if spec.connectedPattern != nil && spec.connectedPattern.MatchString(line) {
			connectedOnce.Do(func() { close(connected) })
		}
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
	connectCtx, connectCancel := context.WithTimeout(ctx, spec.connectTimeout)
	defer connectCancel()
	select {
	case p.url = <-urls:
	case <-p.done:
		return nil, tunnelExitError(p.err)
	case <-connectCtx.Done():
		if err := parent.Err(); err != nil {
			return nil, err
		}
		return nil, fmt.Errorf("no public URL after %s", spec.connectTimeout)
	}
	if spec.connectedPattern != nil {
		select {
		case <-connected:
		case <-p.done:
			return nil, tunnelExitError(p.err)
		case <-connectCtx.Done():
			if err := parent.Err(); err != nil {
				return nil, err
			}
			return nil, fmt.Errorf("got %s but no tunnel connection after %s", p.url, spec.connectTimeout)
		}
	}
	// Give process exit/cancellation precedence over a buffered stale URL.
	select {
	case <-p.done:
		return nil, tunnelExitError(p.err)
	default:
	}
	if err := parent.Err(); err != nil {
		return nil, err
	}
	connectCancel()
	if spec.onConnected != nil {
		spec.onConnected(p.url)
	}
	readyCtx, readyCancel := context.WithTimeout(ctx, spec.readyTimeout)
	defer readyCancel()
	ready := make(chan error, 1)
	go func() { ready <- spec.probe(readyCtx, p.url) }()
	var probeErr error
	select {
	case probeErr = <-ready:
	case <-p.done:
		return nil, tunnelExitError(p.err)
	}
	select {
	case <-p.done:
		return nil, tunnelExitError(p.err)
	default:
	}
	if err := parent.Err(); err != nil {
		return nil, err
	}
	p.verified = probeErr == nil
	if !p.verified {
		p.probeErr = probeErr
		publicURL, probe := p.url, spec.probe
		p.verify = func(ctx context.Context) error { return probe(ctx, publicURL) }
	}
	keep = true
	return p, nil
}

func tunnelExitError(err error) error {
	if err == nil {
		return errors.New("tunnel program exited before it was connected")
	}
	return fmt.Errorf("tunnel program exited: %w", err)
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
// MCP initialize POST to /mcp. Host names are resolved by the system first;
// if that fails (Windows caches the NXDOMAIN of a quick tunnel host name
// that was looked up a moment too early) they are resolved through public
// DNS servers, so a stale local cache does not fail a working tunnel.
func waitForTunnelHealth(ctx context.Context, publicURL string) error {
	transport := http.DefaultTransport.(*http.Transport).Clone()
	transport.DialContext = fallbackDNSDialer(lookupPublicDNS)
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
			return fmt.Errorf("%w (last check: %v)", ctx.Err(), lastErr)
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

// fallbackDNSDialer dials normally and, only when the system resolver
// cannot resolve the host, retries with addresses from lookup. TLS still
// verifies the certificate for the original host name.
func fallbackDNSDialer(lookup func(context.Context, string) ([]string, error)) func(context.Context, string, string) (net.Conn, error) {
	dialer := &net.Dialer{Timeout: 10 * time.Second, KeepAlive: 30 * time.Second}
	return func(ctx context.Context, network, address string) (net.Conn, error) {
		conn, err := dialer.DialContext(ctx, network, address)
		var dnsErr *net.DNSError
		if err == nil || !errors.As(err, &dnsErr) {
			return conn, err
		}
		host, port, splitErr := net.SplitHostPort(address)
		if splitErr != nil || net.ParseIP(host) != nil {
			return nil, err
		}
		addresses, lookupErr := lookup(ctx, host)
		if lookupErr != nil || len(addresses) == 0 {
			return nil, fmt.Errorf("%w (public DNS: %v)", err, lookupErr)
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

var publicDNSServers = []string{"1.1.1.1:53", "8.8.8.8:53"}

// lookupPublicDNS resolves host with Go's own DNS client against public
// servers, bypassing the operating system's DNS cache.
func lookupPublicDNS(ctx context.Context, host string) ([]string, error) {
	var lastErr error
	for _, server := range publicDNSServers {
		resolver := &net.Resolver{
			PreferGo: true,
			Dial: func(ctx context.Context, network, _ string) (net.Conn, error) {
				dialer := net.Dialer{Timeout: 3 * time.Second}
				return dialer.DialContext(ctx, network, server)
			},
		}
		lookupCtx, cancel := context.WithTimeout(ctx, 5*time.Second)
		addresses, err := resolver.LookupHost(lookupCtx, host)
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

// tunnelBanner returns the block with the exact text to paste into ChatGPT.
// It has no right border: a long translated line or URL may wrap in a narrow
// console window without breaking the frame, and the URL sits alone on its
// line so it can be selected and copied whole.
func tunnelBanner(publicURL string) string {
	mcpURL := publicURL + "/mcp"
	supportsSSE := !strings.HasSuffix(strings.TrimPrefix(publicURL, "https://"), ".trycloudflare.com")
	rule := strings.Repeat("=", 64)
	var b strings.Builder
	b.WriteString("\n" + rule + "\n")
	b.WriteString("  " + locales.T("tunnel.active") + "\n\n")
	b.WriteString("  " + locales.T("tunnel.paste_chatgpt") + "\n\n")
	b.WriteString(mcpURL + "\n\n")
	if supportsSSE {
		b.WriteString("  " + locales.T("tunnel.try_sse") + "\n")
		b.WriteString(publicURL + "/sse\n\n")
	}
	for _, line := range strings.Split(locales.T("tunnel.steps"), "\n") {
		b.WriteString("  " + line + "\n")
	}
	b.WriteString(rule + "\n\n")
	return b.String()
}

func printTunnelURL(publicURL string) {
	fmt.Print(tunnelBanner(publicURL))
}
