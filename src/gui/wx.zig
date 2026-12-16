//! Win32 declarations the DevSpace window needs beyond the FerrumScope set
//! (ferrumscope/win32.zig), plus small helpers: UTF-16 text, clipboard,
//! double-buffered painting and saving a window picture (screenshots for
//! the scaling and theme checks).

const std = @import("std");
pub const w = @import("ferrumscope/win32.zig");

pub const HDC = ?*anyopaque;

pub const PAINTSTRUCT = extern struct {
    hdc: HDC,
    fErase: w.BOOL,
    rcPaint: w.RECT,
    fRestore: w.BOOL,
    fIncUpdate: w.BOOL,
    rgbReserved: [32]u8,
};

pub const SIZE = extern struct { cx: i32, cy: i32 };

pub const SCROLLINFO = extern struct {
    cbSize: u32 = @sizeOf(SCROLLINFO),
    fMask: u32 = 0,
    nMin: i32 = 0,
    nMax: i32 = 0,
    nPage: u32 = 0,
    nPos: i32 = 0,
    nTrackPos: i32 = 0,
};

pub const TEXTMETRICW = extern struct {
    tmHeight: i32,
    tmAscent: i32,
    tmDescent: i32,
    tmInternalLeading: i32,
    tmExternalLeading: i32,
    tmAveCharWidth: i32,
    tmMaxCharWidth: i32,
    tmWeight: i32,
    tmOverhang: i32,
    tmDigitizedAspectX: i32,
    tmDigitizedAspectY: i32,
    tmFirstChar: u16,
    tmLastChar: u16,
    tmDefaultChar: u16,
    tmBreakChar: u16,
    tmItalic: u8,
    tmUnderlined: u8,
    tmStruckOut: u8,
    tmPitchAndFamily: u8,
    tmCharSet: u8,
};

pub const BITMAPINFOHEADER = extern struct {
    biSize: u32 = @sizeOf(BITMAPINFOHEADER),
    biWidth: i32,
    biHeight: i32,
    biPlanes: u16 = 1,
    biBitCount: u16 = 32,
    biCompression: u32 = 0,
    biSizeImage: u32 = 0,
    biXPelsPerMeter: i32 = 0,
    biYPelsPerMeter: i32 = 0,
    biClrUsed: u32 = 0,
    biClrImportant: u32 = 0,
};

pub extern "user32" fn PostMessageW(?w.HWND, u32, w.WPARAM, w.LPARAM) callconv(.winapi) w.BOOL;
pub extern "user32" fn BeginPaint(w.HWND, *PAINTSTRUCT) callconv(.winapi) HDC;
pub extern "user32" fn EndPaint(w.HWND, *const PAINTSTRUCT) callconv(.winapi) w.BOOL;
pub extern "user32" fn DrawTextW(HDC, [*]const u16, i32, *w.RECT, u32) callconv(.winapi) i32;
pub extern "user32" fn GetDC(?w.HWND) callconv(.winapi) HDC;
pub extern "user32" fn ReleaseDC(?w.HWND, HDC) callconv(.winapi) i32;
pub extern "user32" fn SetScrollInfo(w.HWND, i32, *const SCROLLINFO, w.BOOL) callconv(.winapi) i32;
pub extern "user32" fn GetScrollInfo(w.HWND, i32, *SCROLLINFO) callconv(.winapi) w.BOOL;
pub extern "user32" fn OpenClipboard(?w.HWND) callconv(.winapi) w.BOOL;
pub extern "user32" fn EmptyClipboard() callconv(.winapi) w.BOOL;
pub extern "user32" fn SetClipboardData(u32, ?*anyopaque) callconv(.winapi) ?*anyopaque;
pub extern "user32" fn CloseClipboard() callconv(.winapi) w.BOOL;
pub extern "user32" fn CreatePopupMenu() callconv(.winapi) ?w.HMENU;
pub extern "user32" fn AppendMenuW(w.HMENU, u32, usize, ?[*:0]const u16) callconv(.winapi) w.BOOL;
pub extern "user32" fn TrackPopupMenu(w.HMENU, u32, i32, i32, i32, w.HWND, ?*const w.RECT) callconv(.winapi) i32;
pub extern "user32" fn DestroyMenu(w.HMENU) callconv(.winapi) w.BOOL;
pub extern "user32" fn GetCursorPos(*w.POINT) callconv(.winapi) w.BOOL;
pub extern "user32" fn ClientToScreen(w.HWND, *w.POINT) callconv(.winapi) w.BOOL;
pub extern "user32" fn GetWindowRect(w.HWND, *w.RECT) callconv(.winapi) w.BOOL;
pub extern "user32" fn DestroyWindow(w.HWND) callconv(.winapi) w.BOOL;
pub extern "user32" fn IsWindowEnabled(w.HWND) callconv(.winapi) w.BOOL;
pub extern "user32" fn PrintWindow(w.HWND, HDC, u32) callconv(.winapi) w.BOOL;
pub extern "user32" fn RedrawWindow(w.HWND, ?*const w.RECT, ?*anyopaque, u32) callconv(.winapi) w.BOOL;
pub extern "user32" fn SystemParametersInfoW(u32, u32, ?*anyopaque, u32) callconv(.winapi) w.BOOL;
pub extern "user32" fn EnumChildWindows(w.HWND, *const fn (w.HWND, w.LPARAM) callconv(.winapi) w.BOOL, w.LPARAM) callconv(.winapi) w.BOOL;
pub extern "user32" fn IsWindowVisible(w.HWND) callconv(.winapi) w.BOOL;
pub extern "user32" fn IsZoomed(w.HWND) callconv(.winapi) w.BOOL;
pub extern "user32" fn SetForegroundWindow(w.HWND) callconv(.winapi) w.BOOL;
pub extern "user32" fn GetWindowTextLengthW(w.HWND) callconv(.winapi) i32;
pub extern "user32" fn GetSystemMetrics(i32) callconv(.winapi) i32;
pub extern "gdi32" fn CreateCompatibleDC(HDC) callconv(.winapi) HDC;
pub extern "gdi32" fn CreateCompatibleBitmap(HDC, i32, i32) callconv(.winapi) ?*anyopaque;
pub extern "gdi32" fn DeleteDC(HDC) callconv(.winapi) w.BOOL;
pub extern "gdi32" fn SelectObject(HDC, ?*anyopaque) callconv(.winapi) ?*anyopaque;
pub extern "gdi32" fn BitBlt(HDC, i32, i32, i32, i32, HDC, i32, i32, u32) callconv(.winapi) w.BOOL;
pub extern "gdi32" fn SetBkMode(HDC, i32) callconv(.winapi) i32;
pub extern "gdi32" fn GetTextMetricsW(HDC, *TEXTMETRICW) callconv(.winapi) w.BOOL;
pub extern "gdi32" fn GetTextExtentPoint32W(HDC, [*]const u16, i32, *SIZE) callconv(.winapi) w.BOOL;
pub extern "gdi32" fn Ellipse(HDC, i32, i32, i32, i32) callconv(.winapi) w.BOOL;
pub extern "gdi32" fn CreateDIBSection(HDC, *const BITMAPINFOHEADER, u32, *?[*]u8, ?*anyopaque, u32) callconv(.winapi) ?*anyopaque;
pub extern "kernel32" fn GlobalAlloc(u32, usize) callconv(.winapi) ?*anyopaque;
pub extern "kernel32" fn GlobalLock(?*anyopaque) callconv(.winapi) ?*anyopaque;
pub extern "kernel32" fn GlobalUnlock(?*anyopaque) callconv(.winapi) w.BOOL;
pub extern "kernel32" fn GlobalFree(?*anyopaque) callconv(.winapi) ?*anyopaque;
pub extern "kernel32" fn GetModuleHandleW(?[*:0]const u16) callconv(.winapi) ?w.HINSTANCE;
pub extern "dwmapi" fn DwmSetWindowAttribute(w.HWND, u32, *const anyopaque, u32) callconv(.winapi) i32;

pub const WM_PAINT: u32 = 0x000F;
pub const WM_CLOSE: u32 = 0x0010;
pub const WM_ERASEBKGND: u32 = 0x0014;
pub const WM_SETTINGCHANGE: u32 = 0x001A;
pub const WM_ENDSESSION: u32 = 0x0016;
pub const WM_KEYDOWN: u32 = 0x0100;
pub const WM_VSCROLL: u32 = 0x0115;
pub const WM_LBUTTONDOWN: u32 = 0x0201;
pub const WM_RBUTTONUP: u32 = 0x0205;
pub const WM_MOUSEWHEEL: u32 = 0x020A;
pub const WM_CTLCOLORBTN: u32 = 0x0135;
pub const WM_APP: u32 = 0x8000;
pub const WM_GETDLGCODE: u32 = 0x0087;

pub const DT_LEFT: u32 = 0x0;
pub const DT_CENTER: u32 = 0x1;
pub const DT_RIGHT: u32 = 0x2;
pub const DT_VCENTER: u32 = 0x4;
pub const DT_WORDBREAK: u32 = 0x10;
pub const DT_SINGLELINE: u32 = 0x20;
pub const DT_CALCRECT: u32 = 0x400;
pub const DT_NOPREFIX: u32 = 0x800;
pub const DT_PATH_ELLIPSIS: u32 = 0x4000;
pub const DT_END_ELLIPSIS: u32 = 0x8000;

pub const SB_VERT: i32 = 1;
pub const SIF_RANGE: u32 = 0x1;
pub const SIF_PAGE: u32 = 0x2;
pub const SIF_POS: u32 = 0x4;
pub const SIF_TRACKPOS: u32 = 0x10;
pub const SIF_ALL: u32 = 0x17;

pub const BS_AUTORADIOBUTTON: u32 = 0x9;
pub const BS_PUSHLIKE: u32 = 0x1000;
pub const BM_SETCHECK: u32 = 0x00F1;
pub const WS_GROUP: u32 = 0x0002_0000;
pub const WS_DISABLED: u32 = 0x0800_0000;
pub const EN_CHANGE: u32 = 0x0300;
pub const EN_KILLFOCUS: u32 = 0x0200;
pub const EM_SETCUEBANNER: u32 = 0x1501;
pub const MF_STRING: u32 = 0x0;
pub const MF_GRAYED: u32 = 0x1;
pub const TPM_RETURNCMD: u32 = 0x0100;
pub const TPM_RIGHTBUTTON: u32 = 0x0002;
pub const MK_SHIFT: usize = 0x4;
pub const VK_SHIFT: i32 = 0x10;

pub const SRCCOPY: u32 = 0x00CC_0020;

pub fn L(comptime s: []const u8) [:0]const u16 {
    return std.unicode.utf8ToUtf16LeStringLiteral(s);
}

/// UTF-8 to UTF-16 in a fixed buffer (cut at the end when it does not fit).
pub fn utf16(buf: []u16, s: []const u8) []u16 {
    var n: usize = 0;
    var it = std.unicode.Utf8View.initUnchecked(s).iterator();
    while (it.nextCodepoint()) |cp| {
        if (cp < 0x10000) {
            if (n + 1 > buf.len) break;
            buf[n] = @intCast(cp);
            n += 1;
        } else {
            if (n + 2 > buf.len) break;
            const v = cp - 0x10000;
            buf[n] = @intCast(0xD800 + (v >> 10));
            buf[n + 1] = @intCast(0xDC00 + (v & 0x3FF));
            n += 2;
        }
    }
    return buf[0..n];
}

/// Same, zero-terminated.
pub fn utf16z(buf: []u16, s: []const u8) [:0]u16 {
    const t = utf16(buf[0 .. buf.len - 1], s);
    buf[t.len] = 0;
    return buf[0..t.len :0];
}

pub fn textWidth(hdc: HDC, s: []const u16) i32 {
    if (s.len == 0) return 0;
    var sz: SIZE = undefined;
    if (GetTextExtentPoint32W(hdc, s.ptr, @intCast(s.len), &sz) == 0) return 0;
    return sz.cx;
}

pub fn textWidth8(hdc: HDC, s: []const u8) i32 {
    var b: [512]u16 = undefined;
    return textWidth(hdc, utf16(&b, s));
}

pub fn textHeight(hdc: HDC) i32 {
    var tm: TEXTMETRICW = undefined;
    if (GetTextMetricsW(hdc, &tm) == 0) return 16;
    return tm.tmHeight;
}

/// Draws UTF-8 text in `r` with DrawText flags.
pub fn drawText(hdc: HDC, s: []const u8, r: w.RECT, color: u32, flags: u32) void {
    var b: [1024]u16 = undefined;
    const t = utf16(&b, s);
    if (t.len == 0) return;
    var rr = r;
    _ = w.SetTextColor(hdc, color);
    _ = SetBkMode(hdc, 1);
    _ = DrawTextW(hdc, t.ptr, @intCast(t.len), &rr, flags | DT_NOPREFIX);
}

/// Draws UTF-8 text in one line, shortened in the middle with "…" when it
/// does not fit (keeps the start and, a bit longer, the end of paths and
/// commands).
pub fn drawMiddle(hdc: HDC, s: []const u8, r: w.RECT, color: u32, flags: u32) void {
    var b: [1024]u16 = undefined;
    const t = utf16(&b, s);
    const avail = r.right - r.left;
    if (t.len == 0 or avail <= 0) return;
    var out: [1024]u16 = undefined;
    var shown: []const u16 = t;
    if (textWidth(hdc, t) > avail) {
        var lo: usize = 0;
        var hi: usize = t.len - 1;
        while (lo < hi) {
            const mid = (lo + hi + 1) / 2;
            if (textWidth(hdc, middle(&out, t, mid)) <= avail) lo = mid else hi = mid - 1;
        }
        shown = middle(&out, t, lo);
    }
    var rr = r;
    _ = w.SetTextColor(hdc, color);
    _ = SetBkMode(hdc, 1);
    _ = DrawTextW(hdc, shown.ptr, @intCast(shown.len), &rr, flags | DT_NOPREFIX | DT_SINGLELINE);
}

fn middle(out: []u16, t: []const u16, keep: usize) []const u16 {
    const head = keep * 2 / 5;
    const tail = keep - head;
    @memcpy(out[0..head], t[0..head]);
    out[head] = 0x2026;
    @memcpy(out[head + 1 .. head + 1 + tail], t[t.len - tail ..]);
    return out[0 .. head + 1 + tail];
}

/// Height DrawText needs for wrapped UTF-8 text at `width`.
pub fn wrappedHeight(hdc: HDC, s: []const u8, width: i32) i32 {
    var b: [1024]u16 = undefined;
    const t = utf16(&b, s);
    if (t.len == 0) return 0;
    var r: w.RECT = .{ .left = 0, .top = 0, .right = width, .bottom = 0 };
    _ = DrawTextW(hdc, t.ptr, @intCast(t.len), &r, DT_WORDBREAK | DT_CALCRECT | DT_NOPREFIX);
    return r.bottom;
}

/// Puts UTF-8 text on the clipboard as Unicode text.
pub fn copyText(owner: ?w.HWND, s: []const u8) bool {
    const a = std.heap.page_allocator;
    const wide = std.unicode.utf8ToUtf16LeAllocZ(a, s) catch return false;
    defer a.free(wide);
    const bytes = (wide.len + 1) * 2;
    const mem = GlobalAlloc(0x0002, bytes) orelse return false; // GMEM_MOVEABLE
    const p = GlobalLock(mem) orelse {
        _ = GlobalFree(mem);
        return false;
    };
    const dst: [*]u16 = @ptrCast(@alignCast(p));
    @memcpy(dst[0 .. wide.len + 1], wide[0 .. wide.len + 1]);
    _ = GlobalUnlock(mem);
    if (OpenClipboard(owner) == 0) {
        _ = GlobalFree(mem);
        return false;
    }
    defer _ = CloseClipboard();
    _ = EmptyClipboard();
    if (SetClipboardData(13, mem) == null) { // CF_UNICODETEXT
        _ = GlobalFree(mem);
        return false;
    }
    return true;
}

/// Back buffer for one WM_PAINT: draw into `dc`, `finish` copies it out.
pub const Buffer = struct {
    ps: PAINTSTRUCT,
    hwnd: w.HWND,
    dc: HDC,
    bmp: ?*anyopaque,
    old: ?*anyopaque,
    rc: w.RECT,

    pub fn begin(hwnd: w.HWND) Buffer {
        var b: Buffer = undefined;
        b.hwnd = hwnd;
        const target = BeginPaint(hwnd, &b.ps);
        _ = w.GetClientRect(hwnd, &b.rc);
        b.dc = CreateCompatibleDC(target);
        b.bmp = CreateCompatibleBitmap(target, @max(1, b.rc.right), @max(1, b.rc.bottom));
        b.old = SelectObject(b.dc, b.bmp);
        return b;
    }

    pub fn finish(b: *Buffer) void {
        _ = BitBlt(b.ps.hdc, 0, 0, b.rc.right, b.rc.bottom, b.dc, 0, 0, SRCCOPY);
        _ = SelectObject(b.dc, b.old);
        _ = w.DeleteObject(b.bmp);
        _ = DeleteDC(b.dc);
        _ = EndPaint(b.hwnd, &b.ps);
    }
};

/// Saves the whole window (frame included) as a 32-bit BMP.
pub fn saveWindowBmp(hwnd: w.HWND, path: []const u8) !void {
    var wr: w.RECT = undefined;
    _ = GetWindowRect(hwnd, &wr);
    const width = wr.right - wr.left;
    const height = wr.bottom - wr.top;
    const screen = GetDC(null);
    defer _ = ReleaseDC(null, screen);
    const dc = CreateCompatibleDC(screen);
    defer _ = DeleteDC(dc);
    var bits: ?[*]u8 = null;
    const bi: BITMAPINFOHEADER = .{ .biWidth = width, .biHeight = -height };
    const bmp = CreateDIBSection(screen, &bi, 0, &bits, null, 0) orelse return error.NoBitmap;
    defer _ = w.DeleteObject(bmp);
    const old = SelectObject(dc, bmp);
    defer _ = SelectObject(dc, old);
    if (PrintWindow(hwnd, dc, 2) == 0) return error.PrintFailed; // PW_RENDERFULLCONTENT
    const size: usize = @intCast(width * height * 4);
    const f = try std.fs.cwd().createFile(path, .{});
    defer f.close();
    var hdr: [54]u8 = @splat(0);
    hdr[0] = 'B';
    hdr[1] = 'M';
    std.mem.writeInt(u32, hdr[2..6], @intCast(54 + size), .little);
    std.mem.writeInt(u32, hdr[10..14], 54, .little);
    std.mem.writeInt(u32, hdr[14..18], 40, .little);
    std.mem.writeInt(i32, hdr[18..22], width, .little);
    std.mem.writeInt(i32, hdr[22..26], -height, .little);
    std.mem.writeInt(u16, hdr[26..28], 1, .little);
    std.mem.writeInt(u16, hdr[28..30], 32, .little);
    try f.writeAll(&hdr);
    try f.writeAll(bits.?[0..size]);
}
