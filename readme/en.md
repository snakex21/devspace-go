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
| **Cloudflare** | Random (auto) | Put `cloudflared.exe` in `tools/` |
| **Pinggy** | Stable | Needs SSH key (`ssh-keygen`) |

Server auto-detects which one is available. Restart the server for a new Cloudflare URL, or use Pinggy for a permanent URL.

### Connection readiness and troubleshooting

The local server starts listening before the tunnel is launched. The console
shows short status lines (local server, starting, connected, ready) and then the
exact URL to paste, ending in `/mcp`, with the ChatGPT steps (Authentication:
No authentication). Raw `cloudflared`/`ssh` output is saved to
`<stateDir>/logs/tunnel.log`; `devspace serve --verbose` also shows it on screen.
A tunnel counts as connected when `cloudflared` reports `Registered tunnel
connection`; Dev Space Go then sends an MCP `initialize` to the public `/mcp`
for up to 90 s (falling back to public DNS if the local DNS cache still says the
new host does not exist). A connected tunnel is never stopped because that check
is slow; it is announced as not yet verified and checked in the background.
`devspace serve --no-tunnel` runs locally only.
Ctrl+C also cancels an in-progress tunnel startup and reaps the child process.

Use **`/mcp`** with the default Cloudflare Quick Tunnel. Quick Tunnels
[do not support SSE](https://developers.cloudflare.com/tunnel/get-started/quick-tunnels/),
so switching to `/sse` will not fix them. The legacy `/sse` endpoint remains
available locally or through a provider that supports SSE.

If the public connection fails, check `http://127.0.0.1:7676/healthz` locally
(adjust the configured host/port) and keep the tunnel log visible. The local
server remains usable if tunnel startup fails. A tunnel process that exits is
reported explicitly; its old URL is no longer active. Restarting a Quick Tunnel
changes the public hostname, so update the MCP client's URL as well.

The readiness check needs outbound HTTPS access to the generated hostname from
the server machine. A local proxy, DNS filter, or firewall blocking that check
can prevent the active banner even if another machine could reach the tunnel.
Quick Tunnels are for development and have no uptime guarantee.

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
