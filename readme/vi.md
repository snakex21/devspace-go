# DevSpace

**Hãy để ChatGPT, Claude hoặc một ứng dụng AI khác làm việc trong các dự án trên máy tính Windows của bạn.**

DevSpace là một máy chủ MCP cục bộ nhỏ dành cho Windows. Ứng dụng AI của bạn kết nối với nó qua một đường hầm công khai và sau đó có thể đọc, tìm kiếm, chỉnh sửa và chạy mã trong các thư mục cục bộ của bạn. Các tệp vẫn nằm trên máy tính của bạn, và không có gì được tải lên dịch vụ nào khác: DevSpace chỉ mở đường hầm và trả lời các yêu cầu của ứng dụng AI.

![Cửa sổ DevSpace đang chạy](../docs/img/en-overview-dark.png)

[English](../README.md) · [Polski](pl.md) · [các ngôn ngữ khác](../README.md)

## Nội dung

- [Bắt đầu nhanh](#bắt-đầu-nhanh)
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

1. Tải `devspace-gui.exe` từ [Releases](https://github.com/snakex21/devspace-go/releases) và đặt vào thư mục riêng, ví dụ `C:\DevSpace`. `devspace.exe` là cùng một máy chủ nhưng không có cửa sổ, dùng cho console.
2. Để có địa chỉ công khai ổn định, hãy tạo tài khoản miễn phí tại [ngrok](https://ngrok.com). Đặt `ngrok.exe` vào thư mục `tools` cạnh DevSpace, chạy `ngrok config add-authtoken <token của bạn>` một lần, rồi sao chép tên miền tĩnh miễn phí của bạn (ví dụ `name.ngrok-free.app`) từ bảng điều khiển ngrok.
3. Nhấp đúp vào `devspace-gui.exe`. Lần khởi động đầu tiên, chương trình sẽ tạo một tệp `devspace.toml` có chú thích bên cạnh và khởi động máy chủ cùng đường hầm.
4. Trong **Cài đặt**, thêm các thư mục dự án của bạn và dán tên miền ngrok, sau đó nhấp **Lưu** và **Khởi động lại**.
5. Nhấp **Sao chép** bên cạnh "Địa chỉ máy chủ MCP" và thêm địa chỉ đó vào ứng dụng AI của bạn (xem [Kết nối](#kết-nối-chatgpt-claude-và-gemini)).

Không cần trình cài đặt hay dòng lệnh. Mọi cài đặt đều nằm trong cửa sổ và trong `devspace.toml`; cả hai luôn được đồng bộ.

## Cửa sổ

**Tổng quan** hiển thị:

- **Địa chỉ máy chủ MCP**: địa chỉ công khai có đường dẫn bí mật. Địa chỉ này ẩn cho đến khi bạn nhấp **Hiện**; **Sao chép** sao chép nó;
- **Đường hầm** đang dùng và trạng thái của nó;
- **Địa chỉ cục bộ** (`http://127.0.0.1:7676/mcp`) và tệp cài đặt;
- **Bắt đầu**, **Dừng** và **Khởi động lại**, cùng với **Kết nối như thế nào?**;
- **Nhật ký**: một dòng cho mỗi lần AI gọi công cụ (làm gì, ở đâu, kết quả và thời gian), cùng với thông báo kết nối và lỗi. Lọc bằng Tất cả / Công cụ / Kết nối / Lỗi, hoặc tìm kiếm trong đó.

![Cách kết nối](../docs/img/en-help.png)

Nếu một DevSpace khác đang chạy trên cùng cổng (ví dụ phiên bản console), cửa sổ sẽ thông báo và đề nghị **Tiếp quản** hoặc **Chỉ xem**.

DevSpace có thể khởi động cùng Windows (một đường tắt trong thư mục Startup) và có thể nằm trong khu vực thông báo. Biểu tượng khay hiển thị trạng thái, và menu của nó có Hiển thị, Sao chép địa chỉ, Khởi động lại và Thoát.

## Cài đặt

![Cài đặt](../docs/img/en-settings-dark.png)

| Mục | Bạn thiết lập gì |
|---|---|
| Địa chỉ cục bộ | Địa chỉ lắng nghe (`127.0.0.1` = chỉ máy tính này, được khuyến nghị) và cổng (mặc định `7676`). |
| Thư mục | Các thư mục dự án mà AI được phép mở; thư mục đầu tiên là mặc định. **Quyền truy cập ngoài dự án**: Toàn bộ máy tính (mặc định), Thư mục đã liệt kê hoặc Chỉ dự án. |
| Giao diện và ngôn ngữ | 48 ngôn ngữ (hoặc ngôn ngữ Windows), giao diện Sáng, Tối hoặc Theo hệ thống, mức độ chi tiết của nhật ký. |
| Bắt đầu | Khởi động máy chủ và đường hầm khi cửa sổ mở (mặc định bật); khởi động cùng Windows; giữ biểu tượng trong khu vực thông báo. |
| Đường hầm | Thứ tự đường hầm, tên miền ngrok và đường dẫn tới `ngrok.exe`, địa chỉ Cloudflare cố định và token của nó, đường dẫn bí mật. |
| Cập nhật | Kiểm tra cập nhật, và có kiểm tra khi khởi động hay không (tối đa một lần mỗi ngày). |
| Khôi phục | **Khôi phục cài đặt mặc định**: tệp hiện tại được giữ lại dưới dạng `devspace.toml.bak-<ngày-giờ>`, và đường dẫn bí mật được giữ nguyên trừ khi bạn yêu cầu cái mới. Mỗi mục cũng có liên kết **Khôi phục mặc định** riêng. |

Thay đổi được lưu bằng **Lưu**. Một số thay đổi (cổng, đường hầm) có hiệu lực sau **Khởi động lại**; cửa sổ sẽ cho bạn biết khi cần.

## Đường hầm và thứ tự của chúng

Ứng dụng AI chạy trên đám mây nên cần một địa chỉ HTTPS công khai dẫn đến máy tính của bạn. DevSpace thử các đường hầm theo thứ tự từ trên xuống trong danh sách và dùng cái đầu tiên hoạt động:

![Thứ tự đường hầm](../docs/img/en-tunnels-dark.png)

| Đường hầm | Địa chỉ | Yêu cầu |
|---|---|---|
| Địa chỉ Cloudflare cố định | Tên máy chủ riêng của bạn, không bao giờ thay đổi | Một tên miền trên Cloudflare và token đường hầm từ Cloudflare Zero Trust; `cloudflared.exe` trong `tools`. |
| **ngrok (khuyến nghị)** | Tên miền tĩnh miễn phí của bạn, không bao giờ thay đổi | Tài khoản ngrok miễn phí, `ngrok.exe` trong `tools`, authtoken đã lưu bằng `ngrok config add-authtoken`, và tên miền trong **Cài đặt**. |
| Đường hầm Cloudflare nhanh | Ngẫu nhiên, mới mỗi lần khởi động | `cloudflared.exe` trong `tools`. Không cần tài khoản. |
| pinggy | Ngẫu nhiên, mới mỗi lần khởi động | `ssh.exe` (có sẵn trong Windows). Không cần tài khoản; các phiên miễn phí có giới hạn thời gian. |

Địa chỉ ổn định rất quan trọng: với địa chỉ ngẫu nhiên, sau mỗi lần khởi động lại bạn phải dán địa chỉ mới vào ứng dụng AI. Đó là lý do ngrok với tên miền tĩnh miễn phí được khuyến nghị. Bỏ chọn một đường hầm để bỏ qua nó, dùng mũi tên để đổi thứ tự, hoặc đặt `provider = 'off'` trong `devspace.toml` để DevSpace chỉ chạy cục bộ.

Khi đường hầm bị ngắt (ngủ, đổi mạng, giới hạn của nhà cung cấp), DevSpace nhận biết và kết nối lại, chuyển sang đường hầm tiếp theo nếu cần.

## Kết nối ChatGPT, Claude và Gemini

Sao chép **Địa chỉ máy chủ MCP** từ cửa sổ. Nó trông giống `https://name.ngrok-free.app/mcp/<secret>`. Thêm nó vào ứng dụng AI của bạn như một máy chủ MCP từ xa. DevSpace dùng giao thức Streamable HTTP và không cần đăng nhập (OAuth).

- **ChatGPT**: Settings → Apps & Connectors → Advanced → bật Developer mode, rồi Create → dán địa chỉ → Authentication: none.
- **Claude** (claude.ai hoặc ứng dụng máy tính): Settings → Connectors → Add custom connector → dán địa chỉ.
- **Gemini**: Gemini CLI kết nối với máy chủ MCP (`"httpUrl"` trong `settings.json` của nó). Ứng dụng web Gemini không có trình kết nối tùy chỉnh vào thời điểm viết tài liệu này.

DevSpace đã được thử nghiệm với ChatGPT. Claude và Gemini tuân theo cùng chuẩn MCP nhưng chưa được thử nghiệm với DevSpace.

Tên menu trong các ứng dụng AI có thể khác nhau tùy theo phiên bản và ngôn ngữ.

## AI có thể làm gì

AI mở một trong các thư mục dự án của bạn làm không gian làm việc, rồi sử dụng các công cụ sau:

| Công cụ | Chức năng |
|---|---|
| `open_workspace`, `open_default_workspace` | Mở một thư mục dự án (và đọc `AGENTS.md` / `CLAUDE.md` của nó). |
| `read`, `write`, `edit` | Đọc tệp, ghi tệp, thay đổi một phần của tệp. |
| `mkdir`, `move`, `ls` | Tạo thư mục, di chuyển hoặc đổi tên, liệt kê. |
| `grep`, `glob` | Tìm kiếm nội dung và tên tệp. |
| `bash`, `bash_jobs` | Chạy lệnh (mặc định PowerShell; cmd, pwsh hoặc bash nếu bạn chọn), kể cả lệnh dài chạy nền, có thể dừng từ cửa sổ. |

## Bảo mật

- **Đường dẫn bí mật.** Địa chỉ công khai kết thúc bằng `/mcp/<secret>`. Các yêu cầu qua đường hầm không có phần này sẽ nhận `404`. Nhờ vậy, người lạ tìm thấy địa chỉ đường hầm cũng không vào được. Hãy coi toàn bộ địa chỉ như một mật khẩu. Nếu bị lộ, nhấp **Tạo mới** trong **Cài đặt** và dán địa chỉ mới vào ứng dụng AI.
- **Truy cập toàn bộ ổ đĩa là mặc định.** Với "Toàn bộ máy tính", AI có thể đọc và ghi bất kỳ thư mục nào trên các ổ đĩa của bạn, không chỉ dự án đang mở. Kho thông tin xác thực (khóa SSH, mật khẩu trình duyệt và tương tự) và cài đặt của chính DevSpace luôn bị chặn. Để hạn chế truy cập, hãy chọn **Thư mục đã liệt kê** hoặc **Chỉ dự án**. Mọi truy cập ngoài dự án đều được ghi lại trong `.devspace-state\outside-access.log`.
- **Lệnh chạy với quyền của bạn.** Công cụ `bash` chạy lệnh bằng quyền của tài khoản Windows của bạn. Chỉ kết nối các ứng dụng AI bạn tin cậy, và theo dõi nhật ký.
- **Chỉ cục bộ.** Với `provider = 'off'`, không có gì truy cập được từ bên ngoài; máy chủ lắng nghe trên `127.0.0.1`.

## Cập nhật

**Cài đặt → Cập nhật → Kiểm tra cập nhật** kiểm tra [các bản phát hành trên GitHub](https://github.com/snakex21/devspace-go/releases) của kho này. Với "Kiểm tra khi DevSpace khởi động (tối đa một lần mỗi ngày)" bật (mặc định), nó kiểm tra tối đa một lần mỗi ngày và chỉ thông báo; không có gì được cài đặt nếu bạn không nhấp.

**Tải xuống và cài đặt** tải `devspace-gui.exe`, `devspace.exe` và `SHA256SUMS` và kiểm tra cả hai tệp theo tổng kiểm (checksum). Nếu tổng kiểm không khớp, không có gì thay đổi. Nếu khớp, DevSpace đóng lại, thay thế tệp của mình, giữ các tệp cũ dưới dạng `.old` và khởi động lại. **Có gì mới** hiển thị ghi chú phát hành. **Khôi phục phiên bản trước** khôi phục các tệp `.old`.

Tệp `devspace.toml` và thư mục `.devspace-state` của bạn không bị ảnh hưởng bởi cập nhật.

## Khắc phục sự cố

| Vấn đề | Cần làm gì |
|---|---|
| "Port 7676 is in use" | Một chương trình khác đang dùng cổng. Cửa sổ sẽ nêu tên nó; chọn cổng khác trong **Cài đặt**, hoặc đóng chương trình kia. Nếu đó là một DevSpace khác, dùng Tiếp quản. |
| Đường hầm không khởi động | Kiểm tra nhật ký (bộ lọc Kết nối). Với ngrok: `ngrok.exe` có trong `tools` không, authtoken đã được lưu chưa, tên miền có đúng không? Khi đó DevSpace sẽ thử đường hầm tiếp theo. |
| Ứng dụng AI không kết nối được | Sao chép lại địa chỉ (phải kết thúc bằng đường dẫn bí mật), kiểm tra trạng thái là "Đang chạy" và đường hầm hiển thị "ngrok — đang hoạt động". Với đường hầm ngẫu nhiên, địa chỉ thay đổi sau mỗi lần khởi động. |
| Địa chỉ đổi sau khi khởi động lại | Dùng đường hầm ổn định: ngrok với tên miền tĩnh hoặc địa chỉ Cloudflare cố định. |
| Cài đặt bị lỗi | **Cài đặt** → **Khôi phục** → **Khôi phục cài đặt mặc định**. Tệp cũ sẽ được giữ lại dưới dạng `devspace.toml.bak-...`. |
| DevSpace bị treo | Nó tự khởi động lại và lần sau sẽ hiển thị báo cáo ngắn. Nhật ký đầy đủ nằm trong `.devspace-state\logs`. |

## Xây dựng từ mã nguồn

DevSpace 3 được viết bằng [Zig](https://ziglang.org) 0.15.2 và không có phụ thuộc nào khác.

```
zig.cmd build                          # zig-out\bin\devspace-gui.exe và devspace.exe
zig.cmd build test                     # kiểm thử đơn vị
zig.cmd build -Doptimize=ReleaseSafe   # bản dựng phát hành
```

`zig.cmd` chạy trình biên dịch đã ghim từ `tools\` (xem [tools/TOOLCHAIN.md](../tools/TOOLCHAIN.md)). Các kiểm thử GUI và khả năng phục hồi nằm trong `tests\`; [docs/DEVELOPMENT.md](../docs/DEVELOPMENT.md), [docs/DESIGN.md](../docs/DESIGN.md) và [docs/RESILIENCE.md](../docs/RESILIENCE.md) mô tả thiết kế và kết quả kiểm thử.

Các phiên bản trước 3.0 được viết bằng Go. Mã đó nằm trong lịch sử git (thẻ hoặc commit trước khi chuyển đổi); DevSpace 3 đọc `.devspace\config.json` cũ một lần và ghi `devspace.toml` từ đó.

Xem [NOTICE.md](../NOTICE.md) để biết giấy phép của các thành phần đi kèm.
