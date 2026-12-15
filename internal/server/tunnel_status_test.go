package server

import (
	"context"
	"encoding/base64"
	"errors"
	"fmt"

	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"slices"
	"strconv"
	"strings"
	"testing"
	"time"

	"github.com/modelcontextprotocol/go-sdk/mcp"
	"github.com/snakex21/devspace-go/internal/config"
	"github.com/snakex21/devspace-go/internal/locales"
)

func polish(t *testing.T) {
	t.Helper()
	locales.Init("pl")
	t.Cleanup(func() { locales.Init("en") })
}

// fakeProvider starts the helper process in mode as a tunnel program.
func fakeProvider(t *testing.T, mode string, adjust func(*tunnelSpec)) tunnelProvider {
	return func(ctx context.Context, _ string) (*tunnelProcess, error) {
		var cmd *exec.Cmd
		spec := cloudflaredSpec(mode, filepath.Join(t.TempDir(), "marker"), &cmd, 10*time.Second, nil, nil)
		if adjust != nil {
			adjust(&spec)
		}
		return startTunnelProcess(ctx, spec)
	}
}

func asPinggy(spec *tunnelSpec) {
	spec.urlPattern = pinggyURLPattern
	spec.connectedPattern = nil
}

// The user's case: trycloudflare.com hands out no tunnel twice, then pinggy
// is refused. Each attempt has its own line and a reason in plain words.
func TestEveryFailedAttemptGetsAPlainReason(t *testing.T) {
	polish(t)
	s := &Server{console: quietConsole(t)}
	var err error
	text := captureStdout(t, func() {
		_, err = s.startTunnelWithProviders(context.Background(), "http://127.0.0.1:7676",
			fakeProvider(t, "cf-noid", nil), fakeProvider(t, "ssh-closed", asPinggy))
	})
	if err == nil {
		t.Fatal("no error")
	}
	want := "Uruchamiam tunel cloudflared (próba 1 z 2)...\n" +
		"Próba 1 nie powiodła się: Cloudflare nie przydzielił adresu.\n" +
		"Uruchamiam tunel cloudflared (próba 2 z 2)...\n" +
		"Próba 2 nie powiodła się: Cloudflare nie przydzielił adresu.\n" +
		"Przełączam na pinggy.\n" +
		"Uruchamiam tunel pinggy...\n" +
		"Tunel pinggy nie działa: serwer pinggy zamknął połączenie (ta sieć może blokować SSH na porcie 443 albo pinggy ogranicza połączenia).\n"
	if text != want {
		t.Fatalf("screen:\n%s\nwant:\n%s", text, want)
	}
}

// After two refused quick tunnels pinggy starts and its box is shown.
func TestPinggyTakesOverAfterTwoFailedQuickTunnels(t *testing.T) {
	polish(t)
	s := &Server{console: quietConsole(t)}
	var tunnel *tunnelProcess
	text := captureStdout(t, func() {
		var err error
		tunnel, err = s.startTunnelWithProviders(context.Background(), "http://127.0.0.1:7676",
			fakeProvider(t, "cf-noid", nil), fakeProvider(t, "pinggy", asPinggy))
		if err != nil {
			t.Error(err)
		}
	})
	if tunnel == nil {
		t.Fatal("no tunnel")
	}
	defer tunnel.stop()
	for _, want := range []string{"Przełączam na pinggy.\nUruchamiam tunel pinggy...\n", "║  https://rnxyz-10-0-0-1.a.free.pinggy.link/mcp", "TUNEL AKTYWNY"} {
		if !strings.Contains(text, want) {
			t.Errorf("screen lacks %q:\n%s", want, text)
		}
	}
}

func TestMissingProgramsAreNamed(t *testing.T) {
	polish(t)
	s := &Server{console: quietConsole(t)}
	missing := func(context.Context, string) (*tunnelProcess, error) { return nil, nil }
	var err error
	text := captureStdout(t, func() {
		_, err = s.startTunnelWithProviders(context.Background(), "http://127.0.0.1:7676", missing, missing)
	})
	if !errors.Is(err, errNoTunnelProvider) {
		t.Fatalf("err = %v", err)
	}
	// A missing cloudflared is not tried a second time.
	want := "Uruchamiam tunel cloudflared (próba 1 z 2)...\n" +
		"Próba 1 nie powiodła się: nie znaleziono programu cloudflared.\n" +
		"Przełączam na pinggy.\n" +
		"Uruchamiam tunel pinggy...\n" +
		"Tunel pinggy nie działa: nie znaleziono ssh (zainstaluj Klienta OpenSSH w funkcjach opcjonalnych Windows).\n"
	if text != want {
		t.Fatalf("screen:\n%s", text)
	}
}

func TestFailureReasons(t *testing.T) {
	locales.Init("en")
	original := tunnelReadyTimeout
	tunnelReadyTimeout = 90 * time.Second
	t.Cleanup(func() { tunnelReadyTimeout = original })
	exited := func(lines ...string) error {
		return &tunnelStartError{kind: "exited", output: lines, err: errors.New("exit status 1")}
	}
	for _, test := range []struct {
		provider string
		err      error
		want     string
	}{
		{"cloudflared", exited("failed to parse quick Tunnel ID: invalid UUID length: 0"), "Cloudflare did not assign an address"},
		{"cloudflared", exited(`failed to request quick Tunnel: dial tcp: lookup api.trycloudflare.com: no such host`), "no internet connection, or the server cannot be reached"},
		{"cloudflared", exited("panic: something else"), "cloudflared stopped with an error (details in devspace.log)"},
		{"cloudflared", fmt.Errorf("%w: https://x.trycloudflare.com", errAddressNeverActive), "the address did not start working within 90 s"},
		{"cloudflared", &tunnelStartError{kind: "no_url", after: 60 * time.Second}, "no address within 60 s"},
		{"cloudflared", &tunnelStartError{kind: "no_connection", after: 60 * time.Second}, "no connection to the tunnel server within 60 s"},
		{"cloudflared", errProgramMissing, "cloudflared not found"},
		{"pinggy", errProgramMissing, "ssh not found (install OpenSSH Client in the Windows optional features)"},
		{"pinggy", exited("ssh: connect to host a.pinggy.io port 443: Connection timed out"), "no internet connection, or the server cannot be reached"},
		{"pinggy", exited("user@a.pinggy.io: Permission denied (publickey)."), "pinggy refused the tunnel"},
		{"pinggy", exited("kex_exchange_identification: read: Connection reset"), "the pinggy server closed the connection (this network may block SSH on port 443, or pinggy is limiting connections)"},
		{"pinggy", exited("something odd"), "ssh stopped with an error (details in devspace.log)"},
		{"named", exited("Provided Tunnel token is not valid."), "Cloudflare rejected the tunnel token"},
		{"named", fmt.Errorf("%w: 502", errAddressNotAnswering), "the address does not reach this server; in Cloudflare its public hostname must point to http://127.0.0.1:7676"},
	} {
		if got := tunnelFailureReason(test.provider, "http://127.0.0.1:7676", test.err); got != test.want {
			t.Errorf("%s %v: %q, want %q", test.provider, test.err, got, test.want)
		}
	}
}

// No internet at start (or after sleep): the supervisor says when it tries
// again and keeps trying; it never exits on its own.
func TestSupervisorAnnouncesTheNextRoundAndKeepsTrying(t *testing.T) {
	polish(t)
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	calls := 0
	text := captureStdout(t, func() {
		superviseTunnel(ctx, "http://127.0.0.1:1", func(context.Context, string) (*tunnelProcess, error) {
			calls++
			if calls == 4 {
				cancel()
				return nil, context.Canceled
			}
			return nil, errors.New("offline")
		}, backoffPolicy{base: time.Millisecond, max: time.Millisecond}, quietConsole(t), nil, nil)
	})
	if calls != 4 || strings.Count(text, "! Żaden tunel teraz nie działa. Serwer działa lokalnie. Kolejna próba za ") != 3 {
		t.Fatalf("calls=%d screen=%q", calls, text)
	}
}

// A short network drop: cloudflared loses its edge connection and gets it
// back by itself. DevSpace says so in two lines and leaves the process (and
// so the address) alone.
func TestNetworkDropKeepsTheTunnelAndItsAddress(t *testing.T) {
	polish(t)
	marker := filepath.Join(t.TempDir(), "marker")
	var cmd *exec.Cmd
	var tunnel *tunnelProcess
	text := captureStdout(t, func() {
		spec := cloudflaredSpec("cf-drop", marker, &cmd, 10*time.Second, nil, nil)
		spec.droppedPattern = cloudflaredDroppedPattern
		var err error
		tunnel, err = startTunnelProcess(context.Background(), spec)
		if err != nil {
			t.Error(err)
			return
		}
		os.WriteFile(marker+".drop", nil, 0o600)
		time.Sleep(300 * time.Millisecond)
		os.WriteFile(marker+".back", nil, 0o600)
		time.Sleep(300 * time.Millisecond)
	})
	if tunnel == nil {
		t.Fatal("no tunnel")
	}
	defer tunnel.stop()
	if want := "! Połączenie przerwane, łączę ponownie...\nPołączono ponownie, adres bez zmian.\n"; text != want {
		t.Fatalf("screen = %q, want %q", text, want)
	}
	select {
	case <-tunnel.done:
		t.Fatal("the tunnel process was stopped")
	default:
	}
	if tunnel.url != "https://fixture.trycloudflare.com" {
		t.Fatalf("url = %q", tunnel.url)
	}
}

// The tunnel process dies: the supervisor restarts it and the new box says
// the address changed.
func TestRestartedTunnelShowsTheAddressChanged(t *testing.T) {
	polish(t)
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	s := &Server{console: quietConsole(t)}
	urls := []string{"https://first-one.trycloudflare.com", "https://second-one.trycloudflare.com"}
	calls := 0
	text := captureStdout(t, func() {
		superviseTunnel(ctx, "http://127.0.0.1:1", func(ctx context.Context, _ string) (*tunnelProcess, error) {
			calls++
			if calls > len(urls) {
				cancel()
				return nil, context.Canceled
			}
			done := make(chan struct{})
			tunnel := &tunnelProcess{url: urls[calls-1], done: done, cancel: func() {}}
			if err := s.announceTunnel(ctx, tunnel); err != nil {
				return nil, err
			}
			close(done) // the program dies right after its box
			return tunnel, nil
		}, backoffPolicy{base: time.Millisecond, max: time.Millisecond}, quietConsole(t), nil, nil)
	})
	first, _, restarted := strings.Cut(text, "! Tunel się zatrzymał.")
	if !restarted {
		t.Fatalf("no restart line:\n%s", text)
	}
	if strings.Contains(first, "Adres się zmienił") || !strings.Contains(first, "first-one") {
		t.Fatalf("first box:\n%s", first)
	}
	_, rest, _ := strings.Cut(text, "Ponowne uruchomienie za ")
	if !strings.Contains(rest, "║  Adres się zmienił: wklej nowy w ChatGPT.") || !strings.Contains(rest, "second-one.trycloudflare.com/mcp") {
		t.Fatalf("second box:\n%s", rest)
	}
}

func fakeTunnelToken(t *testing.T) string {
	t.Helper()
	return base64.StdEncoding.EncodeToString([]byte(`{"a":"0123456789abcdef0123456789abcdef","t":"00000000-0000-0000-0000-000000000001","s":"ZmFrZS1zZWNyZXQtZm9yLXRlc3RzLW9ubHk="}`))
}

// The named tunnel command carries the token only in its environment, so it
// is not visible in the process list, and uses the configured address.
func TestNamedTunnelCommandKeepsTheTokenOutOfTheArguments(t *testing.T) {
	token := fakeTunnelToken(t)
	spec := namedTunnelSpec(`C:\tools\cloudflared.exe`, config.NamedTunnel{Hostname: "devspace.example.com", Token: token}, quietConsole(t))
	cmd := spec.command(context.Background())
	if want := []string{`C:\tools\cloudflared.exe`, "tunnel", "--no-autoupdate", "run"}; !slices.Equal(cmd.Args, want) {
		t.Fatalf("args = %v", cmd.Args)
	}
	if !slices.Contains(cmd.Env, "TUNNEL_TOKEN="+token) {
		t.Fatal("token not in the environment")
	}
	if spec.fixedURL != "https://devspace.example.com" || spec.urlPattern != nil {
		t.Fatalf("fixedURL = %q", spec.fixedURL)
	}
}

func namedProviderFor(t *testing.T, console *tunnelConsole, mode, token string, probe func(context.Context, string) error) namedProvider {
	start := func(ctx context.Context, _ string) (*tunnelProcess, error) {
		var cmd *exec.Cmd
		marker := filepath.Join(t.TempDir(), "marker")
		spec := namedTunnelSpec("unused", config.NamedTunnel{Hostname: "devspace.example.com", Token: token}, console)
		spec.command = func(ctx context.Context) *exec.Cmd {
			cmd = helperCommand(mode, marker, &cmd)(ctx)
			cmd.Env = append(cmd.Env, "TUNNEL_TOKEN="+token)
			return cmd
		}
		spec.connectTimeout = 10 * time.Second
		spec.probe = probe
		tunnel, err := startTunnelProcess(ctx, spec)
		if tunnel != nil {
			tunnel.permanent = true
		}
		return tunnel, err
	}
	return namedProvider{name: "named", label: "cloudflared (devspace.example.com)", attempts: 1, start: start}
}

func TestPermanentAddressIsShownAsPermanent(t *testing.T) {
	polish(t)
	stateDir := t.TempDir()
	console := newTunnelConsole(&syncBuffer{}, stateDir, false)
	s := &Server{console: console}
	token := fakeTunnelToken(t)
	var tunnel *tunnelProcess
	text := captureStdout(t, func() {
		var err error
		tunnel, err = s.startTunnelChain(context.Background(), "http://127.0.0.1:7676", []namedProvider{
			namedProviderFor(t, console, "named", token, func(context.Context, string) error { return nil }),
		})
		if err != nil {
			t.Error(err)
		}
	})
	if tunnel == nil {
		t.Fatal("no tunnel")
	}
	defer tunnel.stop()
	console.Close()
	for _, want := range []string{
		"Uruchamiam tunel cloudflared (devspace.example.com)...\nTunel połączony.\n",
		"║  https://devspace.example.com/mcp",
		"║  To stały adres: po ponownym uruchomieniu się nie zmieni.",
	} {
		if !strings.Contains(text, want) {
			t.Errorf("screen lacks %q:\n%s", want, text)
		}
	}
	logData, _ := os.ReadFile(filepath.Join(stateDir, "logs", tunnelLogName))
	if strings.Contains(text, token) || strings.Contains(string(logData), token) {
		t.Fatal("the token reached the screen or the log")
	}
	if !strings.Contains(string(logData), "token:[token hidden]") {
		t.Fatalf("settings line not masked in the log:\n%s", logData)
	}
}

// A permanent address that does not reach this server (for example its
// public hostname points to another port) falls back to the quick tunnel.
func TestBrokenPermanentAddressFallsBackToQuickTunnel(t *testing.T) {
	polish(t)
	original := tunnelReadyTimeout
	tunnelReadyTimeout = 300 * time.Millisecond
	t.Cleanup(func() { tunnelReadyTimeout = original })
	s := &Server{console: quietConsole(t)}
	token := fakeTunnelToken(t)
	quick := namedProvider{name: "cloudflared", label: "cloudflared", attempts: 2, start: fakeProvider(t, "cloudflared", func(spec *tunnelSpec) {
		spec.probe = func(context.Context, string) error { return nil }
	})}
	var tunnel *tunnelProcess
	text := captureStdout(t, func() {
		var err error
		tunnel, err = s.startTunnelChain(context.Background(), "http://127.0.0.1:7676", []namedProvider{
			namedProviderFor(t, s.console, "named", token, func(ctx context.Context, _ string) error {
				<-ctx.Done()
				return errors.New("unexpected status 502 Bad Gateway")
			}),
			quick,
		})
		if err != nil {
			t.Error(err)
		}
	})
	if tunnel == nil {
		t.Fatal("no tunnel")
	}
	defer tunnel.stop()
	for _, want := range []string{
		"Tunel cloudflared (devspace.example.com) nie działa: adres nie prowadzi do tego serwera; w Cloudflare jego publiczna nazwa hosta musi wskazywać na http://127.0.0.1:7676.\nPrzełączam na cloudflared.\nUruchamiam tunel cloudflared (próba 1 z 2)...\n",
		"║  https://fixture.trycloudflare.com/mcp",
	} {
		if !strings.Contains(text, want) {
			t.Errorf("screen lacks %q:\n%s", want, text)
		}
	}
	if strings.Contains(text, "To stały adres") {
		t.Error("quick tunnel shown as permanent")
	}
}

func TestBadTokenIsExplained(t *testing.T) {
	polish(t)
	s := &Server{console: quietConsole(t)}
	text := captureStdout(t, func() {
		_, _ = s.startTunnelChain(context.Background(), "http://127.0.0.1:7676", []namedProvider{
			namedProviderFor(t, s.console, "named-badtoken", fakeTunnelToken(t), nil),
		})
	})
	if want := "Uruchamiam tunel cloudflared (devspace.example.com)...\nTunel cloudflared (devspace.example.com) nie działa: Cloudflare odrzucił token tunelu.\n"; text != want {
		t.Fatalf("screen = %q", text)
	}
}

// Without a permanent address the order stays as before: quick tunnel, then
// pinggy. With one it comes first. --pinggy and --quick pick one.
func TestTunnelProviderOrder(t *testing.T) {
	cfg := config.DefaultConfig()
	cfg.ConfigDir = t.TempDir()
	s := &Server{cfg: cfg, console: quietConsole(t)}
	names := func() string {
		var out []string
		for _, p := range s.tunnelProviders("http://127.0.0.1:7676") {
			out = append(out, p.name+"x"+strconv.Itoa(p.attempts))
		}
		return strings.Join(out, ",")
	}
	if got := names(); got != "cloudflaredx2,pinggyx1" {
		t.Fatalf("default = %s", got)
	}
	if err := cfg.SaveNamedTunnel(config.NamedTunnel{Hostname: "devspace.example.com", Token: fakeTunnelToken(t)}); err != nil {
		t.Fatal(err)
	}
	if got := names(); got != "namedx1,cloudflaredx2,pinggyx1" {
		t.Fatalf("with permanent address = %s", got)
	}
	for mode, want := range map[string]string{"pinggy": "pinggyx1", "quick": "cloudflaredx2", "named": "namedx1"} {
		cfg.Tunnel = mode
		if got := names(); got != want {
			t.Errorf("%s: %s", mode, got)
		}
	}
}

// A request interrupted in the middle (ChatGPT cancels, the connection
// drops during a long shell command) kills the command with every process
// it started, and the server keeps serving the next request.
func TestInterruptedToolCallLeavesNothingBehind(t *testing.T) {
	if runtime.GOOS != "windows" {
		t.Skip("uses PowerShell")
	}
	_, endpoint, root, _ := fullAccessServer(t, nil)
	session := mcpSession(t, endpoint, nil)
	if r := callTool(t, session, "open_default_workspace", map[string]any{}); r.IsError {
		t.Fatal(textOf(r))
	}
	shell := ""
	tools, err := session.ListTools(context.Background(), nil)
	if err != nil {
		t.Fatal(err)
	}
	for _, tool := range tools.Tools {
		if tool.Name == "bash" || tool.Name == "run_shell" {
			shell = tool.Name
		}
	}
	if shell == "" {
		t.Fatal("no shell tool")
	}
	pidFile := filepath.Join(root, "pid.txt")
	ctx, cancel := context.WithCancel(context.Background())
	result := make(chan error, 1)
	go func() {
		_, err := session.CallTool(ctx, &mcp.CallToolParams{Name: shell, Arguments: map[string]any{
			"workspaceId": "default",
			"command":     "$PID | Out-File -Encoding ascii pid.txt; Start-Sleep -Seconds 120",
			"timeout":     300,
		}})
		result <- err
	}()
	pid := 0
	deadline := time.Now().Add(30 * time.Second)
	for pid == 0 {
		if time.Now().After(deadline) {
			t.Fatal("the command did not start")
		}
		if data, err := os.ReadFile(pidFile); err == nil {
			pid, _ = strconv.Atoi(strings.TrimSpace(string(data)))
		}
		time.Sleep(20 * time.Millisecond)
	}
	// Drop the connection mid-request, like a client that gives up.
	cancel()
	<-result
	deadline = time.Now().Add(15 * time.Second)
	for processAlive(pid) {
		if time.Now().After(deadline) {
			t.Fatalf("shell %d still runs after the request was interrupted", pid)
		}
		time.Sleep(50 * time.Millisecond)
	}
	// The next request works.
	again := callTool(t, session, shell, map[string]any{"workspaceId": "default", "command": "Write-Output next-ok"})
	if again.IsError || !strings.Contains(textOf(again), "next-ok") {
		t.Fatalf("next request: %s", textOf(again))
	}
}

func processAlive(pid int) bool {
	out, err := exec.Command("tasklist", "/FI", "PID eq "+strconv.Itoa(pid), "/NH").Output()
	return err == nil && strings.Contains(string(out), " "+strconv.Itoa(pid)+" ")
}
