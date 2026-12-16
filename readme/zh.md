# DevSpace

**让 ChatGPT、Claude 或其他 AI 应用在您自己的电脑上处理项目。**

DevSpace 是一个适用于 Windows（带窗口）以及 Linux 和 macOS（控制台程序，实验性）的小型本地 MCP 服务器。您的 AI 应用通过公共隧道连接到它，然后就能读取、搜索、编辑和运行本地文件夹中的代码。文件始终保存在您的电脑上，不会上传到任何额外的服务：DevSpace 只负责打开隧道并响应 AI 应用的请求。

![DevSpace 窗口，正在运行](../docs/img/en-overview-dark.png)

[English](../README.md) · [Polski](pl.md) · [其他语言](../README.md)

## 目录

- [快速开始](#快速开始)
- [Linux 和 macOS（实验性）](#linux-和-macos实验性)
- [从 DevSpace 2.x 升级](#从-devspace-2x-升级)
- [窗口](#窗口)
- [设置](#设置)
- [隧道及其顺序](#隧道及其顺序)
- [连接 ChatGPT、Claude 和 Gemini](#连接-chatgptclaude-和-gemini)
- [AI 可以做什么](#ai-可以做什么)
- [安全](#安全)
- [更新](#更新)
- [故障排除](#故障排除)
- [从源代码构建](#从源代码构建)

## 快速开始

1. 从 [Releases](https://github.com/snakex21/devspace-go/releases) 下载 `devspace-gui.exe`，放入其自己的文件夹，例如 `C:\DevSpace`。`devspace.exe` 是同一个服务器的无窗口版本，适用于控制台。
2. 如需稳定的公共地址，请注册一个免费的 [ngrok](https://ngrok.com) 账户。将 `ngrok.exe` 放入 DevSpace 旁边的 `tools` 文件夹，运行一次 `ngrok config add-authtoken <your token>`，然后从 ngrok 控制面板复制您的免费静态域名（例如 `name.ngrok-free.app`）。
3. 双击 `devspace-gui.exe`。首次启动时，它会在自身旁边写入一个带注释的 `devspace.toml`，并启动服务器和隧道。
4. 在 **设置** 中添加您的项目文件夹并粘贴 ngrok 域名，然后点击 **保存** 和 **重新启动**。
5. 点击“MCP 服务器地址”旁边的 **复制**，并将该地址添加到您的 AI 应用中（参见[连接](#连接-chatgptclaude-和-gemini)）。

无需安装程序，也无需命令行。所有设置都在窗口和 `devspace.toml` 中；两者始终保持同步。

## Linux 和 macOS（实验性）

自 3.1 起，每个版本还提供控制台安装包：`devspace-linux-x64.tar.gz`、`devspace-linux-arm64.tar.gz`、`devspace-macos-arm64.tar.gz`（Apple silicon）和 `devspace-macos-x64.tar.gz`（Intel）。它与 `devspace.exe` 是同一个服务器，具有相同的工具和隧道，只是没有窗口：设置保存在 `devspace.toml` 中。这些安装包在 GitHub 上自动构建和测试，但在真实机器上使用还很少，因此请报告遇到的问题。

1. 从 [Releases](https://github.com/snakex21/devspace-go/releases) 下载适用于您系统的安装包和 `SHA256SUMS`，进行校验（`sha256sum -c SHA256SUMS --ignore-missing`，macOS 上为 `shasum -a 256 -c SHA256SUMS --ignore-missing`），然后解压：`tar -xzf devspace-linux-x64.tar.gz`。
2. `cd devspace-linux-x64`；如果解压工具丢失了执行权限，则运行 `chmod +x devspace`。macOS 上该程序未经公证；如果 macOS 拒绝打开它，请运行 `xattr -d com.apple.quarantine devspace`（仅针对您已校验过校验和的文件）。
3. 运行 `./devspace`。首次启动时，它会在 Linux 上把带注释的 `devspace.toml` 写入 `~/.config/devspace/`（若设置了 `$XDG_CONFIG_HOME` 则写入 `$XDG_CONFIG_HOME/devspace`），在 macOS 上写入 `~/Library/Application Support/DevSpace/`，状态保存在旁边的 `.devspace-state` 中，并启动服务器和隧道。若需便携式设置，请将 `devspace.toml` 放在程序旁边：此时将使用该文件夹。`--config FILE` 可指定其他文件。
4. 隧道程序：安装 `ngrok` 或 `cloudflared`（放在您的 `PATH` 中），或将它们放入程序旁边或 `devspace.toml` 旁边的 `tools` 文件夹；pinggy 使用 `ssh`（OpenSSH）。
5. 编辑 `devspace.toml`（项目文件夹位于 `[workspaces]` 下，ngrok 域名位于 `[tunnel.ngrok]` 下），然后按 Ctrl+C 停止 DevSpace 并重新启动。将控制台中方框内的 MCP 服务器地址复制到您的 AI 应用中（参见[连接](#连接-chatgptclaude-和-gemini)）。

与 Windows 的区别：

- `bash` 工具运行您的登录 shell `bash -l`（若没有 bash 则为 `sh`）；设置 `shell = 'powershell'` 时运行 PowerShell 7（`pwsh`）。
- 完全访问还会阻止钥匙串和密钥环（`~/Library/Keychains`、`~/.local/share/keyrings`）、浏览器配置文件以及 DevSpace 自身的设置文件夹。`devspace.toml` 和状态文件仅您本人可读。
- 停止某个命令时，它启动的所有进程也会一并停止，但有意脱离其会话的程序（守护进程、`setsid`）除外。
- 没有自动更新：下载新安装包并替换程序。
- 不内置随系统启动功能。如需此功能，在 Linux 上可使用 systemd 用户服务（`~/.config/systemd/user/devspace.service`，包含 `ExecStart=/path/to/devspace` 和 `Restart=on-failure`，然后执行 `systemctl --user enable --now devspace`），在 macOS 上可使用带 `KeepAlive` 的 LaunchAgent。

## 从 DevSpace 2.x 升级

**DevSpace 3.0.0 仅适用于 Windows。** 从 3.1 起，Linux 和 macOS 有上面的控制台安装包（实验性）；在这些系统上您也可以继续使用 DevSpace 2.x。

1. 关闭 DevSpace 2.x。
2. 将 `devspace-gui.exe`（如果您使用控制台，还有 `devspace.exe`）放入旧 DevSpace 的文件夹或新文件夹，然后双击 `devspace-gui.exe`。
3. **将新地址粘贴到您的 AI 应用中。** DevSpace 2.x 没有秘密路径，因此您 AI 应用中的地址以 `/mcp` 结尾，通过隧道将无法再使用。请从窗口复制新的 **MCP 服务器地址**（它以 `/mcp/<secret>` 结尾），并在 AI 应用中替换旧地址：移除旧连接器，并用此地址添加新连接器。

您的设置会自动迁移：DevSpace 3 首次启动时会读取一次旧的 `.devspace\config.json`（文件夹、端口、访问模式、隧道、ngrok 域名）并写入 `devspace.toml`。`tools` 文件夹（`ngrok.exe`、`cloudflared.exe`）照常使用。如果您使用永久 Cloudflare 地址，请将其指向新的隧道端口（参见[隧道](#隧道及其顺序)）。

## 窗口

**概览** 显示：

- **MCP 服务器地址**：带秘密路径的公共地址。在您点击 **显示** 之前它是隐藏的；**复制** 会复制它；
- 正在使用的 **隧道** 及其状态；
- **本地地址**（`http://127.0.0.1:7676/mcp`）和设置文件；
- **启动**、**停止** 和 **重新启动**，以及 **如何连接？**；
- **日志**：AI 每次工具调用对应一行（做了什么、在哪里、结果和时间），以及连接消息和错误。可用 全部 / 工具 / 连接 / 错误 过滤，或搜索其中内容。

![如何连接](../docs/img/en-help.png)

如果同一端口上已经运行另一个 DevSpace（例如控制台版本），窗口会提示并提供 **接管** 或 **仅查看**。

DevSpace 可以随 Windows 一起启动（在“启动”文件夹中放置快捷方式），也可以常驻通知区域。托盘图标显示状态，其菜单包括 显示、复制地址、重新启动 和 退出。

## 设置

![设置](../docs/img/en-settings-dark.png)

| 部分 | 您设置的内容 |
|---|---|
| 本地地址 | 监听地址（`127.0.0.1` = 仅本机，推荐）和端口（默认 `7676`）。 |
| 文件夹 | AI 可以打开的项目文件夹；第一个为默认。**项目之外的访问**：整台计算机（默认）、所列文件夹 或 仅项目。 |
| 外观与语言 | 47 种语言（或 Windows 语言）、浅色、深色 或 跟随系统 主题，以及日志的详细程度。 |
| 启动 | 窗口打开时启动服务器和隧道（默认开启）；随 Windows 启动；将图标保留在通知区域。 |
| 隧道 | 隧道顺序、ngrok 域名和 `ngrok.exe` 路径、永久 Cloudflare 地址及其令牌、秘密路径。 |
| 更新 | 检查更新，以及是否在启动时检查（每天最多一次）。 |
| 恢复 | **恢复默认设置**：当前文件会保存为 `devspace.toml.bak-<date-time>`，除非您要求新的秘密路径，否则它会保持不变。每个部分还有自己的 **恢复默认** 链接。 |

更改通过 **保存** 保存。其中一些（端口、隧道）在 **重新启动** 后生效；窗口会告诉您。

## 隧道及其顺序

AI 应用运行在云端，因此它需要一个指向您电脑的公共 HTTPS 地址。DevSpace 会从列表顶部开始尝试隧道，并使用第一个可用的隧道：

![隧道顺序](../docs/img/en-tunnels-dark.png)

| 隧道 | 地址 | 所需条件 |
|---|---|---|
| 永久 Cloudflare 地址 | 您自己的主机名，永不改变 | Cloudflare 上的域名，以及来自 Cloudflare Zero Trust 的隧道令牌；`tools` 中的 `cloudflared.exe`。在 Cloudflare 中，将隧道的服务设置为 `http://127.0.0.1:7677`（本地端口 + 1）。 |
| **ngrok（推荐）** | 您的免费静态域名，永不改变 | 免费的 ngrok 账户，`tools` 中的 `ngrok.exe`，用 `ngrok config add-authtoken` 保存的 authtoken，以及 设置 中的域名。 |
| 快速 Cloudflare 隧道 | 随机，每次启动都会更换 | `tools` 中的 `cloudflared.exe`。无需账户。 |
| pinggy | 随机，每次启动都会更换 | `ssh.exe`（Windows 内置）。无需账户；免费会话有时间限制。 |

稳定的地址很重要：使用随机地址时，每次重启后都必须将新地址粘贴到 AI 应用中。因此推荐使用带免费静态域名的 ngrok。取消勾选某个隧道即可跳过它，使用箭头调整顺序，或在 `devspace.toml` 中设置 `provider = 'off'`，使 DevSpace 仅在本地运行。

当隧道断开（休眠、网络变化、提供商的限制）时，DevSpace 会察觉并重新连接，必要时切换到下一个隧道。

## 连接 ChatGPT、Claude 和 Gemini

从窗口复制 **MCP 服务器地址**。它看起来像 `https://name.ngrok-free.app/mcp/<secret>`。将它作为远程 MCP 服务器添加到您的 AI 应用中。DevSpace 使用 Streamable HTTP 传输，无需登录（OAuth）。

- **ChatGPT**：Settings → Apps & Connectors → Advanced → 开启 Developer mode，然后 Create → 粘贴地址 → Authentication: none。
- **Claude**（claude.ai 或桌面应用）：Settings → Connectors → Add custom connector → 粘贴地址。
- **Gemini**：Gemini CLI 可连接 MCP 服务器（在其 `settings.json` 中使用 `"httpUrl"`）。撰写本文时，Gemini 网页应用还不支持自定义连接器。

DevSpace 已在 ChatGPT 中测试。Claude 和 Gemini 遵循相同的 MCP 标准，但尚未与 DevSpace 一起测试。

AI 应用中的菜单名称可能因版本和语言而异。

## AI 可以做什么

AI 会将一个项目文件夹作为工作区打开，然后使用以下工具：

| 工具 | 功能 |
|---|---|
| `open_workspace`、`open_default_workspace` | 打开一个项目文件夹（并读取其中的 `AGENTS.md` / `CLAUDE.md`）。 |
| `read`、`write`、`edit` | 读取文件、写入文件、修改文件的部分内容。 |
| `mkdir`、`move`、`ls` | 创建文件夹、移动或重命名、列出内容。 |
| `grep`、`glob` | 搜索内容和文件名。 |
| `bash`、`bash_jobs` | 运行命令（默认 PowerShell；您可选择 cmd、pwsh 或 bash），也可在后台运行较长的命令，并可在窗口中停止。 |

## 安全

- **秘密路径。** 公共地址以 `/mcp/<secret>` 结尾。通过隧道发送且不含该路径的请求会收到 `404`。这可以阻止发现隧道地址的陌生人。请将完整地址视为密码。如果它泄露，请在 设置 中点击 **生成新的**，并将新地址粘贴到 AI 应用中。
- **默认拥有整个磁盘的访问权限。** 在“整台计算机”模式下，AI 可以读写您驱动器上的任何文件夹，而不仅限于打开的项目。凭据存储（SSH 密钥、浏览器密码等）和 DevSpace 自身的设置始终被阻止。要限制访问，请选择 **所列文件夹** 或 **仅项目**。项目之外的每次访问都会记录在 `.devspace-state\outside-access.log` 中。这也意味着 AI 可以更改 DevSpace 启动的程序（例如 `tools\ngrok.exe`），并以您的用户权限运行命令，因此请仅与您信任的 AI 应用和聊天一起使用。
- **隧道流量有自己的端口。** 隧道会转发到 `127.0.0.1` 上的独立端口（本地端口 + 1，默认 `7677`）。到达该端口的所有内容都被视为来自互联网，无论其标头如何，都需要秘密路径。本地端口只响应本机上的程序；来自隧道程序的请求如果带有转发标头或重复的 `Host` 标头，将被拒绝或视为远程请求。 该端口不会自行更改：如果已被占用，DevSpace 将无法启动，并会指出正在使用它的程序。窗口和控制台会显示隧道端口。
- **DevSpace 自身的机密受到保护。** `devspace.toml` 及其所有副本（例如 `devspace.toml.bak-...`）、`.devspace-state` 文件夹和 `cloudflare-tunnel.json` 无法通过文件工具读取或更改，无论位于哪个文件夹，也无论处于哪种访问模式。
- **在已设置隧道的情况下关闭秘密路径**需要确认，只要它保持关闭，窗口就会显示红色警告。
- **命令以您的身份运行。** `bash` 工具会使用您的 Windows 账户权限运行命令。请只连接您信任的 AI 应用，并留意日志。
- **仅限本地。** 使用 `provider = 'off'` 时，外部无法访问任何内容；服务器仅监听 `127.0.0.1`。

## 更新

**设置 → 更新 → 检查更新** 会查看本仓库的 [GitHub 发布版本](https://github.com/snakex21/devspace-go/releases)。开启“DevSpace 启动时检查（每天最多一次）”（默认）后，它每天最多检查一次，且仅作提示；未经您点击，不会安装任何内容。

**下载并安装** 会下载 `devspace-gui.exe`、`devspace.exe` 和 `SHA256SUMS`，并用校验和检查这两个文件。如果校验和不匹配，则不会有任何更改。随后 DevSpace 关闭、替换其文件、将旧文件保留为 `.old` 并重新启动。**新内容** 显示发布说明。**恢复到上一版本** 恢复 `.old` 文件。

您的 `devspace.toml` 和 `.devspace-state` 文件夹不会因更新而被改动。在 Linux 和 macOS 上没有自动更新：请从 Releases 下载新安装包。

## 故障排除

| 问题 | 解决方法 |
|---|---|
| “Port 7676 is in use” | 另一个程序正在使用该端口。窗口会指明是哪个程序；在 设置 中选择其他端口，或关闭该程序。如果是另一个 DevSpace，请使用 接管。 |
| 隧道无法启动 | 检查日志（连接 过滤器）。对于 ngrok：`tools` 中是否有 `ngrok.exe`，authtoken 是否已保存，域名是否正确？然后 DevSpace 会尝试下一个隧道。 |
| AI 应用无法连接 | 重新复制地址（必须以您的秘密路径结尾），确认状态为“运行中”，并且隧道显示“ngrok — 正在工作”。使用随机隧道时，每次启动地址都会改变。 |
| 重启后地址改变 | 使用稳定的隧道：带静态域名的 ngrok，或永久 Cloudflare 地址。 |
| 设置出错 | 设置 → 恢复 → 恢复默认设置。旧文件会保留为 `devspace.toml.bak-...`。 |
| DevSpace 崩溃 | 它会自动重新启动，并在下次显示一份简短报告。完整日志位于 `.devspace-state\logs`。 |

## 从源代码构建

DevSpace 3 使用 [Zig](https://ziglang.org) 0.15.2 编写，没有其他依赖项。

```
zig.cmd build                          # zig-out\bin\devspace-gui.exe and devspace.exe
zig.cmd build test                     # unit tests
zig.cmd build -Doptimize=ReleaseSafe   # release build
zig build cross -Doptimize=ReleaseSafe # Linux and macOS packages (zig-out/cross/<os>-<arch>/devspace)
```

`zig.cmd` 会运行 `tools\` 中固定版本的编译器（参见 [tools/TOOLCHAIN.md](../tools/TOOLCHAIN.md)）。GUI 和弹性测试位于 `tests\` 中；[docs/DEVELOPMENT.md](../docs/DEVELOPMENT.md)、[docs/DESIGN.md](../docs/DESIGN.md) 和 [docs/RESILIENCE.md](../docs/RESILIENCE.md) 描述了设计和测试结果。

3.0 之前的版本使用 Go 编写。该代码保存在 git 历史中（切换前的标签或提交）；DevSpace 3 会读取一次旧的 `.devspace\config.json`，并从中写入 `devspace.toml`。

有关所含组件的许可证，请参阅 [NOTICE.md](../NOTICE.md)。
