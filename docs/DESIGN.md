# DevSpace in Zig: design

Status: phase 0 (specification, plan, proof of the riskiest parts).
Toolchain: **Zig 0.15.2**, the same version as the user's Minecraft-in-Zig project
and FerrumScope (`minimum_zig_version = "0.15.2"`). No third-party Zig packages:
everything below uses the standard library and Win32 directly.

Inputs: `docs/INVENTORY.md` (the Go feature inventory), the Go agent's lessons
learned (marked **L1..L15** below), and the user's decisions:

- One program, two front-ends over one core library: a console mode and a GUI.
- **Everything starts by double-click.** No required flags or environment
  variables. Flags are optional overrides only.
- Settings live in a plain, commented config file that is also editable in the GUI.
- The GUI uses FerrumScope's stack (pure Win32 + GDI, no dependencies).

---

## 1. Programs and modules

Two executables built from one source tree, like FerrumScope (`ferrumscope.exe` +
`ferrumscope-gui.exe`):

| Exe | Subsystem | Double-click does |
|---|---|---|
| `devspace.exe` | console | `serve`: server + tunnel, short console output |
| `devspace-gui.exe` | windows | window; starts server + tunnel automatically from the config |

Two exes, not one, because a console-subsystem exe always flashes a console
window and a windows-subsystem exe has no usable stdout. Both are thin: the GUI
links the core in-process and **does not shell out to the CLI** (no second
process to supervise, no stdout parsing, state comes as typed events).

```
src/
  core/                       library shared by both front-ends
    core.zig                  public API: Core.start/stop/restart, events
    config.zig                devspace.toml model, load/validate/import from Go
    toml.zig                  TOML subset parser + line-preserving editor
    http_server.zig           listener, connection threads, routing, limits
    mcp.zig                   JSON-RPC dispatch, initialize, tools/list
    tools/                    one file per tool group (fs, edit, search, shell, workspace)
    pathguard.zig             containment, canonicalisation, deny lists, audit
    access.zig                outside-access modes full/roots/off, origin
    proc_windows.zig          job-object process runner
    workspaces.zig            workspace registry + persistence
    tunnel/
      supervisor.zig          state machine, chain, backoff
      ngrok.zig cloudflared.zig pinggy.zig
      probe.zig               end-to-end readiness (MCP initialize through the URL)
      dns.zig                 minimal DNS client for authoritative lookups
      classify.zig            failure reasons from provider output
    log.zig                   file log, secret masking, event fan-out
    i18n.zig                  Go locale JSON files, Go-style %s/%d formatting
    events.zig                typed state/event stream consumed by the front-ends
  main.zig                    console front-end
  gui/
    ferrumscope/              Win32 base copied from FerrumScope (see NOTICE.md)
    gui_main.zig              window, layout, message loop
    log_view.zig              virtual owner-drawn log list
    settings_view.zig         settings form bound to config.zig
tests/
  parity/parity.py            Go-vs-Zig request comparison
  conformance/                ChatGPT request sequence against Zig only
  fakes/                      fake ngrok / cloudflared / ssh (Zig programs)
```

### Core API (used by both front-ends)

```zig
const core = Core.init(gpa, config_path);
core.start();          // HTTP server, then tunnel supervisor
core.restart();        // stop + start, keeps the event history
core.stop();
core.subscribe(sink);  // events: state changes, short lines, verbose lines
core.snapshot();       // current state: listening addr, tunnel state, public URL
```

Events are produced on worker threads and delivered through a bounded ring
buffer. The console sink prints them; the GUI sink posts `WM_APP+n` to the
window (FerrumScope's `poller.zig` pattern). **L6:** nothing is called while a
lock is held: producers copy the event into the ring under a short mutex, release
it, then notify (`PostMessageW` / console write).

---

## 2. HTTP server and Streamable HTTP MCP

Same transport as Go: **stateless Streamable HTTP with JSON responses**. One POST
carries one JSON-RPC message; the server never sends server-initiated messages,
so no SSE stream is needed. This was a hard-won fix in Go (proxies drop
`Mcp-Session-Id`), so it stays.

| Request | Response (identical to Go, verified by `tests/parity`) |
|---|---|
| POST `/mcp` request | 200 `application/json`, `Cache-Control: no-cache, no-transform` |
| POST `/mcp` `initialize` | as above plus a random `Mcp-Session-Id` (any or none is accepted later) |
| POST `/mcp` notification / client response | 202, empty body |
| POST without `Accept: application/json, text/event-stream` | 400 text |
| GET `/mcp` with SSE accept | 405 `Allow: POST`; without it 400 |
| DELETE `/mcp` | 400 "DELETE requires an Mcp-Session-Id header" |
| `/healthz` | `{"ok":true,"name":"devspace-go"}` |
| anything else, incl. `/.well-known/oauth-*` | 404 `404 page not found` |
| malformed JSON | 400 text |
| unknown method | **intended difference**: JSON-RPC `-32601` (Go SDK sends HTTP 400 text) |

Methods: `initialize` (versions 2025-11-25, 2025-06-18, 2025-03-26, 2024-11-05;
unknown means latest), `ping`, `tools/list`, `tools/call`, empty
`resources/list`, `resources/templates/list`, `prompts/list`. No batching. The
legacy `/sse` endpoint is dropped (quick tunnels cannot carry SSE, ChatGPT uses
`/mcp`).

Tool definitions (names, descriptions, input and output schemas, annotations)
are byte-for-byte the Go ones: `tests/fixtures/go-tools-list.json` is the
reference and the tools/list test compares against it.

Implementation (as built in M1): `std.http.Server` per connection on its own
thread, at most 64 connections (more get 503 at once), keep-alive, a
per-request arena, body limit 10 MiB (Go's), header buffer 16 KiB; deadlines:
2 min idle before a request, 10 s for the headers from the first byte, 2 min
for the body and for the reply; a tool call has no deadline of its own (its
tool has one) and is cancelled when the client disconnects. Error replies close
the connection. Handlers never panic on
input: all errors become HTTP 500 or a tool error. Release builds use
`ReleaseSafe`. **L8:** the outermost per-request wrapper owns error recovery;
bookkeeping (active-request counters, audit entries) is registered with `defer`
inside it, so it runs on every path.

**Remote vs local (L14):** a request is local only if the TCP peer is loopback,
no forwarding header is present (`Cf-Connecting-Ip, Cf-Ray, X-Forwarded-*,
Forwarded, Via, True-Client-Ip, X-Real-Ip, Cdn-Loop, Cf-Ipcountry`) **and** Host
is localhost/loopback. Tunnels connect from loopback, so the peer address alone
proves nothing.

**Interrupted requests (L7):** each tool call gets a cancel token tied to its
connection. A watcher (WSAPoll on the socket for hang-up while a long tool runs)
fires the token; the shell tool then kills its job.

---

## 3. Tools and security

All 11 tools from the inventory, same schemas and output strings: `open_workspace`,
`open_default_workspace`, `read`, `write`, `mkdir`, `move`, `edit`, `grep`,
`glob`, `ls`, `bash`. Dropped: legacy tool naming, minimal tool mode,
`mode:worktree` (field kept, never implemented in Go).

Security is ported exactly (INVENTORY §2): lexical containment with a separator
boundary, case-insensitive on Windows (CompareStringOrdinal, not ASCII only);
canonicalisation through `GetFinalPathNameByHandleW` (links, junctions, 8.3
names, case, subst); refusal of UNC, `\\?\`, `\\.\`, ADS, drive-relative
paths, reserved names, trailing dots and spaces; access modes `full` / `roots` /
`off`; both deny lists; the outside-access audit log (JSONL, 5 MiB, one
rotation). The proof already does lexical + physical containment and refuses
junction escapes with Go's exact message.

### Process runner (Windows job objects), proven in phase 0

`src/core/proc_windows.zig`:

1. `CreateJobObjectW`. Kill-on-close (`JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE`) is
   always set for tunnels; for shell commands see decision D2.
2. `CreateProcessW` with `CREATE_SUSPENDED | CREATE_NO_WINDOW |
   CREATE_NEW_PROCESS_GROUP | EXTENDED_STARTUPINFO_PRESENT`, assign to the job,
   then `ResumeThread`. This closes the race Go documents (a grandchild started
   before the assignment escaped).
3. `PROC_THREAD_ATTRIBUTE_HANDLE_LIST`: only the child's stdin and stdout/stderr
   pipe ends are inherited, so parallel commands never leak each other's pipes.
4. stdout and stderr share one pipe drained by a reader thread, with an output cap.
5. `wait(timeout)` waits on {process, cancel event}; on timeout or cancel it runs
   `TerminateJobObject`, then joins the reader.

Shell semantics follow Go: default 30 s, max 300 s, 256 KiB captured (with "N
more bytes discarded"), non-zero exit is not an error, the same timeout and
cancel texts. PowerShell gets `-NoProfile -NonInteractive -EncodedCommand
<base64 UTF-16>` instead of `-Command`, which removes every quoting pitfall
(**L15**), with `[Console]::OutputEncoding = UTF-8` prepended so Polish
characters survive. The environment block is merged case-insensitively (`Path`
vs `PATH`, L15).

---

## 4. Configuration

### File format: TOML (a documented subset)

`devspace.toml` next to the exe (portable, like Go's `.devspace/`). Why TOML and
not JSON with comments:

- comments are native, so editors highlight it and nobody's tooling breaks;
- single-quoted literal strings make Windows paths readable: `'D:\Projekty'`
  instead of `"D:\\Projekty"` (a real error source for hand edits);
- it is the same line-oriented shape as FerrumScope's `settings.ini`, so the
  same line-preserving writer works.

Supported subset: `key = value`, `[table]`, strings (basic and literal), integers,
booleans, single-line string arrays, `#` comments. Anything else is a clear
error message naming the line.

Example (first-run file, created when no config exists):

```toml
# DevSpace settings. Edit here or in the window; both stay in sync.
port = 7676                    # local MCP server: http://127.0.0.1:7676/mcp
roots = ['C:\Users\me']        # folders ChatGPT may open; the first is the default
language = 'auto'

[access]
mode = 'full'                  # full | roots | off  (see decision D1)
remote = true

[tunnel]
provider = 'auto'              # auto | ngrok | cloudflare | quick | pinggy | off
ngrok_domain = ''              # e.g. 'name.ngrok-free.dev' (set once in the window)
```

**First run:** the exe writes this file with sensible defaults: the user's home
as root, `provider = 'auto'`. If `ngrok.exe` is found (`<exe folder>\tools`, the
exe folder, `<settings folder>\tools`, then PATH; parent folders are never
searched), auto prefers ngrok and the GUI asks once for the ngrok
domain. If `.devspace\config.json` (or legacy `.webcoder\config.json`) exists
next to the exe, its values are imported into the new file once (**L13**).
`cloudflare-tunnel.json` keeps its Go format and owner-only DACL (it holds a
secret and is never merged into the TOML). The ngrok authtoken stays in ngrok's
own config; the GUI can set it by running `ngrok config add-authtoken` and never
logs it (**L10**).

### GUI and file stay in sync without losing edits

- The editor changes values **in place on their line**, keeping comments,
  order, unknown keys and formatting. New keys are appended with a short
  comment. Writes are atomic (temp file + `MoveFileExW(REPLACE_EXISTING)`).
- The GUI watches the file (`ReadDirectoryChangesW` on the exe folder, with
  500 ms polling of size and mtime as a fallback) and reloads it when it changes.
  If the user also has unsaved edits in the window, the GUI shows "The file
  changed on disk" with Reload / Keep mine. A save never overwrites a newer file
  blindly: it re-reads, applies only the fields edited in the window, and
  writes.
- Invalid file: the GUI shows the error and line and keeps the last good
  settings running; it does not "fix" the file.
- Overrides by flags (`--port`, `--root`, `--no-tunnel`, `--verbose`, ...) apply
  to that run only and are never written back.

---

## 5. Tunnel supervisor

Providers (commands as in INVENTORY §5):

| Provider | Start | Public URL | Ready when |
|---|---|---|---|
| ngrok | `ngrok http 127.0.0.1:<port> --log stdout --log-format logfmt [--url https://<domain>]` | local API `/api/tunnels` on the loopback address from the `starting web service` log line (only loopback accepted) | end-to-end probe passes |
| Cloudflare named | `cloudflared tunnel --no-autoupdate run`, token in env `TUNNEL_TOKEN` | fixed `https://<hostname>` | `Registered tunnel connection` + probe |
| Cloudflare quick | `cloudflared tunnel --no-autoupdate --url ...` | `*.trycloudflare.com` from output | connection line + authoritative DNS + probe |
| pinggy | `ssh -T -p 443 ... -R 0:127.0.0.1:<port> a.pinggy.io` | regex on real output | URL line + probe |

**Order (L3):** a permanent address is the main path, quick tunnels are a
fallback only. With `provider = 'auto'`: Cloudflare named (if configured), ngrok
(if `ngrok.exe` is present; with a domain it is permanent), quick Cloudflare,
pinggy. When `ngrok.exe` and a domain are present ngrok is the default.

### State machine

```
Off ──start──> Starting(p, attempt) ──url──> Connecting ──connected──> Verifying
  ^                 │ exit/timeout             │ exit                    │ probe ok
  │                 v                          v                         v
  │            AttemptFailed(reason) ──> next attempt / next provider   Active(url, changed, permanent)
  │                 │ chain exhausted                                    │ drop lines      │ process exit
  │                 v                                                    v                 v
  │            Backoff(delay) ──timer──> Starting                    Reconnecting ──> Active   Backoff
  └──── stop ─────── from any state (kills the job) ─────────────────────────────────────────────┘
```

Rules:

- **Readiness (L1)** is only an end-to-end `POST <url>/mcp initialize` that
  returns 200 and our `serverInfo.name`. "Connected" from the provider is not
  enough. Probe: 15 s per try, backoff 0.5 s doubling to 5 s, budget 90 s.
- **DNS (L2):** a fresh `trycloudflare.com` name is never looked up through the
  system resolver before it works (that caches NXDOMAIN, also for resolvers
  ChatGPT shares). `dns.zig` (about 300 lines, UDP, A/NS only) asks
  `trycloudflare.com`'s authoritative servers directly, and the probe dials the
  returned IP with TLS SNI set to the host (`std.crypto.tls.Client`). ngrok dev
  domains and named hostnames are stable and use the normal path.
- **Never kill a connected tunnel because a check is slow.** Only a definite
  answer stops it: authoritative NXDOMAIN after the full budget (quick), or a
  permanent address that answers with something that is not us. Otherwise:
  "the address does not answer yet", and the tunnel is kept.
- **Reconnects (L9):** cloudflared drop/re-register lines give Reconnecting and
  Active without a restart; ngrok's `session closed` / `reconnecting` logfmt
  lines are handled the same way. A process exit gives Backoff (5 s doubling to
  1 min, equal jitter, reset after 2 min up), and every message says **why** and
  **whether the address changed**.
- **Classification (L4):** reasons come from the last output lines.
  `kex_exchange_identification: Connection closed` is "pinggy refused the
  connection", not a crash. `ERR_NGROK_108/334` means "another ngrok agent is
  already running" (with the fix), authtoken errors mean "set the ngrok
  authtoken", and domain errors name the domain.
- **Secrets (L10):** every provider line goes through the masker (JWT-like
  `eyJ...`, `token=`, `authtoken:`, the literal configured tokens) **before** it
  reaches the log or the GUI.
- Tunnel processes run in a kill-on-close job: if DevSpace dies, the tunnel dies.

---

## 6. Logging and console

- `<state>\logs\devspace.log`: everything (requests, tool calls, raw provider
  output, masked). The previous run is kept as `devspace.log.1`.
- Console (**L5**): one short translated line per state change, the URL box
  (no emoji, double-line frame as in Go) and errors. `--verbose` (or the GUI
  toggle) adds the detail stream. The `\r` countdown is used only on a real TTY.
- The GUI log view shows the same short lines, with a "Details" toggle for
  the verbose stream.

---

## 7. i18n

Reuse the Go locale files unchanged: 47 languages, `{"lang","name","strings"}`,
flat dotted keys, Go `%s`/`%d` verbs. They are embedded at build time
(`@embedFile`, about 500 KB in total). The formatter supports `%s %d %v %%`
positionally, as Go uses them.
Selection: config `language`, then `GetUserDefaultLocaleName`, then `en`, with
the fallback chain exact, base language, en, key.

Tests (**L12**): a build step extracts every `t("...")` key from the sources,
and keys built at runtime (`tunnel.reason.<x>`) are listed in one table. Then
for every language: no missing key, and the same sequence of format verbs as
`en`. The GUI layout gets screenshot checks in long languages (de, fi), RTL
(ar, he) and CJK (ja, zh).

---

## 8. UI

### Comparison (this app, Windows)

| | Startup | Look | Polish / 50 languages, RTL, CJK | DPI | Scrolling log | Effort |
|---|---|---|---|---|---|---|
| Console TUI | instant | plain | console fonts lack CJK fallback in conhost; no RTL | n/a | yes | low |
| **Native Win32 + GDI** | ~50 ms, small exe | native, themed light/dark via FerrumScope's skin | Uniscribe shaping + Windows font linking (CJK, Thai, Indic); RTL via `WS_EX_LAYOUTRTL` | Per-Monitor V2 (FerrumScope `dpi.zig`) | virtual list, cheap | medium, **mostly reused** |
| Immediate mode (dvui, raygui) | fast | custom, not native | own text stack: bundled fonts per script, limited or no shaping/RTL | manual | yes | medium-high, new dependency |
| Local web UI | needs a browser | good | excellent | excellent | yes | medium; a second app shell plus an HTTP API on the same port as an unauthenticated public tunnel (risk) |

**Decision (user + recommendation): native Win32, FerrumScope's stack.** It is the
only option that is fast, small, renders all 47 languages correctly through the
OS, and already exists in the user's own code (Zig 0.15.2, same patterns).
FerrumScope covers European languages only, so **RTL is new work** (mirror the
layout with `WS_EX_LAYOUTRTL`, `DT_RTLREADING`), and CJK and Indic rely on
system font linking, which ships with Windows 10/11.

### GUI content (`devspace-gui.exe`)

- Header: state ("Running, tunnel active" / "Starting ngrok..." / "Stopped"),
  the public `/mcp` address with **Copy**, "address changed" highlight, and
  **Start / Stop / Restart**.
- Log view: a virtual owner-drawn list (`LBS_NODATA | LBS_OWNERDRAWFIXED`) over a
  ring of 5000 lines, auto-scroll unless the user scrolled up, Ctrl+C copies
  selected lines, "Details" toggle for the verbose stream, "Open log file".
- Settings: roots (list + Browse), access mode (+ remote checkbox), extra roots
  and blocked paths, tunnel provider, ngrok domain (+ "Set authtoken"), named
  Cloudflare hostname + token (stored in `cloudflare-tunnel.json` with owner-only
  ACL), language, theme (light/dark/system), "Edit file" (opens
  `devspace.toml`). Settings that need a restart say so and offer Restart.
- Layout from font metrics (FerrumScope `Em`): text wraps, nothing has a fixed
  width, long translations grow the row (**L11**: Fyne layouts overflowed).
- Threads: the UI thread owns all windows; the core runs on its own threads and
  posts `WM_APP` messages; the log ring is read under a short lock on
  `WM_PAINT` only for the visible rows.
- Tray icon (FerrumScope `tray.zig` pattern): close to tray optional; tooltip
  shows the state.

Reused from FerrumScope (copied, see NOTICE.md): `win32.zig`, `gdi.zig`,
`dpi.zig`, `theme.zig`, `skin.zig`, `icons.zig`, `overflow.zig`, `sysdll.zig`
and the manifest (comctl32 v6, PerMonitorV2, asInvoker). Planned later: the
`poller.zig` message pattern, `tray.zig`, `input_box.zig`, `i18n/system.zig`.

---

## 9. State

`workspaces.tsv` in the state folder (id, root, mode, last_used) replaces
SQLite: the database only kept workspace IDs across restarts. IDs from the Go
database are not imported (decision D3); `default` / `latest` keep working.

---

## 10. Test strategy

1. **Unit** (`zig build test`): path guard (escapes, junctions, ADS, UNC,
   reserved names, case), read/edit/write semantics, Go line splitting, TOML
   parser and line-preserving editor (round trip keeps comments byte for byte),
   i18n completeness and verb matching, failure classifier on real provider
   output samples, secret masker, DNS packet encode/decode, supervisor state
   machine with a fake clock.
2. **Process runner** (in place): output and exit code, cancel kills a 3-process
   tree (every PID checked dead), timeout kills the tree, a background
   grandchild cannot stall the reply, EscapeArg-compatible quoting.
3. **MCP conformance** (`tests/conformance`): the exact ChatGPT sequence
   (`initialize`, `notifications/initialized`, `tools/list`, `tools/call`, GET
   405, the four OAuth well-known 404s, DELETE 400, missing-Accept 400) against
   Zig only, with expected bodies taken from the Go fixtures.
4. **Fake tunnels** (`tests/fakes`, small Zig programs built by `build.zig`):
   `fake-ngrok.exe` serves `/api/tunnels` on loopback and prints logfmt;
   `fake-cloudflared.exe` and `fake-ssh.exe` print scripted output. Each also
   proxies a local "public" port to our server, so the end-to-end probe runs
   offline. Scenarios: slow URL, never in DNS, drop then reconnect, crash,
   `kex_exchange_identification`, `ERR_NGROK_108`, bad authtoken, bad domain,
   address changed. The DNS resolver and the clock are injectable. **No real
   tunnel is ever started by tests.**
5. **Parity** (`tests/parity/parity.py`): the same request sequence against Go
   (a copy built in a temp folder from the read-only repo) and Zig on test
   ports; compares status, content type, session header and normalised JSON.
   It grows with each tool until M4.
6. **GUI**: screenshot checks at 96/144/192 DPI and in de, ar, ja (FerrumScope
   has `--dpi=` and `--lang=` switches and overlap/resize scripts to copy), and
   a startup-time check.

---

## 11. Plan and milestones

Estimates are focused agent working days, including tests.

| Milestone | Content | The user can | Estimate |
|---|---|---|---|
| **M1** local server | config file + first-run file + Go config import; all 11 tools with security; workspaces; logging; console mode; **plus a simple ngrok start** (`ngrok http` with the configured domain, no fallback chain), since the user only uses ngrok | double-click `devspace.exe`, paste the ngrok URL in ChatGPT, work | 5-7 days |
| **M2** tunnel supervisor | state machine, ngrok via API, named Cloudflare, quick Cloudflare + authoritative DNS + TLS probe, pinggy, classification, reconnects, fake-tunnel tests | rely on automatic restarts and clear reasons | 5-7 days |
| **M3** GUI | `devspace-gui.exe` on FerrumScope's base: header, log view, settings, file sync, tray, RTL, DPI and language screenshots | double-click the window, Start/Stop, Copy URL, change settings | 6-8 days |
| **M4** parity and switch | full parity suite green (intended differences listed), performance check, README in the existing languages, rename `serverInfo` (D4), retire Go | switch fully | 2-3 days |

Total: about 4 weeks of focused work.

## 12. Decisions (confirmed by the user)

- **D1 Access: full-disk read-write stays the default** (it is the point of the
  tool; the model needs it when it needs it). Strangers are kept out instead by
  an **unguessable secret path**: the public URL is `/mcp/<32 random chars>`
  (base32, 160 bits), generated on first run, stored as `[server] secret_path`,
  shown in the console box and the GUI with Copy. Requests that arrive through a
  tunnel (remote origin, section 2) are answered only on the secret path; other
  paths get 404. Plain `/mcp` keeps working for local clients. The GUI has one
  click to turn it off (`secret_path = ''`) or regenerate it (the box then says
  the address changed). The switch is `policy.zig: secret_path_default_on`.
- **D2 Shell: the same capabilities as an IDE agent.**
  - Foreground (default): timeout 30 s, max 300 s, tree kill on cancel or
    timeout, and leftover processes are killed when the command returns.
  - `bash` gets `background: true`: the command keeps running in its own job;
    the call returns at once with a job id and the first output (up to 2 s).
  - Tool `bash_jobs` with `action`: `list` (id, command, state, runtime, exit
    code), `output` (incremental: `offset` in, `nextOffset` and `dropped` out;
    1 MiB ring per job), `wait` (until exit or `timeout` seconds, max 300),
    `stop` (tree kill).
  - The GUI lists background jobs with Stop.
  - **On exit all background jobs are stopped** (kill-on-close job objects; this
    also covers crashes). A job started with `survive: true` uses a named job
    object `Local\DevSpace-job-<id>` without kill-on-close and is recorded in
    `<state>\jobs.tsv`; on the next start DevSpace re-opens it by name, so it
    appears in `bash_jobs list` and the GUI again and can be stopped. Survivors
    are never started automatically.
  - These are additions to the Go tool contract; the parity suite lists them
    as intended differences.
- **D3 Workspace IDs: SQLite dropped**; `workspaces.tsv` (section 9).
- **D4 Same repository.** The Zig code lives in `zig/` inside `devspace-go`
  (history of the separate phase-0 repo merged in). At M4 it becomes the root,
  Go moves to `legacy/` or is removed, and the name changes to `devspace`
  (probe, `/healthz` and `serverInfo` change together).

Resilience requirements and their fault-injection tests: `docs/RESILIENCE.md`.
