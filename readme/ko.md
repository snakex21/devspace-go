# DevSpace

[English](../README.md) · [Polski](pl.md) · [다른 언어](../README.md)

**ChatGPT, Claude 또는 다른 AI 앱이 여러분의 Windows 컴퓨터에 있는 프로젝트에서 작업하도록 하세요.**

DevSpace는 Windows용 작은 로컬 MCP 서버입니다. AI 앱은 공개 터널을 통해 이 서버에 연결한 뒤, 여러분의 로컬 폴더에 있는 코드를 읽고, 검색하고, 편집하고, 실행할 수 있습니다. 파일은 여러분의 컴퓨터에 그대로 남으며, 추가 서비스에 아무것도 업로드되지 않습니다. DevSpace는 터널을 열고 AI 앱의 요청에 응답할 뿐입니다.

![실행 중인 DevSpace 창](../docs/img/en-overview-dark.png)

## 목차

- [빠른 시작](#빠른-시작)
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

1. [Releases](https://github.com/snakex21/devspace-go/releases)에서 `devspace-gui.exe`를 다운로드하여 별도의 폴더(예: `C:\DevSpace`)에 넣으세요. `devspace.exe`는 창 없이 콘솔에서 쓰는 같은 서버입니다.
2. 고정된 공개 주소가 필요하면 무료 [ngrok](https://ngrok.com) 계정을 만드세요. `ngrok.exe`를 DevSpace 옆의 `tools` 폴더에 넣고, `ngrok config add-authtoken <your token>`을 한 번 실행한 뒤, ngrok 대시보드에서 무료 고정 도메인(예: `name.ngrok-free.app`)을 복사하세요.
3. `devspace-gui.exe`를 더블 클릭하세요. 처음 시작하면 옆에 주석이 달린 `devspace.toml`을 만들고, 서버와 터널을 시작합니다.
4. **설정**에서 프로젝트 폴더를 추가하고 ngrok 도메인을 붙여 넣은 다음, **저장**와 **다시 시작**를 클릭하세요.
5. "MCP 서버 주소" 옆의 **복사**를 클릭하고, 그 주소를 AI 앱에 추가하세요([연결](#chatgpt-claude-gemini-연결) 참고).

설치 프로그램이나 명령줄은 필요 없습니다. 모든 설정은 창과 `devspace.toml`에 있으며, 둘은 항상 동기화됩니다.

## 창

**개요**에는 다음이 표시됩니다.

- **MCP 서버 주소**: 비밀 경로가 포함된 공개 주소. **표시**를 클릭하기 전까지 숨겨져 있으며, **복사**로 복사할 수 있습니다.
- 사용 중인 **터널**과 그 상태.
- **로컬 주소**(`http://127.0.0.1:7676/mcp`)과 설정 파일.
- **시작**, **중지**, **다시 시작**, 그리고 **연결 방법은?**.
- **로그**: AI가 호출한 도구마다 한 줄씩(무엇을, 어디서, 결과, 시간), 그리고 연결 메시지와 오류. 전체 / 도구 / 연결 / 오류로 걸러 보거나 검색할 수 있습니다.

![연결 방법](../docs/img/en-help.png)

같은 포트에서 다른 DevSpace(예: 콘솔 버전)가 이미 실행 중이면 창이 이를 알리고 **가져오기** 또는 **보기 전용**를 제안합니다.

DevSpace는 Windows와 함께 시작할 수 있고(시작 프로그램 폴더의 바로 가기), 알림 영역에 상주할 수 있습니다. 트레이 아이콘은 상태를 보여 주며, 그 메뉴에는 표시, 주소 복사, 다시 시작, 종료가 있습니다.

## 설정

![설정](../docs/img/en-settings-dark.png)

| 섹션 | 설정 내용 |
|---|---|
| 로컬 주소 | 수신 주소(`127.0.0.1` = 이 컴퓨터만, 권장)와 포트(기본값 `7676`). |
| 폴더 | AI가 열 수 있는 프로젝트 폴더. 첫 번째가 기본값입니다. **프로젝트 외부 액세스**: 컴퓨터 전체(기본값), 나열된 폴더, 또는 프로젝트만. |
| 모양 및 언어 | 48개 언어(또는 Windows 언어), 밝게, 어둡게 또는 시스템 테마, 로그의 상세 수준. |
| 시작 | 창을 열 때 서버와 터널 시작(기본값 켜짐), Windows와 함께 시작, 알림 영역에 아이콘 유지. |
| 터널 | 터널 순서, ngrok 도메인과 `ngrok.exe` 경로, 고정 Cloudflare 주소와 그 토큰, 비밀 경로. |
| 업데이트 | 업데이트 확인, 그리고 시작할 때 확인할지 여부(하루에 최대 한 번). |
| 복원 | **기본 설정 복원**: 현재 파일은 `devspace.toml.bak-<date-time>`으로 보관되며, 새 것을 요청하지 않는 한 비밀 경로는 유지됩니다. 각 섹션에는 개별 **기본값 복원** 링크도 있습니다. |

변경 사항은 **저장**로 저장합니다. 일부(포트, 터널)는 **다시 시작** 후에 적용되며, 창이 그때를 알려 줍니다.

## 터널과 그 순서

AI 앱은 클라우드에서 실행되므로, 여러분의 컴퓨터로 연결되는 공개 HTTPS 주소가 필요합니다. DevSpace는 목록 위에서부터 터널을 시도하고, 처음으로 작동하는 터널을 사용합니다.

![터널 순서](../docs/img/en-tunnels-dark.png)

| 터널 | 주소 | 필요한 것 |
|---|---|---|
| 고정 Cloudflare 주소 | 여러분의 호스트 이름, 절대 바뀌지 않음 | Cloudflare의 도메인과 Cloudflare Zero Trust의 터널 토큰; `tools` 폴더의 `cloudflared.exe`. |
| **ngrok (권장)** | 무료 고정 도메인, 절대 바뀌지 않음 | 무료 ngrok 계정, `tools` 폴더의 `ngrok.exe`, `ngrok config add-authtoken`으로 저장한 authtoken, 그리고 설정의 도메인. |
| 빠른 Cloudflare 터널 | 무작위, 시작할 때마다 새로 생성 | `tools` 폴더의 `cloudflared.exe`. 계정 불필요. |
| pinggy | 무작위, 시작할 때마다 새로 생성 | `ssh.exe`(Windows에 기본 포함). 계정 불필요; 무료 세션은 시간 제한이 있습니다. |

안정적인 주소는 중요합니다. 무작위 주소를 쓰면 재시작할 때마다 새 주소를 AI 앱에 다시 붙여 넣어야 합니다. 그래서 무료 고정 도메인을 쓰는 ngrok을 권장합니다. 터널을 건너뛰려면 체크를 해제하고, 화살표로 순서를 바꾸거나, `devspace.toml`에서 `provider = 'off'`로 설정하면 DevSpace를 로컬에서만 실행합니다.

터널이 끊어지면(절전, 네트워크 변경, 제공업체 제한 등) DevSpace가 이를 감지하고 다시 연결하며, 필요하면 다음 터널로 넘어갑니다.

## ChatGPT, Claude, Gemini 연결

창에서 **MCP 서버 주소**을 복사하세요. 모양은 `https://name.ngrok-free.app/mcp/<secret>`과 비슷합니다. 이를 AI 앱에 원격 MCP 서버로 추가하세요. DevSpace는 Streamable HTTP 전송 방식을 사용하며 로그인(OAuth)이 필요 없습니다.

- **ChatGPT**: Settings → Apps & Connectors → Advanced → Developer mode 켜기, 그다음 Create → 주소 붙여 넣기 → Authentication: none.
- **Claude** (claude.ai 또는 데스크톱 앱): Settings → Connectors → Add custom connector → 주소 붙여 넣기.
- **Gemini**: Gemini CLI는 MCP 서버에 연결합니다(`settings.json`의 `"httpUrl"`). 이 글을 쓸 당시 Gemini 웹 앱에는 사용자 지정 커넥터가 없었습니다.

AI 앱의 메뉴 이름은 버전과 언어에 따라 다를 수 있습니다.

DevSpace는 ChatGPT로 테스트되었습니다. Claude와 Gemini도 같은 MCP 표준을 따르지만, 아직 DevSpace로 테스트되지는 않았습니다.

## AI가 할 수 있는 일

AI는 프로젝트 폴더 하나를 작업 공간으로 열고, 다음 도구를 사용합니다.

| 도구 | 기능 |
|---|---|
| `open_workspace`, `open_default_workspace` | 프로젝트 폴더를 열기(그리고 그 `AGENTS.md` / `CLAUDE.md`를 읽기). |
| `read`, `write`, `edit` | 파일 읽기, 쓰기, 일부 내용 변경. |
| `mkdir`, `move`, `ls` | 폴더 만들기, 이동 또는 이름 바꾸기, 목록 보기. |
| `grep`, `glob` | 내용과 파일 이름 검색. |
| `bash`, `bash_jobs` | 명령 실행(기본은 PowerShell, 원하면 cmd, pwsh 또는 bash), 긴 명령은 백그라운드에서도 실행할 수 있으며 창에서 중지할 수 있습니다. |

## 보안

- **비밀 경로.** 공개 주소는 `/mcp/<secret>`으로 끝납니다. 이것 없이 터널을 통해 보낸 요청은 `404`를 받습니다. 터널 주소를 알아낸 낯선 사람을 막아 줍니다. 전체 주소를 비밀번호처럼 다루세요. 유출되면 설정에서 **새로 생성**를 클릭하고, 새 주소를 AI 앱에 붙여 넣으세요.
- **전체 디스크 접근이 기본값입니다.** "컴퓨터 전체"에서는 AI가 열린 프로젝트뿐 아니라 드라이브의 어떤 폴더든 읽고 쓸 수 있습니다. 자격 증명 저장소(SSH 키, 브라우저 비밀번호 등)와 DevSpace 자체 설정은 항상 차단됩니다. 접근을 제한하려면 **나열된 폴더** 또는 **프로젝트만**를 선택하세요. 프로젝트 밖의 모든 접근은 `.devspace-state\outside-access.log`에 기록됩니다.
- **명령은 여러분의 권한으로 실행됩니다.** `bash` 도구는 Windows 계정의 권한으로 명령을 실행합니다. 신뢰하는 AI 앱만 연결하고, 로그를 지켜보세요.
- **로컬 전용.** `provider = 'off'`이면 외부에서 아무것도 접근할 수 없습니다. 서버는 `127.0.0.1`에서 수신합니다.

## 업데이트

**설정 → 업데이트 → 업데이트 확인**은 이 저장소의 [GitHub 릴리스](https://github.com/snakex21/devspace-go/releases)를 확인합니다. "DevSpace 시작 시 확인 (하루에 최대 한 번)"가 켜져 있으면(기본값), 확인은 하루에 최대 한 번이며 알려 주기만 합니다. 여러분이 클릭하지 않으면 아무것도 설치되지 않습니다.

**다운로드 및 설치**은 `devspace-gui.exe`, `devspace.exe`, `SHA256SUMS`를 다운로드하고, 두 파일을 체크섬과 대조합니다. 체크섬이 맞지 않으면 아무것도 바뀌지 않습니다. 맞으면 DevSpace가 종료되고, 파일을 교체하며, 이전 파일을 `.old`로 남긴 뒤 다시 시작합니다. **새로운 기능**는 릴리스 노트를 보여 줍니다. **이전 버전 복원**은 `.old` 파일을 되돌립니다.

`devspace.toml`과 `.devspace-state` 폴더는 업데이트로 변경되지 않습니다.

## 문제 해결

| 문제 | 할 일 |
|---|---|
| "Port 7676 is in use" | 다른 프로그램이 포트를 사용 중입니다. 창에 그 이름이 표시됩니다. 설정에서 다른 포트를 고르거나 그 프로그램을 종료하세요. 다른 DevSpace라면 가져오기를 사용하세요. |
| 터널이 시작되지 않음 | 로그를 확인하세요(연결 필터). ngrok의 경우: `ngrok.exe`가 `tools`에 있는지, authtoken이 저장되었는지, 도메인이 맞는지 확인하세요. 그러면 DevSpace가 다음 터널을 시도합니다. |
| AI 앱이 연결되지 않음 | 주소를 다시 복사하세요(비밀 경로로 끝나야 합니다). 상태가 "실행 중"인지, 터널에 "ngrok — 작동 중"가 표시되는지 확인하세요. 무작위 터널은 시작할 때마다 주소가 바뀝니다. |
| 재시작 후 주소가 바뀜 | 안정적인 터널을 사용하세요: 고정 도메인의 ngrok 또는 고정 Cloudflare 주소. |
| 설정이 잘못됨 | 설정 → 복원 → 기본 설정 복원. 이전 파일은 `devspace.toml.bak-...`로 남습니다. |
| DevSpace가 충돌함 | 스스로 다시 시작하며, 다음번에는 짧은 보고서를 보여 줍니다. 전체 로그는 `.devspace-state\logs`에 있습니다. |

## 소스에서 빌드하기

DevSpace 3는 [Zig](https://ziglang.org) 0.15.2로 작성되었으며 다른 의존성은 없습니다.

```
zig.cmd build                          # zig-out\bin\devspace-gui.exe and devspace.exe
zig.cmd build test                     # unit tests
zig.cmd build -Doptimize=ReleaseSafe   # release build
```

`zig.cmd`는 `tools\`에 있는 고정된 컴파일러를 실행합니다([tools/TOOLCHAIN.md](../tools/TOOLCHAIN.md) 참고). GUI와 복원력 테스트는 `tests\`에 있으며, [docs/DEVELOPMENT.md](../docs/DEVELOPMENT.md), [docs/DESIGN.md](../docs/DESIGN.md), [docs/RESILIENCE.md](../docs/RESILIENCE.md)에 설계와 테스트 결과가 설명되어 있습니다.

3.0 이전 버전은 Go로 작성되었습니다. 그 코드는 git 기록(전환 전의 태그나 커밋)에 있습니다. DevSpace 3는 예전 `.devspace\config.json`을 한 번 읽고, 그것으로 `devspace.toml`을 작성합니다.

포함된 부분의 라이선스는 [NOTICE.md](../NOTICE.md)를 참고하세요.
