package server

import (
	"context"
	"os"
	"os/exec"
	"path/filepath"
	"slices"
	"strings"
	"testing"
	"time"

	"github.com/snakex21/devspace-go/internal/config"
	"github.com/snakex21/devspace-go/internal/locales"
)

func TestNgrokCommandUsesTheUsersConfigAndStaticDomain(t *testing.T) {
	cmd := ngrokSpec(`C:\tools\ngrok.exe`, "http://127.0.0.1:7676", "name.ngrok-free.app").command(context.Background())
	want := []string{`C:\tools\ngrok.exe`, "http", "http://127.0.0.1:7676", "--log", "stdout", "--log-format", "logfmt", "--url", "https://name.ngrok-free.app"}
	if !slices.Equal(cmd.Args, want) {
		t.Fatalf("args = %v", cmd.Args)
	}
	// No authtoken or config path of DevSpace's own: ngrok uses its own.
	if cmd.Env != nil {
		t.Fatalf("env = %v", cmd.Env)
	}
	if args := ngrokSpec("ngrok", "http://127.0.0.1:7676", "").command(context.Background()).Args; slices.Contains(args, "--url") {
		t.Fatalf("--url without a domain: %v", args)
	}
}

func fakeNgrok(t *testing.T, mode string, console *tunnelConsole) tunnelProvider {
	return func(ctx context.Context, origin string) (*tunnelProcess, error) {
		var cmd *exec.Cmd
		spec := ngrokSpec("unused", origin, "")
		spec.command = func(ctx context.Context) *exec.Cmd {
			cmd = helperCommand(mode, filepath.Join(t.TempDir(), "marker"), &cmd)(ctx)
			cmd.Env = append(cmd.Env, "FAKE_NGROK_FORWARD=http://localhost:7676")
			return cmd
		}
		spec.connectTimeout = 10 * time.Second
		spec.probe = func(context.Context, string) error { return nil }
		spec.output = console.raw("ngrok")
		return startTunnelProcess(ctx, spec)
	}
}

// The URL comes from ngrok's local API, found through its log line.
func TestNgrokURLComesFromItsLocalAPI(t *testing.T) {
	polish(t)
	stateDir := t.TempDir()
	console := newTunnelConsole(&syncBuffer{}, stateDir, false)
	s := &Server{console: console}
	var tunnel *tunnelProcess
	text := captureStdout(t, func() {
		var err error
		tunnel, err = s.startTunnelChain(context.Background(), "http://127.0.0.1:7676", []namedProvider{
			{name: "ngrok", label: "ngrok", attempts: 1, start: fakeNgrok(t, "ngrok", console)},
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
	if tunnel.url != "https://fixture-static.ngrok-free.app" {
		t.Fatalf("url = %q", tunnel.url)
	}
	mustContainAll(t, text, "Uruchamiam tunel ngrok...", "Tunel połączony.", "║  https://fixture-static.ngrok-free.app/mcp")
	logData, _ := os.ReadFile(filepath.Join(stateDir, "logs", tunnelLogName))
	if strings.Contains(string(logData), "2abcDEFghiJKLmnoPQRstu_secret") || !strings.Contains(string(logData), "authtoken=***") {
		t.Fatalf("authtoken not masked:\n%s", logData)
	}
}

func mustContainAll(t *testing.T, text string, wants ...string) {
	t.Helper()
	for _, want := range wants {
		if !strings.Contains(text, want) {
			t.Errorf("lacks %q:\n%s", want, text)
		}
	}
}

func TestNgrokFailuresAreExplained(t *testing.T) {
	polish(t)
	for mode, want := range map[string]string{
		"ngrok-limit": "Tunel ngrok nie działa: ",
		"ngrok-auth":  "Tunel ngrok nie działa: ",
	} {
		s := &Server{console: quietConsole(t)}
		var events []StatusEvent
		s.observer = recorder{&events}
		_, _ = s.startTunnelChain(context.Background(), "http://127.0.0.1:7676", []namedProvider{
			{name: "ngrok", label: "ngrok", attempts: 1, start: fakeNgrok(t, mode, s.console)},
		})
		last := events[len(events)-1]
		wantKey := map[string]string{"ngrok-limit": "ngrok_limit", "ngrok-auth": "ngrok_auth"}[mode]
		if last.Kind != StatusAttemptFailed || last.ReasonKey != wantKey || strings.HasPrefix(last.Reason, "tunnel.") || !strings.Contains(last.Reason, "ngrok") {
			t.Errorf("%s: %+v", mode, last)
		}
		_ = want
	}
}

type recorder struct{ events *[]StatusEvent }

func (r recorder) Status(e StatusEvent) { *r.events = append(*r.events, e) }

func TestEveryNgrokReasonIsTranslated(t *testing.T) {
	polish(t)
	for _, key := range []string{"ngrok_missing", "ngrok_limit", "ngrok_auth", "ngrok_domain"} {
		if text := locales.T("tunnel.reason." + key); strings.HasPrefix(text, "tunnel.") || !strings.Contains(text, "ngrok") {
			t.Errorf("%s: %q", key, text)
		}
	}
	if key, _ := tunnelFailureKey("ngrok", "http://127.0.0.1:7676", errProgramMissing); key != "ngrok_missing" {
		t.Errorf("missing ngrok.exe: %s", key)
	}
}

func TestNgrokAPIMustBeLocal(t *testing.T) {
	if _, err := ngrokPublicURL(context.Background(), "203.0.113.5:4040", "http://127.0.0.1:7676"); err == nil {
		t.Fatal("asked a remote API")
	}
}

func TestNgrokProviderOrder(t *testing.T) {
	cfg := config.DefaultConfig()
	cfg.ConfigDir = t.TempDir()
	cfg.Ngrok.Domain = "name.ngrok-free.app"
	s := &Server{cfg: cfg, console: quietConsole(t)}
	names := func() []string {
		var out []string
		for _, p := range s.tunnelProviders("http://127.0.0.1:7676") {
			out = append(out, p.label)
		}
		return out
	}
	if got := names(); !slices.Equal(got, []string{"ngrok (name.ngrok-free.app)", "cloudflared", "pinggy"}) {
		t.Fatalf("got %v", got)
	}
	if err := cfg.SaveNamedTunnel(config.NamedTunnel{Hostname: "devspace.example.com", Token: fakeTunnelToken(t)}); err != nil {
		t.Fatal(err)
	}
	if got := names(); !slices.Equal(got, []string{"cloudflared (devspace.example.com)", "ngrok (name.ngrok-free.app)", "cloudflared", "pinggy"}) {
		t.Fatalf("got %v", got)
	}
	cfg.Tunnel = "ngrok"
	if got := names(); !slices.Equal(got, []string{"ngrok (name.ngrok-free.app)"}) {
		t.Fatalf("--ngrok: %v", got)
	}
	cfg.Tunnel = ""
	cfg.Ngrok = config.NgrokConfig{}
	_ = cfg.RemoveNamedTunnel()
	if got := names(); !slices.Equal(got, []string{"cloudflared", "pinggy"}) {
		t.Fatalf("default: %v", got)
	}
}
