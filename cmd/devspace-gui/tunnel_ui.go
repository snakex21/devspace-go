package main

import (
	"errors"
	"net/url"
	"strconv"
	"strings"

	"fyne.io/fyne/v2"
	"fyne.io/fyne/v2/container"
	"fyne.io/fyne/v2/dialog"
	"fyne.io/fyne/v2/theme"
	"fyne.io/fyne/v2/widget"

	devconfig "github.com/snakex21/devspace-go/internal/config"
	"github.com/snakex21/devspace-go/internal/locales"
)

// namedTunnelGuide is Cloudflare's guide to creating a tunnel in the
// dashboard and adding a public hostname.
const namedTunnelGuide = "https://developers.cloudflare.com/cloudflare-one/connections/connect-networks/get-started/create-remote-tunnel/"

// tunnelSection is the optional "permanent address" part of the form: a
// Cloudflare named tunnel's hostname and token. Empty means the quick
// tunnel with a random address, as before. The token is stored in its own
// owner-only file (config.NamedTunnelFile), never in config.json.
type tunnelSection struct {
	cfg    *devconfig.Config
	window fyne.Window
	// howBtn opens the explanation with the link to Cloudflare's guide.
	howBtn   *widget.Button
	hostname *widget.Entry
	token    *widget.Entry
	copyBtn  *widget.Button
	remove   *widget.Button
}

func newTunnelSection(cfg *devconfig.Config, w fyne.Window) *tunnelSection {
	t := &tunnelSection{
		cfg:      cfg,
		window:   w,
		hostname: widget.NewEntry(),
		token:    widget.NewEntry(),
	}
	t.howBtn = widget.NewButtonWithIcon("", theme.HelpIcon(), t.showHelp)
	t.hostname.SetPlaceHolder("devspace.example.com")
	// An unreadable file leaves the fields empty; the server reports it.
	if named, err := cfg.LoadNamedTunnel(); err == nil {
		t.hostname.SetText(named.Hostname)
		t.token.SetText(named.Token)
	}
	t.copyBtn = widget.NewButtonWithIcon("", theme.ContentCopyIcon(), func() {
		fyne.CurrentApp().Clipboard().SetContent(strings.TrimSpace(t.token.Text))
	})
	t.remove = widget.NewButtonWithIcon("", theme.DeleteIcon(), t.confirmRemove)
	t.relabel()
	return t
}

// helpText explains the setup; the service is this server's local address.
func (t *tunnelSection) helpText() string {
	port := t.cfg.Port
	if port <= 0 {
		port = 7676
	}
	return locales.T("gui.named_help", "http://127.0.0.1:"+strconv.Itoa(port))
}

func (t *tunnelSection) showHelp() {
	guide, _ := url.Parse(namedTunnelGuide)
	text := widget.NewLabel(t.helpText())
	text.Wrapping = fyne.TextWrapWord
	content := container.NewVBox(text, widget.NewHyperlink(locales.T("gui.named_steps"), guide))
	d := dialog.NewCustom(locales.T("gui.named_title"), "OK", content, t.window)
	d.Resize(fyne.NewSize(560, 300))
	d.Show()
}

func (t *tunnelSection) relabel() {
	t.howBtn.SetText(locales.T("gui.named_steps"))
	t.token.SetPlaceHolder(locales.T("gui.named_token_placeholder"))
	t.copyBtn.SetText(locales.T("gui.named_copy"))
	t.remove.SetText(locales.T("gui.named_remove"))
}

func (t *tunnelSection) formItems() []*widget.FormItem {
	hostname := widget.NewFormItem(locales.T("gui.named_hostname"), t.hostname)
	hostname.HintText = locales.T("gui.named_short")
	return []*widget.FormItem{
		widget.NewFormItem(locales.T("gui.named_title"), container.NewHBox(t.howBtn)),
		hostname,
		widget.NewFormItem(locales.T("gui.named_token"),
			container.NewBorder(nil, nil, nil, container.NewHBox(t.copyBtn, t.remove), t.token)),
	}
}

// apply saves the permanent address, or removes it when both fields are
// empty. Errors are translated for the dialog.
func (t *tunnelSection) apply() error {
	hostname := strings.TrimSpace(t.hostname.Text)
	token := strings.TrimSpace(t.token.Text)
	switch {
	case hostname == "" && token == "":
		return t.cfg.RemoveNamedTunnel()
	case hostname == "" || token == "":
		return errors.New(locales.T("gui.named_incomplete"))
	}
	if _, err := devconfig.NormalizeTunnelHostname(hostname); err != nil {
		return errors.New(locales.T("gui.named_hostname_invalid"))
	}
	parsed, err := devconfig.ParseTunnelToken(token)
	if err != nil {
		return errors.New(locales.T("gui.named_token_invalid"))
	}
	if err := t.cfg.SaveNamedTunnel(devconfig.NamedTunnel{Hostname: hostname, Token: parsed}); err != nil {
		return err
	}
	// Show what was stored: the bare token, even if a whole command was pasted.
	t.token.SetText(parsed)
	return nil
}

func (t *tunnelSection) confirmRemove() {
	dialog.ShowConfirm(locales.T("gui.named_title"), locales.T("gui.named_remove_confirm"), func(ok bool) {
		if !ok {
			return
		}
		if err := t.cfg.RemoveNamedTunnel(); err != nil {
			dialog.ShowError(err, t.window)
			return
		}
		t.hostname.SetText("")
		t.token.SetText("")
		dialog.ShowInformation(locales.T("gui.named_title"), locales.T("gui.named_removed"), t.window)
	}, t.window)
}
