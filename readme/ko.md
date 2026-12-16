# DevSpace

**ChatGPT, Claude 또는 다른 AI 앱이 사용자의 컴퓨터에 있는 프로젝트에서 작업하도록 하세요.**

DevSpace는 Windows용(창이 있는)과 Linux 및 macOS용(콘솔 프로그램, 실험적) 작은 로컬 MCP 서버입니다. AI 앱은 공개 터널을 통해 이 서버에 연결한 뒤 로컬 폴더의 코드를 읽고, 검색하고, 편집하고, 실행할 수 있습니다. 파일은 사용자의 컴퓨터에 그대로 남으며 추가 서비스로 업로드되는 것은 없습니다. DevSpace는 터널을 열고 AI 앱의 요청에 응답할 뿐입니다.

![실행 중인 DevSpace 창](../docs/img/en-overview-dark.png)

[English](../README.md) · [Polski](pl.md) · [다른 언어](../README.md)

## 목차

- [빠른 시작](#빠른-시작)
- [Linux 및 macOS (실험적)](#linux-및-macos-실험적)
- [DevSpace 2.x에서 업그레이드](#devspace-2x에서-업그레이드)
- [창](#창)
- [설정](#설정)
- [터널과 그 순서](#터널과-그-순서)
- [ChatGPT, Claude, Gemini 연결](#chatgpt-claude-gemini-연결)
- [AI가 할 수 있는 일](#ai가-할-수-있는-일)
- [보안](#보안)
- [업데이트](#업데이트)
- [문제 해결](#문제-해결)
- [소스에서 빌드하기](#소스에서-빌드하기)

## 빠른 시작

1. [Releases](https://github.com/snakex21/devspace-go/releases)에서 `devspace-gui.exe`를 내려받아 별도의 폴더(예: `C:\DevSpace`)에 넣습니다. `devspace.exe`는 창 없이 실행되는 같은 서버이며 콘솔용입니다.
2. 고정된 공개 주소를 원한다면 [ngrok](https://ngrok.com)에서 무료 계정을 만듭니다. `ngrok.exe`를 DevSpace 옆의 `tools` 폴더에 넣고, `ngrok config add-authtoken <your token>`을 한 번 실행한 뒤, ngrok 대시보드에서 무료 고정 도메인(예: `name.ngrok-free.app`)을 복사합니다.
3. `devspace-gui.exe`를 더블 클릭합니다. 처음 실행하면 옆에 주석이 달린 `devspace.toml`을 만들고 서버와 터널을 시작합니다.
4. **설정**에서 프로젝트 폴더를 추가하고 ngrok 도메인을 붙여넣은 다음, **저장**와 **다시 시작**를 클릭합니다.
5. "MCP 서버 주소" 옆의 **복사**를 클릭하고 그 주소를 AI 앱에 추가합니다([연결](#chatgpt-claude-gemini-연결) 참조).

설치 프로그램이나 명령줄은 필요하지 않습니다. 모든 설정은 창과 `devspace.toml`에 있으며, 둘은 항상 동기화됩니다.

## Linux 및 macOS (실험적)

3.1부터 모든 릴리스에는 콘솔 패키지도 포함됩니다: `devspace-linux-x64.tar.gz`, `devspace-linux-arm64.tar.gz`, `devspace-macos-arm64.tar.gz`(Apple 실리콘)와 `devspace-macos-x64.tar.gz`(Intel). `devspace.exe`와 같은 도구와 터널을 쓰는 같은 서버이지만 창은 없습니다. 설정은 `devspace.toml`에 있습니다. 이 패키지는 GitHub에서 자동으로 빌드되고 테스트되지만, 실제 컴퓨터에서는 아직 많이 사용되지 않았으므로 문제가 있으면 알려 주세요.

1. 시스템에 맞는 패키지와 `SHA256SUMS`를 [Releases](https://github.com/snakex21/devspace-go/releases)에서 내려받아 체크섬을 확인하고(`sha256sum -c SHA256SUMS --ignore-missing`, macOS에서는 `shasum -a 256 -c SHA256SUMS --ignore-missing`) 압축을 풉니다: `tar -xzf devspace-linux-x64.tar.gz`.
2. `cd devspace-linux-x64`를 실행하고, 압축 해제 도구가 실행 권한을 잃었다면 `chmod +x devspace`를 실행합니다. macOS에서는 프로그램이 공증(notarization)을 받지 않았습니다. macOS가 열기를 거부하면 `xattr -d com.apple.quarantine devspace`를 실행하세요(체크섬을 확인한 파일에 대해서만).
3. `./devspace`를 실행합니다. 처음 시작할 때 Linux에서는 `~/.config/devspace/`(`$XDG_CONFIG_HOME`이 설정되어 있으면 `$XDG_CONFIG_HOME/devspace`), macOS에서는 `~/Library/Application Support/DevSpace/`에 주석이 달린 `devspace.toml`을 만들고, 상태는 그 옆의 `.devspace-state`에 저장한 뒤 서버와 터널을 시작합니다. 휴대용으로 쓰려면 프로그램 옆에 `devspace.toml`을 두세요. 그러면 그 폴더가 사용됩니다. `--config FILE`은 다른 파일을 선택합니다.
4. 터널 프로그램: `ngrok` 또는 `cloudflared`를 설치하거나(`PATH`에 등록), 프로그램 옆이나 `devspace.toml` 옆의 `tools` 폴더에 넣으세요. pinggy는 `ssh`(OpenSSH)를 사용합니다.
5. `devspace.toml`을 편집합니다(프로젝트 폴더는 `[workspaces]` 아래, ngrok 도메인은 `[tunnel.ngrok]` 아래). 그다음 Ctrl+C로 DevSpace를 멈추고 다시 시작합니다. 콘솔의 박스에 표시된 MCP 서버 주소를 AI 앱에 복사합니다([연결](#chatgpt-claude-gemini-연결) 참조).

Windows와 다른 점:

- `bash` 도구는 로그인 셸 `bash -l`을 실행합니다(bash가 없으면 `sh`). `shell = 'powershell'`이면 PowerShell 7(`pwsh`)을 사용합니다.
- 전체 디스크 접근 모드에서도 키체인과 키링(`~/Library/Keychains`, `~/.local/share/keyrings`), 브라우저 프로필, DevSpace 자체 설정 폴더는 차단됩니다. `devspace.toml`과 상태 파일은 사용자만 읽을 수 있습니다.
- 명령이 중지되면 그 명령이 시작한 모든 것도 함께 중지되며, 세션을 의도적으로 떠나는 프로그램(데몬, `setsid`)만 예외입니다.
- 자동 업데이트가 없습니다. 새 패키지를 내려받아 프로그램을 교체하세요.
- 시스템 시작 시 자동 실행은 내장되어 있지 않습니다. 원하면 Linux에서는 systemd 사용자 서비스(`~/.config/systemd/user/devspace.service`에 `ExecStart=/path/to/devspace`와 `Restart=on-failure`를 넣고 `systemctl --user enable --now devspace`), macOS에서는 `KeepAlive`가 있는 LaunchAgent를 사용하세요.

## DevSpace 2.x에서 업그레이드

**DevSpace 3.0.0는 Windows 전용이었습니다.** 3.1부터 Linux와 macOS에는 위에서 설명한 콘솔 패키지가 있으며(실험적), 그 시스템에서는 DevSpace 2.x를 계속 사용할 수도 있습니다.

1. DevSpace 2.x를 닫습니다.
2. `devspace-gui.exe`(콘솔을 쓴다면 `devspace.exe`도)를 기존 DevSpace 폴더나 새 폴더에 넣고 `devspace-gui.exe`를 더블 클릭합니다.
3. **AI 앱에 새 주소를 붙여넣습니다.** DevSpace 2.x에는 비밀 경로가 없었기 때문에 AI 앱의 주소는 `/mcp`로 끝나며, 터널을 통해서는 더 이상 작동하지 않습니다. 창에서 새 **MCP 서버 주소**를 복사하고(`/mcp/<secret>`로 끝납니다), AI 앱의 기존 주소를 바꿉니다. 이전 커넥터를 제거하고 이 주소로 새 커넥터를 추가하세요.

설정은 그대로 옮겨집니다. DevSpace 3는 처음 시작할 때 기존 `.devspace\config.json`을 한 번 읽어(폴더, 포트, 접근 모드, 터널, ngrok 도메인) `devspace.toml`을 작성합니다. `tools` 폴더(`ngrok.exe`, `cloudflared.exe`)는 이전과 같이 사용됩니다. 고정 Cloudflare 주소를 사용한다면 새 터널 포트로 연결하세요([터널](#터널과-그-순서) 참조).

## 창

**개요**에는 다음이 표시됩니다.

- **MCP 서버 주소**: 비밀 경로가 포함된 공개 주소. **표시**를 클릭하기 전까지 숨겨져 있으며, **복사**로 복사할 수 있습니다.
- 사용 중인 **터널**과 그 상태.
- **로컬 주소**(`http://127.0.0.1:7676/mcp`)과 설정 파일.
- **시작**, **중지**, **다시 시작** 그리고 **연결 방법은?**.
- **로그**: AI가 수행한 도구 호출마다 한 줄씩(무엇을, 어디서, 결과와 시간), 그리고 연결 메시지와 오류. 전체 / 도구 / 연결 / 오류로 필터링하거나 검색할 수 있습니다.

![연결 방법](../docs/img/en-help.png)

같은 포트에서 다른 DevSpace(예: 콘솔 버전)가 이미 실행 중이면 창이 이를 알려 주고 **가져오기** 또는 **보기 전용**를 제안합니다.

DevSpace는 Windows와 함께 시작할 수 있고(시작 프로그램 폴더의 바로 가기), 알림 영역에 상주할 수도 있습니다. 트레이 아이콘은 상태를 보여 주며, 메뉴에는 표시, 주소 복사, 다시 시작, 종료가 있습니다.

## 설정

![설정](../docs/img/en-settings-dark.png)

| 섹션 | 설정 내용 |
|---|---|
| 로컬 주소 | 수신 주소(`127.0.0.1` = 이 컴퓨터만, 권장)와 포트(기본값 `7676`). |
| 폴더 | AI가 열 수 있는 프로젝트 폴더. 첫 번째 폴더가 기본값입니다. **프로젝트 외부 액세스**: 컴퓨터 전체(기본값), 나열된 폴더 또는 프로젝트만. |
| 모양 및 언어 | 47개 언어(또는 Windows 언어), 밝게, 어둡게 또는 시스템 테마, 로그의 상세 수준. |
| 시작 | 창을 열 때 서버와 터널 시작(기본값: 켜짐). Windows와 함께 시작. 아이콘을 알림 영역에 유지. |
| 터널 | 터널 순서, ngrok 도메인과 `ngrok.exe` 경로, 고정 Cloudflare 주소와 그 토큰, 비밀 경로. |
| 업데이트 | 업데이트 확인, 그리고 시작할 때 확인할지 여부(하루에 최대 한 번). |
| 복원 | **기본 설정 복원**: 현재 파일은 `devspace.toml.bak-<날짜-시간>`으로 보관되며, 새 경로를 요청하지 않는 한 비밀 경로는 유지됩니다. 각 섹션에는 개별 **기본값 복원** 링크도 있습니다. |

변경 사항은 **저장**로 저장됩니다. 일부 설정(포트, 터널)은 **다시 시작** 후에 적용되며, 창에서 알려 줍니다.

## 터널과 그 순서

AI 앱은 클라우드에서 실행되므로 사용자의 컴퓨터로 연결되는 공개 HTTPS 주소가 필요합니다. DevSpace는 목록 맨 위부터 터널을 시도하여 처음 작동하는 것을 사용합니다.

![터널 순서](../docs/img/en-tunnels-dark.png)

| 터널 | 주소 | 필요한 것 |
|---|---|---|
| 고정 Cloudflare 주소 | 자신의 호스트 이름, 변경되지 않음 | Cloudflare의 도메인과 Cloudflare Zero Trust의 터널 토큰, `tools`에 `cloudflared.exe`. Cloudflare에서 터널 서비스를 `http://127.0.0.1:7677`(로컬 포트 + 1)로 설정합니다. |
| **ngrok(권장)** | 무료 고정 도메인, 변경되지 않음 | 무료 ngrok 계정, `tools`의 `ngrok.exe`, `ngrok config add-authtoken`으로 저장한 authtoken, 설정의 도메인. |
| 빠른 Cloudflare 터널 | 무작위, 시작할 때마다 새로 생성 | `tools`의 `cloudflared.exe`. 계정 불필요. |
| pinggy | 무작위, 시작할 때마다 새로 생성 | `ssh.exe`(Windows에 내장). 계정 불필요. 무료 세션은 시간이 제한됩니다. |

안정적인 주소가 중요합니다. 무작위 주소를 사용하면 재시작할 때마다 AI 앱에 새 주소를 다시 붙여넣어야 합니다. 그래서 무료 고정 도메인을 가진 ngrok을 권장합니다. 터널을 건너뛰려면 체크를 해제하고, 화살표로 순서를 바꿀 수 있으며, `devspace.toml`에서 `provider = 'off'`를 설정하면 DevSpace는 로컬에서만 실행됩니다.

터널이 끊어지면(절전, 네트워크 변경, 제공업체 제한 등) DevSpace가 이를 감지하고 다시 연결하며, 필요하면 다음 터널로 넘어갑니다.

## ChatGPT, Claude, Gemini 연결

창에서 **MCP 서버 주소**를 복사합니다. 모양은 `https://name.ngrok-free.app/mcp/<secret>`와 같습니다. 이를 AI 앱에 원격 MCP 서버로 추가합니다. DevSpace는 Streamable HTTP 전송을 사용하며 로그인(OAuth)이 필요하지 않습니다.

- **ChatGPT**: Settings → Apps & Connectors → Advanced → Developer mode 켜기, 그다음 Create → 주소 붙여넣기 → Authentication: none.
- **Claude**(claude.ai 또는 데스크톱 앱): Settings → Connectors → Add custom connector → 주소 붙여넣기.
- **Gemini**: Gemini CLI는 MCP 서버에 연결합니다(`settings.json`의 `"httpUrl"`). 이 문서를 작성할 당시 Gemini 웹 앱에는 사용자 지정 커넥터가 없었습니다.

AI 앱의 메뉴 이름은 버전과 언어에 따라 다를 수 있습니다.

DevSpace는 ChatGPT로 테스트되었습니다. Claude와 Gemini는 같은 MCP 표준을 따르지만 아직 DevSpace로 테스트되지 않았습니다.

## AI가 할 수 있는 일

AI는 프로젝트 폴더 중 하나를 작업 공간으로 열고 다음 도구를 사용합니다.

| 도구 | 기능 |
|---|---|
| `open_workspace`, `open_default_workspace` | 프로젝트 폴더를 엽니다(그리고 `AGENTS.md` / `CLAUDE.md`를 읽습니다). |
| `read`, `write`, `edit` | 파일을 읽고, 쓰고, 일부를 변경합니다. |
| `mkdir`, `move`, `ls` | 폴더를 만들고, 이동하거나 이름을 바꾸고, 목록을 표시합니다. |
| `grep`, `glob` | 내용과 파일 이름을 검색합니다. |
| `bash`, `bash_jobs` | 명령을 실행합니다(기본값은 PowerShell이며, cmd, pwsh 또는 bash를 선택할 수 있음). 긴 명령도 백그라운드에서 실행할 수 있고, 창에서 중지할 수 있습니다. |

## 보안

- **비밀 경로.** 공개 주소는 `/mcp/<secret>`로 끝납니다. 이것이 없는 터널 요청은 `404`를 받습니다. 터널 주소를 알아낸 낯선 사람이 접근하지 못하도록 막아 줍니다. 전체 주소를 비밀번호처럼 취급하세요. 유출되면 설정에서 **새로 생성**를 클릭하고 새 주소를 AI 앱에 붙여넣으세요.
- **전체 디스크 접근이 기본값입니다.** "컴퓨터 전체" 모드에서 AI는 열린 프로젝트뿐 아니라 드라이브의 어떤 폴더든 읽고 쓸 수 있습니다. 자격 증명 저장소(SSH 키, 브라우저 비밀번호 등)와 DevSpace 자체의 설정은 항상 차단됩니다. 접근을 제한하려면 **나열된 폴더** 또는 **프로젝트만**를 선택하세요. 프로젝트 밖의 모든 접근은 `.devspace-state\outside-access.log`에 기록됩니다. 이는 또한 AI가 DevSpace가 시작하는 프로그램(예: `tools\ngrok.exe`)을 바꾸고 사용자 권한으로 명령을 실행할 수 있다는 뜻이므로, 신뢰하는 AI 앱과 대화에서만 사용하세요.
- **터널 트래픽은 고유 포트를 사용합니다.** 터널은 `127.0.0.1`의 별도 포트(로컬 포트 + 1, 기본값 `7677`)로 전달됩니다. 그곳에 도착하는 모든 것은 인터넷에서 온 것으로 간주되며, 헤더 내용과 관계없이 비밀 경로가 필요합니다. 로컬 포트는 이 컴퓨터의 프로그램에만 응답합니다. 전달 헤더가 있거나 `Host` 헤더가 반복되는 터널 프로그램의 요청은 거부되거나 원격 요청으로 처리됩니다. 이 포트는 스스로 바뀌지 않습니다. 이미 사용 중이면 DevSpace가 시작되지 않고 해당 포트를 쓰는 프로그램의 이름을 알려 줍니다. 창과 콘솔에 터널 포트가 표시됩니다.
- **DevSpace 자체의 비밀은 보호됩니다.** `devspace.toml`과 그 모든 사본(예: `devspace.toml.bak-...`), `.devspace-state` 폴더, `cloudflare-tunnel.json`은 어떤 폴더에서든, 어떤 접근 모드에서든 파일 도구로 읽거나 변경할 수 없습니다.
- **비밀 경로를 끄려면**(터널이 설정된 경우) 확인이 필요하며, 꺼져 있는 동안 창에 빨간 경고가 표시됩니다.
- **명령은 사용자의 권한으로 실행됩니다.** `bash` 도구는 Windows 계정 권한으로 명령을 실행합니다. 신뢰하는 AI 앱만 연결하고 로그를 살펴보세요.
- **로컬 전용.** `provider = 'off'`이면 외부에서 아무것도 접근할 수 없으며, 서버는 `127.0.0.1`에서 수신합니다.

## 업데이트

**설정 → 업데이트 → 업데이트 확인**는 이 저장소의 [GitHub 릴리스](https://github.com/snakex21/devspace-go/releases)를 확인합니다. "DevSpace 시작 시 확인 (하루에 최대 한 번)"가 켜져 있으면(기본값) 하루에 최대 한 번 확인하고 알려 주기만 합니다. 사용자가 클릭하지 않으면 아무것도 설치되지 않습니다.

**다운로드 및 설치**은 `devspace-gui.exe`, `devspace.exe`, `SHA256SUMS`를 내려받아 두 파일을 체크섬과 대조합니다. 체크섬이 일치하지 않으면 아무것도 바뀌지 않습니다. 일치하면 DevSpace가 종료되고, 파일을 교체하며, 이전 파일을 `.old`로 보관한 뒤 다시 시작합니다. **새로운 기능**는 릴리스 노트를 보여 줍니다. **이전 버전 복원**은 `.old` 파일을 되돌립니다.

업데이트는 `devspace.toml`과 `.devspace-state` 폴더를 건드리지 않습니다. Linux와 macOS에서는 자동 업데이트가 없으므로 GitHub 릴리스에서 새 패키지를 내려받으세요.

## 문제 해결

| 문제 | 해결 방법 |
|---|---|
| "Port 7676 is in use" | 다른 프로그램이 포트를 사용 중입니다. 창에 이름이 표시되니, 설정에서 다른 포트를 고르거나 그 프로그램을 종료하세요. 다른 DevSpace라면 가져오기를 사용하세요. |
| 터널이 시작되지 않음 | 로그(연결 필터)를 확인하세요. ngrok의 경우: `ngrok.exe`가 `tools`에 있는지, authtoken이 저장되었는지, 도메인이 맞는지 확인합니다. DevSpace는 그다음 터널을 시도합니다. |
| AI 앱이 연결할 수 없음 | 주소를 다시 복사하세요(비밀 경로로 끝나야 합니다). 상태가 "실행 중"인지, 터널에 "ngrok — 작동 중"가 표시되는지 확인합니다. 무작위 터널에서는 시작할 때마다 주소가 바뀝니다. |
| 재시작 후 주소가 바뀜 | 안정적인 터널을 사용하세요. 고정 도메인이 있는 ngrok 또는 고정 Cloudflare 주소입니다. |
| 설정이 잘못됨 | 설정 → 복원 → 기본 설정 복원. 이전 파일은 `devspace.toml.bak-...`로 남습니다. |
| DevSpace가 충돌함 | 자동으로 다시 시작되며, 다음에 짧은 보고서를 보여 줍니다. 전체 로그는 `.devspace-state\logs`에 있습니다. |

## 소스에서 빌드하기

DevSpace 3는 [Zig](https://ziglang.org) 0.15.2로 작성되었으며 다른 의존성은 없습니다.

```
zig.cmd build                          # zig-out\bin\devspace-gui.exe and devspace.exe
zig.cmd build test                     # unit tests
zig.cmd build -Doptimize=ReleaseSafe   # release build
zig build cross -Doptimize=ReleaseSafe # Linux and macOS packages (zig-out/cross/<os>-<arch>/devspace)
```

`zig.cmd`는 `tools\`에 있는 고정 버전 컴파일러를 실행합니다([tools/TOOLCHAIN.md](../tools/TOOLCHAIN.md) 참조). GUI와 복원력 테스트는 `tests\`에 있습니다. 설계와 테스트 결과는 [docs/DEVELOPMENT.md](../docs/DEVELOPMENT.md), [docs/DESIGN.md](../docs/DESIGN.md), [docs/RESILIENCE.md](../docs/RESILIENCE.md)에 설명되어 있습니다.

3.0 이전 버전은 Go로 작성되었습니다. 해당 코드는 git 기록(전환 이전의 태그나 커밋)에 있습니다. DevSpace 3는 그 이전 `.devspace\config.json`을 한 번 읽고 거기서 `devspace.toml`을 작성합니다.

포함된 부분의 라이선스는 [NOTICE.md](../NOTICE.md)를 참조하세요.
