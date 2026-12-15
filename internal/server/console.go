package server

import (
	"fmt"
	"io"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"time"
)

// tunnelConsole sends the raw output of cloudflared and ssh, and details of
// tunnel failures, to a log file instead of the screen. With verbose set,
// the raw output is shown on screen as well. A nil *tunnelConsole drops it.
type tunnelConsole struct {
	mu      sync.Mutex
	out     io.Writer
	log     io.WriteCloser
	logPath string
	verbose bool
}

const tunnelLogName = "tunnel.log"

// newTunnelConsole opens <stateDir>/logs/tunnel.log, replacing the log of
// the previous run. Without a usable state directory raw output is dropped
// (or shown, with verbose).
func newTunnelConsole(out io.Writer, stateDir string, verbose bool) *tunnelConsole {
	c := &tunnelConsole{out: out, verbose: verbose}
	if stateDir == "" {
		return c
	}
	dir := filepath.Join(stateDir, "logs")
	if err := os.MkdirAll(dir, 0700); err != nil {
		return c
	}
	path := filepath.Join(dir, tunnelLogName)
	file, err := os.OpenFile(path, os.O_CREATE|os.O_WRONLY|os.O_TRUNC, 0600)
	if err != nil {
		return c
	}
	c.log, c.logPath = file, path
	return c
}

func (c *tunnelConsole) Close() error {
	if c == nil {
		return nil
	}
	c.mu.Lock()
	defer c.mu.Unlock()
	if c.log == nil {
		return nil
	}
	err := c.log.Close()
	c.log = nil
	return err
}

// LogPath is the raw output log, or "" when there is none.
func (c *tunnelConsole) LogPath() string {
	if c == nil {
		return ""
	}
	return c.logPath
}

func (c *tunnelConsole) writer() io.Writer {
	if c == nil || c.out == nil {
		return os.Stdout
	}
	return c.out
}

// logf records a detail in the log file only (on screen with verbose).
func (c *tunnelConsole) logf(format string, args ...any) {
	if c == nil {
		return
	}
	line := fmt.Sprintf(format, args...)
	c.mu.Lock()
	defer c.mu.Unlock()
	c.writeLogLocked("devspace", line)
	if c.verbose {
		fmt.Fprintln(c.writer(), line)
	}
}

// raw returns the output sink for one tunnel program. It is safe for the
// concurrent stdout and stderr writers of a process.
func (c *tunnelConsole) raw(source string) func(string) {
	return func(line string) {
		if c == nil {
			return
		}
		c.mu.Lock()
		defer c.mu.Unlock()
		c.writeLogLocked(source, line)
		if c.verbose {
			fmt.Fprintln(c.writer(), line)
		}
	}
}

func (c *tunnelConsole) writeLogLocked(source, line string) {
	if c.log == nil {
		return
	}
	stamp := time.Now().Format("2006-01-02 15:04:05")
	fmt.Fprintf(c.log, "%s [%s] %s\n", stamp, source, strings.TrimRight(line, "\r\n"))
}
