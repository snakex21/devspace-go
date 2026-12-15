# Dev Space Go (Go Edition) - English

**Give ChatGPT & Claude secure access to your local machine. Turn any MCP host into your coding partner.**

Dev Space Go is a self-hosted MCP server that lets AI assistants read, edit, search, and run code in your real local projects — your files, your tools, your terminal — without uploading anything to a third party. You run it on your machine and expose it through a tunnel you control.

---

## Table of Contents

- [Quick Start](#quick-start)
- [Installation](#installation)
- [What AI Can Do](#what-ai-can-do)
- [Configuration](#configuration)
- [Tunnel (Remote Access)](#tunnel-remote-access)
- [Shell Support](#shell-support)
- [Security](#security)
- [Building from Source](#building-from-source)
- [Platform Support](#platform-support)
- [Project Structure](#project-structure)

### 🌍 Translations

| Language | | Language | | Language | |
|---|---|---|---|---|---|
| [Afrikaans](readme/af.md) | [العربية](readme/ar.md) | [Български](readme/bg.md) | [বাংলা](readme/bn.md) | [Català](readme/ca.md) |
| [Čeština](readme/cs.md) | [Dansk](readme/da.md) | [Deutsch](readme/de.md) | [Ελληνικά](readme/el.md) | [English](readme/en.md) |
| [Español](readme/es.md) | [Eesti](readme/et.md) | [فارسی](readme/fa.md) | [Suomi](readme/fi.md) | [Français](readme/fr.md) |
| [Gaeilge](readme/ga.md) | [עברית](readme/he.md) | [हिन्दी](readme/hi.md) | [Hrvatski](readme/hr.md) | [Magyar](readme/hu.md) |
| [Bahasa](readme/id.md) | [Italiano](readme/it.md) | [日本語](readme/ja.md) | [한국어](readme/ko.md) | [Lietuvių](readme/lt.md) |
| [Latviešu](readme/lv.md) | [Melayu](readme/ms.md) | [Malti](readme/mt.md) | [Nederlands](readme/nl.md) | [Norsk](readme/no.md) |
| [Polski](readme/pl.md) | [Português](readme/pt.md) | [Română](readme/ro.md) | [Русский](readme/ru.md) | [Slovenčina](readme/sk.md) |
| [Slovenščina](readme/sl.md) | [Српски](readme/sr.md) | [Svenska](readme/sv.md) | [Kiswahili](readme/sw.md) | [தமிழ்](readme/ta.md) |
| [ไทย](readme/th.md) | [Türkçe](readme/tr.md) | [Українська](readme/uk.md) | [اردو](readme/ur.md) | [Tiếng Việt](readme/vi.md) |
| [简体中文](readme/zh.md) | [isiZulu](readme/zu.md) |

---

## Quick Start

### 1. Download
Pick your platform from [Releases](../../releases) or build from source:
```bash
./scripts/unix/build.sh      # Linux / Mac
.\scripts\windows\build.ps1   # Windows
```

### 2. Configure (GUI or text)
```bash
devspace-gui                  # Desktop configurator (GUI)
devspace init                 # Text-based configurator
```

### 3. Run
```bash
devspace                      # Starts server. Auto-detects config.
```

This also auto-starts a Cloudflare Tunnel if `cloudflared` is found in `tools/`.

### 4. Connect your MCP client
```
https://YOUR-TUNNEL.trycloudflare.com/mcp
```
Or locally: `http://127.0.0.1:7676/mcp`

---

## Installation

No Node.js, no npm, no Python. Single binary.

| Platform | Download |
|---|---|
| **Windows** | `devspace.exe` + `devspace-gui.exe` |
| **Linux** | `devspace` (GUI: compile natively) |
| **macOS Intel** | `devspace` (GUI: compile natively) |
| **macOS M-chip** | `devspace` (GUI: compile natively) |

Requires **Go 1.23+** only if building from source.

---

## What AI Can Do

Once connected, the AI can open one of your approved project folders as a workspace:

- **Read, write, and edit** files inside the workspace
- **Search code** with regex and inspect directories
- **Run shell commands** (PowerShell on Windows, bash on Unix)
- **Discover project instructions** from `AGENTS.md` / `CLAUDE.md`
- **Auto-configure** with portable `.devspace/config.json`

8 MCP tools: `open_workspace`, `read`, `write`, `edit`, `grep`, `glob`, `ls`, `bash`

---

## Configuration

All config lives **in the same folder as the executable** (portable):

```
.devspace/
└── config.json       ← allowed roots, port, shell, language
```

### config.json
```json
{
  "host": "127.0.0.1",
  "port": 7676,
  "allowedRoots": ["C:/projects"],
  "publicBaseUrl": "http://127.0.0.1:7676",
  "shell": "auto",
  "lang": "auto",
  "toolMode": "full",
  "toolNaming": "short"
}
```

| Field | Default | Description |
|---|---|---|
| `shell` | `auto` | `auto`, `powershell`, `cmd`, `bash`, `sh` |
| `lang` | `auto` | Auto-detect from OS. Supports 47 languages |
| `toolMode` | `full` | `full` (all tools) or `minimal` (shell only for search) |
| `toolNaming` | `short` | `short` (read, write) or `legacy` (read_file, write_file) |

No environment variables needed — everything is in the portable config file.

---

## Tunnel (Remote Access)

For ChatGPT web version (HTTPS required), Dev Space Go auto-starts a tunnel:

| Tunnel | URL type | Setup |
|---|---|---|
| **Permanent address** (optional) | Your own hostname, never changes | A free Cloudflare account and your own domain on Cloudflare; set it in the GUI |
| **ngrok** (optional) | Your free static domain (`*.ngrok-free.dev`), never changes | Your own ngrok account, `ngrok.exe` in `tools/` or on PATH (not included, not downloaded), authtoken added once with `ngrok config add-authtoken` |
| **Cloudflare quick tunnel** (default) | Random, changes on every start | `cloudflared.exe` included in `tools/` |
| **Pinggy** (backup) | Random on the free plan | OpenSSH client (`ssh`) |

Order: the permanent address if you set one up, then ngrok if set up, then
the quick tunnel (two attempts), then pinggy. To use only one:
`devspace serve --permanent`, `--ngrok`, `--quick` or `--pinggy` (or
`DEVSPACE_TUNNEL=named|ngrok|quick|pinggy`, or `"tunnel"` in `config.json`).
`--no-tunnel` (`DEVSPACE_TUNNEL=off`) runs the server locally only, for
example at `http://127.0.0.1:7676/mcp`.

ngrok is set up in `config.json` (`"ngrok": {"domain": "name.ngrok-free.dev"}`,
or `{"enabled": true}` for a random address) or with `DEVSPACE_NGROK_DOMAIN`.
DevSpace runs `ngrok http <local address> --url https://<domain>` with ngrok's
own configuration and authtoken; it never reads, prints or logs the token
(tokens in tunnel output are masked in the log). The address is read from
ngrok's local API (`127.0.0.1:4040/api/tunnels`). The free plan's browser
warning page is shown only to `GET` requests from web browsers; ChatGPT calls
the MCP server with `POST` from its servers, so the warning does not block it
(DevSpace's own readiness check is also a `POST`). Only one ngrok agent can
serve a domain: close an ngrok started by hand before using `--ngrok`.

### What the console shows

Short lines in your language, then the box with the address to paste into
ChatGPT (ending in **`/mcp`**, Authentication: **No authentication**):

```
Starting cloudflared tunnel (attempt 1 of 2)...
Attempt 1 failed: Cloudflare did not assign an address.
Starting cloudflared tunnel (attempt 2 of 2)...
Tunnel connected.
Waiting for the address to become active... 12/90 s
```

Every failed attempt gets one line with the reason in plain words (no address
assigned, the address did not start working within 90 s, no internet, cloudflared
not found, ssh not found, the pinggy server closed the connection, Cloudflare
rejected the tunnel token, ...), followed by "Switching to pinggy." when the
next tunnel is tried. When nothing works: "No tunnel works right now. The server
works locally. Next try in 10s." The server never exits because of the tunnel;
it keeps trying (5 s doubling up to 1 min), which also covers starting without
internet, sleep and a Wi-Fi switch.

The JSON log, the details and the raw output of `cloudflared`/`ssh` go to
`<stateDir>/logs/devspace.log` (replaced on every start; the tunnel token is
never written there). `devspace serve --verbose` (`DEVSPACE_TUNNEL_VERBOSE=1`,
`"logging": {"tunnelOutput": true}`) shows them on screen too.

### Readiness

A Cloudflare tunnel counts as connected when `cloudflared` reports `Registered
tunnel connection` (up to 60 s; pinggy: its URL, up to 30 s). A new quick tunnel
host name then takes a while to appear in DNS, and a resolver asked too early
caches "no such host", so ChatGPT keeps failing even once the name exists. Dev
Space Go therefore asks only the `trycloudflare.com` authoritative name servers
for the new name, sends an MCP `initialize` to the public `/mcp` through the
address they return, and prints the box when that works. If the name is still
unknown after 90 s, Cloudflare did not publish it (its edge answers "Error 1016"),
so that tunnel is stopped and the next one is tried.

Use **`/mcp`** with a quick tunnel. Quick Tunnels
[do not support SSE](https://developers.cloudflare.com/tunnel/get-started/quick-tunnels/),
so switching to `/sse` will not fix them.

### Drops and restarts

- A short network drop: `cloudflared` reconnects by itself and keeps its
  address. The console shows "Connection lost, reconnecting..." and then
  "Reconnected, the address is unchanged."; nothing is restarted.
- The tunnel program exits: it is restarted automatically with the attempt
  lines. A quick tunnel then gets a new address, and its box starts with "The
  address changed: paste the new one into ChatGPT." A permanent address stays
  the same.
- A request interrupted in the middle (ChatGPT cancels, the connection drops
  during a long shell command) stops that command together with every process
  it started; the next request is served normally. Shell commands run for 30 s
  by default, at most 300 s.

### Permanent address (optional)

Without it nothing changes: a quick tunnel with a random address. With your own
domain on Cloudflare you get an address that never changes, so it is pasted
into ChatGPT once. One-time setup (no command line needed):

1. In the [Cloudflare dashboard](https://dash.cloudflare.com/) open **Zero
   Trust > Networks > Tunnels** and choose **Create a tunnel** > **Cloudflared**.
   Name it, for example `devspace`.
2. On the "Install and run a connector" page copy the command shown there (it
   contains the token). Do not run it: Dev Space Go runs the tunnel itself.
3. Under **Public Hostname** add a hostname under your domain, for example
   `devspace.example.com`, with service type **HTTP** and URL
   `127.0.0.1:7676` (your port). Save.
4. In `devspace-gui.exe`, section **Permanent address (optional)**: enter the
   hostname, paste the token (or the whole copied command) and click **Save**.
5. Start Dev Space Go. The box shows `https://devspace.example.com/mcp` and
   "This address is permanent". Paste it into ChatGPT once.

The token is stored only on this computer in `<configDir>/cloudflare-tunnel.json`,
readable only by your Windows account (0600 elsewhere), and is passed to
`cloudflared` through the environment, not the command line. It is never written
to the console or the log, and `.devspace/` is ignored by git. **Remove** in the
GUI (or clearing both fields and saving) deletes it; to revoke it, delete the
tunnel in the Cloudflare dashboard. If the permanent address fails (wrong token,
hostname pointing elsewhere, no connection), the console says why and switches to
the quick tunnel and then pinggy.

Security: the tunnel has no authentication. Anyone who knows the address can use
the server, and a permanent address does not change, so keep it private and stop
the server when you do not need it (or add Cloudflare Access in front of it).
Quick Tunnels and free pinggy tunnels are for development and have no uptime
guarantee.

---

## Shell Support

| OS | Default | Alternatives |
|---|---|---|
| **Windows** | PowerShell | `cmd` / `pwsh` |
| **Linux** | bash | `sh` / any shell |
| **macOS** | bash | `sh` / `zsh` |

Set `"shell"` in config.json or choose in the GUI.

---

## Security

- **No built-in authentication** — anyone with the public tunnel URL can use the server
- **Path containment** — all file ops validated against allowed roots
- **Tunnel access** — treat the public tunnel URL as a secret and stop the server when it is not in use
- **No third-party uploads** — your code never leaves your machine

---

## Building from Source

```bash
git clone https://github.com/waishnav/devspace-go
cd devspace-go

# Build everything (all platforms)
.\scripts\windows\build.ps1     # Windows
./scripts/unix/build.sh          # Linux / Mac
make -f scripts/unix/Makefile    # Linux / Mac (make)

# Build just for current platform
go build -o devspace ./cmd/devspace/
go build -o devspace-gui ./cmd/devspace-gui/
```

---

## Platform Support

| Platform | Server | GUI |
|---|---|---|
| **Windows** | ✅ | ✅ |
| **Linux** | ✅ | 🔧 (compile natively) |
| **macOS Intel** | ✅ | 🔧 (compile natively) |
| **macOS M-chip** | ✅ | 🔧 (compile natively) |

GUI requires Fyne (OpenGL) — cannot cross-compile. Server compiles everywhere.

---

## Project Structure

```
devspace-go/
├── cmd/
│   ├── devspace/           ← CLI + MCP server
│   └── devspace-gui/       ← Desktop GUI configurator (Fyne)
├── internal/
│   ├── config/             ← Portable config system
│   ├── locales/            ← 47 language translations
│   ├── logger/             ← Structured logging (zerolog)
│   ├── server/             ← HTTP + MCP + tunnel orchestration
│   ├── skills/             ← AGENTS.md / skill discovery
│   ├── store/              ← SQLite workspace sessions
│   ├── tools/              ← read, write, edit, grep, glob, ls, bash
│   └── workspace/          ← Workspace & path validation
├── scripts/
│   ├── windows/            ← PowerShell build script
│   └── unix/               ← Bash + Makefile build scripts
├── readme/                 ← Translations of this file (47 languages)
├── build/                  ← Compiled binaries (all platforms)
├── tools/                  ← cloudflared.exe, etc.
├── go.mod / go.sum
└── README.md
```

---

Built in Go. Zero npm. Zero Node.js. One binary.
