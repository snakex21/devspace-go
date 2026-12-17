# Resilience requirements

Hard requirement: DevSpace keeps working, or recovers by itself and says what
happened, for every failure below. Each row has a fault-injection test. The
**M** column is the milestone in which the test must pass; each milestone report
lists which rows pass.

Ground rules (apply everywhere):

- **R0.1 No unbounded waits.** Every wait has a timeout: socket reads and writes,
  process waits, pipe reads (a reader thread plus a timed join), DNS, HTTP
  probes, locks (critical sections only copy data; L6). Test: a lint step
  (`tests/lint/waits.py`) fails on every thread join, `accept` and INFINITE
  wait that lacks a `// bounded: ...` or `// waits-forever: ...` comment saying
  what ends it. A **watchdog thread** logs any request, tool or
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
| Q3 | Slow command | Never blocks other requests: one thread per connection, at most 64 connections (more get 503 at once); tools run without holding any shared lock | 20 parallel `bash Start-Sleep 5` plus a ping that must answer in < 1 s | M1 |
| Q4 | Foreground timeout | Tree killed at the timeout (default 30 s, max 300 s), Go's message | process-runner tests (exists) and a tool-level test | M1 |
| Q5 | Background job floods output | Ring buffer per job (1 MiB), incremental read with offsets reports dropped bytes | job printing continuously; read with offsets | M1 |
| Q6 | Slowloris / half-open client | Idle keep-alive 2 min before a request starts; headers complete within 10 s of the first byte; body and reply 2 min each; a reaper thread closes connections past their deadline | raw socket sending one byte per second | M1 |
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
| C4 | Two instances | The second one says so calmly (health check naming PID and kind, plus a named mutex `Local\DevSpace-<port>`) and never starts a second server; the window offers "Take over" (clean shutdown of the other through a local, token-protected control endpoint, then start with the same settings and address) or "View only" (its address, tunnel and log lines), and "Start here" when the other ends; the console has `--take-over` | console and window in both orders, take over, view, the other ending, a non-DevSpace program on the port | M1 (console), M3 (GUI) |
| **Crashes** |||||
| X1 | Panic in the server | Crash log `<state>\logs\crash-<time>.txt` (message, stack trace, last 200 log lines, version); the process exits; children die (R0.3) | debug-only `/debug/panic` route compiled into test builds | M1 |
| X2 | Crash under the GUI | The GUI runs the core in-process, so a panic takes the window too; a tiny supervisor (the double-clicked `devspace-gui.exe`, which runs the window as a `--child`) restarts it once per minute at most and shows the crash report once, on the restarted or the next window | panic test under the supervisor | M3 |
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

## Results per milestone

### M1 (2026-12-15)

Run with `python tests/resilience/m1.py <devspace.exe> <work dir>` (it needs
`zig build fakes` for the tunnel rows), `python tests/lint/waits.py`,
`python tests/soak.py ...` and `zig build test`.

| Row | Result | Notes |
|---|---|---|
| R0.1 | pass (lint) | 0 unmarked waits; the stall-reporting watchdog thread is not built yet (M2) |
| R0.3 | pass | shell trees, background jobs and ngrok die with DevSpace, also on panic and `taskkill /F` |
| N6 | pass (simple) | ngrok that exits is restarted with backoff (5 s after a working tunnel, doubling to 60 s); full supervisor in M2 |
| N7 | pass (simple ngrok) | ERR_NGROK_108/334, 4018/105/107, 313-320/15002/15013 explained in plain words (Go's translations), retried after 60 s |
| Q1 | pass | client disconnect kills the shell tree within 3 s |
| Q2 | pass | 50 MB shell output capped like Go; 100 MB read refused without limit, works with offset/limit; grep stops at 500; RSS 8 MB |
| Q3 | pass | ping 1-200 ms while 20 slow commands run |
| Q4 | pass | timeout 1 s kills the tree in 1.2 s with Go's message |
| Q5 | pass | 1 GB flooding job: last 1 MiB kept, dropped bytes reported, RSS 9 MB |
| Q6 | pass | trickling client cut after 10 s |
| Q7 | pass | 160 malformed bodies and broken HTTP: no crash (found and fixed a std.http assert); 413 for 11 MB |
| F1 | partial | config save: a read-only settings file is refused and kept, a failed save leaves no temp file (unit test). A real disk-full volume needs an admin-made VHD: not run; the message path is the same as F3 |
| F2 | pass | locked file named as "used by another process" |
| F3 | pass | "Access is denied." |
| F4 | pass | write/read/edit/move/ls on a 330-character path |
| F5 | pass | name with a lone surrogate shown with one U+FFFD; invalid output bytes become U+FFFD |
| F6 | pass | edit keeps CRLF, read strips it |
| C1 | pass | bad value and bad TOML: no start, "devspace.toml line N: ..." |
| C2 | partial | line-numbered parse errors (unit tests); watching the file is M3 |
| C3 | pass | "used by another program" |
| C4 | pass (console) | "DevSpace is already running on port N" |
| X1 | pass | crash-<time>.txt with message, symbolized stack, last 200 log lines; jobs die |
| X3 | pass | the console says where the crash log is |
| S1 | pass (15 min) | 9 368 mixed tool calls, fake ngrok restarted every 20 s: private 16.7 -> 14.3 MB, handles 107 -> 104, threads 11 -> 10 (window averages). The first run failed (36 -> 69 MB): smp_allocator kept freed request memory in per-thread caches with thread-per-connection; request arenas now use page_allocator |
| D1/D2 | pass | secret path for remote clients; background jobs, survivors found again after a restart |
| N1-N5, N8, N9, X2 | not in M1 | M2/M3 |

### M2, first part: the provider chain (2026-12-15)

`tests/resilience/m1.py --only tunnel` (fake ngrok, cloudflared and ssh in
the test's own `tools\` folder; never a real tunnel): 19 checks pass.

| Row | Result | Notes |
|---|---|---|
| chain | pass | Go order: permanent Cloudflare address, ngrok (domain set), quick tunnel (2 attempts), pinggy; "Starting ...", "Attempt N failed: <reason>", "Switching to ..." lines; ngrok missing falls through to cloudflared |
| N1 | pass | everything failing: each reason in plain words, "No tunnel works right now ... Next try in Ns", server answers locally |
| N2 (quick refused) | pass | "Cloudflare did not assign an address" per attempt, then pinggy |
| N6 | pass | program exits: "The tunnel stopped. Restarting in Ns", online again |
| N7 | pass | ngrok 108/334, authtoken, domain |
| N8 | pass | `trycloudflare.com` names resolved only at the zone's authoritative servers (live-checked: NXDOMAIN for an unknown name); a name that never appears fails the attempt; another failed check keeps the tunnel and warns |
| N9 | pass | `kex_exchange_identification` explained as "the pinggy server closed the connection" |
| named | pass | `cloudflare-tunnel.json` (next to devspace.toml or in `.devspace\`): token only in the environment, masked in the log, not on the command line; a permanent address that does not answer is explained and skipped |
| no program | pass | "No tunnel program found ... works locally only" |
| N2 (drop lines), N3, N4, N5, stall watchdog | not yet | reconnect lines are implemented for cloudflared but not fault-tested; periodic health probe, sleep/wake and the watchdog come next |

The end-to-end check (DNS, TLS with the Windows certificate store, POST
initialize) was verified piecewise against real hosts; a full run through a
real tunnel happens on the user's first start (tests never open one).

### M2, second part, and the M3 window (2026-12-16)

`tests/resilience/m1.py` (all groups, Debug console build): **70 passed,
0 failed** (64 from M1 and the chain, 6 new in `--only m2`).
`tests/gui/gui_test.py`: 45/45 (window, settings, jobs, the
other-instance and start/tray checks); the 4 X2 checks run with
`GUI_TEST_X2=1` on a Debug build (passed with the jobs commit).
`tests/gui/scroll_test.py`: 174/174 (Debug, 96/144/192 DPI, dark and
light), 58/58 on ReleaseSafe. `tests/lint/waits.py`: 0 unmarked waits.
`zig build test`: pass, including "every language has every string".

| Row | Result | Notes |
|---|---|---|
| order | pass | `tunnel.order = [...]` is followed exactly; unchecked providers are skipped; a permanent Cloudflare entry without settings is skipped with a reason; an empty list means no tunnel with a clear line |
| N2 (drop lines) | pass | fake cloudflared prints "Connection terminated ... Unregistered tunnel connection", then "Registered": state "reconnecting", the process is not killed, one "TUNNEL ACTIVE" box |
| N3 | pass | back online without a restart; the address stays and the line says so |
| N4 | pass | `NotifyIpInterfaceChange` (both front-ends) counts only when the best route to the internet moved (another interface or gateway, a new IPv4 source address, a route lost or gained; netroute.zig): virtual adapters, DHCP renewals and IPv6 privacy-address rotation are ignored. `WM_POWERBROADCAST` resume (window) always counts. Then, after 3 s to settle, an immediate end-to-end check with the N5 rules; ngrok rebuilding its own session ("session closed" ... "client session established") is waited for (up to 60 s), not restarted (m1: fake ngrok `flap`). A restart of a tunnel with a fixed address (ngrok domain, named Cloudflare) says the address stays, and "the address is unchanged: nothing to do" after it |
| N5 | pass | end-to-end check every 60 s (tests: 1 s); 3 failures, 5 s then 10 s apart: "the tunnel stopped answering", restart; checks are skipped while the provider reconnects by itself (up to 60 s). DevSpace's own "503 server busy" (`x-devspace: busy`) counts as working: the request went through the tunnel. When all 64 slots are taken, the slot of the keep-alive connection idle longest (1 s or more) goes to the new connection at once (that client is closed within 250 ms); a request in flight is never taken (m1 `busy`: 63 idle clients + 1 call in flight, new requests answered 200 within 1 s) |
| R0.1 watchdog | pass | tool calls (timeout + 15 s; others 60 s) and tunnel checks (45 s) that overrun log "stall: <stage> has been running for N ms", then "stall over" |
| N8 (late DNS) | pass | unchanged from the first part |
| C2 | pass (window) | the settings view watches devspace.toml: an outside edit reloads the form, a broken file is shown with its line and kept; saved settings that need a restart say so |
| C3 | pass | a port held by another program names it with its PID ("python.exe (PID 1234)") and offers "Change port" |
| C4 | pass | window after console and console after window: calm state, PID and kind named; "Take over" stops the other cleanly (exit 0) and serves the same port; "View only" shows its state; "Start here" when it ends; the console's `--take-over` hands the window back to the calm state. Two instances with the same settings no longer write one log file (a named mutex per log folder; the second writes devspace-<pid>.log) |
| X2 | pass | panic after the minimum run time: crash report, window restarted and serving again, the report shown once (`logs\crash-seen.txt`); a second crash sooner than the minimum is a loop: the supervisor stops (exit 3) and nothing is left serving; the next start shows the newest report |
| jobs | pass | running background jobs are listed under the buttons with Stop; Stop ends the job and it leaves the list |
| scrolling | pass | settings and log repaint exactly what a full repaint would draw after wheel, scrollbar drag, arrows, Page Up/Down, Home/End while lines arrive |
| start / tray | pass | the window starts the server and tunnel when it opens (setting, default on); "Start with Windows" writes or removes `DevSpace.lnk` in the user's Startup folder (tests use a temporary folder and check the real one is untouched), a moved exe is detected and "Fix shortcut" repoints it; with the tray on, X hides the window (a note once), Show and Exit work, `--startup` starts hidden |
| S1 (4 h) | not yet | M4 |

### 3.0.0: the switch (M4), restore, updater (2026-12-16)

The Zig version is now the whole repository (the Go code is in the git
history). Server name `devspace`, version 3.0.0; the tunnel probe still
accepts an older DevSpace that answers as `devspace-go`.

| Row | Result | Notes |
|---|---|---|
| restore | pass | "Restore default settings" asks first; Cancel changes nothing; Restore keeps `devspace.toml.bak-<date-time>` with the old file, writes the commented defaults and keeps the secret path; with "new secret address" the secret changes; per-section links reset only their section and wait for Save (R1-R4) |
| update: no network | pass | every updater test runs against a mock release server on 127.0.0.1 (`DEVSPACE_TEST_UPDATE_URL`, accepted only for `http://127.0.0.1:`) |
| update: bad sum | pass | a SHA256 mismatch deletes the staged files, the exes and the window stay (U3) |
| update: swap | pass | the helper waits for the window to exit, renames the exes to `.old`, copies the new ones in (putting the old one back if a copy fails) and starts the window; the config is untouched (U4, U5) |
| update: rollback | pass | "Restore the previous version" swaps `.old` back and starts the window; the newer files become `.old` (U6) |
| update: check on start | pass | at most once a day (`<state>\update-check.txt`), only in a real start; it only reports (U1, U2) |
| language list | pass | owner-drawn rows on one baseline for every script, about 14 rows at 100/150/200 %, one wheel notch = the system's lines (high-resolution deltas add up), type-to-search ("pol" -> Polski) (L1-L4) |

### 3.0.0 review fixes (2026-12-16)

An independent review of 9ab8c64 found a local/remote bypass (two Host
headers to plain /mcp were served as local; pinggy carried no forwarding
header). Fixed structurally:

| Row | Result | Notes |
|---|---|---|
| tunnel listener | pass | tunnels forward to a second listener on 127.0.0.1 (local port + 1, or a free port when taken); everything there is remote and needs the secret path, whatever the headers say (`m1.py --only sec`: ngrok, quick Cloudflare, pinggy, named Cloudflare pointed at the tunnel port) |
| local listener | pass | local only with a loopback peer, no forwarding header, one loopback Host header, and a peer program that is not a tunnel program (`peer.zig`: owner of the client socket by `GetExtendedTcpTable`); a named tunnel still pointed at the old local port is remote (the fake runs as cloudflared.exe) |
| duplicate headers | pass | two Host, token or forwarding headers: 400 on both listeners |
| pinggy | pass | started with `x:xff` (X-Forwarded-For) as a further signal |
| own secrets | pass | `devspace.toml*` (backups, temp files), `.devspace-state`, `.devspace`, `cloudflare-tunnel.json` are refused by name in every mode, also inside the workspace, and hidden from grep/glob/ls walks |
| secret off | pass | with a tunnel set up, turning the secret off asks first (No keeps it); while it is off the overview shows a red warning and the console prints it (S1, S2) |
| updater | pass | tags must be plain names (U7), downloads stop at the size limit while streaming (U8), the two exes are swapped all-or-nothing (unit test: a failure at every step of either file leaves the old pair, no `.new`/`.old` left) and rollback is all-or-nothing too |
| stop | pass | the accept loops poll a stop flag instead of closing a socket under a blocked accept (in Debug that printed a stack trace per listener, which filled a test's stdout pipe and hung the console's exit) |

### 3.0.0 review fixes, round 2 (2026-12-16)

| Row | Result | Notes |
|---|---|---|
| walking tools in every mode | pass | the secret-file hiding is its own check by name (`skipWhileWalking`: `devspace.toml*`, `.webcoder*`, `.devspace`, `.devspace-state`, `cloudflare-tunnel.json`) and no longer switches on the roots-based hiding; `m1.py --only modes`: ls, glob, `**/*.txt` and grep see the workspace in full, roots and off, with the workspace inside a listed folder and outside all of them; secrets hidden and unreadable in all six |
| glob with folders | pass | a pattern with `/` matches the path below the search folder part by part, `**` is any number of folders (unit test, MODE rows) |
| tunnel port | pass | always the local port + 1 when a tunnel is configured; taken or impossible (port 65535): no start, a message naming the program and `127.0.0.1:<port+1>` (TP2); shown in the window next to the local address and in the console (TP1); without a tunnel the unused listener may take any free port (TP3) |
| header names | pass | whitespace, a tab or a separator in a header name: 400 (H1, RFC 9112 5.1) |
| connection close | pass | the socket is closed after a response to `Connection: close` (also when the body was read) and to HTTP/1.0 (H2, H3); pipelined requests are answered in order (H4, H5) |
| peer check | pass | a peer process whose name cannot be read counts as remote (unit test) |
| repeated forwarding headers | pass | field bug in 1.0 (ChatGPT sends its own X-Forwarded-For, ngrok adds a second line: 400 "duplicate header"); only Host and X-DevSpace-Token must be single now. The fake tunnels append X-Forwarded-For like ngrok, and send a ChatGPT-like request with repeated X-Forwarded-For, Forwarded and X-Forwarded-Host: 200 with the secret, 404 without; the local port with two X-Forwarded-For is remote (404) |
| tunnel program status | pass | Settings shows under the ngrok.exe field, and for cloudflared.exe and ssh.exe (pinggy), where the program was found by the tunnel's own lookup (`locateProgram`: next to the exe, next to the settings, then PATH; the 3.1 order is in the next table) with its `--version` (run once per file in the background, no window, 3 s limit; ssh is never run), or that it is missing with how to get it, or that a typed path does not exist; live while typing and after Browse (gui_test TS1-TS5) |

### 3.1: review should-fixes and Linux/macOS (2026-12-16)

| Row | Result | Notes |
|---|---|---|
| pipelining | pass | every queued request is answered, in order: an error reply (404, 405, a 400 for a missing Accept value) keeps the connection when the request's body has a known length up to 64 KB, so the requests behind it are still answered (H6: five mixed GET/POST/notification, a 404 GET, a 404 POST with a body, a 400 in the middle); a framing error (malformed header name, duplicate Host or token, a body read only in part, chunked or oversized bodies) still closes after its reply (H7) |
| version probe | pass | `--version` runs only once the path is settled (the field is left, Browse or Save) and only for `.exe` files; while typing, the line shows where the file is (gui_test TS6-TS8) |
| program lookup | pass | `<exe folder>\tools`, the exe folder, `<settings folder>\tools`, then the PATH folders (absolute entries only); parent folders and the current folder are never searched |
| tunnel port | pass | strict whenever a tunnel can start: a non-empty `tunnel.order` counts even with `provider = 'off'` (TP4, unit test) |
| Linux/macOS process tree | CI | `/bin/sh -c` in its own session; cancel and timeout kill the whole group; a guardian process (a fork of DevSpace that holds one end of a pipe) kills every listed group when DevSpace dies in any way, the POSIX stand-in for the Windows job object's kill-on-close. The leader is left unreaped (waitid WNOWAIT) until the last killpg, so `-pid` cannot name another group; the guardian checks the leader's start time before it kills. Survivors are never listed, are reaped by a reaper thread when they exit (no zombies), and are found again by their group id plus the leader's start time from a file in the 0700 state folder (a reused PID is never killed). A program that calls `setsid` itself leaves the group and is not stopped with it (Windows job objects do not have this gap) |
| Linux/macOS peer check | CI | the client of a loopback connection is found through `/proc/net/tcp{,6}` and `/proc/<pid>/fd` (Linux; the last owners, normally the tunnel program, are checked first and the full scan runs only on a miss; the unit test prints the timings) or libproc (macOS; the struct layouts are checked at compile time against `<sys/proc_info.h>`); a process that cannot be inspected (another user's) counts as remote, as on Windows |
| Linux/macOS files | CI | settings and token files are 0600, the state folder 0700 and must belong to the user; the port lock and the survivor files are inside it (not in /tmp); the deny list adds keychains, keyrings, browser profiles, `~/.config/devspace`, system folders; on macOS the deny checks ignore ASCII case (case-insensitive file system) |
| Linux/macOS tests | CI | `m1.py` runs on Linux and macOS with `zig build fakes` (Zig fakes per OS) in GitHub Actions; F2 (mandatory file locks) is Windows-only |
| tunnel command lines | pass | every argument is quoted for the platform (`/bin/sh -c` on Linux and macOS), and `tunnel.ngrok.domain` must be a host name (unit test with `;`, `$(...)`, backticks, spaces) |
| console tunnel row | pass | follows `tunnel.order` when set: an empty list says that no tunnel is ticked, a list shows the order |
