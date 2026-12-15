//! The log view: a painted, virtual list of the ring's lines that pass the
//! filter. Activity lines are drawn in columns (time, tool, subject,
//! outcome, duration) with the outcome in green / amber / red; other lines
//! in the colour of their kind. Click selects, Shift+click extends,
//! Ctrl+C copies, Ctrl+A selects all, right click offers the same.
//! Sticks to the newest line unless the user scrolled up.

const std = @import("std");
const wx = @import("wx.zig");
const w = wx.w;
const gdi = @import("ferrumscope/gdi.zig");
const theme = @import("ferrumscope/theme.zig");
const model = @import("model.zig");

const pal = theme.pal;
const L = wx.L;

pub const class_name = L("DevSpaceLogView");

pub const Texts = struct {
    empty: []const u8 = "",
    empty_filtered: []const u8 = "",
    copy: []const u8 = "Copy",
    copy_all: []const u8 = "Copy all",
};

const State = struct {
    hwnd: ?w.HWND = null,
    ring: *model.Ring = undefined,
    labels: model.Labels = undefined,
    texts: Texts = .{},
    font: ?w.HFONT = null,
    bold: ?w.HFONT = null,
    dpi: u32 = 96,
    rows: std.ArrayList(u64) = .empty,
    top: usize = 0,
    follow: bool = true,
    sel_a: ?u64 = null,
    sel_b: ?u64 = null,
    filter: model.Filter = .all,
    details: bool = false,
    query: [256]u8 = undefined,
    query_len: usize = 0,
    row_h: i32 = 20,
};

var s: State = .{};
const gpa = std.heap.page_allocator;

pub fn register(inst: ?w.HINSTANCE) void {
    const wc: w.WNDCLASSEXW = .{
        .style = 0x0008 | 0x0002 | 0x0001, // CS_DBLCLKS | CS_HREDRAW | CS_VREDRAW
        .lpfnWndProc = proc,
        .hInstance = inst,
        .hCursor = w.LoadCursorW(null, @ptrFromInt(w.IDC_ARROW)),
        .lpszClassName = class_name,
    };
    _ = w.RegisterClassExW(&wc);
}

pub fn create(parent: w.HWND, inst: ?w.HINSTANCE, ring: *model.Ring, labels: model.Labels, texts: Texts) ?w.HWND {
    s.ring = ring;
    s.labels = labels;
    s.texts = texts;
    s.hwnd = w.CreateWindowExW(0, class_name, null, w.WS_CHILD | w.WS_VISIBLE | wx.w.WS_VSCROLL | w.WS_TABSTOP, 0, 0, 10, 10, parent, null, inst, null);
    return s.hwnd;
}

pub fn setFonts(font: ?w.HFONT, bold: ?w.HFONT, dpi: u32) void {
    s.font = font;
    s.bold = bold;
    s.dpi = dpi;
    const dc = wx.GetDC(s.hwnd);
    defer _ = wx.ReleaseDC(s.hwnd, dc);
    const old = wx.SelectObject(dc, font);
    s.row_h = wx.textHeight(dc) + px(6);
    _ = wx.SelectObject(dc, old);
    update();
}

/// Scrollbar colours follow the theme (dark scrollbar on Windows 10 1809+).
pub fn themeChanged() void {
    const h = s.hwnd orelse return;
    _ = w.SetWindowTheme(h, if (theme.is_dark) L("DarkMode_Explorer") else L("Explorer"), null);
    _ = w.InvalidateRect(h, null, 0);
}

pub fn setFilter(f: model.Filter, details: bool, query: []const u8) void {
    s.filter = f;
    s.details = details;
    const n = @min(query.len, s.query.len);
    @memcpy(s.query[0..n], query[0..n]);
    s.query_len = n;
    s.follow = true;
    update();
}

fn px(v: i32) i32 {
    return @divTrunc(v * @as(i32, @intCast(s.dpi)) + 48, 96);
}

fn pageRows() usize {
    const h = s.hwnd orelse return 1;
    var rc: w.RECT = undefined;
    _ = w.GetClientRect(h, &rc);
    const inner = rc.bottom - 2 * px(4);
    return @intCast(@max(1, @divTrunc(inner, s.row_h)));
}

/// New lines arrived or the filter changed: rebuild the visible rows.
pub fn update() void {
    const h = s.hwnd orelse return;
    const top_seq: ?u64 = if (s.top < s.rows.items.len) s.rows.items[s.top] else null;
    s.rows.clearRetainingCapacity();
    {
        s.ring.mutex.lock();
        defer s.ring.mutex.unlock();
        var seq = s.ring.oldest();
        while (seq < s.ring.total) : (seq += 1) {
            const e = s.ring.get(seq).?;
            if (model.visible(e, s.filter, s.details, s.query[0..s.query_len])) s.rows.append(gpa, seq) catch break;
        }
    }
    const page = pageRows();
    const n = s.rows.items.len;
    if (s.follow or top_seq == null) {
        s.top = if (n > page) n - page else 0;
    } else {
        s.top = 0;
        for (s.rows.items, 0..) |q, i| if (q >= top_seq.?) {
            s.top = i;
            break;
        };
        s.top = @min(s.top, if (n > page) n - page else 0);
    }
    syncScroll();
    _ = w.InvalidateRect(h, null, 0);
}

fn syncScroll() void {
    const h = s.hwnd orelse return;
    const si: wx.SCROLLINFO = .{
        .fMask = wx.SIF_RANGE | wx.SIF_PAGE | wx.SIF_POS | 0x8, // SIF_DISABLENOSCROLL
        .nMin = 0,
        .nMax = @intCast(@max(s.rows.items.len, 1) - 1),
        .nPage = @intCast(pageRows()),
        .nPos = @intCast(s.top),
    };
    _ = wx.SetScrollInfo(h, wx.SB_VERT, &si, 1);
}

fn scrollTo(top: isize) void {
    const page = pageRows();
    const n = s.rows.items.len;
    const max_top: isize = @intCast(if (n > page) n - page else 0);
    s.top = @intCast(std.math.clamp(top, 0, max_top));
    s.follow = s.top == @as(usize, @intCast(max_top));
    syncScroll();
    if (s.hwnd) |h| _ = w.InvalidateRect(h, null, 0);
}

fn rowAt(y: i32) ?usize {
    if (y < px(4)) return null;
    const i = s.top + @as(usize, @intCast(@divTrunc(y - px(4), s.row_h)));
    return if (i < s.rows.items.len) i else null;
}

fn isSelected(seq: u64) bool {
    const a = s.sel_a orelse return false;
    const b = s.sel_b orelse a;
    return seq >= @min(a, b) and seq <= @max(a, b);
}

/// Text of the selected rows (or all visible rows), one per line.
fn copyRows(all: bool) void {
    var out: std.ArrayList(u8) = .empty;
    defer out.deinit(gpa);
    s.ring.mutex.lock();
    for (s.rows.items) |seq| {
        if (!all and !isSelected(seq)) continue;
        const e = s.ring.get(seq) orelse continue;
        out.print(gpa, "{s}  {s}\r\n", .{ e.time, e.slice() }) catch break;
    }
    s.ring.mutex.unlock();
    if (out.items.len > 0) _ = wx.copyText(s.hwnd, out.items);
}

fn contextMenu(hwnd: w.HWND) void {
    const m = wx.CreatePopupMenu() orelse return;
    defer _ = wx.DestroyMenu(m);
    var b1: [64]u16 = undefined;
    var b2: [64]u16 = undefined;
    _ = wx.AppendMenuW(m, if (s.sel_a == null) wx.MF_GRAYED else wx.MF_STRING, 1, wx.utf16z(&b1, s.texts.copy).ptr);
    _ = wx.AppendMenuW(m, if (s.rows.items.len == 0) wx.MF_GRAYED else wx.MF_STRING, 2, wx.utf16z(&b2, s.texts.copy_all).ptr);
    var pt: w.POINT = undefined;
    _ = wx.GetCursorPos(&pt);
    switch (wx.TrackPopupMenu(m, wx.TPM_RETURNCMD | wx.TPM_RIGHTBUTTON, pt.x, pt.y, 0, hwnd, null)) {
        1 => copyRows(false),
        2 => copyRows(true),
        else => {},
    }
}

fn proc(hwnd: w.HWND, msg: u32, wp: w.WPARAM, lp: w.LPARAM) callconv(.winapi) w.LRESULT {
    switch (msg) {
        wx.WM_PAINT => {
            paint(hwnd);
            return 0;
        },
        wx.WM_ERASEBKGND => return 1,
        w.WM_SIZE => {
            if (s.follow) scrollTo(std.math.maxInt(i32)) else scrollTo(@intCast(s.top));
            return 0;
        },
        wx.WM_VSCROLL => {
            var si: wx.SCROLLINFO = .{ .fMask = wx.SIF_ALL };
            _ = wx.GetScrollInfo(hwnd, wx.SB_VERT, &si);
            const page: isize = @intCast(pageRows());
            const top: isize = @intCast(s.top);
            const next: isize = switch (wp & 0xFFFF) {
                0 => top - 1, // SB_LINEUP
                1 => top + 1,
                2 => top - page,
                3 => top + page,
                4, 5 => si.nTrackPos, // SB_THUMBPOSITION, SB_THUMBTRACK
                6 => 0, // SB_TOP
                7 => std.math.maxInt(i32), // SB_BOTTOM
                else => top,
            };
            scrollTo(next);
            return 0;
        },
        wx.WM_MOUSEWHEEL => {
            const delta: i16 = @bitCast(@as(u16, @truncate(wp >> 16)));
            var lines: u32 = 3;
            _ = wx.SystemParametersInfoW(0x0068, 0, &lines, 0); // SPI_GETWHEELSCROLLLINES
            const step: isize = @divTrunc(@as(isize, delta) * @as(isize, @intCast(@min(lines, 20))), 120);
            scrollTo(@as(isize, @intCast(s.top)) - step);
            return 0;
        },
        wx.WM_LBUTTONDOWN => {
            _ = w.SetFocus(hwnd);
            const y: i32 = @as(i16, @bitCast(@as(u16, @truncate(@as(usize, @bitCast(lp)) >> 16))));
            if (rowAt(y)) |i| {
                const seq = s.rows.items[i];
                if (wp & wx.MK_SHIFT != 0 and s.sel_a != null) s.sel_b = seq else {
                    s.sel_a = seq;
                    s.sel_b = seq;
                }
            } else {
                s.sel_a = null;
                s.sel_b = null;
            }
            _ = w.InvalidateRect(hwnd, null, 0);
            return 0;
        },
        wx.WM_RBUTTONUP => {
            contextMenu(hwnd);
            return 0;
        },
        wx.WM_GETDLGCODE => return 0x0001, // DLGC_WANTARROWS
        wx.WM_KEYDOWN => {
            const ctrl = w.GetKeyState(w.VK_CONTROL) < 0;
            const page: isize = @intCast(pageRows());
            const top: isize = @intCast(s.top);
            switch (wp) {
                'C' => if (ctrl) copyRows(s.sel_a == null),
                'A' => if (ctrl and s.rows.items.len > 0) {
                    s.sel_a = s.rows.items[0];
                    s.sel_b = s.rows.items[s.rows.items.len - 1];
                    _ = w.InvalidateRect(hwnd, null, 0);
                },
                0x26 => scrollTo(top - 1), // up
                0x28 => scrollTo(top + 1), // down
                0x21 => scrollTo(top - page), // page up
                0x22 => scrollTo(top + page),
                0x24 => scrollTo(0), // home
                0x23 => scrollTo(std.math.maxInt(i32)), // end
                else => return w.DefWindowProcW(hwnd, msg, wp, lp),
            }
            return 0;
        },
        else => {},
    }
    return w.DefWindowProcW(hwnd, msg, wp, lp);
}


fn paint(hwnd: w.HWND) void {
    var b = wx.Buffer.begin(hwnd);
    defer b.finish();
    const dc = b.dc;
    const rc = b.rc;
    gdi.fillRect(dc, rc, pal.value_bg);
    const old_font = wx.SelectObject(dc, s.font);
    defer _ = wx.SelectObject(dc, old_font);
    const pad = px(8);
    const gap = px(12);

    if (s.rows.items.len == 0) {
        const msg = if (s.filter == .all and s.query_len == 0) s.texts.empty else s.texts.empty_filtered;
        const r: w.RECT = .{ .left = rc.left + pad * 3, .top = rc.top + pad * 3, .right = rc.right - pad * 3, .bottom = rc.bottom };
        wx.drawText(dc, msg, r, pal.muted, wx.DT_WORDBREAK | wx.DT_CENTER);
        return;
    }

    const time_w = wx.textWidth8(dc, "00:00:00");
    var tool_w: i32 = wx.textWidth8(dc, "bash_jobs");
    const dur_w = wx.textWidth8(dc, "00 min 00 s");
    const page = pageRows();
    const end = @min(s.rows.items.len, s.top + page + 1);

    // Copies of the rows on screen (the ring keeps changing).
    var shown: [128]model.Entry = undefined;
    var count: usize = 0;
    {
        s.ring.mutex.lock();
        defer s.ring.mutex.unlock();
        for (s.rows.items[s.top..end]) |seq| {
            if (count == shown.len) break;
            const e = s.ring.get(seq) orelse continue;
            shown[count] = e.*;
            count += 1;
        }
    }
    const width = rc.right - rc.left;
    for (shown[0..count]) |*e| if (e.kind.isTool()) {
        if (model.split(e.slice(), s.labels)) |p| tool_w = @max(tool_w, wx.textWidth8(dc, p.tool));
    };
    tool_w = @min(tool_w, @divTrunc(width, 4));

    var y = rc.top + px(4);
    for (shown[0..count], s.top..) |*e, i| {
        const row: w.RECT = .{ .left = rc.left, .top = y, .right = rc.right, .bottom = y + s.row_h };
        const seq = s.rows.items[i];
        if (isSelected(seq)) gdi.fillRect(dc, row, pal.accent_bg);
        const flags = wx.DT_SINGLELINE | wx.DT_VCENTER;
        var x = rc.left + pad;
        wx.drawText(dc, &e.time, .{ .left = x, .top = y, .right = x + time_w, .bottom = row.bottom }, pal.muted, flags);
        x += time_w + gap;
        const right = rc.right - pad;
        const parts = if (e.kind.isTool()) model.split(e.slice(), s.labels) else null;
        if (parts) |p| {
            wx.drawText(dc, p.tool, .{ .left = x, .top = y, .right = x + tool_w, .bottom = row.bottom }, pal.accent, flags | wx.DT_END_ELLIPSIS);
            x += tool_w + gap;
            const dur_l = right - dur_w;
            wx.drawText(dc, p.duration, .{ .left = dur_l, .top = y, .right = right, .bottom = row.bottom }, pal.muted, flags | wx.DT_RIGHT);
            const avail = dur_l - gap - x;
            const out_w = @min(wx.textWidth8(dc, p.outcome), if (p.subject.len == 0) avail else @divTrunc(avail * 9, 20));
            const out_l = dur_l - gap - out_w;
            const tone: u32 = switch (e.kind) {
                .tool_ok => pal.good,
                .tool_warn => pal.warn,
                else => pal.bad,
            };
            wx.drawText(dc, p.outcome, .{ .left = out_l, .top = y, .right = dur_l - gap, .bottom = row.bottom }, tone, flags | wx.DT_END_ELLIPSIS);
            if (p.subject.len > 0) wx.drawMiddle(dc, p.subject, .{ .left = x, .top = y, .right = out_l - gap, .bottom = row.bottom }, pal.text, flags);
        } else {
            const color: u32 = switch (e.kind) {
                .err => pal.bad,
                .detail => pal.muted,
                else => pal.text,
            };
            wx.drawText(dc, e.slice(), .{ .left = x, .top = y, .right = right, .bottom = row.bottom }, color, flags | wx.DT_END_ELLIPSIS);
        }
        y += s.row_h;
    }
}
