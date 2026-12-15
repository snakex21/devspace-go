package server

import (
	"encoding/json"
	"fmt"
	"io"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"time"

	"github.com/rs/zerolog"
)

// tunnelConsole keeps the screen down to the tunnel box and real errors.
// The server's JSON log, the tunnel start lines, the raw output of
// cloudflared and ssh and details of tunnel failures go to
// <stateDir>/logs/devspace.log. With verbose set, all of it is shown on
// screen as well. A nil *tunnelConsole drops it.
type tunnelConsole struct {
	mu      sync.Mutex
	out     io.Writer
	log     io.WriteCloser
	logPath string
	verbose bool
}

const tunnelLogName = "devspace.log"

// newTunnelConsole opens <stateDir>/logs/devspace.log, replacing the log of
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

// logWriter is the output for the server's zerolog logger: every entry goes
// to the log file; on screen, everything with verbose, otherwise only
// errors, as one short line.
func (c *tunnelConsole) logWriter() zerolog.LevelWriter {
	return consoleLogWriter{c}
}

type consoleLogWriter struct{ c *tunnelConsole }

func (w consoleLogWriter) Write(p []byte) (int, error) {
	return w.WriteLevel(zerolog.NoLevel, p)
}

func (w consoleLogWriter) WriteLevel(level zerolog.Level, p []byte) (int, error) {
	c := w.c
	if c == nil {
		return len(p), nil
	}
	c.mu.Lock()
	defer c.mu.Unlock()
	if c.log != nil {
		_, _ = c.log.Write(p)
	}
	switch {
	case c.verbose:
		_, _ = c.writer().Write(p)
	case level >= zerolog.ErrorLevel && level < zerolog.NoLevel:
		fmt.Fprintln(c.writer(), shortLogLine(p))
	}
	return len(p), nil
}

// shortLogLine turns a JSON log entry into "! message: error".
func shortLogLine(p []byte) string {
	var entry struct {
		Message string `json:"message"`
		Error   string `json:"error"`
	}
	if json.Unmarshal(p, &entry) != nil || entry.Message == "" {
		return "! " + strings.TrimSpace(string(p))
	}
	if entry.Error != "" {
		return "! " + entry.Message + ": " + entry.Error
	}
	return "! " + entry.Message
}
