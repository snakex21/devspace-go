# DevSpace

**Let ChatGPT, Claude or another AI app work in the projects on your own computer.**

DevSpace is a small local MCP server for Windows (with a window), and for Linux and macOS (a console program, experimental). Your AI app connects to it through a public tunnel and can then read, search, edit and run code in your local folders. The files stay on your computer, and nothing is uploaded to an extra service: DevSpace only opens the tunnel and answers the AI app's requests.

![DevSpace window, running](docs/img/en-overview-dark.png)

**Languages:** English · [Polski](readme/pl.md) · [Deutsch](readme/de.md) · [Español](readme/es.md) · [Français](readme/fr.md) · [Italiano](readme/it.md) · [Português](readme/pt.md) · [Nederlands](readme/nl.md) · [Čeština](readme/cs.md) · [Slovenčina](readme/sk.md) · [Українська](readme/uk.md) · [Русский](readme/ru.md) · [Български](readme/bg.md) · [Српски](readme/sr.md) · [Hrvatski](readme/hr.md) · [Slovenščina](readme/sl.md) · [Magyar](readme/hu.md) · [Română](readme/ro.md) · [Ελληνικά](readme/el.md) · [Türkçe](readme/tr.md) · [Dansk](readme/da.md) · [Svenska](readme/sv.md) · [Norsk](readme/no.md) · [Suomi](readme/fi.md) · [Eesti](readme/et.md) · [Latviešu](readme/lv.md) · [Lietuvių](readme/lt.md) · [Gaeilge](readme/ga.md) · [Malti](readme/mt.md) · [Català](readme/ca.md) · [Afrikaans](readme/af.md) · [isiZulu](readme/zu.md) · [Kiswahili](readme/sw.md) · [العربية](readme/ar.md) · [עברית](readme/he.md) · [فارسی](readme/fa.md) · [اردو](readme/ur.md) · [हिन्दी](readme/hi.md) · [বাংলা](readme/bn.md) · [தமிழ்](readme/ta.md) · [ไทย](readme/th.md) · [Tiếng Việt](readme/vi.md) · [Bahasa Indonesia](readme/id.md) · [Bahasa Melayu](readme/ms.md) · [简体中文](readme/zh.md) · [日本語](readme/ja.md) · [한국어](readme/ko.md)

## Contents

- [Quick start](#quick-start)
- [Linux and macOS (experimental)](#linux-and-macos-experimental)
- [Upgrading from DevSpace 2.x](#upgrading-from-devspace-2x)
- [The window](#the-window)
- [Settings](#settings)
- [Tunnels and their order](#tunnels-and-their-order)
- [Connecting ChatGPT, Claude and Gemini](#connecting-chatgpt-claude-and-gemini)
- [What the AI can do](#what-the-ai-can-do)
- [Security](#security)
- [Updates](#updates)
- [Troubleshooting](#troubleshooting)
- [Building from source](#building-from-source)

## Quick start

1. Download `devspace-gui.exe` from [Releases](https://github.com/snakex21/devspace-go/releases) and put it in its own folder, for example `C:\DevSpace`. `devspace.exe` is the same server without a window, for a console.
2. For a stable public address, get a free [ngrok](https://ngrok.com) account. Put `ngrok.exe` in a `tools` folder next to DevSpace, run `ngrok config add-authtoken <your token>` once, and copy your free static domain (for example `name.ngrok-free.app`) from the ngrok dashboard.
3. Double-click `devspace-gui.exe`. On the first start it writes a commented `devspace.toml` next to itself and starts the server and the tunnel.
4. In **Settings**, add your project folders and paste the ngrok domain, then click **Save** and **Restart**.
5. Click **Copy** next to "MCP server address" and add that address in your AI app (see [Connecting](#connecting-chatgpt-claude-and-gemini)).

No installer and no command line are needed. All settings are in the window and in `devspace.toml`; both stay in sync.

## Linux and macOS (experimental)

Since 3.1 every release also has console packages: `devspace-linux-x64.tar.gz`, `devspace-linux-arm64.tar.gz`, `devspace-macos-arm64.tar.gz` (Apple silicon) and `devspace-macos-x64.tar.gz` (Intel). It is the same server with the same tools and tunnels as `devspace.exe`, without a window: the settings are in `devspace.toml`. These packages are built and tested automatically on GitHub, but have had little use on real machines yet, so please report problems.

1. Download the package for your system and `SHA256SUMS` from [Releases](https://github.com/snakex21/devspace-go/releases), check it (`sha256sum -c SHA256SUMS --ignore-missing`, on macOS `shasum -a 256 -c SHA256SUMS --ignore-missing`) and unpack it: `tar -xzf devspace-linux-x64.tar.gz`.
2. `cd devspace-linux-x64` and, if your unpacking tool lost the mode, `chmod +x devspace`. On macOS the program is not notarized; if macOS refuses to open it, run `xattr -d com.apple.quarantine devspace` (only for a file whose sum you checked).
3. Run `./devspace`. On the first start it writes a commented `devspace.toml` to `~/.config/devspace/` on Linux (`$XDG_CONFIG_HOME/devspace` if set) or `~/Library/Application Support/DevSpace/` on macOS, with its state in `.devspace-state` next to it, and starts the server and the tunnel. For a portable setup, put a `devspace.toml` next to the program: then that folder is used. `--config FILE` picks another file.
4. Tunnel programs: install `ngrok` or `cloudflared` (in your `PATH`) or put them in a `tools` folder next to the program or next to `devspace.toml`; pinggy uses `ssh` (OpenSSH).
5. Edit `devspace.toml` (project folders under `[workspaces]`, the ngrok domain under `[tunnel.ngrok]`), then stop DevSpace with Ctrl+C and start it again. Copy the MCP server address from the box in the console into your AI app (see [Connecting](#connecting-chatgpt-claude-and-gemini)).

What is different from Windows:

- The `bash` tool runs your login shell `bash -l` (or `sh` if there is no bash); PowerShell 7 (`pwsh`) with `shell = 'powershell'`.
- Full access also blocks the keychains and keyrings (`~/Library/Keychains`, `~/.local/share/keyrings`), browser profiles and DevSpace's own settings folder. `devspace.toml` and the state files are readable only by you.
- When a command is stopped, everything it started is stopped with it, except programs that leave its session on purpose (daemons, `setsid`).
- No automatic updates: download the new package and replace the program.
- Starting with the system is not built in. If you want it, use a systemd user service on Linux (`~/.config/systemd/user/devspace.service` with `ExecStart=/path/to/devspace` and `Restart=on-failure`, then `systemctl --user enable --now devspace`) or a LaunchAgent with `KeepAlive` on macOS.

## Upgrading from DevSpace 2.x

**DevSpace 3.0.0 was for Windows only.** From 3.1, Linux and macOS have the console packages above (experimental); you can also keep using DevSpace 2.x there.

1. Close DevSpace 2.x.
2. Put `devspace-gui.exe` (and `devspace.exe` if you use the console) in the folder of your old DevSpace, or in a new folder, and double-click `devspace-gui.exe`.
3. **Paste the new address into your AI app.** DevSpace 2.x had no secret path, so the address in your AI app ends with `/mcp` and will no longer work through the tunnel. Copy the new **MCP server address** from the window (it ends with `/mcp/<secret>`) and replace the old address in your AI app: remove the old connector and add a new one with this address.

Your settings carry over: on its first start DevSpace 3 reads the old `.devspace\config.json` once (folders, port, access mode, tunnel, ngrok domain) and writes `devspace.toml`. The `tools` folder (`ngrok.exe`, `cloudflared.exe`) is used as before. If you use a permanent Cloudflare address, point it at the new tunnel port (see [Tunnels](#tunnels-and-their-order)).

## The window

**Overview** shows:

- the **MCP server address**: the public address with the secret path. It is hidden until you click **Show**; **Copy** copies it;
- the **Tunnel** in use and its state;
- the **Local address** (`http://127.0.0.1:7676/mcp`) and the settings file;
- **Start**, **Stop** and **Restart**, and **How to connect?**;
- the **Log**: one line for every tool call the AI makes (what, where, the result and the time), plus connection messages and errors. Filter it with All / Tools / Connection / Errors, or search it.

![How to connect](docs/img/en-help.png)

If another DevSpace already runs on the same port (for example the console version), the window says so and offers **Take over** or **View only**.

DevSpace can start with Windows (a shortcut in your Startup folder) and can live in the notification area. The tray icon shows the state, and its menu has Show, Copy address, Restart and Exit.

## Settings

![Settings](docs/img/en-settings-dark.png)

| Section | What you set |
|---|---|
| Local address | Listen address (`127.0.0.1` = only this computer, recommended) and port (default `7676`). |
| Folders | Project folders the AI may open; the first one is the default. **Access outside the project**: Whole computer (default), Listed folders, or Project only. |
| Appearance and language | 47 languages (or the Windows language), Light, Dark or System theme, how detailed the log is. |
| Start | Start the server and tunnel when the window opens (default on); start with Windows; keep the icon in the notification area. |
| Tunnel | The tunnel order, the ngrok domain and `ngrok.exe` path, a permanent Cloudflare address and its token, the secret path. |
| Updates | Check for updates, and whether to check on start (at most once a day). |
| Restore | **Restore default settings**: the current file is kept as `devspace.toml.bak-<date-time>`, and the secret path stays unless you ask for a new one. Each section also has its own **Restore defaults** link. |

Changes are saved with **Save**. Some of them (port, tunnel) apply after **Restart**; the window tells you when.

## Tunnels and their order

The AI app runs in the cloud, so it needs a public HTTPS address that leads to your computer. DevSpace tries the tunnels from the top of the list and uses the first one that works:

![Tunnel order](docs/img/en-tunnels-dark.png)

| Tunnel | Address | What it needs |
|---|---|---|
| Permanent Cloudflare address | Your own hostname, never changes | A domain on Cloudflare and a tunnel token from Cloudflare Zero Trust; `cloudflared.exe` in `tools`. In Cloudflare, set the tunnel's service to `http://127.0.0.1:7677` (the local port + 1). |
| **ngrok (recommended)** | Your free static domain, never changes | A free ngrok account, `ngrok.exe` in `tools`, the authtoken saved with `ngrok config add-authtoken`, and the domain in Settings. |
| Quick Cloudflare tunnel | Random, new at every start | `cloudflared.exe` in `tools`. No account. |
| pinggy | Random, new at every start | `ssh.exe` (built into Windows). No account; free sessions are time-limited. |

A stable address matters: with a random one you have to paste the new address into your AI app after every restart. That is why ngrok with a free static domain is the recommended choice. Untick a tunnel to skip it, use the arrows to change the order, or set `provider = 'off'` in `devspace.toml` to keep DevSpace local only.

When the tunnel drops (sleep, network change, the provider's limit), DevSpace notices it and connects again, falling back to the next tunnel if needed.

## Connecting ChatGPT, Claude and Gemini

Copy the **MCP server address** from the window. It looks like `https://name.ngrok-free.app/mcp/<secret>`. Add it to your AI app as a remote MCP server. DevSpace uses the Streamable HTTP transport and needs no sign-in (OAuth).

- **ChatGPT**: Settings → Apps & Connectors → Advanced → turn on Developer mode, then Create → paste the address → Authentication: none.
- **Claude** (claude.ai or the desktop app): Settings → Connectors → Add custom connector → paste the address.
- **Gemini**: the Gemini CLI connects to MCP servers (`"httpUrl"` in its `settings.json`). The Gemini web app had no custom connectors when this was written.

DevSpace has been tested with ChatGPT. Claude and Gemini follow the same MCP standard but have not been tested with DevSpace yet.

## What the AI can do

The AI opens one of your project folders as a workspace and then uses these tools:

| Tool | What it does |
|---|---|
| `open_workspace`, `open_default_workspace` | Open a project folder (and read its `AGENTS.md` / `CLAUDE.md`). |
| `read`, `write`, `edit` | Read files, write them, change parts of them. |
| `mkdir`, `move`, `ls` | Create folders, move or rename, list. |
| `grep`, `glob` | Search contents and file names. |
| `bash`, `bash_jobs` | Run commands (PowerShell by default; cmd, pwsh or bash if you choose), also long ones in the background, which you can stop from the window. |

## Security

- **The secret path.** The public address ends with `/mcp/<secret>`. Requests through the tunnel without it get `404`. It keeps strangers who find your tunnel address out. Treat the full address like a password. If it leaks, click **Generate new** in Settings and paste the new address into your AI app.
- **Full-disk access is the default.** With "Whole computer", the AI can read and write any folder on your drives, not only the open project. Credential stores (SSH keys, browser passwords and similar) and DevSpace's own settings are always blocked. To limit access, choose **Listed folders** or **Project only**. Every access outside the project is recorded in `.devspace-state\outside-access.log`. It also means the AI can change the programs DevSpace starts (for example `tools\ngrok.exe`) and run commands with your user rights, so use it only with AI apps and chats you trust.
- **Tunnel traffic has its own port.** Tunnels forward to a separate port on `127.0.0.1` (the local port + 1, `7677` by default). This port never moves on its own: if it is taken, DevSpace does not start and names the program that uses it. The window and the console show the tunnel port. Everything that arrives there counts as coming from the internet and needs the secret path, whatever its headers say. The local port answers only to programs on this computer; requests from tunnel programs, with forwarding headers or with a repeated `Host` header are refused or treated as remote.
- **DevSpace's own secrets are blocked.** `devspace.toml` and every copy of it (for example `devspace.toml.bak-...`), the `.devspace-state` folder and `cloudflare-tunnel.json` cannot be read or changed through the file tools, in any folder and in any access mode.
- **Turning the secret path off** with a tunnel set up asks for confirmation, and the window shows a red warning as long as it stays off.
- **Commands run as you.** The `bash` tool runs commands with your Windows account's rights. Only connect AI apps you trust, and watch the log.
- **Local only.** With `provider = 'off'`, nothing is reachable from outside; the server listens on `127.0.0.1`.

## Updates

**Settings → Updates → Check for updates** looks at this repository's [GitHub releases](https://github.com/snakex21/devspace-go/releases). With "Check when DevSpace starts (at most once a day)" on (the default), it looks at most once a day and only tells you; nothing is installed without your click.

**Download and install** downloads `devspace-gui.exe`, `devspace.exe` and `SHA256SUMS`, and checks both files against the sums. If a sum does not match, nothing changes. Then DevSpace closes, replaces its files, keeps the previous ones as `.old` and starts again. **What's new** shows the release notes. **Restore the previous version** brings the `.old` files back.

Your `devspace.toml` and the `.devspace-state` folder are not touched by an update. On Linux and macOS there is no automatic update: download the new package from Releases.

## Troubleshooting

| Problem | What to do |
|---|---|
| "Port 7676 is in use" | Another program uses the port. The window names it; pick another port in Settings, or close the other program. If it is another DevSpace, use Take over. |
| The tunnel does not start | Check the log (Connection filter). For ngrok: is `ngrok.exe` in `tools`, is the authtoken saved, is the domain right? DevSpace then tries the next tunnel. |
| The AI app cannot connect | Copy the address again (it must end with your secret path), check that the state is "Running", and that the tunnel shows "ngrok — working". With a random tunnel the address changes at every start. |
| Address changed after a restart | Use a stable tunnel: ngrok with a static domain, or a permanent Cloudflare address. |
| Settings went wrong | Settings → Restore → Restore default settings. The old file stays as `devspace.toml.bak-...`. |
| DevSpace crashed | It starts again by itself, and shows a short report next time. The full log is in `.devspace-state\logs`. |

## Building from source

DevSpace 3 is written in [Zig](https://ziglang.org) 0.15.2 and has no other dependencies.

```
zig.cmd build                          # zig-out\bin\devspace-gui.exe and devspace.exe
zig.cmd build test                     # unit tests
zig.cmd build -Doptimize=ReleaseSafe   # release build
zig build cross -Doptimize=ReleaseSafe # Linux and macOS packages (zig-out/cross/<os>-<arch>/devspace)
```

`zig.cmd` runs the pinned compiler from `tools\` (see [tools/TOOLCHAIN.md](tools/TOOLCHAIN.md)). The GUI and resilience tests are in `tests\`; [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md), [docs/DESIGN.md](docs/DESIGN.md) and [docs/RESILIENCE.md](docs/RESILIENCE.md) describe the design and the test results.

Versions before 3.0 were written in Go. That code is in the git history (tag or commit before the switch); DevSpace 3 reads its old `.devspace\config.json` once and writes `devspace.toml` from it.

See [NOTICE.md](NOTICE.md) for licences of bundled parts.
