# DevSpace

**让 ChatGPT、Claude 或其他 AI 应用在您自己的 Windows 电脑上的项目中工作。**

DevSpace 是一个适用于 Windows 的小型本地 MCP 服务器。您的 AI 应用通过公共隧道连接到它，然后就可以在您的本地文件夹中读取、搜索、编辑和运行代码。文件保留在您的电脑上，不会上传到任何额外的服务：DevSpace 只负责打开隧道并响应 AI 应用的请求。

![正在运行的 DevSpace 窗口](../docs/img/en-overview-dark.png)

[English](../README.md) · [Polski](pl.md) · [其他语言](../README.md)

## 目录

- [快速开始](#快速开始)
- [窗口](#窗口)
- [设置](#设置)
- [隧道及其顺序](#隧道及其顺序)
- [连接 ChatGPT、Claude 和 Gemini](#连接-chatgptclaude-和-gemini)
- [AI 能做什么](#ai-能做什么)
- [安全](#安全)
- [更新](#更新)
- [故障排除](#故障排除)
- [从源代码构建](#从源代码构建)

## 快速开始

1. 从 [Releases](https://github.com/snakex21/devspace-go/releases) 下载 `devspace-gui.exe`，并放入单独的文件夹，例如 `C:\DevSpace`。`devspace.exe` 是同一服务器的无窗口版本，供控制台使用。
2. 若要获得稳定的公共地址，请注册一个免费的 [ngrok](https://ngrok.com) 账户。将 `ngrok.exe` 放入 DevSpace 旁边的 `tools` 文件夹，运行一次 `ngrok config add-authtoken <您的令牌>`，然后从 ngrok 控制台复制您的免费静态域名（例如 `name.ngrok-free.app`）。
3. 双击 `devspace-gui.exe`。首次启动时，它会在其旁边写入一个带注释的 `devspace.toml`，并启动服务器和隧道。
4. 在 **设置** 中添加您的项目文件夹并粘贴 ngrok 域名，然后点击 **保存** 和 **重新启动**。
5. 点击 "MCP 服务器地址" 旁边的 **复制**，并将该地址添加到您的 AI 应用中（参见 [连接](#连接-chatgptclaude-和-gemini)）。

无需安装程序，也无需命令行。所有设置都在窗口和 `devspace.toml` 中，两者保持同步。

## 窗口

**概览** 显示：

- **MCP 服务器地址**：带有秘密路径的公共地址。点击 **显示** 之前它是隐藏的；**复制** 可复制它；
- 正在使用的 **隧道** 及其状态；
- **本地地址**（`http://127.0.0.1:7676/mcp`）和设置文件；
- **启动**、**停止** 和 **重新启动**，以及 **如何连接？**；
- **日志**：AI 每次工具调用对应一行（做了什么、在哪里、结果和时间），另外还有连接消息和错误。可用 全部 / 工具 / 连接 / 错误 过滤，或进行搜索。

![如何连接](../docs/img/en-help.png)

如果同一端口上已运行另一个 DevSpace（例如控制台版本），窗口会提示并提供 **接管** 或 **仅查看**。

DevSpace 可以随 Windows 启动（在您的“启动”文件夹中设置快捷方式），也可以驻留在通知区域。托盘图标显示状态，其菜单包含 显示、复制地址、重新启动 和 退出。

## 设置

![设置](../docs/img/en-settings-dark.png)

| 部分 | 您可以设置的内容 |
|---|---|
| 本地地址 | 监听地址（`127.0.0.1` = 仅本机，推荐）和端口（默认 `7676`）。 |
| 文件夹 | AI 可以打开的项目文件夹；第一个为默认。**项目之外的访问**：整台计算机（默认）、所列文件夹 或 仅项目。 |
| 外观与语言 | 48 种语言（或 Windows 语言）、浅色、深色 或 跟随系统 主题，日志的详细程度。 |
| 启动 | 窗口打开时启动服务器和隧道（默认开启）；随 Windows 启动；让图标保留在通知区域。 |
| 隧道 | 隧道顺序、ngrok 域名和 `ngrok.exe` 路径、永久 Cloudflare 地址及其令牌、秘密路径。 |
| 更新 | 检查更新，以及是否在启动时检查（每天最多一次）。 |
| 恢复 | **恢复默认设置**：当前文件会保存为 `devspace.toml.bak-<日期时间>`，除非您要求新的，否则秘密路径保持不变。每个部分还有自己的 **恢复默认** 链接。 |

更改通过 **保存** 保存。其中一些（端口、隧道）在 **重新启动** 后生效；窗口会告诉您。

## 隧道及其顺序

AI 应用运行在云端，因此需要一个通往您电脑的公共 HTTPS 地址。DevSpace 会从列表顶部开始尝试隧道，并使用第一个可用的隧道：

![隧道顺序](../docs/img/en-tunnels-dark.png)

| 隧道 | 地址 | 所需条件 |
|---|---|---|
| 永久 Cloudflare 地址 | 您自己的主机名，永不改变 | Cloudflare 上的域名，以及来自 Cloudflare Zero Trust 的隧道令牌；`tools` 中的 `cloudflared.exe`。 |
| **ngrok（推荐）** | 您的免费静态域名，永不改变 | 免费 ngrok 账户，`tools` 中的 `ngrok.exe`，通过 `ngrok config add-authtoken` 保存的 authtoken，以及 **设置** 中的域名。 |
| 快速 Cloudflare 隧道 | 随机，每次启动都会更换 | `tools` 中的 `cloudflared.exe`。无需账户。 |
| pinggy | 随机，每次启动都会更换 | `ssh.exe`（Windows 内置）。无需账户；免费会话有时间限制。 |

稳定的地址很重要：使用随机地址时，每次重启后都必须在 AI 应用中粘贴新地址。这就是推荐使用带免费静态域名的 ngrok 的原因。取消勾选即可跳过某个隧道，使用箭头调整顺序，或在 `devspace.toml` 中设置 `provider = 'off'`，使 DevSpace 仅在本地运行。

当隧道断开（休眠、网络变化、服务商限制）时，DevSpace 会察觉并重新连接，必要时切换到下一个隧道。

## 连接 ChatGPT、Claude 和 Gemini

从窗口复制 **MCP 服务器地址**。它看起来像 `https://name.ngrok-free.app/mcp/<secret>`。将其作为远程 MCP 服务器添加到您的 AI 应用中。DevSpace 使用 Streamable HTTP 传输，无需登录（OAuth）。

- **ChatGPT**：Settings → Apps & Connectors → Advanced → 开启 Developer mode，然后 Create → 粘贴地址 → Authentication: none。
- **Claude**（claude.ai 或桌面应用）：Settings → Connectors → Add custom connector → 粘贴地址。
- **Gemini**：Gemini CLI 可以连接 MCP 服务器（其 `settings.json` 中的 `"httpUrl"`）。撰写本文时，Gemini 网页应用还不支持自定义连接器。

DevSpace 已在 ChatGPT 上测试。Claude 和 Gemini 遵循相同的 MCP 标准，但尚未与 DevSpace 一起测试。

AI 应用中的菜单名称可能因版本和语言而异。

## AI 能做什么

AI 会打开您的一个项目文件夹作为工作区，然后使用以下工具：

| 工具 | 功能 |
|---|---|
| `open_workspace`、`open_default_workspace` | 打开项目文件夹（并读取其中的 `AGENTS.md` / `CLAUDE.md`）。 |
| `read`、`write`、`edit` | 读取文件、写入文件、修改文件的部分内容。 |
| `mkdir`、`move`、`ls` | 创建文件夹、移动或重命名、列出内容。 |
| `grep`、`glob` | 搜索内容和文件名。 |
| `bash`、`bash_jobs` | 运行命令（默认 PowerShell；若您选择，也可用 cmd、pwsh 或 bash），也可在后台运行较长的命令，并可在窗口中停止。 |

## 安全

- **秘密路径。** 公共地址以 `/mcp/<secret>` 结尾。通过隧道发送且不带该路径的请求会收到 `404`。这样可以防止找到隧道地址的陌生人进入。请将完整地址视为密码。如果泄露，请在 **设置** 中点击 **生成新的**，并将新地址粘贴到 AI 应用中。
- **默认可访问整个磁盘。** 在“整台计算机”模式下，AI 可以读写您驱动器上的任何文件夹，而不仅仅是打开的项目。凭据存储（SSH 密钥、浏览器密码等）和 DevSpace 自身的设置始终被阻止。若要限制访问，请选择 **所列文件夹** 或 **仅项目**。项目之外的每次访问都会记录在 `.devspace-state\outside-access.log` 中。
- **命令以您的身份运行。** `bash` 工具使用您的 Windows 账户权限运行命令。请只连接您信任的 AI 应用，并留意日志。
- **仅限本地。** 使用 `provider = 'off'` 时，外部无法访问任何内容；服务器监听 `127.0.0.1`。

## 更新

**设置 → 更新 → 检查更新** 会查看本仓库的 [GitHub 发布版本](https://github.com/snakex21/devspace-go/releases)。开启“DevSpace 启动时检查（每天最多一次）”（默认）后，它每天最多检查一次，且仅通知您；未经您点击，不会安装任何内容。

**下载并安装** 会下载 `devspace-gui.exe`、`devspace.exe` 和 `SHA256SUMS`，并用校验和检查这两个文件。若校验和不匹配，则不做任何更改。否则，DevSpace 会关闭、替换自身文件、将旧文件保留为 `.old`，然后重新启动。**新内容** 显示发布说明。**恢复到上一版本** 会恢复 `.old` 文件。

更新不会改动您的 `devspace.toml` 和 `.devspace-state` 文件夹。

## 故障排除

| 问题 | 解决方法 |
|---|---|
| "Port 7676 is in use" | 该端口正被其他程序占用。窗口会指出是哪个程序；在 **设置** 中选择其他端口，或关闭那个程序。如果是另一个 DevSpace，请使用 接管。 |
| 隧道无法启动 | 检查日志（连接 过滤器）。对于 ngrok：`tools` 中是否有 `ngrok.exe`，authtoken 是否已保存，域名是否正确？然后 DevSpace 会尝试下一个隧道。 |
| AI 应用无法连接 | 重新复制地址（必须以您的秘密路径结尾），检查状态是否为“运行中”，以及隧道是否显示“ngrok — 正在工作”。使用随机隧道时，每次启动地址都会改变。 |
| 重启后地址改变 | 使用稳定的隧道：带静态域名的 ngrok，或永久 Cloudflare 地址。 |
| 设置出错 | **设置** → **恢复** → **恢复默认设置**。旧文件会保留为 `devspace.toml.bak-...`。 |
| DevSpace 崩溃 | 它会自动重新启动，并在下次显示简短报告。完整日志位于 `.devspace-state\logs`。 |

## 从源代码构建

DevSpace 3 使用 [Zig](https://ziglang.org) 0.15.2 编写，没有其他依赖项。

```
zig.cmd build                          # zig-out\bin\devspace-gui.exe 和 devspace.exe
zig.cmd build test                     # 单元测试
zig.cmd build -Doptimize=ReleaseSafe   # 发布版构建
```

`zig.cmd` 会运行 `tools\` 中固定版本的编译器（参见 [tools/TOOLCHAIN.md](../tools/TOOLCHAIN.md)）。GUI 和弹性测试位于 `tests\`；[docs/DEVELOPMENT.md](../docs/DEVELOPMENT.md)、[docs/DESIGN.md](../docs/DESIGN.md) 和 [docs/RESILIENCE.md](../docs/RESILIENCE.md) 描述了设计与测试结果。

3.0 之前的版本使用 Go 编写。该代码保存在 git 历史中（切换前的标签或提交）；DevSpace 3 会读取一次旧的 `.devspace\config.json`，并据此写入 `devspace.toml`。

捆绑组件的许可证请参见 [NOTICE.md](../NOTICE.md)。
