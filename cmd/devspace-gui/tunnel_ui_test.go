package main

import (
	"encoding/base64"
	"os"
	"strings"
	"testing"

	"fyne.io/fyne/v2/test"
	"fyne.io/fyne/v2/widget"

	devconfig "github.com/snakex21/devspace-go/internal/config"
	"github.com/snakex21/devspace-go/internal/locales"
)

func TestTunnelSectionSavesShowsAndRemoves(t *testing.T) {
	app := test.NewTempApp(t)
	locales.Init("pl")
	locales.SetLocale("pl")
	t.Cleanup(func() { locales.Init("en"); locales.SetLocale("en") })
	cfg := devconfig.DefaultConfig()
	cfg.ConfigDir = t.TempDir()
	w := test.NewTempWindow(t, widget.NewLabel(""))
	section := newTunnelSection(cfg, w)
	if section.hostname.Text != "" || section.token.Text != "" {
		t.Fatal("fields not empty without a saved address")
	}
	if len(section.formItems()) != 3 || !strings.Contains(section.helpText(), "http://127.0.0.1:7676") || section.copyBtn.Text != "Kopiuj" {
		t.Fatalf("section: %q %q", section.helpText(), section.copyBtn.Text)
	}
	// Empty stays empty: the quick tunnel, as before.
	if err := section.apply(); err != nil {
		t.Fatal(err)
	}
	if _, err := os.Stat(cfg.NamedTunnelPath()); !os.IsNotExist(err) {
		t.Fatal("empty fields created a file")
	}
	section.hostname.SetText("devspace.example.com")
	if err := section.apply(); err == nil || err.Error() != locales.T("gui.named_incomplete") {
		t.Fatalf("half filled: %v", err)
	}
	section.token.SetText("abc")
	if err := section.apply(); err == nil || err.Error() != locales.T("gui.named_token_invalid") {
		t.Fatalf("bad token: %v", err)
	}
	token := base64.StdEncoding.EncodeToString([]byte(`{"a":"0123456789abcdef0123456789abcdef","t":"00000000-0000-0000-0000-000000000001","s":"ZmFrZQ=="}`))
	section.token.SetText("cloudflared.exe service install " + token)
	if err := section.apply(); err != nil {
		t.Fatal(err)
	}
	if section.token.Text != token {
		t.Fatalf("token field shows %q", section.token.Text)
	}
	// Reopened, the token is shown in full; Copy puts it on the clipboard.
	again := newTunnelSection(cfg, w)
	if again.hostname.Text != "devspace.example.com" || again.token.Text != token {
		t.Fatalf("reloaded %q %q", again.hostname.Text, again.token.Text)
	}
	test.Tap(again.copyBtn)
	if app.Clipboard().Content() != token {
		t.Fatal("copy did not put the token on the clipboard")
	}
	// Clearing both fields removes the file.
	again.hostname.SetText("")
	again.token.SetText("")
	if err := again.apply(); err != nil {
		t.Fatal(err)
	}
	if _, err := os.Stat(cfg.NamedTunnelPath()); !os.IsNotExist(err) {
		t.Fatal("cleared fields kept the file")
	}
}
