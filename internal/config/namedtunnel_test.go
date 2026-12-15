package config

import (
	"encoding/base64"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func testToken() string {
	return base64.StdEncoding.EncodeToString([]byte(`{"a":"0123456789abcdef0123456789abcdef","t":"00000000-0000-0000-0000-000000000001","s":"ZmFrZS1zZWNyZXQtZm9yLXRlc3RzLW9ubHk="}`))
}

func TestParseTunnelTokenAcceptsTokenOrDashboardCommand(t *testing.T) {
	token := testToken()
	for _, input := range []string{
		token,
		"  " + token + "\n",
		"cloudflared.exe service install " + token,
		"cloudflared tunnel run --token " + token,
	} {
		got, err := ParseTunnelToken(input)
		if err != nil || got != token {
			t.Errorf("%q: %q %v", input, got, err)
		}
	}
	for _, input := range []string{"", "hello", "eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxIn0.sig", base64.StdEncoding.EncodeToString([]byte(`{"a":"x"}`))} {
		if _, err := ParseTunnelToken(input); err == nil {
			t.Errorf("%q accepted", input)
		}
	}
}

func TestNormalizeTunnelHostname(t *testing.T) {
	for input, want := range map[string]string{
		"devspace.example.com":               "devspace.example.com",
		" https://DevSpace.Example.com/mcp ": "devspace.example.com",
		"http://a.b.example.co.uk/":          "a.b.example.co.uk",
		"devspace.example.com.":              "devspace.example.com",
	} {
		if got, err := NormalizeTunnelHostname(input); err != nil || got != want {
			t.Errorf("%q: %q %v", input, got, err)
		}
	}
	for _, input := range []string{"", "localhost", "exa mple.com", "x.trycloudflare.com", "-a.example.com", "a..com"} {
		if _, err := NormalizeTunnelHostname(input); err == nil {
			t.Errorf("%q accepted", input)
		}
	}
}

func TestNamedTunnelSaveLoadRemove(t *testing.T) {
	cfg := DefaultConfig()
	cfg.ConfigDir = t.TempDir()
	if named, err := cfg.LoadNamedTunnel(); err != nil || named.Configured() {
		t.Fatalf("empty: %+v %v", named, err)
	}
	token := testToken()
	if err := cfg.SaveNamedTunnel(NamedTunnel{Hostname: "https://devspace.example.com/mcp", Token: "cloudflared service install " + token}); err != nil {
		t.Fatal(err)
	}
	named, err := cfg.LoadNamedTunnel()
	if err != nil || named.Hostname != "devspace.example.com" || named.Token != token || named.URL() != "https://devspace.example.com" {
		t.Fatalf("loaded %+v %v", named, err)
	}
	// The token is in its own file, never in config.json.
	if data, err := os.ReadFile(cfg.NamedTunnelPath()); err != nil || !strings.Contains(string(data), token) {
		t.Fatalf("file: %v", err)
	}
	if _, err := os.Stat(cfg.NamedTunnelPath() + ".tmp"); !os.IsNotExist(err) {
		t.Fatal("temporary file left behind")
	}
	assertOwnerOnly(t, cfg.NamedTunnelPath())
	if err := cfg.RemoveNamedTunnel(); err != nil {
		t.Fatal(err)
	}
	if _, err := os.Stat(cfg.NamedTunnelPath()); !os.IsNotExist(err) {
		t.Fatal("not removed")
	}
	if err := cfg.RemoveNamedTunnel(); err != nil {
		t.Fatal("second remove:", err)
	}
	if err := cfg.SaveNamedTunnel(NamedTunnel{Hostname: "devspace.example.com", Token: "nope"}); err == nil {
		t.Fatal("invalid token saved")
	}
}

func TestTunnelProviderValues(t *testing.T) {
	for value, want := range map[string]string{"": "", "auto": "", "pinggy": "pinggy", "QUICK": "quick", "cloudflared": "quick", "named": "named", "permanent": "named", "off": ""} {
		cfg := &Config{Tunnel: value}
		if got := cfg.TunnelProvider(); got != want {
			t.Errorf("%q: %q, want %q", value, got, want)
		}
	}
}

func TestNgrokSettingsFromConfigFileAndEnvironment(t *testing.T) {
	dir := t.TempDir()
	t.Setenv("DEVSPACE_CONFIG_DIR", dir)
	t.Setenv("DEVSPACE_NGROK_DOMAIN", "")
	if err := os.WriteFile(filepath.Join(dir, "config.json"), []byte(`{"ngrok":{"domain":"name.ngrok-free.dev"}}`), 0o600); err != nil {
		t.Fatal(err)
	}
	cfg := LoadConfig()
	if cfg.Ngrok.Domain != "name.ngrok-free.dev" || !cfg.Ngrok.Configured() {
		t.Fatalf("ngrok = %+v", cfg.Ngrok)
	}
	t.Setenv("DEVSPACE_NGROK_DOMAIN", "other.ngrok-free.dev")
	if cfg = LoadConfig(); cfg.Ngrok.Domain != "other.ngrok-free.dev" {
		t.Fatalf("env ignored: %+v", cfg.Ngrok)
	}
	if (NgrokConfig{}).Configured() {
		t.Fatal("empty settings turn ngrok on")
	}
}
