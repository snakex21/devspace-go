# DevSpace

**Cho phép ChatGPT, Claude hoặc ứng dụng AI khác làm việc trên các dự án trong máy tính của bạn.**

DevSpace là một máy chủ MCP cục bộ nhỏ dành cho Windows (có cửa sổ) và cho Linux và macOS (chương trình bảng điều khiển, thử nghiệm). Ứng dụng AI của bạn kết nối tới nó qua một đường hầm công khai (tunnel) và sau đó có thể đọc, tìm kiếm, chỉnh sửa và chạy mã trong các thư mục cục bộ của bạn. Tệp vẫn nằm trên máy tính của bạn, và không có gì được tải lên dịch vụ nào khác: DevSpace chỉ mở đường hầm và trả lời các yêu cầu của ứng dụng AI.

![Cửa sổ DevSpace, đang chạy](../docs/img/en-overview-dark.png)

[English](../README.md) · [Polski](pl.md) · [các ngôn ngữ khác](../README.md)

## Mục lục

- [Bắt đầu nhanh](#bắt-đầu-nhanh)
- [Linux và macOS (thử nghiệm)](#linux-và-macos-thử-nghiệm)
- [Nâng cấp từ DevSpace 2.x](#nâng-cấp-từ-devspace-2x)
- [Cửa sổ](#cửa-sổ)
- [Cài đặt](#cài-đặt)
- [Đường hầm và thứ tự của chúng](#đường-hầm-và-thứ-tự-của-chúng)
- [Kết nối ChatGPT, Claude và Gemini](#kết-nối-chatgpt-claude-và-gemini)
- [AI có thể làm gì](#ai-có-thể-làm-gì)
- [Bảo mật](#bảo-mật)
- [Cập nhật](#cập-nhật)
- [Khắc phục sự cố](#khắc-phục-sự-cố)
- [Xây dựng từ mã nguồn](#xây-dựng-từ-mã-nguồn)

## Bắt đầu nhanh

1. Tải `devspace-gui.exe` từ [Releases](https://github.com/snakex21/devspace-go/releases) và đặt vào thư mục riêng, ví dụ `C:\DevSpace`. `devspace.exe` là cùng một máy chủ nhưng không có cửa sổ, dành cho bảng điều khiển (console).
2. Để có địa chỉ công khai ổn định, hãy tạo tài khoản [ngrok](https://ngrok.com) miễn phí. Đặt `ngrok.exe` vào thư mục `tools` cạnh DevSpace, chạy `ngrok config add-authtoken <your token>` một lần, rồi sao chép tên miền tĩnh miễn phí của bạn (ví dụ `name.ngrok-free.app`) từ bảng điều khiển ngrok.
3. Nhấp đúp `devspace-gui.exe`. Lần khởi động đầu tiên, nó sẽ ghi một tệp `devspace.toml` có chú thích bên cạnh chính nó, rồi khởi động máy chủ và đường hầm.
4. Trong **Cài đặt**, thêm các thư mục dự án của bạn và dán tên miền ngrok, sau đó nhấp **Lưu** và **Khởi động lại**.
5. Nhấp **Sao chép** bên cạnh "Địa chỉ máy chủ MCP" và thêm địa chỉ đó vào ứng dụng AI của bạn (xem [Kết nối](#kết-nối-chatgpt-claude-và-gemini)).

Không cần trình cài đặt hay dòng lệnh. Mọi cài đặt đều nằm trong cửa sổ và trong `devspace.toml`; hai nơi này luôn đồng bộ.

## Linux và macOS (thử nghiệm)

Từ 3.1, mỗi bản phát hành cũng có các gói bảng điều khiển: `devspace-linux-x64.tar.gz`, `devspace-linux-arm64.tar.gz`, `devspace-macos-arm64.tar.gz` (Apple silicon) và `devspace-macos-x64.tar.gz` (Intel). Đây là cùng một máy chủ, với cùng công cụ và đường hầm như `devspace.exe`, nhưng không có cửa sổ: cài đặt nằm trong `devspace.toml`. Các gói này được tự động xây dựng và thử nghiệm trên GitHub, nhưng chưa được dùng nhiều trên máy thật, vì vậy hãy báo cáo sự cố.

1. Tải gói cho hệ thống của bạn và `SHA256SUMS` từ [Releases](https://github.com/snakex21/devspace-go/releases), kiểm tra (`sha256sum -c SHA256SUMS --ignore-missing`, trên macOS là `shasum -a 256 -c SHA256SUMS --ignore-missing`) rồi giải nén: `tar -xzf devspace-linux-x64.tar.gz`.
2. `cd devspace-linux-x64` và, nếu công cụ giải nén làm mất quyền thực thi, `chmod +x devspace`. Trên macOS, chương trình chưa được notarize; nếu macOS từ chối mở, chạy `xattr -d com.apple.quarantine devspace` (chỉ với tệp bạn đã kiểm tra tổng kiểm).
3. Chạy `./devspace`. Lần khởi động đầu tiên, nó ghi một `devspace.toml` có chú thích vào `~/.config/devspace/` trên Linux (hoặc `$XDG_CONFIG_HOME/devspace` nếu có đặt) hoặc `~/Library/Application Support/DevSpace/` trên macOS, với trạng thái lưu trong `.devspace-state` bên cạnh, rồi khởi động máy chủ và đường hầm. Để dùng dạng portable, đặt một `devspace.toml` cạnh chương trình: khi đó thư mục đó sẽ được dùng. `--config FILE` chọn tệp khác.
4. Chương trình đường hầm: cài `ngrok` hoặc `cloudflared` (trong `PATH` của bạn) hoặc đặt chúng vào thư mục `tools` cạnh chương trình hoặc cạnh `devspace.toml`; pinggy dùng `ssh` (OpenSSH).
5. Sửa `devspace.toml` (thư mục dự án dưới `[workspaces]`, tên miền ngrok dưới `[tunnel.ngrok]`), rồi dừng DevSpace bằng Ctrl+C và khởi động lại. Sao chép địa chỉ máy chủ MCP từ khung trong bảng điều khiển vào ứng dụng AI của bạn (xem [Kết nối](#kết-nối-chatgpt-claude-và-gemini)).

Khác với Windows:

- Công cụ `bash` chạy shell đăng nhập `bash -l` của bạn (hoặc `sh` nếu không có bash); PowerShell 7 (`pwsh`) với `shell = 'powershell'`.
- Quyền truy cập đầy đủ cũng chặn kho khóa (`~/Library/Keychains`, `~/.local/share/keyrings`), hồ sơ trình duyệt và thư mục cài đặt của chính DevSpace. `devspace.toml` và các tệp trạng thái chỉ bạn mới đọc được.
- Khi một lệnh bị dừng, mọi thứ nó khởi động cũng bị dừng theo, trừ các chương trình rời khỏi phiên của nó có chủ đích (daemon, `setsid`).
- Không có cập nhật tự động: tải gói mới và thay thế chương trình.
- Không tích hợp sẵn khởi động cùng hệ thống. Nếu cần, dùng dịch vụ người dùng systemd trên Linux (`~/.config/systemd/user/devspace.service` với `ExecStart=/path/to/devspace` và `Restart=on-failure`, rồi `systemctl --user enable --now devspace`) hoặc LaunchAgent với `KeepAlive` trên macOS.

## Nâng cấp từ DevSpace 2.x

**DevSpace 3.0.0 chỉ dành cho Windows.** Từ 3.1, Linux và macOS có các gói bảng điều khiển ở trên (thử nghiệm); bạn cũng có thể tiếp tục dùng DevSpace 2.x trên các hệ thống đó.

1. Đóng DevSpace 2.x.
2. Đặt `devspace-gui.exe` (và `devspace.exe` nếu bạn dùng bảng điều khiển) vào thư mục DevSpace cũ hoặc một thư mục mới, rồi nhấp đúp `devspace-gui.exe`.
3. **Dán địa chỉ mới vào ứng dụng AI của bạn.** DevSpace 2.x không có đường dẫn bí mật, nên địa chỉ trong ứng dụng AI của bạn kết thúc bằng `/mcp` và sẽ không còn hoạt động qua đường hầm. Sao chép **Địa chỉ máy chủ MCP** mới từ cửa sổ (nó kết thúc bằng `/mcp/<secret>`) và thay địa chỉ cũ trong ứng dụng AI: xóa trình kết nối cũ và thêm một trình kết nối mới với địa chỉ này.

Cài đặt của bạn được giữ nguyên: ở lần khởi động đầu tiên, DevSpace 3 đọc một lần tệp `.devspace\config.json` cũ (thư mục, cổng, chế độ truy cập, đường hầm, tên miền ngrok) và ghi `devspace.toml`. Thư mục `tools` (`ngrok.exe`, `cloudflared.exe`) vẫn được dùng như trước. Nếu bạn dùng địa chỉ Cloudflare cố định, hãy trỏ nó tới cổng đường hầm mới (xem [Đường hầm](#đường-hầm-và-thứ-tự-của-chúng)).

## Cửa sổ

**Tổng quan** hiển thị:

- **Địa chỉ máy chủ MCP**: địa chỉ công khai có đường dẫn bí mật. Nó bị ẩn cho đến khi bạn nhấp **Hiện**; **Sao chép** sao chép nó;
- **Đường hầm** đang dùng và trạng thái của nó;
- **Địa chỉ cục bộ** (`http://127.0.0.1:7676/mcp`) và tệp cài đặt;
- **Bắt đầu**, **Dừng** và **Khởi động lại**, cùng **Kết nối như thế nào?**;
- **Nhật ký**: một dòng cho mỗi lần AI gọi công cụ (làm gì, ở đâu, kết quả và thời gian), cùng các thông báo kết nối và lỗi. Lọc bằng Tất cả / Công cụ / Kết nối / Lỗi, hoặc tìm kiếm trong đó.

![Cách kết nối](../docs/img/en-help.png)

Nếu một DevSpace khác đã chạy trên cùng cổng (ví dụ phiên bản bảng điều khiển), cửa sổ sẽ thông báo và đề nghị **Tiếp quản** hoặc **Chỉ xem**.

DevSpace có thể khởi động cùng Windows (một lối tắt trong thư mục Startup) và có thể nằm trong khay thông báo. Biểu tượng khay thể hiện trạng thái, và menu của nó có Hiển thị, Sao chép địa chỉ, Khởi động lại và Thoát.

## Cài đặt

![Cài đặt](../docs/img/en-settings-dark.png)

| Mục | Bạn thiết lập gì |
|---|---|
| Địa chỉ cục bộ | Địa chỉ lắng nghe (`127.0.0.1` = chỉ máy này, được khuyến nghị) và cổng (mặc định `7676`). |
| Thư mục | Các thư mục dự án mà AI được phép mở; thư mục đầu tiên là mặc định. **Quyền truy cập ngoài dự án**: Toàn bộ máy tính (mặc định), Thư mục đã liệt kê hoặc Chỉ dự án. |
| Giao diện và ngôn ngữ | 47 ngôn ngữ (hoặc ngôn ngữ Windows), giao diện Sáng, Tối hoặc Theo hệ thống, mức chi tiết của nhật ký. |
| Bắt đầu | Khởi động máy chủ và đường hầm khi cửa sổ mở (mặc định bật); khởi động cùng Windows; giữ biểu tượng trong khay thông báo. |
| Đường hầm | Thứ tự đường hầm, tên miền ngrok và đường dẫn tới `ngrok.exe`, địa chỉ Cloudflare cố định và mã thông báo của nó, đường dẫn bí mật. |
| Cập nhật | Kiểm tra cập nhật, và có kiểm tra khi khởi động hay không (tối đa mỗi ngày một lần). |
| Khôi phục | **Khôi phục cài đặt mặc định**: tệp hiện tại được giữ lại dưới tên `devspace.toml.bak-<date-time>`, và đường dẫn bí mật được giữ nguyên trừ khi bạn yêu cầu cái mới. Mỗi mục cũng có liên kết **Khôi phục mặc định** riêng. |

Các thay đổi được lưu bằng **Lưu**. Một số thay đổi (cổng, đường hầm) có hiệu lực sau **Khởi động lại**; cửa sổ sẽ cho bạn biết.

## Đường hầm và thứ tự của chúng

Ứng dụng AI chạy trên đám mây, nên nó cần một địa chỉ HTTPS công khai dẫn về máy tính của bạn. DevSpace thử các đường hầm từ đầu danh sách và dùng cái đầu tiên hoạt động:

![Thứ tự đường hầm](../docs/img/en-tunnels-dark.png)

| Đường hầm | Địa chỉ | Yêu cầu |
|---|---|---|
| Địa chỉ Cloudflare cố định | Tên máy chủ riêng của bạn, không bao giờ thay đổi | Một tên miền trên Cloudflare và mã thông báo đường hầm từ Cloudflare Zero Trust; `cloudflared.exe` trong `tools`. Trong Cloudflare, đặt dịch vụ của đường hầm thành `http://127.0.0.1:7677` (cổng cục bộ + 1). |
| **ngrok (khuyến nghị)** | Tên miền tĩnh miễn phí của bạn, không bao giờ thay đổi | Tài khoản ngrok miễn phí, `ngrok.exe` trong `tools`, authtoken đã lưu bằng `ngrok config add-authtoken`, và tên miền trong Cài đặt. |
| Đường hầm Cloudflare nhanh | Ngẫu nhiên, mới mỗi lần khởi động | `cloudflared.exe` trong `tools`. Không cần tài khoản. |
| pinggy | Ngẫu nhiên, mới mỗi lần khởi động | `ssh.exe` (có sẵn trong Windows). Không cần tài khoản; phiên miễn phí có giới hạn thời gian. |

Địa chỉ ổn định rất quan trọng: với địa chỉ ngẫu nhiên, bạn phải dán địa chỉ mới vào ứng dụng AI sau mỗi lần khởi động lại. Đó là lý do ngrok với tên miền tĩnh miễn phí được khuyến nghị. Bỏ chọn một đường hầm để bỏ qua nó, dùng các mũi tên để đổi thứ tự, hoặc đặt `provider = 'off'` trong `devspace.toml` để giữ DevSpace chỉ chạy cục bộ.

Khi đường hầm bị ngắt (ngủ, đổi mạng, giới hạn của nhà cung cấp), DevSpace nhận ra và kết nối lại, chuyển sang đường hầm tiếp theo nếu cần.

## Kết nối ChatGPT, Claude và Gemini

Sao chép **Địa chỉ máy chủ MCP** từ cửa sổ. Nó trông như `https://name.ngrok-free.app/mcp/<secret>`. Thêm nó vào ứng dụng AI của bạn như một máy chủ MCP từ xa. DevSpace dùng giao thức Streamable HTTP và không cần đăng nhập (OAuth).

- **ChatGPT**: Settings → Apps & Connectors → Advanced → bật Developer mode, rồi Create → dán địa chỉ → Authentication: none.
- **Claude** (claude.ai hoặc ứng dụng máy tính): Settings → Connectors → Add custom connector → dán địa chỉ.
- **Gemini**: Gemini CLI kết nối tới máy chủ MCP (`"httpUrl"` trong `settings.json` của nó). Ứng dụng web Gemini không có trình kết nối tùy chỉnh khi tài liệu này được viết.

DevSpace đã được thử nghiệm với ChatGPT. Claude và Gemini tuân theo cùng tiêu chuẩn MCP nhưng chưa được thử nghiệm với DevSpace.

Tên mục menu trong các ứng dụng AI có thể khác nhau tùy phiên bản và ngôn ngữ.

## AI có thể làm gì

AI mở một trong các thư mục dự án của bạn làm không gian làm việc, rồi dùng các công cụ sau:

| Công cụ | Chức năng |
|---|---|
| `open_workspace`, `open_default_workspace` | Mở một thư mục dự án (và đọc `AGENTS.md` / `CLAUDE.md` của nó). |
| `read`, `write`, `edit` | Đọc tệp, ghi tệp, thay đổi một phần của tệp. |
| `mkdir`, `move`, `ls` | Tạo thư mục, di chuyển hoặc đổi tên, liệt kê. |
| `grep`, `glob` | Tìm kiếm theo nội dung và tên tệp. |
| `bash`, `bash_jobs` | Chạy lệnh (mặc định PowerShell; cmd, pwsh hoặc bash nếu bạn chọn), cũng chạy các lệnh dài ở nền, và bạn có thể dừng chúng từ cửa sổ. |

## Bảo mật

- **Đường dẫn bí mật.** Địa chỉ công khai kết thúc bằng `/mcp/<secret>`. Yêu cầu qua đường hầm mà thiếu phần này sẽ nhận `404`. Điều này ngăn người lạ tìm được địa chỉ đường hầm. Hãy coi toàn bộ địa chỉ như mật khẩu. Nếu nó bị rò rỉ, nhấp **Tạo mới** trong Cài đặt và dán địa chỉ mới vào ứng dụng AI.
- **Truy cập toàn bộ ổ đĩa là mặc định.** Với "Toàn bộ máy tính", AI có thể đọc và ghi bất kỳ thư mục nào trên các ổ đĩa của bạn, không chỉ dự án đang mở. Kho thông tin xác thực (khóa SSH, mật khẩu trình duyệt và tương tự) và cài đặt riêng của DevSpace luôn bị chặn. Để hạn chế truy cập, chọn **Thư mục đã liệt kê** hoặc **Chỉ dự án**. Mọi truy cập ngoài dự án đều được ghi vào `.devspace-state\outside-access.log`. Điều này cũng có nghĩa là AI có thể thay đổi các chương trình mà DevSpace khởi động (ví dụ `tools\ngrok.exe`) và chạy lệnh với quyền người dùng của bạn, vì vậy chỉ dùng với các ứng dụng AI và cuộc trò chuyện mà bạn tin cậy.
- **Lưu lượng đường hầm có cổng riêng.** Đường hầm chuyển tiếp tới một cổng riêng trên `127.0.0.1` (cổng cục bộ + 1, mặc định `7677`). Mọi thứ đến đó được coi là đến từ internet và cần đường dẫn bí mật, bất kể tiêu đề của nó là gì. Cổng cục bộ chỉ phản hồi các chương trình trên máy này; yêu cầu từ chương trình đường hầm có tiêu đề chuyển tiếp hoặc có tiêu đề `Host` lặp lại sẽ bị từ chối hoặc được coi là từ xa. Cổng này không bao giờ tự thay đổi: nếu đã bị chiếm, DevSpace sẽ không khởi động và sẽ nêu tên chương trình đang dùng cổng đó. Cửa sổ và bảng điều khiển hiển thị cổng đường hầm.
- **Bí mật của DevSpace được chặn.** `devspace.toml` và mọi bản sao của nó (ví dụ `devspace.toml.bak-...`), thư mục `.devspace-state` và `cloudflare-tunnel.json` không thể đọc hoặc thay đổi qua các công cụ tệp, ở bất kỳ thư mục nào và trong bất kỳ chế độ truy cập nào.
- **Tắt đường dẫn bí mật** khi đã thiết lập đường hầm sẽ yêu cầu xác nhận, và cửa sổ hiển thị cảnh báo đỏ chừng nào nó còn tắt.
- **Lệnh chạy với quyền của bạn.** Công cụ `bash` chạy lệnh với quyền của tài khoản Windows của bạn. Chỉ kết nối các ứng dụng AI bạn tin cậy, và theo dõi nhật ký.
- **Chỉ cục bộ.** Với `provider = 'off'`, không có gì có thể truy cập từ bên ngoài; máy chủ lắng nghe tại `127.0.0.1`.

## Cập nhật

**Cài đặt → Cập nhật → Kiểm tra cập nhật** kiểm tra [các bản phát hành trên GitHub](https://github.com/snakex21/devspace-go/releases) của kho này. Khi "Kiểm tra khi DevSpace khởi động (tối đa một lần mỗi ngày)" được bật (mặc định), nó kiểm tra tối đa mỗi ngày một lần và chỉ thông báo; không có gì được cài đặt nếu bạn không nhấp.

**Tải xuống và cài đặt** tải `devspace-gui.exe`, `devspace.exe` và `SHA256SUMS`, rồi kiểm tra cả hai tệp theo tổng kiểm (checksum). Nếu tổng không khớp, không có gì thay đổi. Sau đó DevSpace đóng lại, thay thế các tệp của nó, giữ các tệp cũ dưới dạng `.old` và khởi động lại. **Có gì mới** hiển thị ghi chú phát hành. **Khôi phục phiên bản trước** khôi phục các tệp `.old`.

`devspace.toml` và thư mục `.devspace-state` của bạn không bị ảnh hưởng bởi bản cập nhật. Trên Linux và macOS không có cập nhật tự động: tải gói mới từ Releases.

## Khắc phục sự cố

| Vấn đề | Nên làm gì |
|---|---|
| "Port 7676 is in use" | Một chương trình khác đang dùng cổng. Cửa sổ sẽ nêu tên nó; chọn cổng khác trong Cài đặt, hoặc đóng chương trình kia. Nếu đó là một DevSpace khác, dùng Tiếp quản. |
| Đường hầm không khởi động | Kiểm tra nhật ký (bộ lọc Kết nối). Với ngrok: `ngrok.exe` có trong `tools` không, authtoken đã được lưu chưa, tên miền có đúng không? DevSpace sau đó thử đường hầm tiếp theo. |
| Ứng dụng AI không kết nối được | Sao chép lại địa chỉ (nó phải kết thúc bằng đường dẫn bí mật của bạn), kiểm tra trạng thái là "Đang chạy" và đường hầm hiển thị "ngrok — đang hoạt động". Với đường hầm ngẫu nhiên, địa chỉ thay đổi sau mỗi lần khởi động. |
| Địa chỉ thay đổi sau khi khởi động lại | Dùng đường hầm ổn định: ngrok với tên miền tĩnh, hoặc địa chỉ Cloudflare cố định. |
| Cài đặt bị lỗi | Cài đặt → Khôi phục → Khôi phục cài đặt mặc định. Tệp cũ được giữ lại dưới tên `devspace.toml.bak-...`. |
| DevSpace bị treo | Nó tự khởi động lại và lần sau sẽ hiển thị một báo cáo ngắn. Nhật ký đầy đủ nằm trong `.devspace-state\logs`. |

## Xây dựng từ mã nguồn

DevSpace 3 được viết bằng [Zig](https://ziglang.org) 0.15.2 và không có phụ thuộc nào khác.

```
zig.cmd build                          # zig-out\bin\devspace-gui.exe and devspace.exe
zig.cmd build test                     # unit tests
zig.cmd build -Doptimize=ReleaseSafe   # release build
zig build cross -Doptimize=ReleaseSafe # Linux and macOS packages (zig-out/cross/<os>-<arch>/devspace)
```

`zig.cmd` chạy trình biên dịch đã ghim từ `tools\` (xem [tools/TOOLCHAIN.md](../tools/TOOLCHAIN.md)). Các kiểm thử GUI và khả năng phục hồi nằm trong `tests\`; [docs/DEVELOPMENT.md](../docs/DEVELOPMENT.md), [docs/DESIGN.md](../docs/DESIGN.md) và [docs/RESILIENCE.md](../docs/RESILIENCE.md) mô tả thiết kế và kết quả kiểm thử.

Các phiên bản trước 3.0 được viết bằng Go. Mã đó nằm trong lịch sử git (thẻ hoặc commit trước khi chuyển đổi); DevSpace 3 đọc một lần tệp `.devspace\config.json` cũ và ghi `devspace.toml` từ nó.

Xem [NOTICE.md](../NOTICE.md) để biết giấy phép của các thành phần đi kèm.
