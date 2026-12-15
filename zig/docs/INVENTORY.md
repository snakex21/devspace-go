# DevSpace (Go) feature inventory

Source: `devspace-go` at commit `c9238d3` (2026-12-15) **plus uncommitted work in the
working tree** (ngrok provider, `status.go` Observer/status events, a `RestartTunnel`
hook, secret masking). The working tree was being edited while this was written; items
marked **WIP** are not committed. Module `github.com/snakex21/devspace-go`, Go 1.26.11,
`server.Version = "2.4.0"`.

Dependencies that matter for the rewrite: `modelcontextprotocol/go-sdk v1.6.1` (MCP),
`modernc.org/sqlite` (pure-Go SQLite), `rs/zerolog` (JSON log), `google/uuid`,
`golang.org/x/sys/windows`, `fyne.io/fyne/v2 v2.7.4` (GUI only).

Things that **do not exist** although the brief or config suggests them:
- `internal/tui` does not exist. Only the `Observer` interface (WIP `status.go`) exists
  so that a full-screen view could be added later.
- **Skills are not implemented.** `internal/skills/` is an empty directory. `skillsEnabled`
  and `skillPaths` are parsed and logged at startup, nothing else.
- Config keys that are parsed but **never used**: `publicBaseUrl` (only printed),
  `worktreeRoot`, `widgets`, `allowedHosts`, `skillPaths`, `logging.toolCalls`,
  `logging.shellCommands`, `logging.trustProxy`. `logging.assets` only filters
  `/mcp-app-assets` request logs, but that route doesn't exist.
- `open_workspace` `mode:"worktree"` always fails with "worktree mode not yet implemented in Go version".
- No OAuth, no authentication of any kind. Commit `7d9ba39` removed the built-in auth.

---

## 1. MCP surface

### 1.1 Transport and HTTP

Listener: `net.Listen("tcp", host:port)`, by default `127.0.0.1:7676`. It binds
**before** any tunnel starts. Routes on a plain `http.ServeMux`:

| Path | Handler | Notes |
|---|---|---|
| `/mcp` | go-sdk `StreamableHTTPHandler` | `Stateless: true`, `JSONResponse: true`, `DisableLocalhostProtection: true`; wrapped in the 64 MiB body limit |
| `/sse` | go-sdk `SSEHandler` (legacy 2024-11-05 HTTP+SSE) | `DisableLocalhostProtection: true`. Stateful by nature: GET opens the stream, POST `?sessionid=` |
| `/healthz` | inline | `200 {"ok":true,"name":"devspace-go"}`, `Content-Type: application/json`, `Cache-Control: no-store`, for any method |
| anything else | ServeMux | 404 `404 page not found` (this includes every `/.well-known/oauth-*` path) |

The go-sdk v1.6.1 streamable handler behaves as follows with these options:
- **No Host/DNS-rebinding check** (it is disabled) and **no Origin/CSRF check**
  (`CrossOriginProtection` is nil). `internal/server/origin.go` does **not** reject
  anything: it only *classifies* a request (see 2.1). There is no CORS: no
  `Access-Control-*` headers are sent, and OPTIONS gets `405 Allow: POST`.
- POST needs `Content-Type: application/json`, otherwise 415. Accept must contain
  **both** `application/json` and `text/event-stream`, otherwise 400.
- GET `/mcp`: 400 if Accept lacks `text/event-stream`, otherwise `405 Method Not Allowed`
  with `Allow: POST` (stateless mode has no standalone stream). DELETE without a session
  header gives 400. Other methods give `405 Allow: POST`.
- `Mcp-Session-Id`: the initialize response still **carries a random one**
  (`rand.Text()`), but in stateless mode any (or no) session ID is accepted on later
  requests. Each POST builds a temporary session that is pre-initialised and closed when
  the request ends. This was a deliberate fix (`bfb878e`, `7d9ba39`) because ChatGPT and
  proxies drop the header. Tests cover a "session-dropping proxy".
- An unsupported `Mcp-Protocol-Version` header gives 400. Supported versions are
  `2025-11-25` (latest), `2025-06-18`, `2025-03-26` and `2024-11-05`. The version is
  negotiated as the client's if it is supported, otherwise the latest. JSON-RPC batches
  are rejected for 2025-06-18 and later. A notification-only POST gets 202.
- The response is a single JSON body (`Content-Type: application/json`,
  `Cache-Control: no-cache, no-transform`), never SSE on `/mcp`.

The MCP server objects are built **once per origin** (local vs remote, using
`sync.Once`), because tool lists and instructions differ by origin. Building one per
request used to cost 1.3 ms and 15k allocations (`2f58724`).

HTTP server limits (`httpserver.go`): ReadHeaderTimeout 10 s, ReadTimeout 2 min,
IdleTimeout 2 min, **WriteTimeout 0** (on purpose: SSE and long shell commands),
MaxHeaderBytes 1 MiB. Body: `Content-Length > 64 MiB` is rejected up front with 413,
and `MaxBytesReader` caps 64 MiB for chunked bodies. Panics in handlers are recovered
and return a logged 500. Panics in tools are recovered and returned as a tool error:
`internal error in tool <name>: <panic>`. Graceful shutdown takes 10 s; request
contexts derive from a base context that is cancelled first, so SSE streams and shell
commands die immediately. A second Ctrl+C force-quits.

**Cancellation on disconnect:** each tool call's context is tied to its HTTP request
context (`boundToHTTPRequest`). When ChatGPT gives up or the tunnel drops, a running
shell command is killed together with its process tree.

**Port in use:** the server probes `GET http://host:port/healthz` (1 s timeout) and the
error says either "another Dev Space Go instance is already running" or "the port is
already used by another program". On Windows, both `WSAEADDRINUSE` and `WSAEACCES`
count as "in use".

Request logging (`logging.requests`, default true): one zerolog line per HTTP request
(`method`, `path`, `remote_addr`, `duration_ms`, msg `http_request`), written to the log
file only.

### 1.2 initialize response

- `serverInfo`: `{"name":"devspace-go","version":"2.4.0"}`. The tunnel readiness probe
  checks `name == "devspace-go"`.
- `capabilities`: go-sdk defaults, `{"logging":{}, "tools":{"listChanged":true}}`. No
  prompts or resources.
- `instructions` (template; `<x>` are the tool names under the current naming):

> Use Dev Space Go as a local coding workspace. Call open_workspace once per project folder or worktree to obtain a workspaceId; if local absolute paths are blocked by the client, call open_default_workspace instead. Reuse that same workspaceId for all later file, search, edit, write, mkdir, move, and shell tools in that folder. If the workspaceId becomes stale after reconnecting, pass workspaceId 'default' or 'latest' to use the most recent/default workspace. Follow instructions returned by open_workspace. Before working under a path listed in availableAgentsFiles, use read to inspect that instruction file and follow it. Prefer `<read>`, `<grep>`, `<glob>`, and `<ls>` for file inspection. Prefer `<edit>` for targeted modifications, `<write>` only for new files or complete rewrites, `<mkdir>` for directory creation, `<move>` for moves/renames, and `<bash>` for tests, builds, git inspection, package scripts, and commands that are better executed by the shell. Do not create, move, rename, or modify files with `<bash>`. On Windows, `<bash>` uses PowerShell.exe; on Unix, bash.`<EXTRA>`

  - In minimal tool mode, the "Prefer read, grep..." sentence becomes: "In minimal tool
    mode, grep, glob, and ls are disabled; use bash with command-line tools such as grep,
    rg, find, ls, and tree for search and directory inspection."
  - `<EXTRA>` in full access mode (for this origin): " Full disk access is enabled:
    besides the open workspace, file tools (read, ls, grep, glob, write, edit, mkdir,
    move) and the shell workingDirectory accept absolute paths anywhere on this machine's
    local drives, read-write, and open_workspace accepts any local folder. Relative paths
    still resolve against the workspace; paths outside it are shown absolute. Use plain
    drive paths (C:\... or /...); UNC and device paths are refused, and a few credential
    stores (SSH private keys, Windows Credential Manager, browser password databases,
    GitHub CLI tokens) and Dev Space Go's own configuration stay blocked."
  - `<EXTRA>` in roots mode: " Besides the open workspace, file tools also accept
    absolute paths inside these folders: `<path (read-only|read-write)>; ...`. Paths
    there are always shown absolute; credential and system locations inside them stay
    blocked."

### 1.3 Tools

Tool naming (`toolNaming`): `short` (default) or `legacy`.

| short | legacy | present in |
|---|---|---|
| `read` | `read_file` | all modes |
| `write` | `write_file` | all |
| `mkdir` | `create_directory` | all |
| `move` | `move_path` | all |
| `edit` | `edit_file` | all |
| `grep` | `grep_files` | `toolMode: full` only (default full) |
| `glob` | `find_files` | full only |
| `ls` | `list_directory` | full only |
| `bash` | `run_shell` | all |
| `open_workspace`, `open_default_workspace` | same | all |

Registration order: open_workspace, open_default_workspace, read, write, mkdir, move,
edit, [grep, glob, ls], bash.

**Schemas** are inferred by go-sdk from Go structs (jsonschema-go v0.4.3). Every input is
`{"type":"object", "properties":..., "required":[fields without omitempty],
"additionalProperties":false}`. Property descriptions come from the `jsonschema:` tags
quoted below. There are no `default`, `minimum` or `maxLength` keywords: all limits are
enforced in code. Unknown properties fail validation and come back as a tool error
`validating "arguments": ...`. **Every tool has an `outputSchema`** (from the Out struct)
and returns `structuredContent` plus one `TextContent`. The text content is the
human-readable string, not the JSON, except where noted. On a tool error (`isError:true`,
text = error message), `structuredContent` is the **zero value** of the output struct
(for example `{"result":""}`).

`workspaceId` (every tool except the two open_* tools) is a required string described as
"Workspace identifier returned by open_workspace." Empty, `default`, `latest` or `last`
(case-insensitive) resolve to the last-used workspace of this process, then the latest
row in SQLite, then a freshly opened default root. Unknown IDs are restored from SQLite
if present. Otherwise the error is `unknown workspaceId: <id>. Call open_workspace first`.
A stored root is re-checked against the allowed roots or the access policy on every
lookup.

#### open_workspace
- Description: "Open a local project directory as a coding workspace. If path is empty or 'default', opens the first configured allowed root. Call this once per project folder or worktree before reading, editing, searching, writing, or running commands. Reuse the returned workspaceId for later calls in the same folder. If a remote client blocks local absolute paths, call open_default_workspace instead."
- Annotations: `readOnlyHint:true`. (In go-sdk, `readOnlyHint`/`idempotentHint` are plain
  bools with omitempty, so `false` is never sent; `destructiveHint`/`openWorldHint` are
  pointers, sent only when set.)
- Input: `path` string **required** (no description); `mode` string optional
  (`checkout` | `worktree`; anything else means checkout); `baseRef` string optional
  (unused).
- Behaviour: an empty path or `default` becomes `allowedRoots[0]` (or the cwd). The path
  must be inside `allowedRoots` (lexical, case-insensitive on Windows/macOS). In full
  access mode for this origin, any plain absolute folder that no deny rule covers is
  also allowed. **The folder is created (`MkdirAll`) if missing**, then it must be a
  directory. The new ID is `ws_<uuidv4>`, persisted to SQLite (a persistence failure is
  only logged).
- Loads `AGENTS.md`, `AGENTS.MD`, `CLAUDE.md` and `CLAUDE.MD` from the root **and** from
  `agentDir` (default `<exe>/.codex`) with full content. Then it walks the root (max
  5000 files / 3 s, skipping `.git .hg .svn .devspace* .webcoder* node_modules dist
  build .next .turbo .cache`, plus a few Unix dot-dirs off Windows) and lists every other
  `AGENTS.md` / `CLAUDE.md` (case-insensitive match) as "available".
- Output (structured): `{workspaceId, root, mode, agentsFiles:[{path,content}]|null,
  availableAgentsFiles:[{path}]|null, instruction}`. Paths are relative to the root with
  forward slashes. Text: `Opened workspace <id>\nRoot: <root>\nMode: checkout\n<instruction>`.
  instruction = "Use this workspaceId in all subsequent tool calls for this project. Do
  not call open_workspace again for this same folder unless this workspaceId stops
  working, the user asks to reopen, or you switch to a different folder/worktree."
- Error text: `failed to open workspace: workspace root not allowed: path X is outside allowed roots`, etc.

#### open_default_workspace
- Description: "Open the default configured workspace without sending a local path. Use this when open_workspace with an absolute Windows/macOS/Linux path is blocked by the MCP client. Returns a workspaceId for the first allowed root."
- `readOnlyHint:true`. Input `{}` (empty object). Output is the same as open_workspace.
  Text starts `Opened default workspace ...`. The instruction adds "You may also pass
  workspaceId 'default' or 'latest' if the exact ID is stale after reconnecting."
- It always opens `allowedRoots[0]` as origin remote, so it creates **a new ID on every
  call**.

#### read
- Description: "Read a file inside an open workspace. Use this for file inspection instead of shell commands like cat. Call open_workspace first and pass workspaceId."
- `readOnlyHint:true`. Input: `workspaceId`*, `path`* ("File path to read, relative to
  the workspace root."), `offset` int ("1-indexed line number to start reading from."),
  `limit` int ("Maximum number of lines to read.").
- Behaviour: offset ≤ 0 becomes 1. Limit ≤ 0 becomes 2000 and is capped at 5000. A
  **file over 2 MiB with no limit** is an error: `file is too large (N bytes). Read with
  offset/limit or inspect with shell`. Lines are read with a 1 MiB max-line scanner (a
  longer line is a read error), joined with `\n` (CRLF is kept as `\r` at line ends).
  Output is capped at 4 MiB, which adds `\n\n[truncated after N lines (B bytes); use
  offset=K to read more]`. Hitting the limit with more lines remaining adds `\n\n[truncated
  after <limit> lines; use offset/limit to read more]`. There are no line-number
  prefixes and no binary detection.
- Errors: `file not found: p`, `path is a directory, not a file: p`.
- Output `{result}`. The text is the content.

#### write
- Description: "Create or completely overwrite a file inside an open workspace. Prefer `<edit>` for targeted changes to existing files. Call open_workspace first and pass workspaceId."
- Annotations: `readOnlyHint:false, destructiveHint:true, idempotentHint:false, openWorldHint:false`.
- Input: `workspaceId`*, `path`*, `content`* ("Complete new file content.").
- Creates parent dirs (0755) and writes 0644 (not atomic). Output text: `Wrote <path> (<n> bytes).`

#### mkdir
- Description: "Create a directory inside an open workspace, including missing parent directories. Use this instead of shell mkdir/New-Item. Call open_workspace first and pass workspaceId."
- `destructiveHint:false, idempotentHint:true, openWorldHint:false`. Input `workspaceId`*,
  `path`*. Text: `Created directory <path>.` (also when it already existed).

#### move
- Description: "Move or rename a file/directory inside an open workspace. Creates missing parent directories for the destination. Use this instead of shell Move-Item/mv. Call open_workspace first and pass workspaceId."
- `destructiveHint:true, idempotentHint:false, openWorldHint:false`. Input `workspaceId`*,
  `sourcePath`*, `targetPath`*, `overwrite` bool ("Overwrite destination if it already
  exists. Default false.").
- Refuses: the workspace root or any parent of it as source or target ("cannot move the
  workspace root or one of its parents"); moving into itself; a missing source; an
  existing target without overwrite. Overwrite does **`RemoveAll(target)`** first. Uses
  `os.Rename`, so there is no cross-volume copy. Text: `Moved a to b.`

#### edit
- Description: "Edit one file inside an open workspace by replacing exact text blocks. Prefer this over `<write>` for targeted changes. Call open_workspace first and pass workspaceId."
- `destructiveHint:true, idempotentHint:false` (readOnlyHint false).
- Input: `workspaceId`*, `path`*, `edits`* array of `{oldText* ("Exact text to replace. Must
  match uniquely."), newText* ("Replacement text.")}`.
- Edits apply sequentially to the in-memory content. Each `oldText` must occur exactly
  once in the *current* content: `edit N: oldText not found in file` / `edit N: oldText
  matches K times, must be unique`. An empty oldText matches everywhere, so it fails as
  "matches". If nothing changed: `no changes made to file`. Files over 64 MiB are refused.
  Writes 0644, non-atomic, and **all or nothing** (nothing is written on any error).
- Output `{status:"applied", result}`. Text `Edited <path>: <n> edit(s) applied.`

#### grep (full mode)
- Description: "Search file contents inside an open workspace. Use this before broad reads when looking for symbols, text, or usage sites. Call open_workspace first and pass workspaceId."
- `readOnlyHint:true`. Input: `workspaceId`*, `pattern`* ("Search pattern."), `path`
  ("Optional path scope relative to the workspace root."), `include` ("Optional include
  glob.").
- The pattern is a Go RE2 regex, case-sensitive, matched per line. `include` is
  `filepath.Match` on the **base name only** (no `**`). The walk does not follow links and
  skips `.git .hg .svn node_modules dist build .next .turbo .cache .devspace(-state)
  .webcoder(-state) tools` below the search root (plus `.android .bun .config .gradle
  .hermes .local .npm .opencode .var` off Windows). An explicitly requested directory is
  still searched.
- It skips "binary" files by extension (`.exe .dll .so .dylib .bin .obj .o .a .png .jpg
  .jpeg .gif .webp .ico .pdf .zip .tar .gz .7z .rar .db .sqlite .sqlite3 .wasm`) and files
  over 2 MiB. Limits: 500 matches, a 20 s walk time, and the 256 KiB output cap.
- Output lines: `relpath:lineNo:line`. It adds `\n\n[truncated after 500 matches]` and
  `\n[skipped N large/binary files]`. With no hits: `No matches found for pattern: <p>`.

#### glob (full mode)
- Description: "Find files by glob pattern inside an open workspace. Use this to discover filenames or narrow file sets before reading. Call open_workspace first and pass workspaceId."
- `readOnlyHint:true`. Input `workspaceId`*, `pattern`* ("File glob pattern."), `path`.
- Matches the **base name** with `filepath.Match` (so `*.go` works but `src/**/*.go`
  doesn't), files only, with the same skip dirs and binary/2 MiB exclusion as grep, and
  a 500-result cap. It returns relative slash paths, one per line, or `No files found matching: <p>`.

#### ls (full mode)
- Description: "List a directory inside an open workspace. Use this for directory inspection before reading files. Call open_workspace first and pass workspaceId."
- `readOnlyHint:true`. Input `workspaceId`*, `path`* (required, but "" means the root).
- One line per entry: `%s %8s %s %s` = `d`/`-`, a human size (`512 B`, `1.5 KB`, units
  KMGT, base 1024), mtime `Jan 02 15:04`, and the name with a trailing `/` for
  directories. Order follows `os.ReadDir` (by name). Not recursive. Empty: `Empty directory`.

#### bash
- Description (full mode): "Run a shell command inside an open workspace. On Windows, uses PowerShell.exe. On Unix, uses bash. Use only for tests, builds, git inspection, and commands that are better executed by the shell. Do not use bash to create, move, rename, or modify files. Prefer read for file inspection, mkdir for creating directories, move for moves/renames, and edit/write for file changes. Call open_workspace first and pass workspaceId." (Minimal mode has its own variant that says grep/glob/ls are disabled.)
- Annotations: `destructiveHint:true, openWorldHint:true`.
- Input: `workspaceId`*, `command`* ("Shell command to run."), `workingDirectory`
  ("Optional working directory relative to the workspace root."), `timeout` int
  ("Timeout in seconds. Defaults to 30, max 300.").
- Shell selection (`shell` config). On Windows: `cmd`/`cmd.exe` gives `cmd.exe /C <cmd>`;
  `pwsh` gives `pwsh -NoProfile -NonInteractive -Command <cmd>`; anything else, including
  auto, gives `powershell.exe -NoProfile -NonInteractive -Command <cmd>`. On Unix: auto
  means `bash -c`, otherwise `<shell> -c`. There is no stdin, the environment is
  inherited, and the cwd is resolved via the guard with `OpExec`.
- Output: stdout and stderr share **one pipe** (interleaved), kept up to 256 KiB, with
  the rest counted and noted as `[output truncated after 262144 bytes; N more bytes
  discarded]`. **A non-zero exit is not an error.** The text becomes `output\n[stderr]
  exit status 1`. Only when there is *no* output does it become an error result
  `command failed: <err>`. Empty output gives `(no output)`. On timeout: `[stderr]
  command timed out after 30s and was terminated`. On client cancel: `command canceled: ...`.
- Background children: `cmd.WaitDelay = 2 s`. If the shell exits but a grandchild holds
  the pipe, the call returns after 2 s with `[background processes are still running;
  their further output is not captured]`, and those processes **keep running** (the job
  is created without kill-on-close for shell commands).

---

## 2. Security model

### 2.1 Request origin (`origin.go`)

`local` only if **all** of these hold: the TCP peer is loopback; **none** of these headers
is present: `Cf-Connecting-Ip, Cf-Ray, Cf-Ipcountry, Cdn-Loop, X-Forwarded-For,
X-Forwarded-Host, X-Forwarded-Proto, X-Real-Ip, True-Client-Ip, Forwarded, Via`; and Host
is `localhost`, `*.localhost`, a loopback IP, or equal to the configured listen host
(not 0.0.0.0/::). Everything else is `remote`. The origin selects which MCP server
(instructions) is used and whether full/roots access applies (`outsideAccess.remote`).
**Nothing is rejected on origin**: a remote request with `remote:true` (the default)
gets the same powers as a local one.

### 2.2 Workspace confinement (`workspace/roots.go`)

`ResolveInRoot(root, input)`:
- A NUL byte gives an error. `""` means the root. An absolute input stays as given. `~/`
  or `~\` means the home dir. **Drive-relative (`C:x`) and rooted (`\x`, `/x` on Windows)
  inputs are refused** as ambiguous. Anything else is joined to the root and `Clean`ed.
- Lexical containment uses `IsPathInsideRoot`: prefix plus separator, case-folded on
  Windows/macOS only.
- Fast path: `Lstat` each existing component below the root. If none is a symlink or
  irregular file (a junction or reparse point), the path is accepted. Otherwise both
  sides are `Canonicalize`d and compared, and a mismatch gives `resolves outside workspace
  root through a link`.
- A path outside the root gives `ErrOutsideRoot`, and the AccessPolicy decides from there.
- Known gap: TOCTOU between the check and the operation.

`Canonicalize(path)`: find the longest existing prefix (Lstat), take its `realPath`, and
re-append the missing tail. Windows `realPath`: `CreateFile(path, 0 access,
SHARE_READ|WRITE|DELETE, OPEN_EXISTING, FILE_FLAG_BACKUP_SEMANTICS)` then
`GetFinalPathNameByHandle(..., VOLUME_NAME_DOS|FILE_NAME_NORMALIZED = 0)`. This resolves
symlinks, junctions, mount points, subst drives, **8.3 short names** and **case**. Then
`\\?\C:\x` becomes `C:\x`, `\\?\UNC\s\sh` becomes `\\s\sh`, and a volume GUID path is
refused. On Unix it is `filepath.EvalSymlinks`.

### 2.3 Outside-workspace access (`workspace/access.go`, config `outsideAccess`)

| mode | meaning |
|---|---|
| `full` (**default** when empty, since `c3c5fe4`) | any plain absolute local path, read and write, for file tools and shell cwd; `open_workspace` accepts any folder; the deny list applies **inside the workspace too** |
| `roots` | only `outsideAccess.roots[]` `{path, access:"read"|"readwrite"}` (default read); the most specific root wins; a whole drive is refused as a root; a root inside a credential location is refused |
| `off` | workspace only (an unknown mode value also means off and is reported) |

`remote` (default true): whether tunnel requests get full/roots. `audit` (default true):
the audit log. `denyDefaults` (default true): the built-in list. `deny[]`: extra absolute
paths.

Plain-path hygiene for every outside path on Windows (`checkPlainWindowsPath`): the
volume must be `X:`, so **UNC, `\\?\` and `\\.\` are refused** (UNC would leak NTLM).
The rest must not contain `: * ? " < > |` (this blocks **ADS** `file:stream`). A
component must not end in a dot or space. **Reserved names** `CON PRN AUX NUL CONIN$
CONOUT$ COM0-9 LPT0-9` (with any extension) are refused. The deny check runs on both
the canonical and the lexical path. A move must never touch a path containing the
workspace root or an extra root.

**Built-in deny list, full mode** (small):
- Folders, reason "credential store". Windows: `%APPDATA%\Microsoft\{Credentials,Protect,Vault}`
  and `%LOCALAPPDATA%\Microsoft\{Credentials,Vault}`. macOS: `~/Library/Keychains`.
- Name rules, anywhere in the path (case-insensitive on Windows/macOS):
  `.git-credentials`; browser DBs `Login Data`, `Login Data For Account`, `Cookies`,
  `logins.json`, `key4.db`, `cookies.sqlite`; `hosts.yml` under a `gh` or `GitHub CLI`
  dir; names starting with `id_rsa`, `id_dsa`, `id_ecdsa` or `id_ed25519` **unless they
  end in `.pub`**.
- Always (when denyDefaults is on): `configDir`, `stateDir`, and the sibling
  `.webcoder` and `.webcoder-state` dirs ("Dev Space Go configuration and state"), so the
  AI can't change its own permissions.

**Built-in deny list, roots mode** (broad):
- Credential folders: `~/.config/gh`, `~/.claude/.credentials.json`, `~/.codex/auth.json`.
  Windows `%APPDATA%\`: `Microsoft\{Credentials,Protect,Crypto,Vault,SystemCertificates}`,
  `Mozilla`, `Opera Software`, `GitHub CLI`, `gh`. `%LOCALAPPDATA%\`:
  `Microsoft\{Credentials,Vault}`, `Microsoft\Edge\User Data`, `Google\Chrome\User Data`,
  `BraveSoftware`, `Chromium`, `Vivaldi`, `Mozilla`. macOS: Keychains, Cookies, the Chrome,
  Firefox, BraveSoftware and Microsoft Edge app support dirs, Safari. Linux: `.mozilla`,
  `.config/{google-chrome,chromium,BraveSoftware}`, `.local/share/keyrings`.
- "System" folders (**lifted when a configured root lies inside them**): `%SystemRoot%`,
  `%ProgramFiles%`, `%ProgramFiles(x86)%`, `%ProgramW6432%`, `%ProgramData%`. macOS:
  `/System /Library /private /etc /usr /bin /sbin`. Linux: `/etc /usr /bin /sbin /lib
  /lib64 /boot /dev /proc /sys /var /run /root`.
- Name rules: dirs `.ssh .gnupg .aws .azure .kube .docker .password-store .devspace
  .devspace-state .webcoder .webcoder-state`; files `.git-credentials .netrc _netrc
  .npmrc .pypirc .pgpass`; `id_rsa*`, `id_dsa*`, `id_ecdsa*` and `id_ed25519*`
  (**including** `.pub`); `.git/config`.

Each deny rule is also added in canonical form when that differs. The walking tools
(grep, glob, ls) hide denied entries through `Guard.Hidden`.

**Audit log**: active in full mode or when roots exist, and `audit != false`. Path:
`<stateDir>/outside-access.log`, JSON lines `{time(RFC3339Nano UTC), origin, tool, op
(read|write|move|exec), input, path, allow, reason}`, file mode 0600. At 5 MiB it rotates
once to `.log.1`. It records every outside-workspace resolution, and in full mode every
denial inside the workspace. Each entry is also mirrored to zerolog as
`outside_workspace_access` (info if allowed, warn if denied).

### 2.4 Process trees (`internal/procutil`)

`Prepare(cmd, killWithParent)` replaces `exec.CommandContext`'s default Cancel (which
kills only the child) with `Tree.Kill`. `Start()` starts the process, then `attach()`.
- **Windows:** `CreateJobObject(nil,nil)`. Only if `killWithParent` (tunnels, not shell
  commands) is `JOBOBJECT_EXTENDED_LIMIT_INFORMATION.LimitFlags =
  JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE` set via `SetInformationJobObject`. Then
  `OpenProcess(PROCESS_SET_QUOTA|PROCESS_TERMINATE, pid)` and
  `AssignProcessToJobObject`. **No `CREATE_SUSPENDED`**, so a grandchild spawned in
  the first milliseconds escapes (a documented limitation). `Kill` calls
  `TerminateJobObject(job, 1)`, falling back to `Process.Kill` if attach failed.
  `Release` closes the job handle. With kill-on-close this kills leftovers, and on a
  crash or hard kill of DevSpace the OS closes the handle, so the tunnel dies too.
  There are no `CREATE_NEW_PROCESS_GROUP` or `CREATE_NO_WINDOW` flags.
- **Unix:** `Setpgid=true`. Kill sends `kill(-pgid, SIGKILL)`. Linux with killWithParent
  sets `Pdeathsig=SIGKILL`. macOS has no equivalent.

### 2.5 Other limits

| What | Limit |
|---|---|
| read | 2000 lines by default, max 5000; 4 MiB output; files over 2 MiB need an explicit limit; 1 MiB max line |
| edit | 64 MiB file |
| grep / glob | 500 results, 2 MiB per file, 20 s (grep), 256 KiB output |
| ls / any text output | 256 KiB (`truncateOutput`) |
| bash | 30 s default, 300 s max, 256 KiB captured, WaitDelay 2 s |
| AGENTS scan | 5000 files / 3 s |
| HTTP body | 64 MiB |

---

## 3. Config, state, files

**Portable layout:** every default lives next to the executable (`os.Executable()` dir).
Relative paths in config are resolved against the exe dir (`resolvePortablePaths`), and
saving writes paths back relative when they are under the exe dir (`PortablePath`).

| Path | Content |
|---|---|
| `<exe>/.devspace/config.json` (`configDir`) | main config; falls back to legacy `<exe>/.webcoder/config.json` and rebases its absolute default paths |
| `<configDir>/cloudflare-tunnel.json` | named tunnel `{"hostname": "...", "token": "eyJ..."}` |
| `<exe>/.devspace-state/` (`stateDir`, 0700) | `devspace.db`, `logs/`, `outside-access.log[.1]` |
| `<stateDir>/devspace.db` | SQLite; migrated by copy from `webcoder.db` (same dir or `../.webcoder-state/`); a legacy DB with `-wal` is used in place |
| `<stateDir>/logs/devspace.log` | **truncated each start**; zerolog JSON lines plus `YYYY-MM-DD HH:MM:SS [source] line` for tunnel output, where source is `devspace`, `cloudflared`, `pinggy` or `ngrok` |
| `<stateDir>/logs/tunnel.log` | **obsolete**: written by `316cc25`, superseded by devspace.log in `7803b25`; a stale file may exist |
| `<exe>/tools/cloudflared.exe` | bundled (about 55 MB) |
| `<exe>/.codex/` (`agentDir`) | extra AGENTS.md/CLAUDE.md source |

**config.json schema** (all optional; the file only overrides non-empty values; bools
inside `logging`, `skillsEnabled` and `outsideAccess` are detected by key presence; a UTF-8
BOM is stripped; invalid JSON means a warning and the file is ignored):
`host` ("127.0.0.1"), `port` (7676), `allowedRoots` ([], **required to run**),
`publicBaseUrl`, `stateDir`, `worktreeRoot`, `agentDir`, `configDir`, `toolMode`
(full|minimal), `toolNaming` (short|legacy), `shell` (auto|powershell|pwsh|cmd|bash|sh),
`lang` (auto|code), `widgets`, `skillsEnabled` (true), `skillPaths`, `allowedHosts`
(["*"]), `logging{level (info; silent|error|warn|info|debug), format (json|text),
requests (true), assets, toolCalls (true), shellCommands, trustProxy, tunnelOutput}`,
`tunnel` (auto | named/permanent | ngrok | quick/cloudflared/trycloudflare |
pinggy/ssh | off/none/false/0/local), `ngrok{enabled, domain}`, `outsideAccess{mode,
roots[{path,access}], remote, deny[], denyDefaults, audit}`.
Writes are atomic (temp file, fsync, chmod 0600, rename). The real user file still has
legacy top-level `logLevel` and `logFormat` keys, which are ignored.

`Problems()` (warnings at start and in `doctor`): port out of range; a root that is not
absolute, missing, inaccessible or not a dir; an invalid outsideAccess mode; an invalid
root access.

**Env vars** (`DEVSPACE_X`, falling back to `WEBCODER_X`): `ALLOWED_ROOTS` (comma),
`PUBLIC_BASE_URL`, `STATE_DIR`, `WORKTREE_ROOT`, `AGENT_DIR`, `CONFIG_DIR` (read
*before* the file, so it selects which file), `TOOL_MODE`, `TOOL_NAMING`, `SHELL`,
`LANG`, `WIDGETS`, `SKILLS` (=0), `SKILL_PATHS`, `ALLOWED_HOSTS`, `LOG_LEVEL`,
`LOG_FORMAT`, `LOG_REQUESTS` (=0), `LOG_ASSETS` (=1), `LOG_TOOL_CALLS` (=0),
`LOG_SHELL_COMMANDS` (=1), `TRUST_PROXY` (=1). Plain `HOST` and `PORT`, unprefixed.
Env is applied first and the **file wins**, except `DEVSPACE_TUNNEL`,
`DEVSPACE_NGROK_DOMAIN` (WIP) and `DEVSPACE_TUNNEL_VERBOSE=1`, which override the file.

**SQLite** (`modernc`, DSN `?_pragma=busy_timeout(5000)&_pragma=foreign_keys(1)`,
journal DELETE (not WAL, on purpose for USB/network drives), 1 connection):
```sql
CREATE TABLE IF NOT EXISTS workspace_sessions (
  id TEXT PRIMARY KEY, root TEXT NOT NULL, mode TEXT NOT NULL DEFAULT 'checkout',
  source_root TEXT DEFAULT '', base_ref TEXT DEFAULT '', base_sha TEXT DEFAULT '',
  managed INTEGER DEFAULT 0,
  created_at TEXT NOT NULL DEFAULT (datetime('now')),
  last_used_at TEXT NOT NULL DEFAULT (datetime('now')));
CREATE INDEX IF NOT EXISTS idx_workspace_sessions_last_used ON workspace_sessions(last_used_at);
```
Timestamps are RFC3339 UTC. `last_used_at` is touched at most once per 30 s per
workspace (and always when the active workspace changes). Rows are never deleted. This
is the only purpose of the DB: workspace IDs survive restarts.

**Named tunnel file:** this is **not DPAPI**. It is plain JSON protected by an ACL. On
save, the hostname is normalised (lowercase; `https://` and any path are stripped;
regex-validated; `*.trycloudflare.com` refused). The token is extracted from the pasted
text with `eyJ[A-Za-z0-9+/_=-]{20,}` (so the whole `cloudflared service install <token>`
command can be pasted) and base64-decoded (std/raw/url/rawurl), and must contain JSON
`a`, `t`, `s`. A temp file is created with O_EXCL 0600, then its DACL is replaced
**before** the secret is written: SDDL `D:P(A;;FA;;;<current user SID>)` via
`SetNamedSecurityInfo(DACL|PROTECTED_DACL)`. Then it is written and renamed. Elsewhere
the mode is 0600. On load an invalid file gives a `StatusNamedInvalid` warning, and the
server falls back to auto without the named tunnel.

**Language detection:** `lang` from config/env; `auto` or empty is replaced by
`LC_ALL[:2]`, then `LANG[:2]`, then (Windows) `GetUserDefaultLocaleName` (kernel32)
first two letters, then `en`.

---

## 4. CLI (`cmd/devspace`)

Flags are stripped from anywhere in argv before the subcommand is dispatched:
`--verbose`/`-v` (sets `DEVSPACE_TUNNEL_VERBOSE=1`), `--no-tunnel` (tunnel=off),
`--ngrok` (WIP), `--pinggy`, `--quick`, `--permanent` (named). The last one given wins.

| Command | Behaviour |
|---|---|
| *(none)* | load config; if `allowedRoots` is empty, print a **Polish** hard-coded error to stderr ("Dev Space Go nie jest skonfigurowany..." and a hint for devspace-gui.exe / `init`) and exit 1; else serve |
| `serve` / `start` | same, with an English error "DEVSPACE_ALLOWED_ROOTS must be set." |
| `init` | interactive: roots (comma; default = home dir), port, public URL; saves config.json (atomic, 0600) |
| `doctor` | prints `[ok]` / `[!]` lines: warnings, roots, access mode summary, deny list status, extra roots, a hard-coded shell ok, the state dir |
| `config get` | prints a fixed table of config values (one label is in Polish: "Język:") |
| `help`, `--help`, `-h` | usage text |
| unknown | "Unknown command: X" (exit 0) |

Before serving, warnings are printed as `Warning: ...` on stderr. The locale is set by
`locales.Init(cfg.Lang)`. Startup log lines (to the file): listening, allowed_roots,
access mode, `skills`/`tool_mode`/`tool_naming`.

---

## 5. Tunnels (`internal/server/tunnel.go`, `ngrok.go`)

**Chain** (auto): [named, if `cloudflare-tunnel.json` is valid] → [ngrok, if
`ngrok.enabled` or `ngrok.domain`] (WIP) → cloudflared quick ×**2 attempts** → pinggy
×1. A forced mode gives a single provider. `named` forced without a file means auto. A
provider whose program is missing returns (nil, nil), counts as `errProgramMissing`,
and is skipped without retry. If no program is installed at all: `StatusLocalOnly`, and
the supervisor stops (no spinning).

Executable lookup (`findToolExecutable`): `<dir>/tools/<name>[.exe]` then `<dir>/<name>`
for the exe dir **and every parent up to the root**, then `<cwd>/tools`, `<cwd>`, then
PATH. ssh comes from PATH only.

| Provider | Command | URL detection | "Connected" signal | Timeout |
|---|---|---|---|---|
| quick | `cloudflared tunnel --no-autoupdate --url http://127.0.0.1:7676` | stdout/stderr regex `https://[a-zA-Z0-9-]+\.trycloudflare\.com\b` | line `Registered tunnel connection` | 60 s total for URL and connection |
| named | `cloudflared tunnel --no-autoupdate run`, env `TUNNEL_TOKEN=<token>` (not argv) | fixed `https://<hostname>` | `Registered tunnel connection` | 60 s |
| pinggy | `ssh -T -p 443 -o StrictHostKeyChecking=accept-new -o BatchMode=yes -o ExitOnForwardFailure=yes -o ConnectTimeout=10 -o ServerAliveInterval=30 -o ServerAliveCountMax=3 -R 0:127.0.0.1:7676 a.pinggy.io` | regex `https://[a-zA-Z0-9-]+(\.[a-zA-Z0-9-]+)+\.pinggy\.(link\|online\|io\|xyz)\b` (at least 2 labels, so `dashboard.pinggy.io` doesn't match) | the URL line itself | 30 s |
| ngrok (WIP) | `ngrok http <origin> --log stdout --log-format logfmt [--url https://<domain>]` (uses ngrok's own authtoken config) | the log line `msg="starting web service" ... addr=(\S+)` gives the API address (must be loopback); poll `GET http://<addr>/api/tunnels` every 250 ms (2 s timeout, 1 MiB) for the first `https` `public_url` whose `config.addr` ends in `:<port>` | URL found | 30 s |

Process output: stdout and stderr are each drained line by line (64 KiB max per line;
longer lines are dropped), the last 12 lines are kept for diagnosis, every line goes to
the log (secrets masked: `eyJ...` JWT-like strings become `***`, and `token=`/`authtoken:`
values become `***`; for named tunnels the literal token is also replaced with `[token
hidden]`). WaitDelay is 2 s. Children run with procutil kill-with-parent.

**Readiness check** (`announceTunnel`, after the connection, up to **90 s**): it POSTs an
MCP `initialize` (protocolVersion `2025-06-18`, clientInfo `devspace-tunnel-check`) to
`<url>/mcp` with `Accept: application/json, text/event-stream`. It expects HTTP 200 and
`result.serverInfo.name == "devspace-go"`, accepting an SSE-framed reply too. Redirects
are not followed. The proxy is disabled. Each request has a 15 s timeout, with a backoff
of 0.5 s doubling to 5 s between tries.
**DNS trick:** for `*.trycloudflare.com` the system resolver is *not* asked for the host
(a premature NXDOMAIN gets cached, including by resolvers ChatGPT shares). Instead the
check looks up NS records of `trycloudflare.com` through the system resolver, queries
those authoritative servers directly (pure-Go resolver, 3 s dial, 5 s per lookup), and
dials the returned IP with TLS SNI still set to the host.
Outcomes:
- pass: verified, then the box is shown;
- DNS NotFound after 90 s: `errAddressNeverActive`, the tunnel is stopped and the next
  attempt/provider is tried (Cloudflare "Error 1016", seen live, `362a70d`);
- a permanent tunnel failing the check: `errAddressNotAnswering`, try the next provider;
- any other failure: `StatusCheckFailed` ("The address does not answer yet"), but **the
  tunnel is kept and the box is shown anyway**;
- the process exits during the check: the box is shown and the supervisor handles the exit.

**Failure classification** (from the last 12 output lines, giving the locale key
`tunnel.reason.<key>`): `offline` (`no such host|could not resolve hostname|network is
unreachable|no route to host|i/o timeout|connection timed out|operation timed
out|connection refused|connectex|actively refused`), `no_address` (quick + `quick
tunnel`, for example "failed to parse quick Tunnel ID: invalid UUID length: 0"),
`pinggy_closed` (`kex_exchange_identification|connection closed by|connection reset`),
`pinggy_denied` (`permission denied|remote port forwarding failed`), `token_invalid`
(named + `token|unauthori[sz]ed`), ngrok `ngrok_limit` (ERR_NGROK_108/334),
`ngrok_auth` (4018/105/107, authtoken), `ngrok_domain` (313/314/315/319/320/15002/15013,
domain), plus `no_url` and `no_connection` (timeouts), `not_in_dns`, `named_check`,
`not_found`, `ssh_missing`, `ngrok_missing`, `crashed` ("%s stopped with an error
(details in devspace.log)").

**Supervisor** (never exits while the server runs): a round runs the whole chain, keeps
the tunnel until its process exits, then backs off. The backoff is base 5 s doubling to a
max of **1 min**, with "equal jitter" (a random value in [d/2, d]). The attempt counter
resets after 2 min of uptime. (An older version capped at 5 min; it was lowered so the
tunnel returns quickly after sleep or a Wi-Fi change.) `RestartTunnel()` (WIP; for a
future TUI key) cancels the round and restarts immediately with the attempt counter at 0.
**Drop handling** (cloudflared only): lines matching `Unregistered tunnel
connection|Connection terminated|Serve tunnel error|failed to serve tunnel
connection|Retrying connection in` are tracked per `connIndex=N`. When the last
connection drops: "Connection lost, reconnecting..."; when one registers again:
"Reconnected, the address is unchanged." The process is **not** restarted. A new URL
after a restart sets `Changed` on the box.

**State/status events** (`StatusKind`): Listening, TunnelOff, Starting(provider, label,
attempt/attempts), AttemptFailed(reasonKey, reason), Switching(label), Connected,
Waiting(total s), WaitDone, Active(url, changed, permanent), CheckFailed, Reconnecting,
Reconnected, Exited(delay), AllFailed(delay), LocalOnly, NamedInvalid, Error.

Lessons from commits: the quick tunnel URL appears *before* any edge connection, so
connection must be awaited (`316cc25`). A 10 s, then 30 s URL timeout was too short
(`c66dda0`, `9ce3669`), and retrying cloudflared once helps. The old 30 s total budget
killed working tunnels whose DNS was not yet visible (`316cc25`). Showing the URL too early
leads to cached NXDOMAIN and a broken ChatGPT connector (`7803b25`). Cloudflare sometimes
never publishes a quick host at all (`362a70d`). An orphaned cloudflared keeps publishing
the port after a crash, hence job objects (`c206317`). The MCP session header gets
dropped, hence stateless (`7d9ba39`, `bfb878e`). Emoji render as boxes in the Windows
console (`7803b25`). Quick Tunnels don't support SSE, so `/sse` is hidden from the box for
`trycloudflare.com`.

---

## 6. Console output (`console.go`, `status.go`)

The screen shows only short translated status lines, the URL box and errors. Everything
else (the zerolog JSON log, tunnel raw output, `logf` details) goes to
`logs/devspace.log`. With `--verbose` it all goes to the screen as well. Errors from the
log (level ≥ error) appear as one line `! message: error`. (WIP: when an Observer is
attached they go to `onError`, and nothing else writes to the screen.)

Plain status lines (en): `Starting %s tunnel...` / `Starting %s tunnel (attempt %d of
%d)...`, `Attempt %d failed: %s.` / `%s tunnel failed: %s.`, `Switching to %s.`, `Tunnel
connected.`, `Waiting for the address to become active... N/90 s` (rewritten in place
with `\r` each second when stdout is a TTY), `! The address does not answer yet (details
in devspace.log).`, `! Connection lost, reconnecting...`, `Reconnected, the address is
unchanged.`, `! The tunnel stopped. Restarting in 5s. The address will change...`, `! No
tunnel works right now. The server works locally. Next try in 10s.`, `! No tunnel
program found (cloudflared or ssh). The server works locally only.`, `! The permanent
address settings (cloudflare-tunnel.json) are invalid; using a random address.`

Box (double-line Unicode `╔═╗║╚╝`, width = max(54, longest line) + 4, no emoji):
```
[The address changed: paste the new one into ChatGPT.]   (only if changed)
[blank]
TUNNEL ACTIVE
https://x.trycloudflare.com/mcp
[This address is permanent: it stays the same after a restart.]   (named)
[https://host/sse]                                    (not for trycloudflare)
(blank)
Paste this in ChatGPT as the MCP server URL:
https://x.trycloudflare.com/mcp
[If ChatGPT complains, try the /sse version.]          (not for trycloudflare)
```
With `--no-tunnel` nothing is printed for the tunnel. "Listening" is only logged.

TUI: **none.** The Observer interface and `tui.hint.<key>` (referenced in a comment) are
placeholders.

---

## 7. i18n (`internal/locales`)

- 47 files embedded with `go:embed *.json`: `af ar bg bn ca cs da de el en es et fa fi fr
  ga he hi hr hu id it ja ko lt lv ms mt nl no pl pt ro ru sk sl sr sv sw ta th tr uk ur vi
  zh zu`. Format: `{"lang":"en","name":"English","strings":{key:value}}` (BOM tolerated).
- Key count: **en and pl have 145**; the other 45 have 128 (they lack the 17 `gui.*`
  access-mode and deny keys). The working tree is changing these counts (ngrok keys are
  being added). A test (`TestTunnelStringsCompleteInEveryLanguage`) requires every
  `tunnel.*` key in every language.
- Naming: `area.name[.sub]`, flat dotted, lower snake. Areas and counts (en): gui 57,
  tunnel 35 (including `tunnel.reason.*` 19), error 15, result 11, tool 8, doctor 6,
  shell 5, server 4, app 2, workspace 2.
- Samples:
  - server: `server.listening`, `server.shutdown`
  - tunnel: `tunnel.active`, `tunnel.paste_chatgpt`, `tunnel.starting_attempt`,
    `tunnel.waiting`, `tunnel.reason.not_in_dns`, `tunnel.reason.pinggy_closed`
  - error/result: `error.workspace_unknown`, `result.truncated_lines`
  - gui: `gui.title`, `gui.roots_placeholder`, `gui.mode_full`, `gui.named_help`,
    `gui.deny_defaults_list`
  - misc: `doctor.ready`, `shell.powershell`
- Placeholders: Go **`fmt.Sprintf` verbs** (`%s`, `%d`); positional only, no named args.
  `T(key, args...)` falls back to the current locale, then en, then the key itself.
  `SetLocale` tries the exact code, then the first 2 chars, then en.
- **Only the console tunnel lines and the GUI actually use translations.** Tool outputs,
  errors, `result.*`, `error.*`, `tool.*`, `doctor.*` and `workspace.*` keys exist but the
  code uses hard-coded English strings (the doctor and init text is English, with a few
  stray Polish strings in main.go).

---

## 8. GUI (`cmd/devspace-gui`, Fyne, dark theme)

`devspace-gui.exe` is a **configurator only**: it does not start or monitor the server.
On start it prints the config warnings and a "configured / first configuration" line to
stdout. Window 640×680, centered, scrollable single form, app ID "" (no AppData prefs).
The language changes live and rebuilds the form.

Form rows (in order):
1. **Host** entry. 2. **Port** entry (validator 1-65535).
3. **Allowed roots** entry (`; `-separated) plus a **Browse** folder dialog (appends;
   dialog size 75% of the window, clamped to 640×480 to 1200×800).
4. **Access outside the project**: a radio with Full access / Only the folders listed
   below / Project only.
5. A checkbox "Also through the public tunnel" (`outsideAccess.remote`).
6. **Listed folders**: a multi-line entry, one `ro <path>` / `rw <path>` per line (`#`
   comments; no prefix means ro), plus Browse (appends `ro <path>`).
7. **Blocked locations**: a checkbox "Block the built-in sensitive locations" and a
   read-only text describing the list.
8. **Your blocked paths**: a list with a Remove button per row, an entry, Browse and Add
   (absolute paths only, deduplicated case-insensitively on Windows). Text still in the
   entry is added on Save.
9. **Public URL** entry (stored, unused by the server).
10. **Permanent address (optional)**: a help button that opens a dialog with the setup
    text (includes `http://127.0.0.1:<port>`) and a hyperlink to Cloudflare's "create
    remote tunnel" guide; a **Hostname** entry (hint "Optional..."); a **Tunnel token**
    entry (shown in clear) with **Copy** (clipboard) and **Remove** (confirm dialog, then
    deletes the file and clears the fields).
11. **Command shell** select: auto, powershell, cmd, bash, sh.
12. **Interface language** select: auto plus 47 codes.

Buttons: **Check configuration** shows an info dialog with a plain-text preview of all
values. **Save configuration** validates (roots non-empty, port, extra-root lines
absolute, deny entries, tunnel: both fields or neither, hostname and token valid), saves
or removes `cloudflare-tunnel.json` (and replaces the token field with the bare parsed
token), then **merges** into the existing config.json. Unknown keys are preserved, a
config.json that is not valid JSON blocks saving, and inside `outsideAccess` the GUI owns
mode, remote, denyDefaults, deny and roots, while other keys like `audit` are kept. It
writes atomically (0600), shows a progress bar and status label, and an info dialog
"Configuration saved in: <dir>. Run: devspace serve". Not editable in the GUI: tool
mode, naming, logging, tunnel provider, ngrok.

The other artifact is `scripts/userscripts/devspace-auto-approve.user.js` (Tampermonkey,
v1.2.0, for `chatgpt.com` and `chat.openai.com`). It polls every 350 ms and auto-clicks
"Always allow" / "Allow" / "Connect" (Polish and English labels) in ChatGPT's MCP
approval dialogs. The `readme/*.md` directory has a translated README in all 47
languages.

---

## 9. Essential vs droppable (recommendation for a lean Zig rewrite)

| Feature | Verdict | Why / note |
|---|---|---|
| Streamable HTTP `/mcp`, stateless, JSON responses, accept and ignore any `Mcp-Session-Id` | **Essential** | This is how ChatGPT works; the stateless design was a hard-won fix. Still return `Mcp-Session-Id` on initialize for compatibility (optional) |
| Protocol version negotiation (2025-11-25 / 06-18 / 03-26 / 11-05), initialize, tools/list, tools/call, ping, notifications → 202 | **Essential** | Minimal JSON-RPC subset; no batching needed |
| `/healthz` with name `devspace-go` | **Essential** | Used for the port-in-use diagnosis and cheap to keep. Keep the name as it is or change both ends together |
| Legacy `/sse` endpoint | Droppable | Quick Tunnels can't do SSE; ChatGPT uses /mcp |
| 405 for GET/OPTIONS, 415/400 for content-type and Accept | Keep (cheap) | Copy the go-sdk semantics |
| outputSchema + structuredContent | Keep, simplified | Every tool's output is `{result:string}` except open_* and edit; it can be emitted by hand |
| Tools: open_workspace, open_default_workspace, read, write, edit, mkdir, move, grep, glob, ls, bash | **Essential** (all 11) | Keep exact names, descriptions, schemas and output strings so ChatGPT behaviour stays the same |
| Legacy tool naming, minimal tool mode | Droppable | No evidence of use; config parsing can stay |
| `mode:worktree`, `baseRef` | Drop (keep the schema field, error) | Never implemented |
| AGENTS.md/CLAUDE.md loading and bounded scan | **Essential** | Part of the open_workspace contract |
| `agentDir` (.codex) extra AGENTS source | Droppable | Rarely meaningful |
| Workspace IDs persisted in SQLite | Simplify | Replace SQLite with a tiny JSON or line file (id, root, last_used). Only `GetSession`, `GetLatestSession` and `Touch` are needed. Dropping SQLite removes the biggest dependency |
| Legacy WebCoder migration (config, DB, env `WEBCODER_*`) | Droppable | One-time migration, already done |
| Path confinement + Windows canonicalisation (`GetFinalPathNameByHandle`), drive-relative/UNC/ADS/reserved-name/trailing-dot hygiene | **Essential** | Core security; port it exactly |
| Access modes full/roots/off, deny lists, `remote` switch | **Essential**: full + off + the small full-mode deny list. Roots mode with the broad list: *nice-to-have* | Full is the default and what the user runs |
| Audit log `outside-access.log` | Keep (small) | Cheap JSONL with rotation |
| Origin classification local/remote | Keep | Needed only for `remote:false`; there is no rejection logic |
| Job objects with kill-on-close for tunnels; job + TerminateJobObject for shell | **Essential** | Consider `CREATE_SUSPENDED` + assign + resume to close the race the Go version documents |
| Shell limits (30/300 s, 256 KiB, WaitDelay 2 s, non-zero exit is not an error) | **Essential** | Keep the output strings |
| Cancel tool on HTTP disconnect | **Essential** | Kills long shell commands when ChatGPT cancels |
| HTTP hardening (timeouts, 64 MiB body, header limit, panic → 500) | **Essential** (in Zig: bounded reads, no panics) | |
| Tunnels: quick cloudflared (2 attempts) + named (token via env) | **Essential** | Named tunnel = the permanent address |
| Pinggy fallback | Keep (small) | One ssh command and one regex |
| ngrok | Optional (WIP in Go) | The API polling adds an HTTP client path. Do it after the others |
| Readiness probe via authoritative NS + MCP initialize, 90 s | **Essential** for the quick tunnel | Needs a minimal DNS client (NS lookup, then an A query to the NS) and a TLS client (std.crypto.tls) |
| Connection drop/reconnect line tracking, supervisor backoff (5 s → 1 min, jitter) | **Essential** | |
| Failure classification into translated reasons | Keep, but en+pl only at first | |
| Console box and status lines, TTY `\r` counter | **Essential** (the UX the user wants) | |
| `devspace.log` (truncated per run), secret masking | **Essential** | |
| zerolog JSON request logs | Simplify | One line format |
| i18n with 47 languages | Simplify | Ship en + pl first and keep the JSON format and `%s` placeholders so the other files can be re-imported later. Only tunnel/console/GUI strings are used |
| System language detection (`GetUserDefaultLocaleName`, LC_ALL/LANG) | Keep (tiny) | |
| CLI: serve/start, flags `--verbose --no-tunnel --quick --pinggy --permanent [--ngrok]`, `doctor`, `help` | Keep | `init` and `config get` are droppable (the GUI or hand edits cover them) |
| Env vars | Keep `DEVSPACE_ALLOWED_ROOTS`, `DEVSPACE_TUNNEL`, `DEVSPACE_TUNNEL_VERBOSE`, `HOST`, `PORT`, `DEVSPACE_CONFIG_DIR`, `DEVSPACE_STATE_DIR`; drop the rest | |
| Unused config keys (`widgets`, `allowedHosts`, `skill*`, `publicBaseUrl`, `worktreeRoot`, `logging.{assets,toolCalls,shellCommands,trustProxy}`) | Drop (tolerate when present) | Dead in Go |
| Named-tunnel file with owner-only DACL | **Essential** | Port `SetNamedSecurityInfo` with the SDDL. DPAPI would be an upgrade, not parity |
| Fyne GUI configurator | Separate decision | A Zig GUI is costly. Options: keep the Go GUI as a separate exe (the files are compatible), or later a small Win32 dialog. Also possible: a TUI or a local web page served by the server itself |
| Auto-approve userscript, translated READMEs | Out of scope | Not part of the binary |
| Skills | N/A | Not implemented in Go; design fresh if wanted |
