//! Notification-area icon ([gui] tray): status colour (icon resources 1-4:
//! plain, running, connecting, error), the address as tooltip, and a menu
//! (Show, Copy address, Restart, Exit). With it on, the X button hides the
//! window here; a balloon says so once (logs\..\tray-note-shown).

const std = @import("std");
const wx = @import("wx.zig");
const w = wx.w;

pub const WM_TRAY = wx.WM_APP + 8;
/// Menu command ids (WM_COMMAND to the window), after main.Id.
pub const cmd_show: u16 = 140;
pub const cmd_copy: u16 = 141;
pub const cmd_restart: u16 = 142;
pub const cmd_exit: u16 = 143;

pub const Look = enum(u8) { plain = 1, running = 2, connecting = 3, err = 4 };

const GUID = extern struct { a: u32 = 0, b: u16 = 0, c: u16 = 0, d: [8]u8 = @splat(0) };
const NOTIFYICONDATAW = extern struct {
    cbSize: u32 = @sizeOf(NOTIFYICONDATAW),
    hWnd: ?w.HWND = null,
    uID: u32 = 1,
    uFlags: u32 = 0,
    uCallbackMessage: u32 = 0,
    hIcon: ?w.HICON = null,
    szTip: [128]u16 = @splat(0),
    dwState: u32 = 0,
    dwStateMask: u32 = 0,
    szInfo: [256]u16 = @splat(0),
    uVersion: u32 = 0,
    szInfoTitle: [64]u16 = @splat(0),
    dwInfoFlags: u32 = 0,
    guidItem: GUID = .{},
    hBalloonIcon: ?w.HICON = null,
};
extern "shell32" fn Shell_NotifyIconW(u32, *NOTIFYICONDATAW) callconv(.winapi) w.BOOL;
extern "user32" fn CreatePopupMenu() callconv(.winapi) ?*anyopaque;
extern "user32" fn AppendMenuW(?*anyopaque, u32, usize, ?[*:0]const u16) callconv(.winapi) w.BOOL;
extern "user32" fn TrackPopupMenu(?*anyopaque, u32, i32, i32, i32, w.HWND, ?*const anyopaque) callconv(.winapi) w.BOOL;
extern "user32" fn DestroyMenu(?*anyopaque) callconv(.winapi) w.BOOL;
extern "user32" fn DestroyIcon(?w.HICON) callconv(.winapi) w.BOOL;
extern "user32" fn RegisterWindowMessageW([*:0]const u16) callconv(.winapi) u32;
extern "user32" fn SetMenuDefaultItem(?*anyopaque, u32, u32) callconv(.winapi) w.BOOL;

const NIM_ADD = 0;
const NIM_MODIFY = 1;
const NIM_DELETE = 2;
const NIM_SETVERSION = 4;
const NIF_MESSAGE = 0x1;
const NIF_ICON = 0x2;
const NIF_TIP = 0x4;
const NIF_INFO = 0x10;
const NIF_SHOWTIP = 0x80;

var shown = false;
var hwnd_: ?w.HWND = null;
var icon: ?w.HICON = null;
var look: Look = .plain;
var tip: [128]u16 = @splat(0);
pub var taskbar_created: u32 = 0;

fn loadIcon(inst: ?w.HINSTANCE, l: Look, size: i32) ?w.HICON {
    return w.LoadImageW(inst, @intFromEnum(l), w.IMAGE_ICON, size, size, 0);
}

fn data() NOTIFYICONDATAW {
    var d: NOTIFYICONDATAW = .{ .hWnd = hwnd_, .uFlags = NIF_MESSAGE | NIF_ICON | NIF_TIP | NIF_SHOWTIP, .uCallbackMessage = WM_TRAY, .hIcon = icon };
    d.szTip = tip;
    return d;
}

pub fn isShown() bool {
    return shown;
}

/// Shows or hides the icon (the setting changed or the window starts).
pub fn set(hwnd: w.HWND, inst: ?w.HINSTANCE, on: bool, size: i32) void {
    hwnd_ = hwnd;
    if (taskbar_created == 0) taskbar_created = RegisterWindowMessageW(wx.L("TaskbarCreated"));
    if (on == shown) return;
    if (on) {
        if (icon == null) icon = loadIcon(inst, look, size);
        var d = data();
        if (Shell_NotifyIconW(NIM_ADD, &d) == 0) return;
        d.uVersion = 4; // NOTIFYICON_VERSION_4
        _ = Shell_NotifyIconW(NIM_SETVERSION, &d);
        shown = true;
    } else remove();
}

pub fn remove() void {
    if (!shown) return;
    var d = data();
    _ = Shell_NotifyIconW(NIM_DELETE, &d);
    shown = false;
}

/// Explorer restarted: add the icon again.
pub fn readd(inst: ?w.HINSTANCE, size: i32) void {
    if (!shown) return;
    shown = false;
    set(hwnd_.?, inst, true, size);
}

/// New state colour and tooltip (no-op when nothing changed).
pub fn update(inst: ?w.HINSTANCE, l: Look, text: []const u8, size: i32) void {
    var t: [128]u16 = @splat(0);
    const n = std.unicode.utf8ToUtf16Le(t[0..127], text[0..cut(text, 127)]) catch 0;
    t[n] = 0;
    const same_tip = std.mem.eql(u16, &t, &tip);
    if (l == look and same_tip and icon != null) return;
    tip = t;
    if (l != look or icon == null) {
        const old = icon;
        look = l;
        icon = loadIcon(inst, l, size);
        if (shown) {
            var d = data();
            _ = Shell_NotifyIconW(NIM_MODIFY, &d);
        }
        if (old) |o| _ = DestroyIcon(o);
        return;
    }
    if (shown) {
        var d = data();
        _ = Shell_NotifyIconW(NIM_MODIFY, &d);
    }
}

/// A UTF-8 prefix of at most `max` UTF-16 units.
fn cut(s: []const u8, max: usize) usize {
    var units: usize = 0;
    var i: usize = 0;
    while (i < s.len) {
        const l = std.unicode.utf8ByteSequenceLength(s[i]) catch 1;
        const u: usize = if (l == 4) 2 else 1;
        if (units + u > max or i + l > s.len) break;
        units += u;
        i += l;
    }
    return i;
}

pub fn balloon(title: []const u8, text: []const u8) void {
    if (!shown) return;
    var d = data();
    d.uFlags = NIF_INFO;
    _ = std.unicode.utf8ToUtf16Le(d.szInfoTitle[0..63], title[0..cut(title, 63)]) catch 0;
    _ = std.unicode.utf8ToUtf16Le(d.szInfo[0..255], text[0..cut(text, 255)]) catch 0;
    d.dwInfoFlags = 0x1; // NIIF_INFO
    _ = Shell_NotifyIconW(NIM_MODIFY, &d);
}

pub const MenuTexts = struct { show: []const u8, copy: []const u8, restart: []const u8, exit: []const u8, can_copy: bool, can_restart: bool };

pub fn menu(hwnd: w.HWND, x: i32, y: i32, t: MenuTexts) void {
    const m = CreatePopupMenu() orelse return;
    defer _ = DestroyMenu(m);
    var b: [128]u16 = undefined;
    _ = AppendMenuW(m, 0, cmd_show, wx.utf16z(&b, t.show).ptr);
    _ = AppendMenuW(m, if (t.can_copy) 0 else 0x1, cmd_copy, wx.utf16z(&b, t.copy).ptr); // MF_GRAYED
    _ = AppendMenuW(m, if (t.can_restart) 0 else 0x1, cmd_restart, wx.utf16z(&b, t.restart).ptr);
    _ = AppendMenuW(m, 0x800, 0, null); // MF_SEPARATOR
    _ = AppendMenuW(m, 0, cmd_exit, wx.utf16z(&b, t.exit).ptr);
    _ = SetMenuDefaultItem(m, cmd_show, 0);
    _ = wx.SetForegroundWindow(hwnd);
    _ = TrackPopupMenu(m, 0x2 | 0x20, x, y, 0, hwnd, null); // TPM_RIGHTBUTTON | TPM_BOTTOMALIGN
    _ = wx.PostMessageW(hwnd, 0, 0, 0); // WM_NULL: the menu closes on the next click elsewhere
}
