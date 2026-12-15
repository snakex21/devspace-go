package config

import (
	"encoding/base64"
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"regexp"
	"strings"
)

// NamedTunnelFile holds the optional permanent address: a Cloudflare named
// tunnel (created in the Cloudflare dashboard) and its public host name. It
// lives next to config.json, is readable only by the current user and is
// never written to logs or the console. Without it DevSpace uses a quick
// tunnel with a random address, as before.
const NamedTunnelFile = "cloudflare-tunnel.json"

// NamedTunnel is a Cloudflare named tunnel: Token is the connector token
// from the dashboard, Hostname the public host name routed to this server.
type NamedTunnel struct {
	Hostname string `json:"hostname"`
	Token    string `json:"token"`
}

// URL is the permanent public address, without /mcp.
func (n NamedTunnel) URL() string { return "https://" + n.Hostname }

// Configured reports whether both fields are set.
func (n NamedTunnel) Configured() bool { return n.Hostname != "" && n.Token != "" }

// NamedTunnelPath is the file that keeps the named tunnel for cfg.
func (c *Config) NamedTunnelPath() string {
	return filepath.Join(c.ConfigDir, NamedTunnelFile)
}

// LoadNamedTunnel reads the named tunnel. A missing file is not an error:
// it returns an empty NamedTunnel (use the quick tunnel).
func (c *Config) LoadNamedTunnel() (NamedTunnel, error) {
	data, err := os.ReadFile(c.NamedTunnelPath())
	if errors.Is(err, os.ErrNotExist) {
		return NamedTunnel{}, nil
	}
	if err != nil {
		return NamedTunnel{}, err
	}
	var n NamedTunnel
	if err := json.Unmarshal(stripBOM(data), &n); err != nil {
		return NamedTunnel{}, fmt.Errorf("%s: %w", NamedTunnelFile, err)
	}
	hostname, err := NormalizeTunnelHostname(n.Hostname)
	if err != nil {
		return NamedTunnel{}, err
	}
	token, err := ParseTunnelToken(n.Token)
	if err != nil {
		return NamedTunnel{}, err
	}
	return NamedTunnel{Hostname: hostname, Token: token}, nil
}

// SaveNamedTunnel validates n and writes it with permissions limited to the
// current user (an owner-only ACL on Windows, mode 0600 elsewhere).
func (c *Config) SaveNamedTunnel(n NamedTunnel) error {
	hostname, err := NormalizeTunnelHostname(n.Hostname)
	if err != nil {
		return err
	}
	token, err := ParseTunnelToken(n.Token)
	if err != nil {
		return err
	}
	if err := os.MkdirAll(c.ConfigDir, 0o700); err != nil {
		return err
	}
	data, err := json.MarshalIndent(NamedTunnel{Hostname: hostname, Token: token}, "", "  ")
	if err != nil {
		return err
	}
	path := c.NamedTunnelPath()
	// Restrict the file before the secret is written into it.
	tmp := path + ".tmp"
	_ = os.Remove(tmp)
	f, err := os.OpenFile(tmp, os.O_CREATE|os.O_EXCL|os.O_WRONLY, 0o600)
	if err != nil {
		return err
	}
	f.Close()
	if err := restrictToOwner(tmp); err != nil {
		os.Remove(tmp)
		return fmt.Errorf("cannot restrict %s: %w", tmp, err)
	}
	if err := os.WriteFile(tmp, append(data, '\n'), 0o600); err != nil {
		os.Remove(tmp)
		return err
	}
	if err := os.Rename(tmp, path); err != nil {
		os.Remove(tmp)
		return err
	}
	return nil
}

// RemoveNamedTunnel deletes the saved named tunnel; DevSpace then uses the
// quick tunnel again. A missing file is not an error.
func (c *Config) RemoveNamedTunnel() error {
	err := os.Remove(c.NamedTunnelPath())
	if errors.Is(err, os.ErrNotExist) {
		return nil
	}
	return err
}

var hostnamePattern = regexp.MustCompile(`^([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z][a-z0-9-]{0,61}[a-z0-9]$`)

// NormalizeTunnelHostname accepts "devspace.example.com" and also a pasted
// URL such as "https://devspace.example.com/mcp".
func NormalizeTunnelHostname(value string) (string, error) {
	host := strings.ToLower(strings.TrimSpace(value))
	host = strings.TrimPrefix(host, "https://")
	host = strings.TrimPrefix(host, "http://")
	if i := strings.IndexAny(host, "/?#"); i >= 0 {
		host = host[:i]
	}
	host = strings.TrimSuffix(host, ".")
	if host == "" {
		return "", errors.New("hostname is empty")
	}
	if len(host) > 253 || !hostnamePattern.MatchString(host) {
		return "", fmt.Errorf("%q is not a host name such as devspace.example.com", host)
	}
	if strings.HasSuffix(host, ".trycloudflare.com") {
		return "", errors.New("a trycloudflare.com address is temporary; use a host name under your own domain")
	}
	return host, nil
}

var tunnelTokenPattern = regexp.MustCompile(`eyJ[A-Za-z0-9+/_=-]{20,}`)

// ParseTunnelToken accepts the connector token, or the whole install or run
// command the Cloudflare dashboard shows (it contains the token), and checks
// that it is a tunnel token (base64 JSON with account, tunnel ID and secret).
func ParseTunnelToken(value string) (string, error) {
	token := tunnelTokenPattern.FindString(strings.TrimSpace(value))
	if token == "" {
		return "", errors.New("no Cloudflare tunnel token found (it starts with eyJ)")
	}
	var fields struct {
		Account string `json:"a"`
		Tunnel  string `json:"t"`
		Secret  string `json:"s"`
	}
	var decoded []byte
	var err error
	for _, enc := range []*base64.Encoding{base64.StdEncoding, base64.RawStdEncoding, base64.URLEncoding, base64.RawURLEncoding} {
		if decoded, err = enc.DecodeString(token); err == nil {
			break
		}
	}
	if err != nil || json.Unmarshal(decoded, &fields) != nil || fields.Account == "" || fields.Tunnel == "" || fields.Secret == "" {
		return "", errors.New("this is not a Cloudflare tunnel token; copy it again from the dashboard")
	}
	return token, nil
}
