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

	"github.com/rs/zerolog"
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
	case "cf-noid":
		// What the user's cloudflared 2026.6.1 printed when trycloudflare.com
		// handed out no tunnel.
		fmt.Fprintln(os.Stderr, "2026-12-15T18:27:32Z INF Requesting new quick Tunnel on trycloudflare.com...")
		fmt.Fprintln(os.Stderr, "failed to parse quick Tunnel ID: invalid UUID length: 0")
		os.Exit(1)
	case "cf-offline":
		fmt.Fprintln(os.Stderr, "2026-12-15T18:27:32Z INF Requesting new quick Tunnel on trycloudflare.com...")
		fmt.Fprintln(os.Stderr, `failed to request quick Tunnel: Post "https://api.trycloudflare.com/tunnel": dial tcp: lookup api.trycloudflare.com: no such host`)
		os.Exit(1)
	case "ssh-closed":
		fmt.Fprintln(os.Stderr, "kex_exchange_identification: Connection closed by remote host")
		os.Exit(255)
	case "cf-drop":
		// A connected tunnel that loses its only edge connection (network
		// drop, sleep) and gets it back by itself, keeping its address.
		for _, line := range cloudflaredBanner {
			fmt.Fprintln(os.Stderr, line)
		}
		fmt.Fprintln(os.Stderr, "2026-12-15T17:25:32Z INF Registered tunnel connection connIndex=0 connection=x event=0 ip=198.41.192.7 location=waw03 protocol=quic")
		waitForFile(marker + ".drop")
		fmt.Fprintln(os.Stderr, "2026-12-15T17:30:00Z ERR Connection terminated error=\"timeout: no recent network activity\" connIndex=0")
		fmt.Fprintln(os.Stderr, "2026-12-15T17:30:00Z INF Retrying connection in up to 1s connIndex=0 event=0 ip=198.41.192.7")
		waitForFile(marker + ".back")
		fmt.Fprintln(os.Stderr, "2026-12-15T17:30:05Z INF Registered tunnel connection connIndex=0 connection=y event=0 ip=198.41.200.13 location=waw04 protocol=quic")
		time.Sleep(time.Minute)
		os.Exit(0)
	case "named":
		// A named tunnel prints no URL; it reads the token from TUNNEL_TOKEN.
		if err := os.WriteFile(marker, []byte(os.Getenv("TUNNEL_TOKEN")), 0600); err != nil {
			os.Exit(8)
		}
		fmt.Fprintln(os.Stderr, "2026-12-15T17:25:31Z INF Settings: map[no-autoupdate:true token:"+os.Getenv("TUNNEL_TOKEN")+"]")
		fmt.Fprintln(os.Stderr, "2026-12-15T17:25:31Z INF Starting tunnel tunnelID=00000000-0000-0000-0000-000000000001")
		fmt.Fprintln(os.Stderr, "2026-12-15T17:25:32Z INF Registered tunnel connection connIndex=0 connection=x event=0 ip=198.41.192.7 location=waw03 protocol=quic")
		time.Sleep(time.Minute)
		os.Exit(0)
	case "ngrok":
		// A fake ngrok: its local API lists the tunnel; its console never
		// shows the URL.
		listener, err := net.Listen("tcp", "127.0.0.1:0")
		if err != nil {
			os.Exit(9)
		}
		forward := os.Getenv("FAKE_NGROK_FORWARD")
		go http.Serve(listener, http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
			if r.URL.Path != "/api/tunnels" {
				http.NotFound(w, r)
				return
			}
			fmt.Fprintf(w, `{"tunnels":[{"name":"x","public_url":"https://fixture-static.ngrok-free.app","proto":"https","config":{"addr":%q}}]}`, forward)
		}))
		fmt.Println(`t=2026-12-15T20:30:00+0100 lvl=info msg="no configuration paths supplied"`)
		fmt.Println(`t=2026-12-15T20:30:00+0100 lvl=info msg="using configuration at default config path" path=C:\Users\x\AppData\Local\ngrok\ngrok.yml authtoken=2abcDEFghiJKLmnoPQRstu_secret`)
		fmt.Println(`t=2026-12-15T20:30:00+0100 lvl=info msg="starting web service" obj=web addr=` + listener.Addr().String() + ` allow_hosts=[]`)
		time.Sleep(time.Minute)
		os.Exit(0)
	case "ngrok-limit":
		fmt.Println(`t=2026-12-15T20:30:01+0100 lvl=eror msg="session closed, starting reconnect loop" obj=tunnels.session err="authentication failed: Your account is limited to 3 simultaneous ngrok agent sessions.\r\n\r\nERR_NGROK_108\r\n"`)
		os.Exit(1)
	case "ngrok-auth":
		fmt.Println(`t=2026-12-15T20:30:01+0100 lvl=eror msg="failed to reconnect session" err="authentication failed: Usage of ngrok requires a verified account and authtoken.\r\n\r\nERR_NGROK_4018\r\n"`)
		os.Exit(1)
	case "named-badtoken":
		fmt.Fprintln(os.Stderr, "Provided Tunnel token is not valid.")
		os.Exit(1)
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

func waitForFile(path string) {
	for i := 0; i < 2000; i++ {
		if _, err := os.Stat(path); err == nil {
			return
		}
		time.Sleep(5 * time.Millisecond)
	}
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
		probe:          probe,
	}
}

// cloudflaredSpec describes a fake cloudflared that must also register.
func cloudflaredSpec(mode, marker string, command **exec.Cmd, connect time.Duration, probe func(context.Context, string) error, output func(string)) tunnelSpec {
	return tunnelSpec{
		command:          helperCommand(mode, marker, command),
		urlPattern:       cloudflaredURLPattern,
		connectedPattern: cloudflaredConnectedPattern,
		connectTimeout:   connect,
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
	if process.url != "https://fixture.trycloudflare.com" {
		t.Fatalf("URL = %q", process.url)
	}
	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()
	if err := process.verify(ctx); err != nil {
		t.Fatal(err)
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
	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()
	if err := process.verify(ctx); err != nil {
		t.Fatal(err)
	}
	process.stop()
}

func TestTunnelStartupFailureAlwaysReapsProcess(t *testing.T) {
	// "url-exit" is left out: a tunnel that dies right after it connected is
	// announced and then restarted by the supervisor.
	for _, mode := range []string{"exit", "hang"} {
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

func TestTunnelCancellationBeforeURLStopsStartup(t *testing.T) {
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	var cmd *exec.Cmd
	finished := make(chan error, 1)
	go func() {
		_, err := startTunnelProcess(ctx, helperSpec("hang", filepath.Join(t.TempDir(), "marker"), &cmd, time.Minute, nil))
		finished <- err
	}()
	time.Sleep(200 * time.Millisecond)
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
}

func TestCancelingContextStopsConnectedTunnel(t *testing.T) {
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	var cmd *exec.Cmd
	process, err := startTunnelProcess(ctx, helperSpec("ready", filepath.Join(t.TempDir(), "marker"), &cmd, 10*time.Second, nil))
	if err != nil {
		t.Fatal(err)
	}
	cancel()
	select {
	case <-process.done:
	case <-time.After(5 * time.Second):
		t.Fatal("tunnel kept running after cancellation")
	}
}

// The user's log: cloudflared registered its connection within a second,
// but the old 30 s budget (URL + check) ran out while this computer could
// not reach the new host name, and the working tunnel was killed. Now the
// tunnel is returned once connected and the box is shown; a check that
// never passes does not stop it.
func TestConnectedTunnelIsKeptWhenReadinessCheckTimesOut(t *testing.T) {
	original := tunnelReadyTimeout
	tunnelReadyTimeout = 200 * time.Millisecond
	t.Cleanup(func() { tunnelReadyTimeout = original })
	marker := filepath.Join(t.TempDir(), "marker")
	var cmd *exec.Cmd
	checked := make(chan struct{})
	process, err := startTunnelProcess(context.Background(), cloudflaredSpec("cloudflared", marker, &cmd, 10*time.Second, func(ctx context.Context, _ string) error {
		<-ctx.Done()
		close(checked)
		return fmt.Errorf("%w (last check: lookup fixture.trycloudflare.com: no such host)", ctx.Err())
	}, nil))
	if err != nil {
		t.Fatalf("connected tunnel was dropped: %v", err)
	}
	defer process.stop()
	s := &Server{console: quietConsole(t)}
	captureStdout(t, func() { s.announceTunnel(context.Background(), process) })
	select {
	case <-checked:
	case <-time.After(5 * time.Second):
		t.Fatal("background check did not run")
	}
	time.Sleep(100 * time.Millisecond)
	select {
	case <-process.done:
		t.Fatal("tunnel process was stopped by the failed check")
	default:
	}
}

func TestTunnelWithURLButNoConnectionIsStoppedAfterConnectTimeout(t *testing.T) {
	var cmd *exec.Cmd
	process, err := startTunnelProcess(context.Background(), cloudflaredSpec("never-registers", filepath.Join(t.TempDir(), "marker"), &cmd, 300*time.Millisecond, func(context.Context, string) error {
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

// Quick tunnel host names are resolved only through lookup (the zone's
// authoritative servers), never through the caching system resolver; other
// hosts are dialed normally.
func TestTunnelDialerResolvesQuickTunnelNamesThroughLookup(t *testing.T) {
	listener, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatal(err)
	}
	defer listener.Close()
	go func() {
		for {
			conn, err := listener.Accept()
			if err != nil {
				return
			}
			conn.Close()
		}
	}()
	_, port, _ := net.SplitHostPort(listener.Addr().String())
	var looked []string
	dial := tunnelDialer(func(_ context.Context, host string) ([]string, error) {
		looked = append(looked, host)
		return []string{"127.0.0.1"}, nil
	})
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	conn, err := dial(ctx, "tcp", net.JoinHostPort("fresh-name.trycloudflare.com", port))
	if err != nil {
		t.Fatal(err)
	}
	conn.Close()
	if len(looked) != 1 || looked[0] != "fresh-name.trycloudflare.com" {
		t.Fatalf("lookups = %v", looked)
	}
	conn, err = dial(ctx, "tcp", listener.Addr().String())
	if err != nil {
		t.Fatal(err)
	}
	conn.Close()
	if len(looked) != 1 {
		t.Fatalf("lookup used for a non-quick-tunnel host: %v", looked)
	}
	if _, err := tunnelDialer(func(context.Context, string) ([]string, error) {
		return nil, &net.DNSError{Err: "no such host", IsNotFound: true}
	})(ctx, "tcp", "missing.trycloudflare.com:443"); err == nil {
		t.Fatal("dial succeeded without an address")
	}
}

// The lookup must use Go's own DNS client against the authoritative server
// (and so bypass the Windows DNS cache and every recursive resolver).
func TestAuthoritativeLookupQueriesTheZoneServer(t *testing.T) {
	original := authoritativeServers
	t.Cleanup(func() { authoritativeServers = original })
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
	authoritativeServers = func(context.Context) ([]string, error) {
		return []string{listener.LocalAddr().String()}, nil
	}
	ctx, cancel := context.WithTimeout(context.Background(), 200*time.Millisecond)
	defer cancel()
	_, _ = lookupAuthoritative(ctx, "fresh-name.trycloudflare.com")
	select {
	case <-queries:
	case <-time.After(time.Second):
		t.Fatal("lookup did not query the authoritative server")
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

// captureStdout returns what fn prints to os.Stdout.
func captureStdout(t *testing.T, fn func()) string {
	t.Helper()
	original := os.Stdout
	reader, writer, err := os.Pipe()
	if err != nil {
		t.Fatal(err)
	}
	os.Stdout = writer
	output := make(chan string, 1)
	go func() {
		var buffer bytes.Buffer
		_, _ = buffer.ReadFrom(reader)
		output <- buffer.String()
	}()
	defer func() { os.Stdout = original }()
	fn()
	writer.Close()
	os.Stdout = original
	return <-output
}

// End to end with a fake cloudflared: the screen shows only the old box,
// as before 0f39108; cloudflared's raw output goes to the log file (and to
// the screen only with verbose).
func TestMockCloudflaredShowsOnlyTheBoxAndKeepsRawOutputInLog(t *testing.T) {
	for _, verbose := range []bool{false, true} {
		t.Run(fmt.Sprintf("verbose=%v", verbose), func(t *testing.T) {
			locales.Init("pl")
			t.Cleanup(func() { locales.Init("en") })
			stateDir := t.TempDir()
			var console *tunnelConsole
			origin := mcpOrigin(t)
			marker := filepath.Join(t.TempDir(), "marker")
			var cmd *exec.Cmd
			var dnsFailures atomic.Int32
			checked := make(chan struct{})
			var tunnel *tunnelProcess
			text := captureStdout(t, func() {
				console = newTunnelConsole(os.Stdout, stateDir, verbose)
				s := &Server{console: console}
				cloudflared := func(ctx context.Context, _ string) (*tunnelProcess, error) {
					return startTunnelProcess(ctx, tunnelSpec{
						command:          helperCommand("cloudflared", marker, &cmd),
						urlPattern:       cloudflaredURLPattern,
						connectedPattern: cloudflaredConnectedPattern,
						connectTimeout:   10 * time.Second,
						// The public name does not resolve for the first checks,
						// then the check reaches the real MCP handler.
						probe: func(ctx context.Context, _ string) error {
							defer close(checked)
							client := &http.Client{Transport: roundTripFunc(func(req *http.Request) (*http.Response, error) {
								if dnsFailures.Add(1) <= 3 {
									return nil, &net.DNSError{Err: "no such host", Name: "fixture.trycloudflare.com", IsNotFound: true}
								}
								return http.DefaultTransport.RoundTrip(req)
							})}
							return waitForTunnelHealthWithClient(ctx, origin.URL, client, time.Millisecond)
						},
						output: console.raw("cloudflared"),
					})
				}
				pinggy := func(context.Context, string) (*tunnelProcess, error) {
					t.Error("pinggy started although cloudflared connected")
					return nil, nil
				}
				var err error
				tunnel, err = s.startTunnelWithProviders(context.Background(), origin.URL, cloudflared, pinggy)
				if err != nil {
					t.Error(err)
					return
				}
				select {
				case <-checked:
				case <-time.After(10 * time.Second):
					t.Error("background check did not finish")
				}
				time.Sleep(50 * time.Millisecond)
			})
			if tunnel == nil {
				t.Fatal("no tunnel")
			}
			defer tunnel.stop()
			console.Close()
			for _, want := range []string{"TUNEL AKTYWNY", "Wklej w ChatGPT jako adres serwera MCP:", "║  https://fixture.trycloudflare.com/mcp"} {
				if !strings.Contains(text, want) {
					t.Errorf("screen lacks %q:\n%s", want, text)
				}
			}
			if strings.Contains(text, "/sse") {
				t.Errorf("Quick Tunnel box offers /sse:\n%s", text)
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
			for _, want := range []string{"Thank you for trying", "Registered tunnel connection", "check passed"} {
				if !strings.Contains(string(logData), want) {
					t.Errorf("log lacks %q:\n%s", want, logData)
				}
			}
		})
	}
}

// The screen shows only errors from the JSON log, as one short line; the
// file gets everything; verbose shows everything on screen too.
func TestLogWriterKeepsInfoOffTheScreen(t *testing.T) {
	for _, verbose := range []bool{false, true} {
		screen := &syncBuffer{}
		dir := t.TempDir()
		console := newTunnelConsole(screen, dir, verbose)
		logger := zerolog.New(console.logWriter())
		logger.Info().Str("address", "127.0.0.1:7676").Msg("Dev Space Go nasłuchuje")
		logger.Warn().Msg("outside_workspace_access")
		logger.Error().Err(errors.New("boom")).Msg("http handler panicked")
		console.Close()
		text := screen.String()
		if verbose {
			if !strings.Contains(text, `"message":"Dev Space Go nasłuchuje"`) {
				t.Errorf("verbose screen lacks info:\n%s", text)
			}
			continue
		}
		if text != "! http handler panicked: boom\n" {
			t.Errorf("screen = %q", text)
		}
		data, err := os.ReadFile(filepath.Join(dir, "logs", tunnelLogName))
		if err != nil {
			t.Fatal(err)
		}
		for _, want := range []string{"nasłuchuje", "outside_workspace_access", "boom"} {
			if !strings.Contains(string(data), want) {
				t.Errorf("log lacks %q", want)
			}
		}
	}
}

func TestExitedTunnelPrintsTranslatedLine(t *testing.T) {
	locales.Init("pl")
	t.Cleanup(func() { locales.Init("en") })
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	calls := 0
	text := captureStdout(t, func() {
		superviseTunnel(ctx, "http://127.0.0.1:1", func(context.Context, string) (*tunnelProcess, error) {
			calls++
			if calls == 2 {
				cancel()
				return nil, context.Canceled
			}
			done := make(chan struct{})
			close(done)
			return &tunnelProcess{done: done, cancel: func() {}, err: errors.New("exit status 1")}, nil
		}, backoffPolicy{base: time.Millisecond, max: time.Millisecond}, quietConsole(t), nil, nil)
	})
	if !strings.HasPrefix(text, "! Tunel się zatrzymał. Ponowne uruchomienie za ") {
		t.Fatalf("screen = %q", text)
	}
}

// Live check of the authoritative lookup (DNS only, no tunnel). Run with
// DEVSPACE_NET_TEST=1.
func TestAuthoritativeLookupLive(t *testing.T) {
	if os.Getenv("DEVSPACE_NET_TEST") != "1" {
		t.Skip("set DEVSPACE_NET_TEST=1 to query the real name servers")
	}
	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()
	addresses, err := lookupAuthoritative(ctx, "api.trycloudflare.com")
	if err != nil || len(addresses) == 0 {
		t.Fatalf("addresses=%v err=%v", addresses, err)
	}
	if _, err := lookupAuthoritative(ctx, "devspace-no-such-name-0000.trycloudflare.com"); err == nil {
		t.Fatal("a missing name resolved")
	}
	t.Logf("api.trycloudflare.com -> %v", addresses)
}

// The live failure: cloudflared registered, but Cloudflare never published
// the host name (the edge answered "Error 1016: Origin DNS error"). After
// the wait such a tunnel is stopped and a new one is started.
func TestTunnelWhoseAddressNeverResolvesIsReplaced(t *testing.T) {
	original := tunnelReadyTimeout
	tunnelReadyTimeout = 100 * time.Millisecond
	t.Cleanup(func() { tunnelReadyTimeout = original })
	locales.Init("pl")
	t.Cleanup(func() { locales.Init("en") })
	s := &Server{console: quietConsole(t)}
	var stopped atomic.Int32
	calls := 0
	newTunnel := func(url string, verify func(context.Context) error) *tunnelProcess {
		done := make(chan struct{})
		var once sync.Once
		return &tunnelProcess{url: url, done: done, verify: verify, cancel: func() { once.Do(func() { stopped.Add(1); close(done) }) }}
	}
	cloudflared := func(context.Context, string) (*tunnelProcess, error) {
		calls++
		if calls == 1 {
			return newTunnel("https://dead-name.trycloudflare.com", func(ctx context.Context) error {
				<-ctx.Done()
				return fmt.Errorf("%w (last check: %w)", ctx.Err(), &net.DNSError{Err: "no such host", Name: "dead-name.trycloudflare.com", IsNotFound: true})
			}), nil
		}
		return newTunnel("https://live-name.trycloudflare.com", func(context.Context) error { return nil }), nil
	}
	var tunnel *tunnelProcess
	var err error
	text := captureStdout(t, func() {
		tunnel, err = s.startTunnelWithProviders(context.Background(), "http://127.0.0.1:1", cloudflared, nil)
	})
	if err != nil || tunnel == nil || tunnel.url != "https://live-name.trycloudflare.com" {
		t.Fatalf("tunnel=%v err=%v", tunnel, err)
	}
	if stopped.Load() != 1 {
		t.Fatalf("dead tunnel stopped %d times", stopped.Load())
	}
	if strings.Contains(text, "dead-name") || !strings.Contains(text, "live-name.trycloudflare.com/mcp") {
		t.Fatalf("screen:\n%s", text)
	}
	if strings.Count(text, "Czekam, aż adres zacznie działać...") != 2 || strings.Count(text, "Tunel połączony.") != 2 {
		t.Fatalf("screen:\n%s", text)
	}
}
