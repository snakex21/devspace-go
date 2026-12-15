# Resilience requirements

Hard requirement: DevSpace keeps working, or recovers by itself and says what
happened, for every failure below. Each row has a fault-injection test. The
**M** column is the milestone in which the test must pass; each milestone report
lists which rows pass.

Ground rules (apply everywhere):

- **R0.1 No unbounded waits.** Every wait has a timeout: socket reads and writes,
  process waits, pipe reads (a reader thread plus a timed join), DNS, HTTP
  probes, locks (critical sections only copy data; L6). Test: a lint step
  (`tests/lint_waits.py`) fails on `INFINITE`, `.join()` without a preceding
  timed wait, `accept`/`read` on a socket without a timeout set, and
  `std.Thread.sleep` loops without an exit condition; an exception list carries a
  justification per line. A **watchdog thread** logs any request, tool or
  supervisor step that runs past its budget (stall report with the stage name).
- **R0.2 Never exit on a runtime failure.** Only a bad start (port taken, no
  config folder writable) ends the process, with a clear message. Everything
  else is retried with a capped backoff and shown as state.
- **R0.3 Nothing left running.** Every child process lives in a job object with
  kill-on-close (tunnels, shell commands, background jobs), so the OS kills
  them if DevSpace dies, even after a crash or `taskkill /F`.
- **R0.4 Flat resources.** Memory, handles and threads return to baseline after
  load (soak test, row S1).

| # | Failure | Expected behaviour | Test (fault injection) | M |
|---|---|---|---|---|
| **Network and tunnel** |||||
| N1 | No internet at start | Server runs locally; tunnel state "waiting for network", retries with backoff (5 s → 1 min, jitter), never exits | fake tunnel exits with `no such host`; supervisor test with fake clock checks backoff and state lines | M2 |
| N2 | Internet lost during work | Detected by the provider's drop lines or the periodic health probe; state "reconnecting"; the tunnel process is not killed while the provider reconnects by itself | fake-cloudflared / fake-ngrok print drop lines, then reconnect lines | M2 |
| N3 | Internet back | Tunnel recovers; the line says whether the address changed | fake provider returns a new or the same URL; check the "address changed" flag | M2 |
| N4 | Sleep/wake, Wi-Fi switch, IP change | `WM_POWERBROADCAST` (GUI) / `NotifyIpInterfaceChange` (both) trigger an immediate health probe; on failure, restart the tunnel and say whether the address changed | inject a network-change event into the supervisor; fake tunnel that stops answering after it | M2 |
| N5 | Tunnel program hangs (alive, no traffic) | End-to-end health probe (`POST <public>/mcp initialize`) every 60 s; 3 failures in a row: restart with backoff | fake tunnel that keeps running but stops proxying | M2 |
| N6 | Tunnel program dies | Restart with backoff, reason from the last output lines | fake tunnel exits with each classified error | M2 |
| N7 | ngrok limits (ERR_NGROK_xxx for requests/bandwidth), agent already running (108/334), bad authtoken, bad domain | Plain message saying what to do (wait, close the other ngrok, set the token, fix the domain); limited ones retried later, configuration ones wait for a settings change | fake-ngrok prints each error code | M1 (simple ngrok), M2 |
| N8 | Fresh quick-tunnel name not in DNS yet | Authoritative DNS lookup only; never cache NXDOMAIN locally; keep a connected tunnel during a slow check (L1, L2) | fake DNS server with delayed answers | M2 |
| N9 | pinggy `kex_exchange_identification` | Classified as "refused", retried, not a crash (L4) | fake-ssh prints the line and exits | M2 |
| **Requests and tools** |||||
| Q1 | Client disconnects mid-request | The tool's cancel token fires; a running shell tree is killed; the next request works | conformance test closes the socket during `bash Start-Sleep 30`, checks the PIDs are gone and a ping succeeds | M1 |
| Q2 | Huge output (shell, read, grep) | Caps and the Go truncation markers; memory stays bounded | `bash` printing 50 MB; `read` of a 100 MB file; grep over many matches | M1 |
| Q3 | Slow command | Never blocks other requests: worker pool (16) plus a per-client limit; extra connections queue (64), then get 503 | 20 parallel `bash Start-Sleep 5` plus a ping that must answer in < 1 s | M1 |
| Q4 | Foreground timeout | Tree killed at the timeout (default 30 s, max 300 s), Go's message | process-runner tests (exists) and a tool-level test | M1 |
| Q5 | Background job floods output | Ring buffer per job (1 MiB), incremental read with offsets reports dropped bytes | job printing continuously; read with offsets | M1 |
| Q6 | Slowloris / half-open client | Header read timeout 10 s, body read timeout 2 min, idle keep-alive 2 min | raw socket sending one byte per second | M1 |
| Q7 | Malformed or oversized requests | 400 / 413, no crash | fuzz the JSON-RPC and HTTP parser with random and truncated input | M1 |
| **Filesystem** |||||
| F1 | Disk full | Clean tool error (`failed to write file: ...`); config save says so and keeps the old file (atomic rename) | write to a size-limited VHD or a `subst` to a full test volume; config save with a read-only folder | M1 |
| F2 | Locked file (sharing violation) | Clean error naming the file | open a file with exclusive sharing in the test, then read/write/move it | M1 |
| F3 | Permission denied | Clean error | file with a deny ACL created by the test | M1 |
| F4 | Long paths (> 260) | Work through `\\?\` internally, displayed without the prefix | create, read, edit, move in a 300-char path | M1 |
| F5 | Non-UTF-8 file names and output | Names converted lossily (WTF-8 → replacement char), output bytes passed as valid UTF-8 JSON; no crash | file named with an unpaired surrogate; a command printing invalid UTF-8 and CP-1250 bytes | M1 |
| F6 | CRLF files | `read` strips the final `\r` per line like Go; `edit` matches bytes exactly and keeps the file's line endings | CRLF fixtures | M1 |
| **Configuration and start** |||||
| C1 | Broken config file at start | Do not start the server; show the parse error with its line number (console waits for Enter; the GUI opens with the error and an "Edit file" button). The file is never rewritten automatically | invalid TOML fixture | M1 |
| C2 | Config edited mid-run with an error | Keep the last good config, show the parse error with the line number; apply when fixed | GUI/core file-watch test writes a broken then a fixed file | M3 (watching), M1 (parse errors) |
| C3 | Port already in use | Clear message: "another DevSpace is already running" (its `/healthz` answers) or "port used by another program" | bind the port in the test first, both variants | M1 |
| C4 | Two instances | The second one says so (health check plus a named mutex `Local\DevSpace-<port>`), the GUI brings the first window to front | start two servers on one port | M1 (console), M3 (GUI) |
| **Crashes** |||||
| X1 | Panic in the server | Crash log `<state>\logs\crash-<time>.txt` (message, stack trace, last 200 log lines, version); the process exits; children die (R0.3) | debug-only `/debug/panic` route compiled into test builds | M1 |
| X2 | Crash under the GUI | The GUI runs the core in-process, so a panic takes the window too; a tiny supervisor (`devspace-gui.exe --supervise`, the parent) restarts it once per minute at most and shows the crash log nicely on the next start | kill/panic test under the supervisor | M3 |
| X3 | Console mode crash | The console prints where the crash log is; double-click users can restart; optional `restart_on_crash = true` runs the same supervisor loop | as X1 | M1 |
| **Soak** |||||
| S1 | Hours of requests, tunnel restarts | Memory, handles and threads flat (±10 %) after warm-up | `tests/soak.py`: 4 h of mixed tool calls, 1 h of fake-tunnel restarts every 30 s; samples `GetProcessHandleCount`, private bytes, thread count every minute | M4 (full), M1 (15 min) |

Notes:

- Q1 and Q4 rest on the job-object runner proven in phase 0
  (`src/core/proc_windows.zig`: suspended start, kill-on-close, handle list).
- C1: a broken file at start is not "fixed" silently, because the user's
  settings are the source of truth; the message points at the line.
- R0.1 exceptions (documented in code): the GUI message loop's `GetMessageW`
  (the OS wakes it) and the main thread's wait for Ctrl+C.
