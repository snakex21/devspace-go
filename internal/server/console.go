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

// Status markers are plain ASCII: the Windows console does not draw emoji
// with its default fonts.
const (
	markWork = "[..]"
	markOK   = "[OK]"
	markWarn = "[!]"
	markFail = "[X]"
	markInfo = "[i]"
)

// tunnelConsole shows short, translated status lines on screen and sends
// the raw output of cloudflared and ssh to a log file. With verbose set, the
// raw output is shown on screen as well. A nil *tunnelConsole prints status
// lines to stdout and drops raw output.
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

// status prints one short line, and records it in the log file.
func (c *tunnelConsole) status(mark, text string) {
	line := mark + " " + text
	if c == nil {
		fmt.Fprintln(os.Stdout, line)
		return
	}
	c.mu.Lock()
	defer c.mu.Unlock()
	fmt.Fprintln(c.writer(), line)
	c.writeLogLocked("devspace", line)
}

// print writes a block of text to the screen only.
func (c *tunnelConsole) print(text string) {
	if c == nil {
		fmt.Fprint(os.Stdout, text)
		return
	}
	c.mu.Lock()
	defer c.mu.Unlock()
	fmt.Fprint(c.writer(), text)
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
		fmt.Fprintln(c.writer(), "     | "+line)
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
			fmt.Fprintln(c.writer(), "     | "+source+": "+line)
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
