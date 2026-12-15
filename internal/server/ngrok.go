package server

import (
	"context"
	"encoding/json"
	"fmt"
	"net"
	"net/http"
	"net/url"
	"os/exec"
	"regexp"
	"strings"
	"time"
)

// ngrokConnectTimeout bounds the wait for ngrok's tunnel to appear in its
// local API.
const ngrokConnectTimeout = 30 * time.Second

// ngrok logs where its local API (the "web service", normally
// 127.0.0.1:4040, or the next free port) listens:
// t=... lvl=info msg="starting web service" obj=web addr=127.0.0.1:4040
var ngrokWebAddrPattern = regexp.MustCompile(`msg="starting web service".*\baddr=(\S+)`)

// startNgrok runs "ngrok http <origin>" with the user's own ngrok
// configuration and authtoken (ngrok reads them itself; DevSpace never
// reads, prints or logs them) and, when set, their static domain. The
// public URL comes from ngrok's local API, not from its console.
func (s *Server) startNgrok(ctx context.Context, origin string) (*tunnelProcess, error) {
	executable := findToolExecutable("ngrok")
	if executable == "" {
		return nil, nil
	}
	domain := ""
	if s.cfg != nil {
		domain = s.cfg.Ngrok.Domain
	}
	s.console.logf("ngrok: %s", executable)
	spec := ngrokSpec(executable, origin, domain)
	spec.output = s.console.raw("ngrok")
	spec.observer = s.observer
	return startTunnelProcess(ctx, spec)
}

func ngrokSpec(executable, origin, domain string) tunnelSpec {
	return tunnelSpec{
		command: func(ctx context.Context) *exec.Cmd {
			args := []string{"http", origin, "--log", "stdout", "--log-format", "logfmt"}
			if domain != "" {
				args = append(args, "--url", "https://"+domain)
			}
			return exec.CommandContext(ctx, executable, args...)
		},
		apiAddrPattern: ngrokWebAddrPattern,
		queryAPI: func(ctx context.Context, addr string) (string, error) {
			return ngrokPublicURL(ctx, addr, origin)
		},
		connectTimeout: ngrokConnectTimeout,
		probe:          waitForTunnelHealth,
	}
}

// ngrokPublicURL reads http://<addr>/api/tunnels and returns the https URL
// of the tunnel that forwards to origin.
func ngrokPublicURL(ctx context.Context, addr, origin string) (string, error) {
	if host, _, err := net.SplitHostPort(addr); err != nil || !isLoopback(host) {
		return "", fmt.Errorf("ngrok API address %q is not local", addr)
	}
	ctx, cancel := context.WithTimeout(ctx, 2*time.Second)
	defer cancel()
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, "http://"+addr+"/api/tunnels", nil)
	if err != nil {
		return "", err
	}
	client := &http.Client{Transport: &http.Transport{Proxy: nil}}
	resp, err := client.Do(req)
	if err != nil {
		return "", err
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		return "", fmt.Errorf("ngrok API: %s", resp.Status)
	}
	var body struct {
		Tunnels []struct {
			PublicURL string `json:"public_url"`
			Proto     string `json:"proto"`
			Config    struct {
				Addr string `json:"addr"`
			} `json:"config"`
		} `json:"tunnels"`
	}
	if err := json.NewDecoder(http.MaxBytesReader(nil, resp.Body, 1<<20)).Decode(&body); err != nil {
		return "", err
	}
	_, wantPort, _ := net.SplitHostPort(strings.TrimPrefix(origin, "http://"))
	for _, tunnel := range body.Tunnels {
		public, err := url.Parse(tunnel.PublicURL)
		if err != nil || public.Scheme != "https" {
			continue
		}
		if wantPort != "" && !strings.HasSuffix(strings.TrimRight(tunnel.Config.Addr, "/"), ":"+wantPort) {
			continue
		}
		return "https://" + public.Host, nil
	}
	return "", nil
}

func isLoopback(host string) bool {
	if host == "localhost" {
		return true
	}
	ip := net.ParseIP(host)
	return ip != nil && ip.IsLoopback()
}
