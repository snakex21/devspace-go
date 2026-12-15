package server

import (
	"bytes"
	"context"
	"errors"
	"fmt"
	"io"
	"net"
	"net/http"
	"net/http/httptest"
	"net/http/httputil"
	"net/url"
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"strings"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	"github.com/snakex21/devspace-go/internal/config"
	"github.com/snakex21/devspace-go/internal/locales"
	"github.com/snakex21/devspace-go/internal/workspace"
)

// cloudflaredBanner is the kind of output a real quick tunnel prints; none of
// it may reach the screen unless verbose output is on.
var cloudflaredBanner = []string{
	"2026-12-15T17:25:27Z INF Thank you for trying Cloudflare Tunnel. Doing so, without a Cloudflare account, is a quick way to experiment and try it out. However, be aware that these account-less Tunnels have no uptime guarantee.",
	"2026-12-15T17:25:27Z INF Requesting new quick Tunnel on trycloudflare.com...",
	"2026-12-15T17:25:31Z INF |  https://fixture.trycloudflare.com                                                         |",
	"2026-12-15T17:25:31Z INF Version 2026.6.1",
	"2026-12-15T17:25:31Z INF ICMP proxy will use 192.168.1.2 as source for IPv4",
	"2026-12-15T17:25:31Z INF Tunnel connection curve preferences: [X25519MLKEM768 CurveP256]",
}

// Re-execute only this helper as a local fake tunnel. It never opens a network
// connection and runs on Windows as well as Unix.
func TestTunnelHelperProcess(t *testing.T) {
	if os.Getenv("DEVSPACE_TUNNEL_HELPER") != "1" {
		return
	}
	args := os.Args
	for len(args) > 0 && args[0] != "--" {
		args = args[1:]
	}
	mode, marker := args[1], args[2]
	switch mode {
	case "exit":
		os.Exit(7)
	case "hang":
		time.Sleep(time.Minute)
		os.Exit(0)
	case "oversized":
		fmt.Fprintln(os.Stderr, strings.Repeat("x", maxTunnelLogLine*2))
	case "cloudflared", "never-registers":
		for _, line := range cloudflaredBanner {
			fmt.Fprintln(os.Stderr, line)
		}
		if mode == "cloudflared" {
			fmt.Fprintln(os.Stderr, "2026-12-15T17:25:32Z INF Registered tunnel connection connIndex=0 connection=x event=0 ip=198.41.192.7 location=waw03 protocol=quic")
		}
		if err := os.WriteFile(marker, []byte("connected"), 0600); err != nil {
			os.Exit(8)
		}
		time.Sleep(time.Minute)
		os.Exit(0)
	case "pinggy":
		fmt.Fprintln(os.Stdout, "You are not requesting for a pty. Upgrade at https://dashboard.pinggy.io")
		fmt.Fprintln(os.Stdout, "http://rnxyz-10-0-0-1.a.free.pinggy.link")
		fmt.Fprintln(os.Stdout, "https://rnxyz-10-0-0-1.a.free.pinggy.link")
		time.Sleep(time.Minute)
		os.Exit(0)
	}
	fmt.Fprintln(os.Stdout, "https://fixture.trycloudflare.com")
	fmt.Fprintln(os.Stderr, "https://fixture.trycloudflare.com")
	if mode == "url-exit" {
		os.Exit(7)
	}
	if mode == "flood" {
		for i := 0; i < 10000; i++ {
			fmt.Fprintln(os.Stdout, strings.Repeat("x", 128))
			fmt.Fprintln(os.Stderr, strings.Repeat("y", 128))
		}
	}
	if err := os.WriteFile(marker, []byte("drained"), 0600); err != nil {
		os.Exit(8)
	}
	time.Sleep(time.Minute)
	os.Exit(0)
}

func helperCommand(mode, marker string, command **exec.Cmd) func(context.Context) *exec.Cmd {
	return func(ctx context.Context) *exec.Cmd {
		cmd := exec.CommandContext(ctx, os.Args[0], "-test.run=^TestTunnelHelperProcess$", "--", mode, marker)
		cmd.Env = append(os.Environ(), "DEVSPACE_TUNNEL_HELPER=1")
		*command = cmd
		return cmd
	}
}

// helperSpec describes a fake URL-only tunnel (like pinggy).
func helperSpec(mode, marker string, command **exec.Cmd, timeout time.Duration, probe func(context.Context, string) error) tunnelSpec {
	return tunnelSpec{
		command:        helperCommand(mode, marker, command),
		urlPattern:     cloudflaredURLPattern,
		connectTimeout: timeout,
		readyTimeout:   timeout,
		probe:          probe,
	}
}

// cloudflaredSpec describes a fake cloudflared that must also register.
func cloudflaredSpec(mode, marker string, command **exec.Cmd, connect, ready time.Duration, probe func(context.Context, string) error, output func(string)) tunnelSpec {
	return tunnelSpec{
		command:          helperCommand(mode, marker, command),
		urlPattern:       cloudflaredURLPattern,
		connectedPattern: cloudflaredConnectedPattern,
		connectTimeout:   connect,
		readyTimeout:     ready,
		probe:            probe,
		output:           output,
	}
}

func waitForMarker(ctx context.Context, marker string) error {
	ticker := time.NewTicker(5 * time.Millisecond)
	defer ticker.Stop()
	for {
		if _, err := os.Stat(marker); err == nil {
			return nil
		}
		select {
		case <-ctx.Done():
			return ctx.Err()
		case <-ticker.C:
		}
	}
}

func quietConsole(t *testing.T) *tunnelConsole {
	t.Helper()
	c := newTunnelConsole(&bytes.Buffer{}, t.TempDir(), false)
	t.Cleanup(func() { c.Close() })
	return c
}

// syncBuffer is a bytes.Buffer safe for the concurrent writers of a console.
type syncBuffer struct {
	mu  sync.Mutex
	buf bytes.Buffer
}

func (b *syncBuffer) Write(p []byte) (int, error) {
	b.mu.Lock()
	defer b.mu.Unlock()
	return b.buf.Write(p)
}

func (b *syncBuffer) String() string {
	b.mu.Lock()
	defer b.mu.Unlock()
	return b.buf.String()
}

func TestTunnelDrainsBothStreamsAfterURLAndReapsOnStop(t *testing.T) {
	marker := filepath.Join(t.TempDir(), "drained")
	var cmd *exec.Cmd
	process, err := startTunnelProcess(context.Background(), helperSpec("flood", marker, &cmd, 10*time.Second, func(ctx context.Context, _ string) error { return waitForMarker(ctx, marker) }))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(process.stop)
	if process.url != "https://fixture.trycloudflare.com" || !process.verified {
		t.Fatalf("URL = %q verified = %v", process.url, process.verified)
	}
	process.stop()
	// stop is safe to call twice, and does not return before Wait finishes.
	process.stop()
	if cmd.ProcessState == nil {
		t.Fatal("child was not reaped")
	}
}

func TestTunnelOversizedLogDoesNotStopURLDetection(t *testing.T) {
	marker := filepath.Join(t.TempDir(), "drained")
	var cmd *exec.Cmd
	process, err := startTunnelProcess(context.Background(), helperSpec("oversized", marker, &cmd, 10*time.Second, func(ctx context.Context, _ string) error { return waitForMarker(ctx, marker) }))
	if err != nil {
		t.Fatal(err)
	}
	process.stop()
}

func TestTunnelStartupFailureAlwaysReapsProcess(t *testing.T) {
	for _, mode := range []string{"exit", "url-exit", "hang"} {
		t.Run(mode, func(t *testing.T) {
			var cmd *exec.Cmd
			timeout := 5 * time.Second
			if mode == "hang" {
				timeout = 150 * time.Millisecond
			}
			started := time.Now()
			process, err := startTunnelProcess(context.Background(), helperSpec(mode, filepath.Join(t.TempDir(), "marker"), &cmd, timeout, func(ctx context.Context, _ string) error { <-ctx.Done(); return ctx.Err() }))
			if err == nil || process != nil {
				t.Fatalf("got process=%#v error=%v", process, err)
			}
			if cmd.ProcessState == nil {
				t.Fatal("failed child was not reaped")
			}
			if time.Since(started) > 3*time.Second {
				t.Fatal("waited for URL timeout after process exited")
			}
		})
	}
}

func TestTunnelCancellationBeforeURLAndDuringReadiness(t *testing.T) {
	for _, mode := range []string{"hang", "ready"} {
		t.Run(mode, func(t *testing.T) {
			ctx, cancel := context.WithCancel(context.Background())
			defer cancel()
			marker := filepath.Join(t.TempDir(), "marker")
			var cmd *exec.Cmd
			finished := make(chan error, 1)
			startedProbe := make(chan struct{})
			go func() {
				_, err := startTunnelProcess(ctx, helperSpec(mode, marker, &cmd, time.Minute, func(ctx context.Context, _ string) error {
					close(startedProbe)
					<-ctx.Done()
					return ctx.Err()
				}))
				finished <- err
			}()
			if mode == "ready" {
				select {
				case <-startedProbe:
				case <-time.After(5 * time.Second):
					t.Fatal("readiness probe never started")
				}
			}
			cancel()
			select {
			case err := <-finished:
				if err == nil {
					t.Fatal("canceled startup succeeded")
				}
				if cmd.Process != nil && cmd.ProcessState == nil {
					t.Fatal("canceled child was not reaped")
				}
			case <-time.After(3 * time.Second):
				t.Fatal("cancel did not interrupt startup")
			}
		})
	}
}

// The user's log: cloudflared registered its connection within a second,
// but the old 30 s budget (URL + check) ran out while this computer could
// not reach the new host name, and the working tunnel was killed. A
// connected tunnel must survive a check that does not pass in time.
func TestConnectedTunnelIsKeptWhenReadinessCheckTimesOut(t *testing.T) {
	marker := filepath.Join(t.TempDir(), "marker")
	var cmd *exec.Cmd
	var probes atomic.Int32
	process, err := startTunnelProcess(context.Background(), cloudflaredSpec("cloudflared", marker, &cmd, 10*time.Second, 200*time.Millisecond, func(ctx context.Context, _ string) error {
		probes.Add(1)
		<-ctx.Done()
		return fmt.Errorf("%w (last check: lookup fixture.trycloudflare.com: no such host)", ctx.Err())
	}, nil))
	if err != nil {
		t.Fatalf("connected tunnel was dropped: %v", err)
	}
	defer process.stop()
	if process.verified || process.verify == nil || process.probeErr == nil {
		t.Fatalf("verified=%v verify=%v probeErr=%v", process.verified, process.verify != nil, process.probeErr)
	}
	select {
	case <-process.done:
		t.Fatal("tunnel process was stopped")
	default:
	}
	if probes.Load() != 1 {
		t.Fatalf("probe ran %d times", probes.Load())
	}
}

func TestTunnelWithURLButNoConnectionIsStoppedAfterConnectTimeout(t *testing.T) {
	var cmd *exec.Cmd
	process, err := startTunnelProcess(context.Background(), cloudflaredSpec("never-registers", filepath.Join(t.TempDir(), "marker"), &cmd, 300*time.Millisecond, time.Minute, func(context.Context, string) error {
		t.Error("probed a tunnel that never connected")
		return nil
	}, nil))
	if err == nil || process != nil || !strings.Contains(err.Error(), "no tunnel connection") {
		t.Fatalf("got process=%v err=%v", process, err)
	}
	if cmd.ProcessState == nil {
		t.Fatal("child was not reaped")
	}
}

func TestPinggyFreeURLIsRecognized(t *testing.T) {
	for line, want := range map[string]string{
		"https://rnxyz-10-0-0-1.a.free.pinggy.link":         "https://rnxyz-10-0-0-1.a.free.pinggy.link",
		"  https://abc.a.pinggy.link  ":                     "https://abc.a.pinggy.link",
		"https://abc.a.pinggy.online":                       "https://abc.a.pinggy.online",
		"Upgrade at https://dashboard.pinggy.io":            "",
		"http://rnxyz-10-0-0-1.a.free.pinggy.link":          "",
		"See https://pinggy.io/docs for the documentation.": "",
	} {
		if got := pinggyURLPattern.FindString(line); got != want {
			t.Errorf("%q: got %q, want %q", line, got, want)
		}
	}
	marker := filepath.Join(t.TempDir(), "marker")
	var cmd *exec.Cmd
	spec := helperSpec("pinggy", marker, &cmd, 5*time.Second, func(context.Context, string) error { return nil })
	spec.urlPattern = pinggyURLPattern
	process, err := startTunnelProcess(context.Background(), spec)
	if err != nil {
		t.Fatal(err)
	}
	defer process.stop()
	if process.url != "https://rnxyz-10-0-0-1.a.free.pinggy.link" {
		t.Fatalf("URL = %q", process.url)
	}
}

func TestTunnelProvidersStopRetryingOnCancellation(t *testing.T) {
	ctx, cancel := context.WithCancel(context.Background())
	calls := 0
	provider := func(context.Context, string) (*tunnelProcess, error) { calls++; cancel(); return nil, context.Canceled }
	s := &Server{console: quietConsole(t)}
	if p, _ := s.startTunnelWithProviders(ctx, "http://127.0.0.1:1", provider, provider); p != nil {
		t.Fatal("canceled provider returned a process")
	}
	if calls != 1 {
		t.Fatalf("called providers %d times after cancellation", calls)
	}
}

// mcpOrigin serves the real MCP handler, as ChatGPT reaches it.
func mcpOrigin(t *testing.T) *httptest.Server {
	t.Helper()
	cfg := config.DefaultConfig()
	cfg.AllowedRoots = []string{t.TempDir()}
	server := &Server{cfg: cfg, registry: workspace.NewRegistry(cfg, nil)}
	mux := http.NewServeMux()
	mux.Handle("/mcp", server.streamableMCPHandler())
	origin := httptest.NewServer(mux)
	t.Cleanup(origin.Close)
	return origin
}

func TestTunnelHealthChecksTheMCPEndpointThroughAProxy(t *testing.T) {
	origin := mcpOrigin(t)
	target, _ := url.Parse(origin.URL)
	// A reverse proxy stands in for the tunnel edge.
	var forwarded atomic.Int32
	proxy := httputil.NewSingleHostReverseProxy(target)
	edge := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		forwarded.Add(1)
		if r.Method != http.MethodPost || r.URL.Path != "/mcp" {
			t.Errorf("probe sent %s %s", r.Method, r.URL.Path)
		}
		proxy.ServeHTTP(w, r)
	}))
	defer edge.Close()
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	if err := waitForTunnelHealthWithClient(ctx, edge.URL, edge.Client(), time.Millisecond); err != nil {
		t.Fatal(err)
	}
	if forwarded.Load() != 1 {
		t.Fatalf("requests = %d", forwarded.Load())
	}
}

func TestTunnelHealthWaitsThroughDNSAndGatewayFailures(t *testing.T) {
	origin := mcpOrigin(t)
	target, _ := url.Parse(origin.URL)
	proxy := httputil.NewSingleHostReverseProxy(target)
	var requests atomic.Int32
	edge := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		switch requests.Add(1) {
		case 1:
			http.Error(w, "not ready", http.StatusBadGateway)
		case 2:
			fmt.Fprint(w, `{"jsonrpc":"2.0","id":1,"result":{"serverInfo":{"name":"another-service"}}}`)
		default:
			proxy.ServeHTTP(w, r)
		}
	}))
	defer edge.Close()
	client := edge.Client()
	transport := client.Transport
	var failures atomic.Int32
	client.Transport = roundTripFunc(func(req *http.Request) (*http.Response, error) {
		if failures.Add(1) == 1 {
			return nil, &net.DNSError{Err: "no such host", Name: "fixture.trycloudflare.com", IsNotFound: true}
		}
		return transport.RoundTrip(req)
	})
	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()
	if err := waitForTunnelHealthWithClient(ctx, edge.URL, client, time.Millisecond); err != nil {
		t.Fatal(err)
	}
	if requests.Load() != 3 {
		t.Fatalf("health requests = %d", requests.Load())
	}
}

func TestTunnelHealthNeverAcceptsWrongOrUnavailableOrigin(t *testing.T) {
	for _, response := range []string{`{"ok":true,"name":"devspace-go"}`, `{"result":{"serverInfo":{"name":"other"}}}`, `<html>Login</html>`} {
		t.Run(response, func(t *testing.T) {
			origin := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) { fmt.Fprint(w, response) }))
			defer origin.Close()
			ctx, cancel := context.WithTimeout(context.Background(), 30*time.Millisecond)
			defer cancel()
			err := waitForTunnelHealthWithClient(ctx, origin.URL, origin.Client(), time.Millisecond)
			if !errors.Is(err, context.DeadlineExceeded) || !strings.Contains(err.Error(), "last check") {
				t.Fatalf("got %v", err)
			}
		})
	}
}

func TestTunnelHealthCancellationInterruptsInFlightRequest(t *testing.T) {
	entered := make(chan struct{})
	origin := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		// The server notices a client disconnect only after the POST body is read.
		_, _ = io.Copy(io.Discard, r.Body)
		close(entered)
		<-r.Context().Done()
	}))
	defer origin.Close()
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	done := make(chan error, 1)
	go func() { done <- waitForTunnelHealthWithClient(ctx, origin.URL, origin.Client(), time.Millisecond) }()
	<-entered
	cancel()
	select {
	case err := <-done:
		if !errors.Is(err, context.Canceled) {
			t.Fatal(err)
		}
	case <-time.After(time.Second):
		t.Fatal("probe did not cancel")
	}
}

// A NXDOMAIN cached by the system resolver must not fail the check: the
// dialer falls back to addresses from public DNS (here: a fake lookup).
func TestFallbackDNSDialerUsesLookupWhenSystemDNSFails(t *testing.T) {
	listener, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	defer listener.Close()
	go func() {
		if conn, err := listener.Accept(); err == nil {
			conn.Close()
		}
	}()
	_, port, _ := net.SplitHostPort(listener.Addr().String())
	var looked []string
	dial := fallbackDNSDialer(func(_ context.Context, host string) ([]string, error) {
		looked = append(looked, host)
		return []string{"127.0.0.1"}, nil
	})
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	conn, err := dial(ctx, "tcp", net.JoinHostPort("devspace-test.invalid", port))
	if err != nil {
		t.Fatal(err)
	}
	conn.Close()
	if len(looked) != 1 || looked[0] != "devspace-test.invalid" {
		t.Fatalf("lookups = %v", looked)
	}
	// A refused connection is not a DNS problem: no fallback lookup.
	listener.Close()
	if _, err := dial(ctx, "tcp", listener.Addr().String()); err == nil {
		t.Fatal("dial to closed port succeeded")
	}
	if len(looked) != 1 {
		t.Fatalf("fallback used for a non-DNS error: %v", looked)
	}
}

// The fallback lookup must use Go's own DNS client (and so bypass the
// Windows DNS cache), which shows as a call to the resolver's Dial.
func TestPublicDNSLookupBypassesSystemResolver(t *testing.T) {
	original := publicDNSServers
	t.Cleanup(func() { publicDNSServers = original })
	listener, err := net.ListenPacket("udp", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	defer listener.Close()
	queries := make(chan struct{}, 8)
	go func() {
		buffer := make([]byte, 512)
		for {
			if _, _, err := listener.ReadFrom(buffer); err != nil {
				return
			}
			queries <- struct{}{}
		}
	}()
	publicDNSServers = []string{listener.LocalAddr().String()}
	ctx, cancel := context.WithTimeout(context.Background(), 200*time.Millisecond)
	defer cancel()
	_, _ = lookupPublicDNS(ctx, "devspace-test.example")
	select {
	case <-queries:
	case <-time.After(time.Second):
		t.Fatal("lookup did not query the configured DNS server")
	}
}

func TestTunnelOrigin(t *testing.T) {
	for address, want := range map[string]string{"0.0.0.0:7676": "http://127.0.0.1:7676", "[::]:7676": "http://[::1]:7676", "127.0.0.1:1234": "http://127.0.0.1:1234", "[::1]:1234": "http://[::1]:1234"} {
		if got := tunnelOrigin(address); got != want {
			t.Errorf("%s: got %s, want %s", address, got, want)
		}
	}
}

func TestTunnelOutputHandlesSplitLinesAndOversizedLines(t *testing.T) {
	var lines []string
	writer := &tunnelOutput{onLine: func(line string) { lines = append(lines, line) }}
	for _, part := range []string{"https://fixture.", "trycloudflare.com\r\n", strings.Repeat("x", maxTunnelLogLine+1), "\nnext\n"} {
		if n, err := writer.Write([]byte(part)); err != nil || n != len(part) {
			t.Fatalf("Write=%d,%v", n, err)
		}
	}
	if len(lines) != 2 || lines[0] != "https://fixture.trycloudflare.com" || lines[1] != "next" {
		t.Fatalf("lines=%#v", lines)
	}
}

func TestFindCloudflaredExecutableUsesPlatformBinary(t *testing.T) {
	dir := t.TempDir()
	t.Chdir(dir)
	tools := filepath.Join(dir, "tools")
	if err := os.Mkdir(tools, 0700); err != nil {
		t.Fatal(err)
	}
	for _, name := range []string{"cloudflared", "cloudflared.exe"} {
		if err := os.WriteFile(filepath.Join(tools, name), []byte("fixture"), 0700); err != nil {
			t.Fatal(err)
		}
	}
	name := "cloudflared"
	if runtime.GOOS == "windows" {
		name = "cloudflared.exe"
	}
	if got := findCloudflaredExecutable(); got != filepath.Join(tools, name) {
		t.Fatalf("found %q, want platform binary %q", got, name)
	}
}

// End to end with a fake cloudflared: the screen shows short status lines
// and the paste instructions; the raw cloudflared output goes to the log.
func TestMockCloudflaredShowsStatusAndKeepsRawOutputInLog(t *testing.T) {
	for _, verbose := range []bool{false, true} {
		t.Run(fmt.Sprintf("verbose=%v", verbose), func(t *testing.T) {
			locales.Init("en")
			screen := &syncBuffer{}
			stateDir := t.TempDir()
			console := newTunnelConsole(screen, stateDir, verbose)
			s := &Server{console: console}
			origin := mcpOrigin(t)
			marker := filepath.Join(t.TempDir(), "marker")
			var cmd *exec.Cmd
			var dnsFailures atomic.Int32
			cloudflared := func(ctx context.Context, _ string) (*tunnelProcess, error) {
				return startTunnelProcess(ctx, tunnelSpec{
					command:          helperCommand("cloudflared", marker, &cmd),
					urlPattern:       cloudflaredURLPattern,
					connectedPattern: cloudflaredConnectedPattern,
					connectTimeout:   10 * time.Second,
					readyTimeout:     10 * time.Second,
					// The public name does not resolve for the first checks,
					// then the check reaches the real MCP handler.
					probe: func(ctx context.Context, _ string) error {
						client := &http.Client{Transport: roundTripFunc(func(req *http.Request) (*http.Response, error) {
							if dnsFailures.Add(1) <= 3 {
								return nil, &net.DNSError{Err: "no such host", Name: "fixture.trycloudflare.com", IsNotFound: true}
							}
							return http.DefaultTransport.RoundTrip(req)
						})}
						return waitForTunnelHealthWithClient(ctx, origin.URL, client, time.Millisecond)
					},
					output:      console.raw("cloudflared"),
					onConnected: func(string) { console.status(markWork, locales.T("tunnel.connected")) },
				})
			}
			pinggy := func(context.Context, string) (*tunnelProcess, error) {
				t.Error("pinggy started although cloudflared connected")
				return nil, nil
			}
			tunnel, err := s.startTunnelWithProviders(context.Background(), origin.URL, cloudflared, pinggy)
			if err != nil {
				t.Fatal(err)
			}
			defer tunnel.stop()
			if !tunnel.verified {
				t.Fatalf("tunnel not verified: %v", tunnel.probeErr)
			}
			console.Close()
			text := screen.String()
			for _, want := range []string{
				"Starting the public tunnel: cloudflared",
				"Tunnel connected",
				"Ready: the MCP server answers through the tunnel.",
				"no uptime guarantee",
				"\nhttps://fixture.trycloudflare.com/mcp\n",
				"No authentication",
				"Developer mode",
			} {
				if !strings.Contains(text, want) {
					t.Errorf("screen lacks %q:\n%s", want, text)
				}
			}
			for _, raw := range []string{"Thank you for trying", "ICMP proxy", "curve preferences", "Registered tunnel connection"} {
				if got := strings.Contains(text, raw); got != verbose {
					t.Errorf("raw line %q on screen = %v with verbose=%v", raw, got, verbose)
				}
			}
			logData, err := os.ReadFile(filepath.Join(stateDir, "logs", tunnelLogName))
			if err != nil {
				t.Fatal(err)
			}
			for _, raw := range []string{"Thank you for trying", "ICMP proxy", "Registered tunnel connection"} {
				if !strings.Contains(string(logData), raw) {
					t.Errorf("log lacks %q", raw)
				}
			}
		})
	}
}

func TestUnverifiedTunnelIsAnnouncedAndCheckedInBackground(t *testing.T) {
	locales.Init("en")
	screen := &syncBuffer{}
	s := &Server{console: newTunnelConsole(screen, t.TempDir(), false)}
	defer s.console.Close()
	done := make(chan struct{})
	defer close(done)
	verified := make(chan struct{})
	tunnel := &tunnelProcess{
		url: "https://fixture.trycloudflare.com", done: done, cancel: func() {},
		probeErr: errors.New("context deadline exceeded (last check: no such host)"),
		verify: func(context.Context) error {
			defer close(verified)
			return nil
		},
	}
	tunnel, err := s.startTunnelWithProviders(context.Background(), "http://127.0.0.1:1",
		func(context.Context, string) (*tunnelProcess, error) { return tunnel, nil },
		func(context.Context, string) (*tunnelProcess, error) { return nil, nil })
	if err != nil || tunnel == nil {
		t.Fatal(err)
	}
	select {
	case <-verified:
	case <-time.After(3 * time.Second):
		t.Fatal("background check never ran")
	}
	deadline := time.Now().Add(3 * time.Second)
	for !strings.Contains(screen.String(), "Ready: the MCP server") && time.Now().Before(deadline) {
		time.Sleep(5 * time.Millisecond)
	}
	text := screen.String()
	if !strings.Contains(text, "this computer could not reach it yet") || !strings.Contains(text, "https://fixture.trycloudflare.com/mcp") || !strings.Contains(text, "Ready: the MCP server") {
		t.Fatalf("screen:\n%s", text)
	}
}
