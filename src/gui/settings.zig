//! The "Ustawienia" view, inside the main window (the tab next to
//! "Przegląd"): local address, folders and access, language, theme and
//! activity lines, the tunnel and the secret path.
//!
//! The form edits devspace.toml in place (config.setValues: comments, layout
//! and unknown keys stay; only changed keys are written; the result must
//! parse as a valid config or nothing is written). Field problems are shown
//! under the field. Language, theme and activity lines apply at once; the
//! rest says when a restart is needed and offers it. Edits made to the file
//! by hand show up here automatically (polled), unless the form has unsaved
//! changes, in which case the footer says so.
//!
//! The permanent Cloudflare address lives in cloudflare-tunnel.json next to
//! devspace.toml (as in Go); Save writes or removes that file.

const std = @import("std");
const core = @import("devspace_core");
const wx = @import("wx.zig");
const w = wx.w;
const gdi = @import("ferrumscope/gdi.zig");
const theme = @import("ferrumscope/theme.zig");
const skin = @import("ferrumscope/skin.zig");
const main = @import("main.zig");
const startup = @import("startup.zig");
const toolstatus = @import("toolstatus.zig");

const config = core.config;
const toml = core.toml;
const i18n = core.i18n;
const Mode = core.access.Mode;
const Provider = config.TunnelProvider;
const L = wx.L;
const pal = theme.pal;
const gpa = std.heap.page_allocator;
const log = core.log;

pub const page_class = L("DevSpaceSettingsPage");
const content_class = L("DevSpaceSettingsContent");
const named_file = "cloudflare-tunnel.json";

const C = enum(u16) {
    host = 200,
    port,
    roots,
    roots_add,
    roots_remove,
    roots_default,
    mode_full,
    mode_roots,
    mode_off,
    extra,
    extra_add,
    extra_remove,
    lang,
    theme_system,
    theme_light,
    theme_dark,
    act_short,
    act_off,
    provider,
    ngrok_domain,
    ngrok_path,
    ngrok_browse,
    cf_host,
    cf_token,
    cf_copy,
    cf_remove,
    secret,
    secret_copy,
    secret_off,
    secret_new,
    save,
    revert,
    restart,
    ro,
    ro_add,
    ro_remove,
    ord_check0,
    ord_check1,
    ord_check2,
    ord_check3,
    ord_up0,
    ord_up1,
    ord_up2,
    ord_up3,
    ord_down0,
    ord_down1,
    ord_down2,
    ord_down3,
    ord_default,
    start_server,
    start_with_windows,
    startup_run,
    tray,
    shortcut_fix,
    reset_all,
    reset_new_secret,
    reset_do,
    reset_cancel,
    reset_server,
    reset_look,
    reset_start,
    update_auto,
    update_check,
    update_install,
    update_changes,
    update_rollback,
};
const n_order = config.default_order.len;

fn ordC(base: C, i: usize) C {
    return @enumFromInt(@intFromEnum(base) + i);
}
const n_c = @typeInfo(C).@"enum".fields.len;
var ctls: [n_c]?w.HWND = @splat(null);

fn hc(c: C) ?w.HWND {
    return ctls[@intFromEnum(c) - 200];
}

const Field = enum { host, port, roots, extra, ro, ngrok_domain, ngrok_path, cf_host, cf_token, secret, startup };
const n_fields = @typeInfo(Field).@"enum".fields.len;

const Buf = struct {
    b: [600]u8 = undefined,
    n: usize = 0,
    fn set(x: *Buf, s: []const u8) void {
        const n = @min(s.len, x.b.len);
        @memcpy(x.b[0..n], s[0..n]);
        x.n = n;
    }
    fn get(x: *const Buf) []const u8 {
        return x.b[0..x.n];
    }
};

var errs: [n_fields]Buf = @splat(.{});
var file_problem: Buf = .{};

// ------------------------------------------------------------------ form state

const Form = struct {
    roots: std.ArrayList([]const u8) = .empty,
    extra: std.ArrayList([]const u8) = .empty,
    ro: std.ArrayList([]const u8) = .empty,
    mode: Mode = .full,
    provider: Provider = .auto,
    /// Tunnel order as shown (slot i); `enabled[i]` is slot i's checkbox.
    order: [n_order]config.OrderName = config.default_order,
    enabled: [n_order]bool = @splat(true),
    /// `tunnel.order` is in the file (or the user changed the list).
    order_explicit: bool = false,
    theme: theme.Mode = .system,
    activity_on: bool = true,
    start_server: bool = true,
    start_with_windows: bool = false,
    startup_run: bool = true,
    tray: bool = false,
    update_auto: bool = true,
    /// The Startup shortcut points to another exe (shown with "Fix shortcut").
    shortcut_stale: bool = false,
    lang: Buf = .{},
    secret: Buf = .{},
};
var form: Form = .{};
/// Values as loaded (for writing only what changed).
var snap_arena = std.heap.ArenaAllocator.init(gpa);
var snapshot: [n_keys]toml.Value = undefined;
var dirty = false;
var loading = false;
/// The ngrok path field is settled (loaded, left, browsed or saved): its
/// program may be asked for --version. False while it is being typed.
var ngrok_probe = true;

const Status = enum { none, unsaved, saved, file_changed, reloaded, failed, reset_done };
/// "Restore default settings" asks first (inline, under the button).
var confirm_reset = false;
var status: Status = .none;
var status_text: Buf = .{};

var page: ?w.HWND = null;
var content: ?w.HWND = null;
var scroll: i32 = 0;
var content_h: i32 = 0;

const Stamp = struct { a: i128 = 0, b: u64 = 0, c: i128 = 0, d: u64 = 0 };
var last_stamp: Stamp = .{};

// ------------------------------------------------------------------ keys

const Key = struct { table: []const u8, key: []const u8 };
const keys = [_]Key{
    .{ .table = "server", .key = "host" },
    .{ .table = "server", .key = "port" },
    .{ .table = "server", .key = "secret_path" },
    .{ .table = "server", .key = "lang" },
    .{ .table = "workspaces", .key = "roots" },
    .{ .table = "access", .key = "mode" },
    .{ .table = "access", .key = "read_write" },
    .{ .table = "access", .key = "read_only" },
    .{ .table = "tunnel", .key = "provider" },
    .{ .table = "tunnel.ngrok", .key = "domain" },
    .{ .table = "tunnel.ngrok", .key = "path" },
    .{ .table = "logging", .key = "activity" },
    .{ .table = "gui", .key = "theme" },
    .{ .table = "gui", .key = "start_server" },
    .{ .table = "gui", .key = "start_with_windows" },
    .{ .table = "gui", .key = "startup_run" },
    .{ .table = "gui", .key = "tray" },
    .{ .table = "gui", .key = "update_check" },
};
const n_keys = keys.len;

fn valueEq(a: toml.Value, b: toml.Value) bool {
    if (std.meta.activeTag(a) != std.meta.activeTag(b)) return false;
    return switch (a) {
        .string => |s| std.mem.eql(u8, s, b.string),
        .integer => |i| i == b.integer,
        .boolean => |x| x == b.boolean,
        .array => |xs| blk: {
            if (xs.len != b.array.len) break :blk false;
            for (xs, b.array) |x, y| if (!valueEq(x, y)) break :blk false;
            break :blk true;
        },
    };
}

fn strings(a: std.mem.Allocator, list: []const []const u8) toml.Value {
    const out = a.alloc(toml.Value, list.len) catch return .{ .array = &.{} };
    for (list, out) |s, *v| v.* = .{ .string = s };
    return .{ .array = out };
}

/// The form as toml values, in `keys` order.
fn current(a: std.mem.Allocator) [n_keys]toml.Value {
    const port = std.fmt.parseInt(i64, std.mem.trim(u8, editText(a, .port), " "), 10) catch 0;
    return .{
        .{ .string = std.mem.trim(u8, editText(a, .host), " ") },
        .{ .integer = port },
        .{ .string = form.secret.get() },
        .{ .string = form.lang.get() },
        strings(a, form.roots.items),
        .{ .string = @tagName(form.mode) },
        strings(a, form.extra.items),
        strings(a, form.ro.items),
        .{ .string = @tagName(form.provider) },
        .{ .string = cleanDomain(editText(a, .ngrok_domain)) },
        .{ .string = std.mem.trim(u8, editText(a, .ngrok_path), " \"") },
        .{ .string = if (form.activity_on) "short" else "off" },
        .{ .string = theme.modeName(form.theme) },
        .{ .boolean = form.start_server },
        .{ .boolean = form.start_with_windows },
        .{ .boolean = form.startup_run },
        .{ .boolean = form.tray },
        .{ .boolean = form.update_auto },
    };
}

fn cleanDomain(s: []const u8) []const u8 {
    var d = std.mem.trim(u8, s, " /");
    for ([_][]const u8{ "https://", "http://" }) |p| if (std.ascii.startsWithIgnoreCase(d, p)) {
        d = d[p.len..];
    };
    return std.mem.trimRight(u8, d, "/");
}

// ------------------------------------------------------------------ controls

fn editText(a: std.mem.Allocator, c: C) []const u8 {
    const h = hc(c) orelse return "";
    var b: [2048]u16 = undefined;
    const n: usize = @intCast(@max(0, w.GetWindowTextW(h, &b, b.len)));
    return std.unicode.utf16LeToUtf8Alloc(a, b[0..n]) catch "";
}

fn setEdit(c: C, s: []const u8) void {
    var b: [2048]u16 = undefined;
    if (hc(c)) |h| _ = w.SetWindowTextW(h, wx.utf16z(&b, s).ptr);
}

fn check(c: C, on: bool) void {
    if (hc(c)) |h| _ = w.SendMessageW(h, wx.BM_SETCHECK, @intFromBool(on), 0);
}

fn make(parent: w.HWND, c: C, class: [*:0]const u16, ex: u32, style: u32) void {
    ctls[@intFromEnum(c) - 200] = w.CreateWindowExW(ex, class, null, w.WS_CHILD | w.WS_VISIBLE | style, 0, 0, 10, 10, parent, @ptrFromInt(@intFromEnum(c)), main.app.inst, null);
}

fn button(parent: w.HWND, c: C, style: u32) void {
    make(parent, c, L("BUTTON"), 0, w.WS_TABSTOP | style);
}

fn edit(parent: w.HWND, c: C, style: u32) void {
    make(parent, c, L("EDIT"), w.WS_EX_CLIENTEDGE, w.WS_TABSTOP | w.ES_AUTOHSCROLL | style);
}

const LBS_NOTIFY: u32 = 0x1;
const LBS_NOINTEGRALHEIGHT: u32 = 0x100;
const LB_ADDSTRING: u32 = 0x180;
const LB_RESETCONTENT: u32 = 0x184;
const LB_SETCURSEL: u32 = 0x186;
const LB_GETCURSEL: u32 = 0x188;
const LB_GETITEMHEIGHT: u32 = 0x1A1;
const CB_SETITEMHEIGHT: u32 = 0x153;
const CB_SETMINVISIBLE: u32 = 0x1701;
const CB_GETCOMBOBOXINFO: u32 = 0x164;
const CB_GETDROPPEDSTATE: u32 = 0x157;
const CBN_CLOSEUP: u32 = 8;
const CBS_OWNERDRAWFIXED: u32 = 0x10;
const CBS_HASSTRINGS: u32 = 0x200;
const WM_DRAWITEM: u32 = 0x2B;
const LB_GETTOPINDEX: u32 = 0x18E;
const LB_SETTOPINDEX: u32 = 0x197;

// ------------------------------------------------------- language list

const DRAWITEMSTRUCT = extern struct { CtlType: u32, CtlID: u32, itemID: u32, itemAction: u32, itemState: u32, hwndItem: ?w.HWND, hDC: wx.HDC, rcItem: w.RECT, itemData: usize };
const COMBOBOXINFO = extern struct { cbSize: u32 = @sizeOf(COMBOBOXINFO), rcItem: w.RECT = undefined, rcButton: w.RECT = undefined, stateButton: u32 = 0, hwndCombo: ?w.HWND = null, hwndItem: ?w.HWND = null, hwndList: ?w.HWND = null };
const SubclassProc = fn (w.HWND, u32, w.WPARAM, w.LPARAM, usize, usize) callconv(.winapi) w.LRESULT;
extern "comctl32" fn SetWindowSubclass(w.HWND, *const SubclassProc, usize, usize) callconv(.winapi) w.BOOL;
extern "comctl32" fn DefSubclassProc(w.HWND, u32, w.WPARAM, w.LPARAM) callconv(.winapi) w.LRESULT;
extern "user32" fn SystemParametersInfoW(u32, u32, ?*anyopaque, u32) callconv(.winapi) w.BOOL;
extern "kernel32" fn GetTickCount() callconv(.winapi) u32;
extern "user32" fn DrawTextW(wx.HDC, [*]const u16, i32, *w.RECT, u32) callconv(.winapi) i32;

/// Row height: the tallest name (DT_CALCRECT with the fallback fonts GDI
/// picks for each script) plus room, so no script is clipped.
extern "gdi32" fn GetDeviceCaps(?*anyopaque, i32) callconv(.winapi) i32;
fn sysDpi() u32 {
    const dc = wx.GetDC(null);
    defer _ = wx.ReleaseDC(null, dc);
    const v = GetDeviceCaps(dc, 90); // LOGPIXELSY: the system DPI
    return if (v > 0) @intCast(v) else 96;
}

fn langRowHeight() i32 {
    const ct = content orelse return px(28);
    const dc = wx.GetDC(ct);
    defer _ = wx.ReleaseDC(ct, dc);
    const old = wx.SelectObject(dc, main.app.font);
    defer _ = wx.SelectObject(dc, old);
    var hmax: i32 = wx.textHeight(dc);
    var b: [128]u16 = undefined;
    for (native) |n| {
        const z = wx.utf16z(&b, n[1]);
        var r: w.RECT = .{ .left = 0, .top = 0, .right = 1000, .bottom = 0 };
        _ = DrawTextW(dc, z.ptr, @intCast(z.len), &r, 0x400 | 0x20 | 0x800); // DT_CALCRECT | DT_SINGLELINE | DT_NOPREFIX
        hmax = @max(hmax, r.bottom - r.top);
    }
    return hmax + px(10);
}

/// Every row on one baseline: the text box is the base font's height,
/// centred in the row, whatever script the name uses.
fn drawLangItem(d: *const DRAWITEMSTRUCT) void {
    if (d.itemID == 0xFFFFFFFF) return;
    const selected = d.itemState & 0x1 != 0; // ODS_SELECTED
    const field = d.itemState & 0x1000 != 0; // ODS_COMBOBOXEDIT
    gdi.fillRect(d.hDC, d.rcItem, if (selected and !field) pal.hover_bg else pal.value_bg);
    var b: [256]u16 = undefined;
    const n = w.SendMessageW(d.hwndItem.?, 0x148, d.itemID, @bitCast(@intFromPtr(&b)));
    if (n <= 0) return;
    const old = wx.SelectObject(d.hDC, main.app.font);
    defer _ = wx.SelectObject(d.hDC, old);
    const th = wx.textHeight(d.hDC);
    const top = d.rcItem.top + @divTrunc(d.rcItem.bottom - d.rcItem.top - th, 2);
    var r: w.RECT = .{ .left = d.rcItem.left + px(8), .top = top, .right = d.rcItem.right - px(4), .bottom = top + th };
    _ = wx.SetBkMode(d.hDC, 1);
    _ = w.SetTextColor(d.hDC, if (selected and !field) pal.text else pal.text);
    _ = DrawTextW(d.hDC, &b, @intCast(n), &r, 0x20 | 0x800 | 0x8000 | 0x100); // SINGLELINE | NOPREFIX | END_ELLIPSIS | NOCLIP (top-aligned: same baseline)
}

const lang_sub_id: usize = 0x4C414E47;
var wheel_acc: i32 = 0;
var search_buf: [32]u8 = undefined;
var search_len: usize = 0;
var search_tick: u32 = 0;

fn langComboHooks() void {
    const h = hc(.lang) orelse return;
    _ = SetWindowSubclass(h, langComboProc, lang_sub_id, 0);
    var info: COMBOBOXINFO = .{};
    if (w.SendMessageW(h, CB_GETCOMBOBOXINFO, 0, @bitCast(@intFromPtr(&info))) != 0) if (info.hwndList) |l| {
        _ = SetWindowSubclass(l, langListProc, lang_sub_id, 0);
    };
}

/// The wheel moves the system's "lines per notch" rows (usually 3); high-
/// resolution wheels add up until a row is due.
fn langListProc(h: w.HWND, msg: u32, wp: w.WPARAM, lp: w.LPARAM, _: usize, _: usize) callconv(.winapi) w.LRESULT {
    if (msg == wx.WM_MOUSEWHEEL) {
        var lines: u32 = 3;
        _ = SystemParametersInfoW(0x68, 0, &lines, 0); // SPI_GETWHEELSCROLLLINES
        if (lines == 0) return 0;
        if (lines == 0xFFFFFFFF) lines = 14; // "one screen"
        const delta: i16 = @bitCast(@as(u16, @truncate(wp >> 16)));
        wheel_acc += delta;
        const per_row = @max(1, @divTrunc(120, @as(i32, @intCast(lines))));
        const rows = @divTrunc(wheel_acc, per_row);
        if (rows != 0) {
            wheel_acc -= rows * per_row;
            const topi: i32 = @intCast(w.SendMessageW(h, LB_GETTOPINDEX, 0, 0));
            _ = w.SendMessageW(h, LB_SETTOPINDEX, @intCast(@max(0, topi - rows)), 0);
        }
        return 0;
    }
    if (msg == 0x0102) if (hc(.lang)) |c| {
        typeSearch(c, @truncate(wp));
        return 0;
    };
    return DefSubclassProc(h, msg, wp, lp);
}

fn langComboProc(h: w.HWND, msg: u32, wp: w.WPARAM, lp: w.LPARAM, _: usize, _: usize) callconv(.winapi) w.LRESULT {
    if (msg == 0x0102 and wp >= 0x20) {
        typeSearch(h, @truncate(wp));
        return 0;
    }
    return DefSubclassProc(h, msg, wp, lp);
}

/// "pol" jumps to Polski: letters typed within a second form a prefix,
/// matched against the native name and the language code.
fn typeSearch(combo: w.HWND, ch: u16) void {
    if (ch < 0x20) return;
    const now = GetTickCount();
    if (now -% search_tick > 1000) search_len = 0;
    search_tick = now;
    var cb: [4]u8 = undefined;
    const n = std.unicode.utf8Encode(ch, &cb) catch return;
    if (search_len + n > search_buf.len) return;
    @memcpy(search_buf[search_len..][0..n], cb[0..n]);
    search_len += n;
    const q = search_buf[0..search_len];
    var found: ?usize = null;
    for (lang_codes[0..lang_count], 1..) |code, i| {
        const name = nativeName(code);
        if ((name.len >= q.len and std.ascii.eqlIgnoreCase(name[0..q.len], q)) or (code.len >= q.len and std.ascii.eqlIgnoreCase(code[0..q.len], q))) {
            found = i;
            break;
        }
    }
    const idx = found orelse return;
    _ = w.SendMessageW(combo, w.CB_SETCURSEL, idx, 0);
    // Closed: apply now, like choosing with the mouse; open: on close.
    if (w.SendMessageW(combo, CB_GETDROPPEDSTATE, 0, 0) == 0) {
        if (content) |ct| _ = w.SendMessageW(ct, w.WM_COMMAND, (@as(usize, w.CBN_SELCHANGE) << 16) | @intFromEnum(C.lang), @bitCast(@intFromPtr(combo)));
    }
}
const WM_CTLCOLORLISTBOX: u32 = 0x134;

const texts = [_]struct { C, []const u8 }{
    .{ .roots_add, "settings.add_folder" },     .{ .roots_remove, "settings.remove" },       .{ .roots_default, "settings.make_default" },
    .{ .mode_full, "settings.mode_full" },      .{ .mode_roots, "settings.mode_roots" },     .{ .mode_off, "settings.mode_off" },
    .{ .extra_add, "settings.add_folder" },     .{ .extra_remove, "settings.remove" },       .{ .theme_system, "settings.theme_system" },
    .{ .theme_light, "settings.theme_light" },  .{ .theme_dark, "settings.theme_dark" },     .{ .act_short, "settings.activity_short" },
    .{ .act_off, "settings.activity_off" },     .{ .ngrok_browse, "settings.browse" },       .{ .cf_copy, "settings.copy" },
    .{ .cf_remove, "settings.remove" },         .{ .secret_copy, "settings.copy" },          .{ .secret_off, "settings.secret_off_btn" },
    .{ .secret_new, "settings.secret_new" },    .{ .save, "settings.save" },                 .{ .revert, "settings.revert" },
    .{ .restart, "window.restart" },          .{ .ro_add, "settings.add_folder" },         .{ .ro_remove, "settings.remove" },
    .{ .ord_default, "settings.order_default" },
    .{ .start_server, "settings.start_server" },
    .{ .start_with_windows, "settings.start_with_windows" },
    .{ .startup_run, "settings.startup_run" },
    .{ .tray, "settings.tray" },
    .{ .shortcut_fix, "settings.shortcut_fix" },
    .{ .reset_all, "settings.reset_all" },
    .{ .reset_new_secret, "settings.reset_new_secret" },
    .{ .reset_do, "settings.reset_do" },
    .{ .reset_cancel, "settings.reset_cancel" },
    .{ .reset_server, "settings.reset_section" },
    .{ .reset_look, "settings.reset_section" },
    .{ .reset_start, "settings.reset_section" },
    .{ .update_auto, "settings.update_auto" },
    .{ .update_check, "settings.update_check" },
    .{ .update_install, "settings.update_install" },
    .{ .update_changes, "settings.update_changes" },
    .{ .update_rollback, "settings.update_rollback" },
};

const providers = [_]struct { Provider, []const u8 }{
    .{ .auto, "settings.provider_auto" },
    .{ .ngrok, "settings.provider_ngrok" },
    .{ .cloudflare, "settings.provider_cloudflare" },
    .{ .quick, "settings.provider_quick" },
    .{ .pinggy, "settings.provider_pinggy" },
    .{ .off, "settings.provider_off" },
};

/// Every language by its own name.
const native = [_]struct { []const u8, []const u8 }{
    .{ "af", "Afrikaans" },         .{ "ar", "العربية" },      .{ "bg", "Български" },   .{ "bn", "বাংলা" },
    .{ "ca", "Català" },            .{ "cs", "Čeština" },       .{ "da", "Dansk" },        .{ "de", "Deutsch" },
    .{ "el", "Ελληνικά" },          .{ "en", "English" },       .{ "es", "Español" },      .{ "et", "Eesti" },
    .{ "fa", "فارسی" },             .{ "fi", "Suomi" },         .{ "fr", "Français" },     .{ "ga", "Gaeilge" },
    .{ "he", "עברית" },             .{ "hi", "हिन्दी" },         .{ "hr", "Hrvatski" },     .{ "hu", "Magyar" },
    .{ "id", "Bahasa Indonesia" },  .{ "it", "Italiano" },      .{ "ja", "日本語" },        .{ "ko", "한국어" },
    .{ "lt", "Lietuvių" },          .{ "lv", "Latviešu" },      .{ "ms", "Bahasa Melayu" }, .{ "mt", "Malti" },
    .{ "nl", "Nederlands" },        .{ "no", "Norsk" },         .{ "pl", "Polski" },       .{ "pt", "Português" },
    .{ "ro", "Română" },            .{ "ru", "Русский" },       .{ "sk", "Slovenčina" },   .{ "sl", "Slovenščina" },
    .{ "sr", "Српски" },            .{ "sv", "Svenska" },       .{ "sw", "Kiswahili" },    .{ "ta", "தமிழ்" },
    .{ "th", "ไทย" },               .{ "tr", "Türkçe" },        .{ "uk", "Українська" },   .{ "ur", "اردو" },
    .{ "vi", "Tiếng Việt" },        .{ "zh", "中文" },           .{ "zu", "isiZulu" },
};

var lang_codes: [64][]const u8 = undefined;
var lang_count: usize = 0;

fn nativeName(code: []const u8) []const u8 {
    for (native) |n| if (std.mem.eql(u8, n[0], code)) return n[1];
    return code;
}

fn addItem(h: w.HWND, msg: u32, s: []const u8) void {
    var b: [600]u16 = undefined;
    _ = w.SendMessageW(h, msg, 0, @bitCast(@intFromPtr(wx.utf16z(&b, s).ptr)));
}

fn fillCombos() void {
    if (hc(.provider)) |h| {
        _ = w.SendMessageW(h, w.CB_RESETCONTENT, 0, 0);
        for (providers) |p| addItem(h, w.CB_ADDSTRING, i18n.get(p[1]));
        for (providers, 0..) |p, i| if (p[0] == form.provider) {
            _ = w.SendMessageW(h, w.CB_SETCURSEL, i, 0);
        };
    }
    if (hc(.lang)) |h| {
        _ = w.SendMessageW(h, w.CB_RESETCONTENT, 0, 0);
        addItem(h, w.CB_ADDSTRING, i18n.get("settings.lang_system"));
        lang_count = i18n.languages(&lang_codes).len;
        for (lang_codes[0..lang_count]) |code| addItem(h, w.CB_ADDSTRING, nativeName(code));
        var sel: usize = 0;
        for (lang_codes[0..lang_count], 1..) |code, i| if (std.ascii.eqlIgnoreCase(code, form.lang.get())) {
            sel = i;
        };
        _ = w.SendMessageW(h, w.CB_SETCURSEL, sel, 0);
    }
}

fn fillList(c: C, items: []const []const u8, mark_first: bool) void {
    const h = hc(c) orelse return;
    _ = w.SendMessageW(h, LB_RESETCONTENT, 0, 0);
    var b: [700]u8 = undefined;
    for (items, 0..) |s, i| {
        const t = if (mark_first and i == 0) std.fmt.bufPrint(&b, "{s}  {s}", .{ i18n.get("settings.default_mark"), s }) catch s else s;
        addItem(h, LB_ADDSTRING, t);
    }
}

/// Button texts after a language change.
pub fn retext() void {
    var b: [128]u16 = undefined;
    for (texts) |t| if (hc(t[0])) |h| {
        _ = w.SetWindowTextW(h, wx.utf16z(&b, i18n.get(t[1])).ptr);
    };
    const was = loading;
    loading = true;
    fillCombos();
    fillList(.roots, form.roots.items, true);
    syncOrder();
    loading = was;
    layout();
}

fn syncChecks() void {
    check(.mode_full, form.mode == .full);
    check(.mode_roots, form.mode == .roots);
    check(.mode_off, form.mode == .off);
    check(.theme_system, form.theme == .system);
    check(.theme_light, form.theme == .light);
    check(.theme_dark, form.theme == .dark);
    check(.act_short, form.activity_on);
    check(.act_off, !form.activity_on);
    check(.start_server, form.start_server);
    check(.start_with_windows, form.start_with_windows);
    check(.startup_run, form.startup_run);
    check(.tray, form.tray);
    check(.update_auto, form.update_auto);
}

pub fn create(parent: w.HWND) ?w.HWND {
    const inst = main.app.inst;
    inline for (.{ .{ page_class, pageProc }, .{ content_class, contentProc } }) |c| {
        const wc: w.WNDCLASSEXW = .{ .lpfnWndProc = c[1], .hInstance = inst, .hCursor = w.LoadCursorW(null, @ptrFromInt(w.IDC_ARROW)), .lpszClassName = c[0] };
        _ = w.RegisterClassExW(&wc);
    }
    const ex_control_parent: u32 = 0x0001_0000;
    page = w.CreateWindowExW(ex_control_parent, page_class, null, w.WS_CHILD | w.WS_CLIPCHILDREN, 0, 0, 10, 10, parent, null, inst, null);
    const p = page orelse return null;
    content = w.CreateWindowExW(ex_control_parent, content_class, null, w.WS_CHILD | w.WS_VISIBLE | w.WS_CLIPCHILDREN | w.WS_VSCROLL, 0, 0, 10, 10, p, null, inst, null);
    const ct = content orelse return null;

    edit(ct, .host, 0);
    edit(ct, .port, 0x2000); // ES_NUMBER
    make(ct, .roots, L("LISTBOX"), 0, w.WS_TABSTOP | w.WS_VSCROLL | LBS_NOTIFY | LBS_NOINTEGRALHEIGHT);
    button(ct, .roots_add, w.BS_PUSHBUTTON);
    button(ct, .roots_remove, w.BS_PUSHBUTTON);
    button(ct, .roots_default, w.BS_PUSHBUTTON);
    button(ct, .mode_full, wx.BS_AUTORADIOBUTTON | wx.BS_PUSHLIKE | wx.WS_GROUP);
    button(ct, .mode_roots, wx.BS_AUTORADIOBUTTON | wx.BS_PUSHLIKE);
    button(ct, .mode_off, wx.BS_AUTORADIOBUTTON | wx.BS_PUSHLIKE);
    make(ct, .extra, L("LISTBOX"), 0, wx.WS_GROUP | w.WS_TABSTOP | w.WS_VSCROLL | LBS_NOTIFY | LBS_NOINTEGRALHEIGHT);
    button(ct, .extra_add, w.BS_PUSHBUTTON);
    button(ct, .extra_remove, w.BS_PUSHBUTTON);
    make(ct, .ro, L("LISTBOX"), 0, w.WS_TABSTOP | w.WS_VSCROLL | LBS_NOTIFY | LBS_NOINTEGRALHEIGHT);
    button(ct, .ro_add, w.BS_PUSHBUTTON);
    button(ct, .ro_remove, w.BS_PUSHBUTTON);
    // Owner-drawn (one baseline for every script), 14 rows visible, own
    // wheel steps and type-to-search (langCombo*).
    make(ct, .lang, L("COMBOBOX"), 0, w.WS_TABSTOP | w.CBS_DROPDOWNLIST | w.WS_VSCROLL | CBS_OWNERDRAWFIXED | CBS_HASSTRINGS);
    langComboHooks();
    button(ct, .theme_system, wx.BS_AUTORADIOBUTTON | wx.BS_PUSHLIKE | wx.WS_GROUP);
    button(ct, .theme_light, wx.BS_AUTORADIOBUTTON | wx.BS_PUSHLIKE);
    button(ct, .theme_dark, wx.BS_AUTORADIOBUTTON | wx.BS_PUSHLIKE);
    button(ct, .act_short, wx.BS_AUTORADIOBUTTON | wx.BS_PUSHLIKE | wx.WS_GROUP);
    button(ct, .act_off, wx.BS_AUTORADIOBUTTON | wx.BS_PUSHLIKE);
    make(ct, .provider, L("COMBOBOX"), 0, wx.WS_GROUP | w.WS_TABSTOP | w.CBS_DROPDOWNLIST);
    if (hc(.provider)) |h| _ = w.ShowWindow(h, w.SW_HIDE); // replaced by the order list
    for (0..n_order) |i| {
        button(ct, ordC(.ord_check0, i), w.BS_AUTOCHECKBOX | wx.WS_GROUP);
        button(ct, ordC(.ord_up0, i), w.BS_PUSHBUTTON);
        button(ct, ordC(.ord_down0, i), w.BS_PUSHBUTTON);
        var b: [4]u16 = undefined;
        if (hc(ordC(.ord_up0, i))) |h| _ = w.SetWindowTextW(h, wx.utf16z(&b, "\u{25B2}").ptr);
        if (hc(ordC(.ord_down0, i))) |h| _ = w.SetWindowTextW(h, wx.utf16z(&b, "\u{25BC}").ptr);
    }
    button(ct, .ord_default, w.BS_PUSHBUTTON);
    button(ct, .start_server, w.BS_AUTOCHECKBOX | wx.WS_GROUP);
    button(ct, .start_with_windows, w.BS_AUTOCHECKBOX | wx.WS_GROUP);
    button(ct, .startup_run, w.BS_AUTOCHECKBOX | wx.WS_GROUP);
    button(ct, .tray, w.BS_AUTOCHECKBOX | wx.WS_GROUP);
    button(ct, .shortcut_fix, w.BS_PUSHBUTTON);
    button(ct, .reset_all, w.BS_PUSHBUTTON);
    button(ct, .reset_new_secret, w.BS_AUTOCHECKBOX | wx.WS_GROUP);
    button(ct, .reset_do, w.BS_PUSHBUTTON);
    button(ct, .reset_cancel, w.BS_PUSHBUTTON);
    for ([_]C{ .reset_server, .reset_look, .reset_start }) |c| button(ct, c, w.BS_PUSHBUTTON);
    button(ct, .update_auto, w.BS_AUTOCHECKBOX | wx.WS_GROUP);
    for ([_]C{ .update_check, .update_install, .update_changes, .update_rollback }) |c| button(ct, c, w.BS_PUSHBUTTON);
    edit(ct, .ngrok_domain, 0);
    edit(ct, .ngrok_path, 0);
    button(ct, .ngrok_browse, w.BS_PUSHBUTTON);
    edit(ct, .cf_host, 0);
    edit(ct, .cf_token, 0);
    button(ct, .cf_copy, w.BS_PUSHBUTTON);
    button(ct, .cf_remove, w.BS_PUSHBUTTON);
    edit(ct, .secret, w.ES_READONLY);
    button(ct, .secret_copy, w.BS_PUSHBUTTON);
    button(ct, .secret_off, w.BS_PUSHBUTTON);
    button(ct, .secret_new, w.BS_PUSHBUTTON);
    button(p, .save, w.BS_PUSHBUTTON);
    button(p, .revert, w.BS_PUSHBUTTON);
    button(p, .restart, w.BS_PUSHBUTTON);

    for ([_]struct { C, skin.Edge }{
        .{ .mode_full, .first },    .{ .mode_roots, .middle }, .{ .mode_off, .last },
        .{ .theme_system, .first }, .{ .theme_light, .middle }, .{ .theme_dark, .last },
        .{ .act_short, .first },    .{ .act_off, .last },
    }) |e| skin.setEdge(hc(e[0]), e[1]);
    skin.setRole(hc(.save), .primary);
    skin.setRole(hc(.cf_remove), .link);
    skin.setRole(hc(.secret_off), .link);
    for (ctls[0 .. @intFromEnum(C.secret_new) - 200 + 1]) |h| skin.setOnCard(h);
    for (ctls[@intFromEnum(C.ro) - 200 ..]) |h| skin.setOnCard(h);
    skin.setRole(hc(.ord_default), .link);
    skin.setRole(hc(.shortcut_fix), .secondary);
    skin.setRole(hc(.reset_all), .secondary);
    skin.setRole(hc(.reset_do), .primary);
    skin.setRole(hc(.reset_cancel), .secondary);
    for ([_]C{ .reset_server, .reset_look, .reset_start }) |c| skin.setRole(hc(c), .link);
    // Header links sit on the page, not on a card.
    for ([_]C{ .reset_server, .reset_look, .reset_start }) |c| skin.setOnPage(hc(c));
    skin.setRole(hc(.update_check), .secondary);
    skin.setRole(hc(.update_install), .primary);
    skin.setRole(hc(.update_changes), .link);
    skin.setRole(hc(.update_rollback), .secondary);
    for ([_]C{ .start_server, .start_with_windows, .startup_run, .tray, .shortcut_fix, .reset_all, .reset_new_secret, .reset_do, .reset_cancel, .update_auto, .update_check, .update_install, .update_changes, .update_rollback }) |c| skin.setOnCard(hc(c));
    if (hc(.restart)) |h| _ = w.ShowWindow(h, w.SW_HIDE);
    retext();
    return page;
}

pub fn setFonts() void {
    for (ctls) |h| if (h) |hh| {
        _ = w.SendMessageW(hh, w.WM_SETFONT, @intFromPtr(main.app.font), 0);
        skin.setBoldFont(hh, main.app.bold);
    };
    const dc = wx.GetDC(content);
    defer _ = wx.ReleaseDC(content, dc);
    const old = wx.SelectObject(dc, main.app.font);
    const ch = wx.textHeight(dc) + px(12);
    _ = wx.SelectObject(dc, old);
    for ([_]C{ .lang, .provider }) |c| if (hc(c)) |h| {
        _ = w.SendMessageW(h, CB_SETITEMHEIGHT, @bitCast(@as(isize, -1)), ch - px(6));
    };
    if (hc(.lang)) |h| {
        _ = w.SendMessageW(h, CB_SETITEMHEIGHT, 0, langRowHeight());
        // The control divides this count by the system DPI scale (measured at
        // 100 % and 150 %): scale it up to get about 14 rows.
        _ = w.SendMessageW(h, CB_SETMINVISIBLE, @intCast(@divTrunc(14 * @as(i32, @intCast(sysDpi())) + 48, 96)), 0);
    }
    layout();
}

fn px(v: i32) i32 {
    return @divTrunc(v * @as(i32, @intCast(main.app.dpi)) + 48, 96);
}

// ------------------------------------------------------------------ load

fn statStamp() Stamp {
    var s: Stamp = .{};
    if (std.fs.cwd().statFile(main.app.cfg_path)) |st| {
        s.a = st.mtime;
        s.b = st.size;
    } else |_| {}
    var buf: [std.fs.max_path_bytes]u8 = undefined;
    if (namedPath(&buf)) |p| if (std.fs.cwd().statFile(p)) |st| {
        s.c = st.mtime;
        s.d = st.size;
    } else |_| {};
    return s;
}

/// cloudflare-tunnel.json: next to devspace.toml, or in .devspace\ (Go).
fn namedPath(buf: []u8) ?[]const u8 {
    const a = std.fmt.bufPrint(buf, "{s}\\.devspace\\{s}", .{ main.app.base_dir, named_file }) catch return null;
    if (std.fs.cwd().access(a, .{})) |_| return a else |_| {}
    return std.fmt.bufPrint(buf, "{s}\\{s}", .{ main.app.base_dir, named_file }) catch null;
}

const Named = struct { hostname: []const u8 = "", token: []const u8 = "" };

fn readNamed(a: std.mem.Allocator) Named {
    var buf: [std.fs.max_path_bytes]u8 = undefined;
    const p = namedPath(&buf) orelse return .{};
    const data = std.fs.cwd().readFileAlloc(a, p, 64 * 1024) catch return .{};
    const text = if (std.mem.startsWith(u8, data, "\xEF\xBB\xBF")) data[3..] else data;
    return std.json.parseFromSliceLeaky(Named, a, text, .{ .ignore_unknown_fields = true }) catch .{};
}

/// Fills the form from devspace.toml (defaults for missing keys).
pub fn load() void {
    loading = true;
    defer loading = false;
    var arena = std.heap.ArenaAllocator.init(gpa);
    defer arena.deinit();
    const a = arena.allocator();
    last_stamp = statStamp();
    file_problem.n = 0;
    for (&errs) |*e| e.n = 0;
    const text = std.fs.cwd().readFileAlloc(a, main.app.cfg_path, 1 << 20) catch "";
    var doc = toml.Document.parse(gpa, text) catch toml.Document.parse(gpa, "") catch return;
    defer doc.deinit();
    {
        var prob: config.Problem = .{};
        if (config.parse(gpa, text, main.app.cfg_path, main.app.base_dir, &prob)) |c0| {
            var c = c0;
            c.deinit();
        } else |_| file_problem.set(i18n.t(a, "settings.file_problem", &.{prob.format(a) catch "?"}));
    }
    setEdit(.host, doc.getString("server", "host") orelse "127.0.0.1");
    var pb: [8]u8 = undefined;
    setEdit(.port, std.fmt.bufPrint(&pb, "{d}", .{doc.getInt("server", "port") orelse config.default_port}) catch "");
    form.secret.set(std.mem.trim(u8, doc.getString("server", "secret_path") orelse "", " /"));
    form.lang.set(doc.getString("server", "lang") orelse "auto");
    freeList(&form.roots);
    freeList(&form.extra);
    freeList(&form.ro);
    if (doc.getStringArray(a, "workspaces", "roots") catch null) |list| for (list) |s| addTo(&form.roots, s);
    if (doc.getStringArray(a, "access", "read_write") catch null) |list| for (list) |s| addTo(&form.extra, s);
    if (doc.getStringArray(a, "access", "read_only") catch null) |list| for (list) |s| addTo(&form.ro, s);
    form.mode = std.meta.stringToEnum(Mode, doc.getString("access", "mode") orelse "full") orelse .full;
    form.provider = std.meta.stringToEnum(Provider, doc.getString("tunnel", "provider") orelse "auto") orelse .auto;
    setEdit(.ngrok_domain, doc.getString("tunnel.ngrok", "domain") orelse "");
    setEdit(.ngrok_path, doc.getString("tunnel.ngrok", "path") orelse "");
    form.activity_on = !std.mem.eql(u8, doc.getString("logging", "activity") orelse "short", "off");
    form.theme = theme.parseMode(doc.getString("gui", "theme") orelse "system");
    form.start_server = doc.getBool("gui", "start_server") orelse true;
    form.start_with_windows = doc.getBool("gui", "start_with_windows") orelse false;
    form.startup_run = doc.getBool("gui", "startup_run") orelse true;
    form.tray = doc.getBool("gui", "tray") orelse false;
    form.update_auto = doc.getBool("gui", "update_check") orelse true;
    checkShortcut(a);
    const named = readNamed(a);
    setEdit(.cf_host, named.hostname);
    setEdit(.cf_token, named.token);
    loadOrder(&doc, a);
    syncOrder();
    showSecret();
    fillCombos();
    fillList(.roots, form.roots.items, true);
    fillList(.extra, form.extra.items, false);
    fillList(.ro, form.ro.items, false);
    syncChecks();

    _ = snap_arena.reset(.free_all);
    const sa = snap_arena.allocator();
    const cur = current(a);
    for (cur, 0..) |v, i| snapshot[i] = dupeValue(sa, v);
    order_snapshot = if (orderValue(a)) |v| dupeValue(sa, v) else null;
    named_snapshot = .{ .hostname = sa.dupe(u8, named.hostname) catch "", .token = sa.dupe(u8, named.token) catch "" };
    dirty = false;
    layout();
}

var named_snapshot: Named = .{};

fn dupeValue(a: std.mem.Allocator, v: toml.Value) toml.Value {
    return switch (v) {
        .string => |s| .{ .string = a.dupe(u8, s) catch "" },
        .array => |xs| blk: {
            const out = a.alloc(toml.Value, xs.len) catch break :blk .{ .array = &.{} };
            for (xs, out) |x, *o| o.* = dupeValue(a, x);
            break :blk .{ .array = out };
        },
        else => v,
    };
}

fn inList(l: []const []const u8, s: []const u8) bool {
    for (l) |x| if (std.ascii.eqlIgnoreCase(std.mem.trimRight(u8, x, "\\/"), std.mem.trimRight(u8, s, "\\/"))) return true;
    return false;
}

fn freeList(l: *std.ArrayList([]const u8)) void {
    for (l.items) |s| gpa.free(s);
    l.clearRetainingCapacity();
}

fn addTo(l: *std.ArrayList([]const u8), s: []const u8) void {
    const t = std.mem.trim(u8, s, " \t");
    if (t.len == 0) return;
    for (l.items) |x| if (std.ascii.eqlIgnoreCase(x, t)) return;
    l.append(gpa, gpa.dupe(u8, t) catch return) catch {};
}

fn showSecret() void {
    setEdit(.secret, if (form.secret.n > 0) form.secret.get() else i18n.get("settings.secret_is_off"));
    if (hc(.secret_copy)) |h| _ = w.EnableWindow(h, @intFromBool(form.secret.n > 0));
    if (hc(.secret_off)) |h| _ = w.EnableWindow(h, @intFromBool(form.secret.n > 0));
}

/// Applies the settings that work without a restart.
pub fn applyLive() void {
    if (!main.app.theme_forced) main.setThemeMode(form.theme);
    if (!main.app.lang_forced) main.setLanguage(form.lang.get());
    main.setActivity(form.activity_on);
    main.setTray(form.tray);
}

// ------------------------------------------------------------------ restart check

/// A fingerprint of everything that needs a restart to take effect.
/// The order as saved: only the enabled providers, in order.
fn orderValue(a: std.mem.Allocator) ?toml.Value {
    if (!form.order_explicit) return null;
    var list: std.ArrayList(toml.Value) = .empty;
    for (form.order, form.enabled) |o, on| if (on) list.append(a, .{ .string = @tagName(o) }) catch {};
    return .{ .array = list.items };
}

fn optEq(x: ?toml.Value, y: ?toml.Value) bool {
    if (x == null or y == null) return x == null and y == null;
    return valueEq(x.?, y.?);
}

var order_snapshot: ?toml.Value = null;

/// Fills the order list from the file: `tunnel.order` if present, else what
/// the automatic chain (or a single `provider`) would do.
fn loadOrder(doc: *const toml.Document, a: std.mem.Allocator) void {
    form.order = config.default_order;
    form.enabled = @splat(false);
    form.order_explicit = false;
    if (doc.get("tunnel", "order")) |v| if (v == .array) {
        form.order_explicit = true;
        var n: usize = 0;
        for (v.array) |item| {
            if (item != .string) continue;
            const o = std.meta.stringToEnum(config.OrderName, std.mem.trim(u8, item.string, " ")) orelse continue;
            if (std.mem.indexOfScalar(config.OrderName, form.order[0..n], o) != null) continue;
            form.order[n] = o;
            form.enabled[n] = true;
            n += 1;
        }
        // The disabled ones follow, in the default order.
        for (config.default_order) |o| if (std.mem.indexOfScalar(config.OrderName, form.order[0..n], o) == null) {
            form.order[n] = o;
            n += 1;
        };
        return;
    };
    _ = a;
    for (form.order, 0..) |o, i| form.enabled[i] = switch (form.provider) {
        .off => false,
        .ngrok => o == .ngrok,
        .cloudflare => o == .cloudflare,
        .quick => o == .@"cloudflare-quick",
        .pinggy => o == .pinggy,
        .auto => orderReason(o) == null,
    };
}

/// Why a provider cannot work yet ("" key = it can), shown greyed out.
fn orderReason(o: config.OrderName) ?[]const u8 {
    var buf: [600]u8 = undefined;
    var fba = std.heap.FixedBufferAllocator.init(&buf);
    const a = fba.allocator();
    return switch (o) {
        .cloudflare => if (cleanDomain(editText(a, .cf_host)).len == 0 or tokenOf(editText(a, .cf_token)).len == 0) "settings.order_needs_named" else null,
        .ngrok => if (cleanDomain(editText(a, .ngrok_domain)).len == 0) "settings.order_needs_domain" else null,
        .@"cloudflare-quick", .pinggy => null,
    };
}

fn orderName(o: config.OrderName) []const u8 {
    return i18n.get(switch (o) {
        .cloudflare => "settings.prov_named",
        .ngrok => "settings.prov_ngrok",
        .@"cloudflare-quick" => "settings.prov_quick",
        .pinggy => "settings.prov_pinggy",
    });
}

fn syncOrder() void {
    var b: [128]u16 = undefined;
    for (0..n_order) |i| {
        if (hc(ordC(.ord_check0, i))) |h| _ = w.SetWindowTextW(h, wx.utf16z(&b, orderName(form.order[i])).ptr);
        check(ordC(.ord_check0, i), form.enabled[i]);
        if (hc(ordC(.ord_up0, i))) |h| _ = w.EnableWindow(h, @intFromBool(i > 0));
        if (hc(ordC(.ord_down0, i))) |h| _ = w.EnableWindow(h, @intFromBool(i + 1 < n_order));
    }
}

pub fn signature(cfg: *const config.Config) u64 {
    var hsh = std.hash.Wyhash.init(0);
    hsh.update(cfg.host);
    hsh.update(std.mem.asBytes(&cfg.port));
    hsh.update(cfg.secret_path);
    for (cfg.roots) |r| hsh.update(r);
    hsh.update(@tagName(cfg.access_mode));
    hsh.update(std.mem.asBytes(&cfg.access_remote));
    for (cfg.read_write) |r| hsh.update(r);
    for (cfg.read_only) |r| hsh.update(r);
    for (cfg.deny) |r| hsh.update(r);
    hsh.update(@tagName(cfg.tunnel));
    if (cfg.tunnel_order) |o| {
        hsh.update("order");
        for (o) |x| hsh.update(@tagName(x));
    }
    hsh.update(cfg.ngrok_domain);
    hsh.update(cfg.ngrok_path);
    var arena = std.heap.ArenaAllocator.init(gpa);
    defer arena.deinit();
    const n = readNamed(arena.allocator());
    hsh.update(n.hostname);
    hsh.update(n.token);
    return hsh.final();
}

/// Signature of the file as it is now (null if it does not load).
pub fn fileSignature() ?u64 {
    var prob: config.Problem = .{};
    var c = config.load(gpa, main.app.cfg_path, main.app.base_dir, &prob) catch return null;
    defer c.deinit();
    return signature(&c);
}

/// Timer: the file changed on disk?
pub fn poll() void {
    const s = statStamp();
    if (std.meta.eql(s, last_stamp)) return;
    last_stamp = s;
    if (dirty) {
        setStatus(.file_changed);
    } else {
        load();
        applyLive();
        setStatus(.reloaded);
    }
    main.updateRestartNeeded();
}

// ------------------------------------------------------------------ save

fn setErr(f: Field, key: []const u8, arg: ?[]const u8) void {
    var mem: [2048]u8 = undefined;
    var fba = std.heap.FixedBufferAllocator.init(&mem);
    errs[@intFromEnum(f)].set(if (arg) |x| i18n.t(fba.allocator(), key, &.{x}) else i18n.get(key));
}

fn validate(a: std.mem.Allocator) bool {
    for (&errs) |*e| e.n = 0;
    const host = std.mem.trim(u8, editText(a, .host), " ");
    const host_ok = std.mem.eql(u8, host, "localhost") or (if (std.net.Address.parseIp(host, 0)) |_| true else |_| false);
    if (!host_ok) setErr(.host, "settings.err_host", null);
    const port_s = std.mem.trim(u8, editText(a, .port), " ");
    const port = std.fmt.parseInt(u16, port_s, 10) catch 0;
    if (port == 0) {
        setErr(.port, "settings.err_port", null);
    } else if (host_ok) {
        if (portProblem(host, port)) |key| setErr(.port, key, port_s);
    }
    if (form.roots.items.len == 0) setErr(.roots, "settings.err_roots_empty", null);
    for (form.roots.items) |r| if (!isDir(r)) {
        setErr(.roots, "settings.err_folder_missing", r);
        break;
    };
    if (form.mode == .roots) {
        for (form.extra.items) |r| if (!isDir(r)) {
            setErr(.extra, "settings.err_folder_missing", r);
            break;
        };
        for (form.ro.items) |r| if (!isDir(r)) {
            setErr(.ro, "settings.err_folder_missing", r);
            break;
        } else if (inList(form.extra.items, r)) {
            setErr(.ro, "settings.err_folder_both", r);
            break;
        };
    }
    const dom = cleanDomain(editText(a, .ngrok_domain));
    if (std.mem.indexOfAny(u8, dom, " \t/\\") != null or (dom.len > 0 and std.mem.indexOfScalar(u8, dom, '.') == null)) setErr(.ngrok_domain, "settings.err_domain", null);
    const np = std.mem.trim(u8, editText(a, .ngrok_path), " \"");
    if (np.len > 0) {
        const full = if (std.fs.path.isAbsolute(np)) np else std.fs.path.join(a, &.{ main.app.base_dir, np }) catch np;
        if (std.fs.cwd().access(full, .{})) |_| {} else |_| setErr(.ngrok_path, "settings.err_file_missing", np);
    }
    const ch = cleanDomain(editText(a, .cf_host));
    const tok = tokenOf(editText(a, .cf_token));
    if ((ch.len == 0) != (tok.len == 0)) {
        setErr(if (ch.len == 0) .cf_host else .cf_token, "settings.err_cf_pair", null);
    } else if (ch.len > 0) {
        if (std.mem.indexOfScalar(u8, ch, '.') == null or std.mem.indexOfAny(u8, ch, " /\\") != null or std.ascii.endsWithIgnoreCase(ch, ".trycloudflare.com"))
            setErr(.cf_host, "settings.err_cf_host", null);
        if (!std.mem.startsWith(u8, tok, "eyJ") or tok.len < 40) setErr(.cf_token, "settings.err_cf_token", null);
    }
    for (errs) |e| if (e.n > 0) return false;
    return true;
}

/// The token itself, also from a pasted "cloudflared service install <token>".
fn tokenOf(s: []const u8) []const u8 {
    const t = std.mem.trim(u8, s, " \t\r\n\"");
    if (std.mem.lastIndexOfAny(u8, t, " \t")) |i| return std.mem.trim(u8, t[i + 1 ..], "\"");
    return t;
}

fn isDir(p: []const u8) bool {
    var d = std.fs.cwd().openDir(p, .{}) catch return false;
    d.close();
    return true;
}

/// "Port in use": only when it is not the port this window's server holds.
fn portProblem(host: []const u8, port: u16) ?[]const u8 {
    if (main.app.svc) |svc| if (svc.cfg.port == port and std.mem.eql(u8, svc.cfg.host, host)) return null;
    const addr = std.net.Address.parseIp(if (std.mem.eql(u8, host, "localhost")) "127.0.0.1" else host, port) catch return null;
    var srv = addr.listen(.{}) catch |e| {
        if (e != error.AddressInUse) return null;
        return if (core.service.isDevSpace(host, port)) "settings.err_port_devspace" else "settings.err_port_busy";
    };
    srv.deinit();
    return null;
}

fn save() void {
    ngrok_probe = true;
    var arena = std.heap.ArenaAllocator.init(gpa);
    defer arena.deinit();
    const a = arena.allocator();
    if (!validate(a)) {
        setStatus(.failed);
        status_text.set(i18n.get("settings.fix_fields"));
        layout();
        return;
    }
    const cur = current(a);
    var changes: std.ArrayList(config.Change) = .empty;
    for (cur, 0..) |v, i| if (!valueEq(v, snapshot[i])) {
        changes.append(a, .{ .table = keys[i].table, .key = keys[i].key, .value = v }) catch {};
    };
    const ov = orderValue(a);
    if (!optEq(ov, order_snapshot)) changes.append(a, .{ .table = "tunnel", .key = "order", .value = ov }) catch {};
    var prob: config.Problem = .{};
    if (changes.items.len > 0) config.setValues(gpa, main.app.cfg_path, main.app.base_dir, changes.items, &prob) catch |e| {
        const why = if (e == error.InvalidConfig) (prob.format(a) catch "?") else @errorName(e);
        status_text.set(i18n.t(a, "settings.not_saved", &.{why}));
        setStatus(.failed);
        return;
    };
    const host = cleanDomain(editText(a, .cf_host));
    const tok = tokenOf(editText(a, .cf_token));
    if (!std.mem.eql(u8, host, named_snapshot.hostname) or !std.mem.eql(u8, tok, named_snapshot.token)) writeNamed(a, host, tok) catch |e| {
        status_text.set(i18n.t(a, "settings.not_saved", &.{@errorName(e)}));
        setStatus(.failed);
        return;
    };
    // The Startup shortcut follows the checkbox (only when it changed, so a
    // stale one is fixed by the button, not silently).
    if (cur[n_keys - 4].boolean != snapshot[n_keys - 4].boolean) applyShortcut(a, form.start_with_windows);
    load();
    applyLive();
    setStatus(.saved);
    main.updateRestartNeeded();
}

/// Creates (on) or removes (off) DevSpace.lnk in the Startup folder.
fn applyShortcut(a: std.mem.Allocator, on: bool) void {
    const exe = std.fs.selfExePathAlloc(a) catch return;
    const r = if (on) startup.create(a, exe, main.app.cfg_path) else startup.remove(a);
    r catch |e| setErr(.startup, "settings.err_shortcut", @errorName(e));
    checkShortcut(a);
}

/// The shortcut points to another file: say so, offer "Fix shortcut".
fn checkShortcut(a: std.mem.Allocator) void {
    errs[@intFromEnum(Field.startup)].n = 0;
    const exe = std.fs.selfExePathAlloc(a) catch return;
    if (startup.stale(a, exe)) |t| {
        form.shortcut_stale = true;
        setErr(.startup, "settings.shortcut_stale", t);
    } else form.shortcut_stale = false;
}

fn writeNamed(a: std.mem.Allocator, host: []const u8, token: []const u8) !void {
    var buf: [std.fs.max_path_bytes]u8 = undefined;
    const p = namedPath(&buf) orelse return error.NameTooLong;
    if (host.len == 0) {
        std.fs.cwd().deleteFile(p) catch |e| if (e != error.FileNotFound) return e;
        return;
    }
    const text = try std.fmt.allocPrint(a, "{f}\n", .{std.json.fmt(Named{ .hostname = host, .token = token }, .{ .whitespace = .indent_2 })});
    const tmp = try std.fmt.allocPrint(a, "{s}.tmp", .{p});
    try std.fs.cwd().writeFile(.{ .sub_path = tmp, .data = text });
    try std.fs.cwd().rename(tmp, p);
}

fn setStatus(s: Status) void {
    status = s;
    if (page) |p| {
        layoutFooter();
        _ = w.InvalidateRect(p, null, 0);
    }
}

fn changed() void {
    if (loading) return;
    dirty = true;
    setStatus(.unsaved);
}

// ------------------------------------------------------------------ pickers

const BROWSEINFOW = extern struct {
    hwndOwner: ?w.HWND,
    pidlRoot: ?*anyopaque = null,
    pszDisplayName: ?[*]u16 = null,
    lpszTitle: ?[*:0]const u16 = null,
    ulFlags: u32 = 0,
    lpfn: ?*anyopaque = null,
    lParam: isize = 0,
    iImage: i32 = 0,
};
extern "shell32" fn SHBrowseForFolderW(*BROWSEINFOW) callconv(.winapi) ?*anyopaque;
extern "shell32" fn SHGetPathFromIDListW(?*anyopaque, [*]u16) callconv(.winapi) w.BOOL;
extern "ole32" fn CoTaskMemFree(?*anyopaque) callconv(.winapi) void;

// The modern folder dialog (IFileOpenDialog with FOS_PICKFOLDERS), called
// through its COM vtable. The window thread is a COM apartment (main.zig).
const GUID = extern struct { a: u32, b: u16, c: u16, d: [8]u8 };
const CLSID_FileOpenDialog: GUID = .{ .a = 0xDC1C5A9C, .b = 0xE88A, .c = 0x4DDE, .d = .{ 0xA5, 0xA1, 0x60, 0xF8, 0x2A, 0x20, 0xAE, 0xF7 } };
const IID_IFileOpenDialog: GUID = .{ .a = 0xD57C7288, .b = 0xD4AD, .c = 0x4768, .d = .{ 0xBE, 0x02, 0x9D, 0x96, 0x95, 0x32, 0xD9, 0x60 } };
const ComObj = extern struct { vtbl: [*]const ?*const anyopaque };
extern "ole32" fn CoCreateInstance(*const GUID, ?*anyopaque, u32, *const GUID, *?*ComObj) callconv(.winapi) i32;

fn vfn(comptime T: type, o: *ComObj, i: usize) T {
    return @ptrCast(o.vtbl[i].?);
}
fn release(o: *ComObj) void {
    _ = vfn(*const fn (*ComObj) callconv(.winapi) u32, o, 2)(o);
}

/// Null when the user cancels; `error.Unavailable` when the dialog cannot be created.
fn pickFolderModern(a: std.mem.Allocator) error{Unavailable}!?[]const u8 {
    var dlg: ?*ComObj = null;
    if (CoCreateInstance(&CLSID_FileOpenDialog, null, 1, &IID_IFileOpenDialog, &dlg) < 0 or dlg == null) return error.Unavailable;
    const d = dlg.?;
    defer release(d);
    var opts: u32 = 0;
    _ = vfn(*const fn (*ComObj, *u32) callconv(.winapi) i32, d, 10)(d, &opts); // GetOptions
    // FOS_PICKFOLDERS | FOS_FORCEFILESYSTEM | FOS_PATHMUSTEXIST | FOS_NOCHANGEDIR
    _ = vfn(*const fn (*ComObj, u32) callconv(.winapi) i32, d, 9)(d, opts | 0x20 | 0x40 | 0x800 | 0x8); // SetOptions
    var title: [128]u16 = undefined;
    _ = vfn(*const fn (*ComObj, [*:0]const u16) callconv(.winapi) i32, d, 17)(d, wx.utf16z(&title, i18n.get("settings.add_folder")).ptr); // SetTitle
    if (vfn(*const fn (*ComObj, ?w.HWND) callconv(.winapi) i32, d, 3)(d, main.app.hwnd) < 0) return null; // Show (cancel too)
    var item: ?*ComObj = null;
    if (vfn(*const fn (*ComObj, *?*ComObj) callconv(.winapi) i32, d, 20)(d, &item) < 0 or item == null) return null; // GetResult
    defer release(item.?);
    var path: ?[*:0]u16 = null;
    const SIGDN_FILESYSPATH: u32 = 0x80058000;
    if (vfn(*const fn (*ComObj, u32, *?[*:0]u16) callconv(.winapi) i32, item.?, 5)(item.?, SIGDN_FILESYSPATH, &path) < 0 or path == null) return null; // GetDisplayName
    defer CoTaskMemFree(path);
    return std.unicode.utf16LeToUtf8Alloc(a, std.mem.span(path.?)) catch null;
}

fn pickFolder(a: std.mem.Allocator) ?[]const u8 {
    return pickFolderModern(a) catch pickFolderOld(a);
}

/// The old tree dialog, kept only for systems without IFileOpenDialog.
fn pickFolderOld(a: std.mem.Allocator) ?[]const u8 {
    var name: [260]u16 = undefined;
    var title: [128]u16 = undefined;
    var bi: BROWSEINFOW = .{ .hwndOwner = main.app.hwnd, .pszDisplayName = &name, .lpszTitle = wx.utf16z(&title, i18n.get("settings.add_folder")).ptr, .ulFlags = 0x1 | 0x40 };
    const pidl = SHBrowseForFolderW(&bi) orelse return null;
    defer CoTaskMemFree(pidl);
    var path: [1024]u16 = @splat(0);
    if (SHGetPathFromIDListW(pidl, &path) == 0) return null;
    const n = std.mem.indexOfScalar(u16, &path, 0) orelse 0;
    if (n == 0) return null;
    return std.unicode.utf16LeToUtf8Alloc(a, path[0..n]) catch null;
}

fn pickExe(a: std.mem.Allocator) ?[]const u8 {
    var file: [1024]u16 = @splat(0);
    const filter = L("ngrok.exe\x00ngrok.exe\x00*.exe\x00*.exe\x00\x00");
    var ofn: w.OPENFILENAMEW = .{ .hwndOwner = main.app.hwnd, .lpstrFilter = filter.ptr, .lpstrFile = &file, .nMaxFile = file.len, .Flags = w.OFN_FILEMUSTEXIST | w.OFN_PATHMUSTEXIST | w.OFN_NOCHANGEDIR };
    if (w.GetOpenFileNameW(&ofn) == 0) return null;
    const n = std.mem.indexOfScalar(u16, &file, 0) orelse 0;
    return std.unicode.utf16LeToUtf8Alloc(a, file[0..n]) catch null;
}

fn listOf(c: C) *std.ArrayList([]const u8) {
    return switch (c) {
        .roots => &form.roots,
        .extra => &form.extra,
        else => &form.ro,
    };
}

fn listSel(c: C) ?usize {
    const h = hc(c) orelse return null;
    const r = w.SendMessageW(h, LB_GETCURSEL, 0, 0);
    return if (r < 0) null else @intCast(r);
}

fn command(id: u16, code: u32) void {
    const c = std.meta.intToEnum(C, id) catch return;
    var arena = std.heap.ArenaAllocator.init(gpa);
    defer arena.deinit();
    const a = arena.allocator();
    switch (c) {
        .host, .port => if (code == wx.EN_CHANGE) changed(),
        // The status line under the field follows what is typed.
        // The status line under the field follows what is typed (where the
        // file is); its --version is asked only once the path is settled:
        // leaving the field, Browse or Save (never a half-typed path).
        .ngrok_path => if (code == wx.EN_CHANGE) {
            if (!loading) ngrok_probe = false;
            changed();
            if (!loading) layout();
        } else if (code == wx.EN_KILLFOCUS and !ngrok_probe) {
            ngrok_probe = true;
            layout();
        },
        // These decide which providers are set up (the order list's notes).
        .ngrok_domain, .cf_host, .cf_token => if (code == wx.EN_CHANGE) {
            changed();
            if (!loading) layout();
        },
        .roots_add, .extra_add, .ro_add => if (pickFolder(a)) |p| {
            const lc: C = switch (c) {
                .roots_add => .roots,
                .extra_add => .extra,
                else => .ro,
            };
            const list = listOf(lc);
            addTo(list, p);
            fillList(lc, list.items, lc == .roots);
            changed();
        },
        .roots_remove, .extra_remove, .ro_remove => {
            const lc: C = switch (c) {
                .roots_remove => .roots,
                .extra_remove => .extra,
                else => .ro,
            };
            const list = listOf(lc);
            if (listSel(lc)) |i| if (i < list.items.len) {
                gpa.free(list.orderedRemove(i));
                fillList(lc, list.items, lc == .roots);
                changed();
            };
        },
        .roots_default => if (listSel(.roots)) |i| if (i > 0 and i < form.roots.items.len) {
            const s = form.roots.orderedRemove(i);
            form.roots.insert(gpa, 0, s) catch {};
            fillList(.roots, form.roots.items, true);
            if (hc(.roots)) |h| _ = w.SendMessageW(h, LB_SETCURSEL, 0, 0);
            changed();
        },
        .mode_full, .mode_roots, .mode_off => {
            form.mode = switch (c) {
                .mode_full => .full,
                .mode_roots => .roots,
                else => .off,
            };
            changed();
            layout();
        },
        .theme_system, .theme_light, .theme_dark => {
            form.theme = switch (c) {
                .theme_light => .light,
                .theme_dark => .dark,
                else => .system,
            };
            main.setThemeMode(form.theme);
            changed();
        },
        .act_short, .act_off => {
            form.activity_on = c == .act_short;
            main.setActivity(form.activity_on);
            changed();
        },
        .lang => if ((code == w.CBN_SELCHANGE or code == CBN_CLOSEUP) and !loading) {
            const sel: usize = @intCast(@max(0, w.SendMessageW(hc(.lang).?, w.CB_GETCURSEL, 0, 0)));
            form.lang.set(if (sel == 0 or sel > lang_count) "auto" else lang_codes[sel - 1]);
            changed();
            main.setLanguage(form.lang.get());
        },
        .provider => if (code == w.CBN_SELCHANGE and !loading) {
            const sel: usize = @intCast(@max(0, w.SendMessageW(hc(.provider).?, w.CB_GETCURSEL, 0, 0)));
            if (sel < providers.len) form.provider = providers[sel][0];
            changed();
        },
        .ngrok_browse => if (pickExe(a)) |p| {
            setEdit(.ngrok_path, p);
            ngrok_probe = true;
            layout();
        },
        .cf_copy => _ = wx.copyText(main.app.hwnd, tokenOf(editText(a, .cf_token))),
        .cf_remove => {
            setEdit(.cf_host, "");
            setEdit(.cf_token, "");
        },
        .secret_copy => _ = wx.copyText(main.app.hwnd, form.secret.get()),
        .secret_off => {
            // With a tunnel, no secret means the whole disk for anyone with the address.
            if (form.provider != .off) {
                var tb: [1024]u16 = undefined;
                var hb: [128]u16 = undefined;
                if (w.MessageBoxW(main.app.hwnd, wx.utf16z(&tb, i18n.get("settings.secret_off_confirm")).ptr, wx.utf16z(&hb, i18n.get("settings.secret_off_title")).ptr, 0x4 | 0x30 | 0x100) != 6) return; // MB_YESNO | MB_ICONWARNING | MB_DEFBUTTON2; IDYES
            }
            form.secret.n = 0;
            showSecret();
            changed();
            layout();
        },
        .secret_new => {
            const s = config.newSecret();
            form.secret.set(&s);
            showSecret();
            changed();
            layout();
        },
        .save => save(),
        .revert => {
            load();
            applyLive();
            setStatus(.none);
            main.updateRestartNeeded();
        },
        .restart => main.restartService(),
        .update_auto => if (!loading) {
            form.update_auto = w.SendMessageW(hc(c).?, w.BM_GETCHECK, 0, 0) == w.BST_CHECKED;
            changed();
        },
        .update_check => startUpdateCheck(false),
        .update_install => startUpdateDownload(),
        .update_changes => showChanges(),
        .update_rollback => runUpdateHelper(true),
        .start_server, .start_with_windows, .startup_run, .tray => if (!loading) {
            const on = w.SendMessageW(hc(c).?, w.BM_GETCHECK, 0, 0) == w.BST_CHECKED;
            switch (c) {
                .start_server => form.start_server = on,
                .start_with_windows => form.start_with_windows = on,
                .startup_run => form.startup_run = on,
                else => form.tray = on,
            }
            changed();
            layout();
        },
        .reset_all => {
            confirm_reset = true;
            check(.reset_new_secret, false);
            layout();
            if (hc(.reset_cancel)) |h| _ = w.SetFocus(h);
        },
        .reset_new_secret => {},
        .reset_cancel => {
            confirm_reset = false;
            layout();
        },
        .reset_do => {
            confirm_reset = false;
            const fresh = w.SendMessageW(hc(.reset_new_secret).?, w.BM_GETCHECK, 0, 0) == w.BST_CHECKED;
            if (config.resetToDefaults(gpa, a, main.app.cfg_path, main.app.base_dir, fresh)) |bak| {
                load();
                applyLive();
                status_text.set(i18n.t(a, "settings.reset_done", &.{std.fs.path.basename(bak)}));
                setStatus(.reset_done);
                main.updateRestartNeeded();
            } else |e| {
                status_text.set(i18n.t(a, "settings.not_saved", &.{@errorName(e)}));
                setStatus(.failed);
            }
            layout();
        },
        .reset_server => {
            // Defaults of this section in the form; "Save" writes them.
            setEdit(.host, "127.0.0.1");
            var pb: [8]u8 = undefined;
            setEdit(.port, std.fmt.bufPrint(&pb, "{d}", .{config.default_port}) catch "7676");
            changed();
        },
        .reset_look => {
            form.lang.set("auto");
            form.theme = .system;
            form.activity_on = true;
            const was = loading;
            loading = true;
            fillCombos();
            syncChecks();
            loading = was;
            changed();
        },
        .reset_start => {
            form.start_server = true;
            form.start_with_windows = false;
            form.startup_run = true;
            form.tray = false;
            const was = loading;
            loading = true;
            fillCombos();
            syncChecks();
            loading = was;
            changed();
            layout();
        },
        .shortcut_fix => {
            var fix_arena = std.heap.ArenaAllocator.init(gpa);
            defer fix_arena.deinit();
            applyShortcut(fix_arena.allocator(), true);
            layout();
        },
        .ord_check0, .ord_check1, .ord_check2, .ord_check3 => if (!loading) {
            const i = @intFromEnum(c) - @intFromEnum(C.ord_check0);
            form.enabled[i] = w.SendMessageW(hc(c).?, w.BM_GETCHECK, 0, 0) == w.BST_CHECKED;
            form.order_explicit = true;
            form.provider = .auto;
            changed();
        },
        .ord_up0, .ord_up1, .ord_up2, .ord_up3, .ord_down0, .ord_down1, .ord_down2, .ord_down3 => {
            const up = @intFromEnum(c) <= @intFromEnum(C.ord_up3);
            const i = @intFromEnum(c) - @intFromEnum(if (up) C.ord_up0 else C.ord_down0);
            const j = if (up) (if (i == 0) return else i - 1) else (if (i + 1 >= n_order) return else i + 1);
            std.mem.swap(config.OrderName, &form.order[i], &form.order[j]);
            std.mem.swap(bool, &form.enabled[i], &form.enabled[j]);
            form.order_explicit = true;
            form.provider = .auto;
            const was = loading;
            loading = true;
            syncOrder();
            loading = was;
            if (hc(ordC(if (up) .ord_up0 else .ord_down0, j))) |h| _ = w.SetFocus(h);
            changed();
            layout();
        },
        .ord_default => {
            form.order_explicit = false;
            form.provider = .auto;
            form.order = config.default_order;
            for (form.order, 0..) |o, i| form.enabled[i] = orderReason(o) == null;
            const was = loading;
            loading = true;
            syncOrder();
            loading = was;
            changed();
            layout();
        },
        .secret, .roots, .extra, .ro => {},
    }
}

// ------------------------------------------------------------------ layout

const Item = struct {
    kind: enum { card, header, label, hint, err, good, frame },
    r: w.RECT,
    text: []const u8 = "",
};
var paint_items: [96]Item = undefined;
var n_items: usize = 0;

fn push(it: Item) void {
    if (n_items < paint_items.len) {
        paint_items[n_items] = it;
        n_items += 1;
    }
}

fn place(c: C, x: i32, y: i32, cw: i32, ch: i32) void {
    if (hc(c)) |h| {
        _ = w.SetWindowPos(h, null, x, y, @max(cw, 1), @max(ch, 1), SWP_NOZORDER | SWP_NOACTIVATE | SWP_NOREDRAW | SWP_NOCOPYBITS | SWP_SHOWWINDOW);
    }
}

const SWP_NOZORDER: u32 = 0x0004;
const SWP_NOACTIVATE: u32 = 0x0010;
const SWP_NOREDRAW: u32 = 0x0008;
const SWP_NOCOPYBITS: u32 = 0x0100;
const SWP_SHOWWINDOW: u32 = 0x0040;
const WM_SETREDRAW: u32 = 0x000B;
/// RDW_INVALIDATE | RDW_ERASE | RDW_ALLCHILDREN | RDW_UPDATENOW | RDW_FRAME
const rdw_all: u32 = 0x0001 | 0x0004 | 0x0080 | 0x0100 | 0x0400;

fn hide(c: C) void {
    if (hc(c)) |h| _ = w.ShowWindow(h, w.SW_HIDE);
}

fn bw(dc: wx.HDC, key: []const u8) i32 {
    return wx.textWidth8(dc, i18n.get(key)) + px(28);
}

const footer_keys = [_][]const u8{ "settings.save", "settings.revert", "window.restart" };

pub fn footerHeight() i32 {
    const dc = wx.GetDC(page);
    defer _ = wx.ReleaseDC(page, dc);
    const old = wx.SelectObject(dc, main.app.font);
    defer _ = wx.SelectObject(dc, old);
    return wx.textHeight(dc) + px(12) + px(24);
}

fn layoutFooter() void {
    const p = page orelse return;
    var rc: w.RECT = undefined;
    _ = w.GetClientRect(p, &rc);
    const dc = wx.GetDC(p);
    defer _ = wx.ReleaseDC(p, dc);
    const old = wx.SelectObject(dc, main.app.font);
    defer _ = wx.SelectObject(dc, old);
    const ch = wx.textHeight(dc) + px(12);
    const fh = footerHeight();
    const y = rc.bottom - fh + px(12);
    var x: i32 = 0;
    for ([_]C{ .save, .revert }, footer_keys[0..2]) |c, k| {
        const width = bw(dc, k);
        place(c, x, y, width, ch);
        x += width + px(8);
    }
    if (hc(.save)) |h| _ = w.EnableWindow(h, @intFromBool(dirty));
    if (hc(.revert)) |h| _ = w.EnableWindow(h, @intFromBool(dirty or status == .file_changed));
    if (main.app.restart_needed and main.app.svc != null) {
        const width = bw(dc, "window.restart");
        place(.restart, rc.right - width, y, width, ch);
        skin.setRole(hc(.restart), .primary);
    } else hide(.restart);
    if (content) |ct| _ = w.MoveWindow(ct, 0, 0, rc.right, @max(10, rc.bottom - fh), 1);
}

pub fn layout() void {
    const ct = content orelse return;
    _ = w.SendMessageW(ct, WM_SETREDRAW, 0, 0);
    defer {
        _ = w.SendMessageW(ct, WM_SETREDRAW, 1, 0);
        _ = wx.RedrawWindow(ct, null, null, rdw_all);
    }
    layoutInner(ct);
    dumpForTests();
}

/// Tests only (DEVSPACE_TEST_SETTINGS_DUMP=<file>): the painted texts, one
/// "<kind>\t<text>" line each, so a test can read the status lines.
fn dumpForTests() void {
    var pb: [std.fs.max_path_bytes]u8 = undefined;
    var fba = std.heap.FixedBufferAllocator.init(&pb);
    const path = std.process.getEnvVarOwned(fba.allocator(), "DEVSPACE_TEST_SETTINGS_DUMP") catch return;
    var out: std.ArrayList(u8) = .empty;
    defer out.deinit(gpa);
    for (paint_items[0..n_items]) |it| out.print(gpa, "{s}\t{s}\n", .{ @tagName(it.kind), it.text }) catch return;
    std.fs.cwd().writeFile(.{ .sub_path = path, .data = out.items }) catch {};
}

fn layoutInner(ct: w.HWND) void {
    layoutFooter();
    var rc: w.RECT = undefined;
    _ = w.GetClientRect(ct, &rc);
    const dc = wx.GetDC(ct);
    defer _ = wx.ReleaseDC(ct, dc);
    const old = wx.SelectObject(dc, main.app.font);
    defer _ = wx.SelectObject(dc, old);
    n_items = 0;
    const th = wx.textHeight(dc);
    const ch = th + px(12);
    const eh = th + px(8);
    const W = rc.right;
    const pad = px(16);
    const gap = px(8);
    const label_keys = [_][]const u8{ "settings.host", "settings.port", "settings.roots", "settings.access", "settings.extra_rw", "settings.extra_ro", "settings.lang", "settings.theme", "settings.activity", "settings.order", "settings.ngrok_domain", "settings.ngrok_path", "settings.cf_host", "settings.cf_token", "settings.secret" };
    var label_w: i32 = 0;
    for (label_keys) |k| label_w = @max(label_w, wx.textWidth8(dc, i18n.get(k)));
    label_w = @min(label_w, @divTrunc(W, 3));
    const xl = pad;
    const xv = xl + label_w + px(20);
    const vw = @max(px(120), W - pad - xv);
    var y: i32 = px(4) - scroll;
    var card_top: i32 = 0;

    if (file_problem.n > 0) {
        const hh = wx.wrappedHeight(dc, file_problem.get(), W);
        push(.{ .kind = .err, .r = .{ .left = 0, .top = y, .right = W, .bottom = y + hh }, .text = file_problem.get() });
        y += hh + px(12);
    }

    const S = struct {
        fn section(yy: *i32, top: *i32, key: []const u8, hdr_h: i32, p: i32) void {
            push(.{ .kind = .header, .r = .{ .left = 0, .top = yy.*, .right = 2000, .bottom = yy.* + hdr_h }, .text = i18n.get(key) });
            yy.* += hdr_h + px(8);
            top.* = yy.*;
            yy.* += p;
        }
        fn end(yy: *i32, top: i32, w_: i32, p: i32) void {
            push(.{ .kind = .card, .r = .{ .left = 0, .top = top, .right = w_, .bottom = yy.* - px(12) + p } });
            yy.* += p - px(12) + px(24);
        }
        fn label(yy: i32, key: []const u8, x: i32, lw: i32, h: i32) void {
            push(.{ .kind = .label, .r = .{ .left = x, .top = yy, .right = x + lw, .bottom = yy + h }, .text = i18n.get(key) });
        }
    };
    var hdr_h: i32 = th;
    {
        const o = wx.SelectObject(dc, main.app.bold);
        hdr_h = wx.textHeight(dc);
        _ = wx.SelectObject(dc, o);
    }

    // Local address.
    {
        const lw = wx.textWidth8(dc, i18n.get("settings.reset_section")) + px(20);
        place(.reset_server, W - lw, y + @divTrunc(hdr_h - ch, 2), lw, ch);
    }
    S.section(&y, &card_top, "settings.sec_server", hdr_h, pad);
    S.label(y, "settings.host", xl, label_w, ch);
    place(.host, xv, y + @divTrunc(ch - eh, 2), @min(vw, px(260)), eh);
    y += ch + px(4);
    afterRow(dc, &y, xv, vw, "settings.host_hint", .host);
    S.label(y, "settings.port", xl, label_w, ch);
    place(.port, xv, y + @divTrunc(ch - eh, 2), px(100), eh);
    y += ch + px(4);
    afterRow(dc, &y, xv, vw, null, .port);
    S.end(&y, card_top, W, pad);

    // Folders.
    S.section(&y, &card_top, "settings.sec_folders", hdr_h, pad);
    const list_btn_w = @max(bw(dc, "settings.add_folder"), @max(bw(dc, "settings.remove"), bw(dc, "settings.make_default")));
    const list_h = 5 * (th + px(4)) + px(4);
    S.label(y, "settings.roots", xl, label_w, ch);
    const list_w = @max(px(120), vw - list_btn_w - gap);
    push(.{ .kind = .frame, .r = .{ .left = xv - 1, .top = y - 1, .right = xv + list_w + 1, .bottom = y + list_h + 1 } });
    place(.roots, xv, y, list_w, list_h);
    place(.roots_add, xv + list_w + gap, y, list_btn_w, ch);
    place(.roots_remove, xv + list_w + gap, y + ch + px(6), list_btn_w, ch);
    place(.roots_default, xv + list_w + gap, y + 2 * (ch + px(6)), list_btn_w, ch);
    y += @max(list_h, 3 * ch + 2 * px(6)) + px(6);
    afterRow(dc, &y, xv, vw, "settings.roots_hint", .roots);
    S.label(y, "settings.access", xl, label_w, ch);
    var x = xv;
    for ([_]C{ .mode_full, .mode_roots, .mode_off }, [_][]const u8{ "settings.mode_full", "settings.mode_roots", "settings.mode_off" }) |c, k| {
        const sw = wx.textWidth8(dc, i18n.get(k)) + px(24);
        place(c, x, y, sw, ch);
        x += sw;
    }
    y += ch + px(6);
    afterRow(dc, &y, xv, vw, switch (form.mode) {
        .full => "settings.mode_full_hint",
        .roots => "settings.mode_roots_hint",
        .off => "settings.mode_off_hint",
    }, null);
    if (form.mode == .roots) {
        S.label(y, "settings.extra_rw", xl, label_w, ch);
        const eh_list = 3 * (th + px(4)) + px(4);
        push(.{ .kind = .frame, .r = .{ .left = xv - 1, .top = y - 1, .right = xv + list_w + 1, .bottom = y + eh_list + 1 } });
        place(.extra, xv, y, list_w, eh_list);
        place(.extra_add, xv + list_w + gap, y, list_btn_w, ch);
        place(.extra_remove, xv + list_w + gap, y + ch + px(6), list_btn_w, ch);
        y += @max(eh_list, 2 * ch + px(6)) + px(6);
        afterRow(dc, &y, xv, vw, "settings.extra_rw_hint", .extra);
        S.label(y, "settings.extra_ro", xl, label_w, ch);
        push(.{ .kind = .frame, .r = .{ .left = xv - 1, .top = y - 1, .right = xv + list_w + 1, .bottom = y + eh_list + 1 } });
        place(.ro, xv, y, list_w, eh_list);
        place(.ro_add, xv + list_w + gap, y, list_btn_w, ch);
        place(.ro_remove, xv + list_w + gap, y + ch + px(6), list_btn_w, ch);
        y += @max(eh_list, 2 * ch + px(6)) + px(6);
        afterRow(dc, &y, xv, vw, "settings.extra_ro_hint", .ro);
    } else {
        for ([_]C{ .extra, .extra_add, .extra_remove, .ro, .ro_add, .ro_remove }) |c| hide(c);
    }
    S.end(&y, card_top, W, pad);

    // Appearance and language.
    {
        const lw = wx.textWidth8(dc, i18n.get("settings.reset_section")) + px(20);
        place(.reset_look, W - lw, y + @divTrunc(hdr_h - ch, 2), lw, ch);
    }
    S.section(&y, &card_top, "settings.sec_look", hdr_h, pad);
    S.label(y, "settings.lang", xl, label_w, ch);
    place(.lang, xv, y, @min(vw, px(280)), ch + 15 * langRowHeight() + px(4));
    y += ch + px(16);
    S.label(y, "settings.theme", xl, label_w, ch);
    x = xv;
    for ([_]C{ .theme_system, .theme_light, .theme_dark }, [_][]const u8{ "settings.theme_system", "settings.theme_light", "settings.theme_dark" }) |c, k| {
        const sw = wx.textWidth8(dc, i18n.get(k)) + px(24);
        place(c, x, y, sw, ch);
        x += sw;
    }
    y += ch + px(16);
    S.label(y, "settings.activity", xl, label_w, ch);
    x = xv;
    for ([_]C{ .act_short, .act_off }, [_][]const u8{ "settings.activity_short", "settings.activity_off" }) |c, k| {
        const sw = wx.textWidth8(dc, i18n.get(k)) + px(24);
        place(c, x, y, sw, ch);
        x += sw;
    }
    y += ch + px(6);
    afterRow(dc, &y, xv, vw, "settings.activity_hint", null);
    S.end(&y, card_top, W, pad);

    // Start.
    {
        const lw = wx.textWidth8(dc, i18n.get("settings.reset_section")) + px(20);
        place(.reset_start, W - lw, y + @divTrunc(hdr_h - ch, 2), lw, ch);
    }
    S.section(&y, &card_top, "settings.sec_start", hdr_h, pad);
    place(.start_server, xv, y, @min(vw, skin.checkWidth(th, wx.textWidth8(dc, i18n.get("settings.start_server")))), ch);
    y += ch + px(6);
    afterRow(dc, &y, xv, vw, "settings.start_server_hint", null);
    place(.start_with_windows, xv, y, @min(vw, skin.checkWidth(th, wx.textWidth8(dc, i18n.get("settings.start_with_windows")))), ch);
    y += ch + px(6);
    if (form.start_with_windows) {
        const ind = skin.checkWidth(th, 0);
        place(.startup_run, xv + ind, y, @min(vw - ind, skin.checkWidth(th, wx.textWidth8(dc, i18n.get("settings.startup_run")))), ch);
        y += ch + px(6);
    } else hide(.startup_run);
    if (form.shortcut_stale) {
        const fw = wx.textWidth8(dc, i18n.get("settings.shortcut_fix")) + px(28);
        place(.shortcut_fix, xv, y, fw, ch);
        y += ch + px(6);
    } else hide(.shortcut_fix);
    afterRow(dc, &y, xv, vw, "settings.start_with_windows_hint", .startup);
    place(.tray, xv, y, @min(vw, skin.checkWidth(th, wx.textWidth8(dc, i18n.get("settings.tray")))), ch);
    y += ch + px(6);
    afterRow(dc, &y, xv, vw, "settings.tray_hint", null);
    S.end(&y, card_top, W, pad);

    // Tunnel.
    S.section(&y, &card_top, "settings.sec_tunnel", hdr_h, pad);
    S.label(y, "settings.order", xl, label_w, ch);
    {
        const arrow_w = ch;
        var name_w: i32 = 0;
        for (config.default_order) |o| name_w = @max(name_w, skin.checkWidth(th, wx.textWidth8(dc, orderName(o))));
        const xc = xv + 2 * arrow_w + gap + px(4);
        const xr = xc + name_w + px(12);
        for (0..n_order) |i| {
            place(ordC(.ord_up0, i), xv, y, arrow_w, ch);
            place(ordC(.ord_down0, i), xv + arrow_w + px(4), y, arrow_w, ch);
            place(ordC(.ord_check0, i), xc, y, name_w, ch);
            if (orderReason(form.order[i])) |k| {
                var ry = y + @divTrunc(ch - th, 2);
                addText(dc, &ry, xr, @max(px(80), xv + vw - xr), i18n.get(k), .hint);
                y = @max(y + ch, ry - px(4)) - ch;
            }
            y += ch + px(6);
        }
        const dw = bw(dc, "settings.order_default");
        place(.ord_default, xv, y, dw, ch);
        y += ch + px(4);
        toolLine(dc, &y, xv, vw, .cloudflared, "cloudflared.exe: ");
        toolLine(dc, &y, xv, vw, .ssh, "ssh.exe (pinggy): ");
        afterRow(dc, &y, xv, vw, if (form.order_explicit and std.mem.indexOfScalar(bool, &form.enabled, true) == null) "settings.order_empty_hint" else "settings.order_hint", null);
    }
    S.label(y, "settings.ngrok_domain", xl, label_w, ch);
    place(.ngrok_domain, xv, y + @divTrunc(ch - eh, 2), @min(vw, px(360)), eh);
    y += ch + px(4);
    afterRow(dc, &y, xv, vw, "settings.ngrok_domain_hint", .ngrok_domain);
    S.label(y, "settings.ngrok_path", xl, label_w, ch);
    const browse_w = bw(dc, "settings.browse");
    place(.ngrok_path, xv, y + @divTrunc(ch - eh, 2), @max(px(100), vw - browse_w - gap), eh);
    place(.ngrok_browse, xv + @max(px(100), vw - browse_w - gap) + gap, y, browse_w, ch);
    y += ch + px(4);
    if (errs[@intFromEnum(Field.ngrok_path)].n == 0) toolLine(dc, &y, xv, vw, .ngrok, "");
    afterRow(dc, &y, xv, vw, "settings.ngrok_path_hint", .ngrok_path);
    S.label(y, "settings.cf_host", xl, label_w, ch);
    place(.cf_host, xv, y + @divTrunc(ch - eh, 2), @min(vw, px(360)), eh);
    y += ch + px(4);
    afterRow(dc, &y, xv, vw, "settings.cf_host_hint", .cf_host);
    S.label(y, "settings.cf_token", xl, label_w, ch);
    const copy_w = bw(dc, "settings.copy");
    const rm_w = bw(dc, "settings.remove");
    const tok_w = @max(px(100), vw - copy_w - rm_w - 2 * gap);
    place(.cf_token, xv, y + @divTrunc(ch - eh, 2), tok_w, eh);
    place(.cf_copy, xv + tok_w + gap, y, copy_w, ch);
    place(.cf_remove, xv + tok_w + gap + copy_w + gap, y, rm_w, ch);
    y += ch + px(4);
    afterRow(dc, &y, xv, vw, null, .cf_token);
    S.label(y, "settings.secret", xl, label_w, ch);
    const off_w = bw(dc, "settings.secret_off_btn");
    const new_w = bw(dc, "settings.secret_new");
    const sec_w = @max(px(100), vw - copy_w - off_w - new_w - 3 * gap);
    place(.secret, xv, y + @divTrunc(ch - eh, 2), sec_w, eh);
    place(.secret_copy, xv + sec_w + gap, y, copy_w, ch);
    place(.secret_new, xv + sec_w + gap + copy_w + gap, y, new_w, ch);
    place(.secret_off, xv + sec_w + gap + copy_w + gap + new_w + gap, y, off_w, ch);
    y += ch + px(4);
    afterRow(dc, &y, xv, vw, "settings.secret_hint", null);
    S.end(&y, card_top, W, pad);

    // Updates.
    S.section(&y, &card_top, "settings.sec_updates", hdr_h, pad);
    {
        place(.update_auto, xv, y, @min(vw, skin.checkWidth(th, wx.textWidth8(dc, i18n.get("settings.update_auto")))), ch);
        y += ch + px(8);
        var x2 = xv;
        const cw = wx.textWidth8(dc, i18n.get("settings.update_check")) + px(28);
        place(.update_check, x2, y, cw, ch);
        x2 += cw + gap;
        if (upd.state == .available) {
            const iw = wx.textWidth8(dc, i18n.get("settings.update_install")) + px(28);
            place(.update_install, x2, y, iw, ch);
            x2 += iw + gap;
            const nw = wx.textWidth8(dc, i18n.get("settings.update_changes")) + px(20);
            place(.update_changes, x2, y, nw, ch);
        } else for ([_]C{ .update_install, .update_changes }) |c| hide(c);
        y += ch + px(6);
        if (upd.text.n > 0) addText(dc, &y, xv, vw, upd.text.get(), if (upd.state == .failed) .err else .hint);
        if (core.updater.hasPrevious(exeDir())) {
            const rw2 = wx.textWidth8(dc, i18n.get("settings.update_rollback")) + px(28);
            place(.update_rollback, xv, y, rw2, ch);
            y += ch + px(6);
        } else hide(.update_rollback);
        {
            var hb: [512]u8 = undefined;
            var fba = std.heap.FixedBufferAllocator.init(&hb);
            upd.hint.set(i18n.t(fba.allocator(), "settings.update_hint", &.{core.updater.repo}));
        }
        addText(dc, &y, xv, vw, upd.hint.get(), .hint);
        y += px(12);
    }
    S.end(&y, card_top, W, pad);

    // Restore all defaults (asks first, inline).
    S.section(&y, &card_top, "settings.sec_reset", hdr_h, pad);
    {
        const rw = wx.textWidth8(dc, i18n.get("settings.reset_all")) + px(28);
        place(.reset_all, xv, y, rw, ch);
        y += ch + px(6);
        if (confirm_reset) {
            addText(dc, &y, xv, vw, i18n.get("settings.reset_confirm"), .hint);
            y += px(6);
            place(.reset_new_secret, xv, y, @min(vw, skin.checkWidth(th, wx.textWidth8(dc, i18n.get("settings.reset_new_secret")))), ch);
            y += ch + px(8);
            const dw = wx.textWidth8(dc, i18n.get("settings.reset_do")) + px(28);
            const cw = wx.textWidth8(dc, i18n.get("settings.reset_cancel")) + px(28);
            place(.reset_do, xv, y, dw, ch);
            place(.reset_cancel, xv + dw + gap, y, cw, ch);
            y += ch + px(6);
        } else for ([_]C{ .reset_new_secret, .reset_do, .reset_cancel }) |c| hide(c);
        afterRow(dc, &y, xv, vw, "settings.reset_hint", null);
    }
    S.end(&y, card_top, W, pad);

    content_h = y + scroll;
    const page_h = rc.bottom;
    const max_scroll = @max(0, content_h - page_h);
    if (scroll > max_scroll) {
        scroll = max_scroll;
        return layoutInner(ct);
    }
    const si: wx.SCROLLINFO = .{ .fMask = wx.SIF_RANGE | wx.SIF_PAGE | wx.SIF_POS, .nMin = 0, .nMax = @max(content_h - 1, 0), .nPage = @intCast(@max(page_h, 0)), .nPos = scroll };
    _ = wx.SetScrollInfo(ct, wx.SB_VERT, &si, 1);
}

fn addText(d: wx.HDC, yy: *i32, x: i32, width: i32, text: []const u8, kind: @TypeOf(paint_items[0].kind)) void {
    if (text.len == 0) return;
    const hh = wx.wrappedHeight(d, text, width);
    push(.{ .kind = kind, .r = .{ .left = x, .top = yy.*, .right = x + width, .bottom = yy.* + hh }, .text = text });
    yy.* += hh + px(4);
}

var tool_bufs: [3][1200]u8 = undefined;
var exe_dir_buf: [std.fs.max_path_bytes]u8 = undefined;
var exe_dir: ?[]const u8 = null;
pub const WM_TOOLS = wx.WM_APP + 21;

/// Where a tunnel program was found (the tunnel's own lookup) and its
/// version, or that it is missing and how to get it. Live: laid out again
/// when the path field changes and when a version arrives.
fn toolLine(d: wx.HDC, yy: *i32, x: i32, width: i32, t: toolstatus.Tool, prefix: []const u8) void {
    var arena = std.heap.ArenaAllocator.init(gpa);
    defer arena.deinit();
    const a = arena.allocator();
    if (exe_dir == null) exe_dir = std.fs.selfExeDirPath(&exe_dir_buf) catch main.app.base_dir;
    const explicit = if (t == .ngrok) std.mem.trim(u8, editText(a, .ngrok_path), " \"") else "";
    const probe = t != .ngrok or explicit.len == 0 or ngrok_probe;
    const line = toolstatus.describe(a, t, explicit, exe_dir.?, main.app.base_dir, probe, content, WM_TOOLS);
    const buf = &tool_bufs[@intFromEnum(t)];
    const text = std.fmt.bufPrint(buf, "{s}{s}", .{ prefix, line.text }) catch line.text;
    if (text.len > 0) {
        const hh = wx.wrappedHeight(d, text, width);
        push(.{ .kind = if (line.tone == .good) .good else .err, .r = .{ .left = x, .top = yy.*, .right = x + width, .bottom = yy.* + hh }, .text = text });
        yy.* += hh + px(4);
    }
    if (line.hint) |h| addText(d, yy, x, width, h, .hint);
}

/// Under a row: the field's problem (red), then the hint (grey).
fn afterRow(d: wx.HDC, yy: *i32, x: i32, width: i32, hint_key: ?[]const u8, field: ?Field) void {
    if (field) |fl| if (errs[@intFromEnum(fl)].n > 0) addText(d, yy, x, width, errs[@intFromEnum(fl)].get(), .err);
    if (hint_key) |k| addText(d, yy, x, width, i18n.get(k), .hint);
    yy.* += px(12);
}

var wheel_rest: i32 = 0;

fn scrollTo(v: i32) void {
    const ct = content orelse return;
    var rc: w.RECT = undefined;
    _ = w.GetClientRect(ct, &rc);
    const next = std.math.clamp(v, 0, @max(0, content_h - rc.bottom));
    if (next == scroll) return;
    scroll = next;
    layout();
}

// ------------------------------------------------------------------ paint and procs

fn paintContent(hwnd: w.HWND) void {
    var b = wx.Buffer.begin(hwnd);
    defer b.finish();
    const dc = b.dc;
    gdi.fillRect(dc, b.rc, pal.bg);
    const old = wx.SelectObject(dc, main.app.font);
    defer _ = wx.SelectObject(dc, old);
    for (paint_items[0..n_items]) |it| if (it.kind == .card) {
        var r = it.r;
        r.right = b.rc.right;
        skin.roundBox(dc, r, px(8), pal.card_bg, pal.rule);
    };
    for (paint_items[0..n_items]) |it| switch (it.kind) {
        .card => {},
        .frame => gdi.frameRect(dc, it.r, pal.edge, 1),
        .header => {
            _ = wx.SelectObject(dc, main.app.bold);
            wx.drawText(dc, it.text, it.r, pal.text, wx.DT_SINGLELINE | wx.DT_VCENTER);
            _ = wx.SelectObject(dc, main.app.font);
        },
        .label => wx.drawText(dc, it.text, it.r, pal.muted, wx.DT_SINGLELINE | wx.DT_VCENTER | wx.DT_END_ELLIPSIS),
        .hint => wx.drawText(dc, it.text, it.r, pal.muted, wx.DT_WORDBREAK),
        .err => wx.drawText(dc, it.text, it.r, pal.bad, wx.DT_WORDBREAK),
        .good => wx.drawText(dc, it.text, it.r, pal.good, wx.DT_WORDBREAK),
    };
}

fn paintPage(hwnd: w.HWND) void {
    var b = wx.Buffer.begin(hwnd);
    defer b.finish();
    const dc = b.dc;
    gdi.fillRect(dc, b.rc, pal.bg);
    const fh = footerHeight();
    const top = b.rc.bottom - fh;
    gdi.fillRect(dc, .{ .left = 0, .top = top, .right = b.rc.right, .bottom = top + 1 }, pal.rule);
    const old = wx.SelectObject(dc, main.app.font);
    defer _ = wx.SelectObject(dc, old);
    const text: []const u8, const tone: u32 = switch (status) {
        .none => if (main.app.restart_needed and main.app.svc != null) .{ i18n.get("settings.restart_needed"), pal.warn } else .{ "", pal.muted },
        .unsaved => .{ i18n.get("settings.unsaved"), pal.muted },
        .saved => .{ if (main.app.restart_needed and main.app.svc != null) i18n.get("settings.restart_needed") else i18n.get("settings.saved"), if (main.app.restart_needed and main.app.svc != null) pal.warn else pal.good },
        .file_changed => .{ i18n.get("settings.file_changed"), pal.warn },
        .reloaded => .{ i18n.get("settings.reloaded"), pal.muted },
        .failed => .{ status_text.get(), pal.bad },
        .reset_done => .{ if (main.app.restart_needed and main.app.svc != null) i18n.get("settings.restart_needed") else status_text.get(), if (main.app.restart_needed and main.app.svc != null) pal.warn else pal.good },
    };
    var x: i32 = 0;
    for ([_]C{ .save, .revert }) |c| if (hc(c)) |h| {
        var r: w.RECT = undefined;
        _ = wx.GetWindowRect(h, &r);
        x += r.right - r.left + px(8);
    };
    var right = b.rc.right;
    if (hc(.restart)) |h| if (wx.IsWindowVisible(h) != 0) {
        var r: w.RECT = undefined;
        _ = wx.GetWindowRect(h, &r);
        right -= r.right - r.left + px(12);
    };
    wx.drawText(dc, text, .{ .left = x + px(8), .top = top + 1, .right = right, .bottom = b.rc.bottom }, tone, wx.DT_SINGLELINE | wx.DT_VCENTER | wx.DT_END_ELLIPSIS);
}

fn colors(wp: w.WPARAM, bg: u32) w.LRESULT {
    const hdc: ?*anyopaque = @ptrFromInt(wp);
    _ = w.SetTextColor(hdc, pal.text);
    _ = w.SetBkColor(hdc, bg);
    return @bitCast(@intFromPtr(gdi.brush(bg)));
}

fn contentProc(hwnd: w.HWND, msg: u32, wp: w.WPARAM, lp: w.LPARAM) callconv(.winapi) w.LRESULT {
    switch (msg) {
        wx.WM_PAINT => {
            paintContent(hwnd);
            return 0;
        },
        wx.WM_ERASEBKGND => return 1,
        w.WM_SIZE => {
            layout();
            return 0;
        },
        w.WM_NOTIFY => if (skin.onNotify(lp)) |r| return r,
        w.WM_COMMAND => {
            command(@truncate(wp & 0xFFFF), @truncate((wp >> 16) & 0xFFFF));
            return 0;
        },
        w.WM_CTLCOLOREDIT, WM_CTLCOLORLISTBOX, w.WM_CTLCOLORSTATIC => return colors(wp, pal.value_bg),
        WM_UPDATE => {
            updateDone(wp);
            return 0;
        },
        WM_TOOLS => {
            layout(); // a program's version arrived
            return 0;
        },
        WM_DRAWITEM => {
            drawLangItem(@ptrFromInt(@as(usize, @bitCast(lp))));
            return 1;
        },
        wx.WM_CTLCOLORBTN => return colors(wp, pal.card_bg),
        wx.WM_LBUTTONDOWN => {
            _ = w.SetFocus(hwnd); // Page Up/Down, Home/End scroll the page
            return 0;
        },
        wx.WM_GETDLGCODE => return 0x0001, // DLGC_WANTARROWS
        wx.WM_KEYDOWN => {
            var rc: w.RECT = undefined;
            _ = w.GetClientRect(hwnd, &rc);
            switch (wp) {
                0x26 => scrollTo(scroll - px(40)),
                0x28 => scrollTo(scroll + px(40)),
                0x21 => scrollTo(scroll - rc.bottom),
                0x22 => scrollTo(scroll + rc.bottom),
                0x24 => scrollTo(0),
                0x23 => scrollTo(content_h),
                else => return w.DefWindowProcW(hwnd, msg, wp, lp),
            }
            return 0;
        },
        wx.WM_VSCROLL => {
            var si: wx.SCROLLINFO = .{ .fMask = wx.SIF_ALL };
            _ = wx.GetScrollInfo(hwnd, wx.SB_VERT, &si);
            const line = px(40);
            const pg: i32 = @intCast(si.nPage);
            scrollTo(switch (wp & 0xFFFF) {
                0 => scroll - line,
                1 => scroll + line,
                2 => scroll - pg,
                3 => scroll + pg,
                4, 5 => si.nTrackPos,
                6 => 0,
                7 => content_h,
                else => scroll,
            });
            return 0;
        },
        wx.WM_MOUSEWHEEL => {
            const delta: i16 = @bitCast(@as(u16, @truncate(wp >> 16)));
            wheel_rest += @as(i32, delta) * px(48);
            const step = @divTrunc(wheel_rest, 120);
            wheel_rest -= step * 120;
            if (step != 0) scrollTo(scroll - step);
            return 0;
        },
        else => {},
    }
    return w.DefWindowProcW(hwnd, msg, wp, lp);
}

fn pageProc(hwnd: w.HWND, msg: u32, wp: w.WPARAM, lp: w.LPARAM) callconv(.winapi) w.LRESULT {
    switch (msg) {
        wx.WM_PAINT => {
            paintPage(hwnd);
            return 0;
        },
        wx.WM_ERASEBKGND => return 1,
        w.WM_SIZE => {
            layout();
            _ = w.InvalidateRect(hwnd, null, 0);
            return 0;
        },
        w.WM_NOTIFY => if (skin.onNotify(lp)) |r| return r,
        w.WM_COMMAND => {
            command(@truncate(wp & 0xFFFF), @truncate((wp >> 16) & 0xFFFF));
            return 0;
        },
        wx.WM_CTLCOLORBTN, w.WM_CTLCOLORSTATIC => return colors(wp, pal.bg),
        else => {},
    }
    return w.DefWindowProcW(hwnd, msg, wp, lp);
}

/// Theme changed: scrollbars and list colours.
pub fn themeChanged() void {
    for ([_]?w.HWND{ content, hc(.roots), hc(.extra), hc(.ro) }) |h| if (h) |hh| {
        _ = w.SetWindowTheme(hh, if (theme.is_dark) L("DarkMode_Explorer") else L("Explorer"), null);
    };
    if (page) |p| _ = wx.RedrawWindow(p, null, null, 0x0001 | 0x0004 | 0x0080);
}

/// Screenshots of the lower sections.
pub fn scrollBy(v: i32) void {
    scrollTo(scroll + v);
}

pub fn isDirty() bool {
    return dirty;
}

// ------------------------------------------------------------------ updates

const WM_UPDATE = wx.WM_APP + 20;
const UpdState = enum { idle, checking, none, available, downloading, failed };
var upd: struct {
    state: UpdState = .idle,
    text: Buf = .{},
    hint: Buf = .{},
    tag: Buf = .{},
    notes: std.ArrayList(u8) = .empty,
    arena: std.heap.ArenaAllocator = std.heap.ArenaAllocator.init(std.heap.page_allocator),
    rel: ?core.updater.Release = null,
    auto: bool = false,
    stage: Buf = .{},
} = .{};
var upd_mutex: std.Thread.Mutex = .{};

fn exeDir() []const u8 {
    const S = struct {
        var buf: [std.fs.max_path_bytes]u8 = undefined;
        var len: usize = 0;
    };
    if (S.len == 0) {
        const p = std.fs.selfExeDirPath(&S.buf) catch return ".";
        S.len = p.len;
    }
    return S.buf[0..S.len];
}

fn setUpd(st: UpdState, text: []const u8) void {
    upd_mutex.lock();
    defer upd_mutex.unlock();
    upd.state = st;
    upd.text.set(text);
}

/// Checks in a thread; `auto` = the once-a-day check when the window opens
/// (it only logs a line when something new is there).
pub fn startUpdateCheck(auto: bool) void {
    if (upd.state == .checking or upd.state == .downloading) return;
    upd.auto = auto;
    setUpd(.checking, i18n.get("settings.update_checking"));
    if (!auto) layout();
    const t = std.Thread.spawn(.{}, checkWorker, .{}) catch return;
    t.detach();
}

fn checkWorker() void {
    var arena = std.heap.ArenaAllocator.init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const rel = core.updater.latest(a) catch |e| {
        setUpd(.failed, i18n.t(a, "settings.update_offline", &.{@errorName(e)}));
        postUpdate(0);
        return;
    };
    const cur = core.mcp.server_version;
    if (!core.updater.newer(rel.tag, cur)) {
        setUpd(.none, i18n.t(a, "settings.update_none", &.{core.updater.versionOf(cur)}));
        postUpdate(0);
        return;
    }
    upd_mutex.lock();
    _ = upd.arena.reset(.free_all);
    const ua = upd.arena.allocator();
    var keep = rel;
    keep.tag = ua.dupe(u8, rel.tag) catch "";
    keep.notes = ua.dupe(u8, rel.notes) catch "";
    keep.sums_url = ua.dupe(u8, rel.sums_url) catch "";
    for (&keep.urls, rel.urls) |*d, u| d.* = ua.dupe(u8, u) catch "";
    upd.rel = keep;
    upd.tag.set(rel.tag);
    upd_mutex.unlock();
    setUpd(.available, i18n.t(a, "settings.update_available", &.{ core.updater.versionOf(rel.tag), core.updater.versionOf(cur) }));
    postUpdate(1);
}

fn postUpdate(code: usize) void {
    if (content) |ct| _ = wx.PostMessageW(ct, WM_UPDATE, code, 0);
}

fn updateDone(code: usize) void {
    if (code == 1 and upd.auto) {
        var b: [256]u8 = undefined;
        var fba = std.heap.FixedBufferAllocator.init(&b);
        log.status("{s}", .{i18n.t(fba.allocator(), "window.update_notice", &.{core.updater.versionOf(upd.tag.get())})});
    }
    if (code == 2) return runUpdateHelper(false); // downloaded and checked
    layout();
}

fn startUpdateDownload() void {
    if (upd.state != .available) return;
    setUpd(.downloading, i18n.get("settings.update_downloading"));
    layout();
    const t = std.Thread.spawn(.{}, downloadWorker, .{}) catch return;
    t.detach();
}

fn downloadWorker() void {
    var arena = std.heap.ArenaAllocator.init(std.heap.page_allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const rel = upd.rel orelse return;
    const stage = core.updater.stageDir(a, main.app.state_dir_main, rel.tag) catch return;
    core.updater.download(a, rel, stage) catch |e| {
        setUpd(.failed, if (e == error.BadHash) i18n.get("settings.update_bad_hash") else i18n.t(a, "settings.update_failed", &.{@errorName(e)}));
        postUpdate(0);
        return;
    };
    upd.stage.set(stage);
    setUpd(.downloading, i18n.get("settings.update_restarting"));
    postUpdate(2);
}

fn showChanges() void {
    const rel = upd.rel orelse return;
    var tb: [8192]u16 = undefined;
    var hb: [128]u16 = undefined;
    const notes = if (rel.notes.len > 6000) rel.notes[0..6000] else rel.notes;
    var title_b: [128]u8 = undefined;
    const title = std.fmt.bufPrint(&title_b, "DevSpace {s}", .{rel.tag}) catch "DevSpace";
    _ = w.MessageBoxW(main.app.hwnd, wx.utf16z(&tb, notes).ptr, wx.utf16z(&hb, title).ptr, 0x40);
}

/// Starts the helper (the new devspace-gui.exe from the stage folder, or a
/// copy of this one for a rollback) and closes this window; the helper waits
/// for it to exit, swaps the files and starts the window again.
fn runUpdateHelper(rollback: bool) void {
    var arena = std.heap.ArenaAllocator.init(gpa);
    defer arena.deinit();
    const a = arena.allocator();
    const dir = exeDir();
    const helper = blk: {
        if (!rollback) break :blk std.fs.path.join(a, &.{ upd.stage.get(), "devspace-gui.exe" }) catch return;
        // A copy of the running exe, outside the folder being swapped.
        const d = std.fs.path.join(a, &.{ main.app.state_dir_main, "update", "rollback" }) catch return;
        std.fs.cwd().makePath(d) catch {};
        const h = std.fs.path.join(a, &.{ d, "devspace-gui.exe" }) catch return;
        const self = std.fs.selfExePathAlloc(a) catch return;
        std.fs.cwd().copyFile(self, std.fs.cwd(), h, .{}) catch |e| {
            setUpd(.failed, i18n.t(a, "settings.update_failed", &.{@errorName(e)}));
            layout();
            return;
        };
        break :blk h;
    };
    var pid_b: [16]u8 = undefined;
    const pid = std.fmt.bufPrint(&pid_b, "{d}", .{std.os.windows.GetCurrentProcessId()}) catch return;
    const argv = [_][]const u8{
        helper,
        if (rollback) "--rollback-update" else std.fmt.allocPrint(a, "--apply-update={s}", .{upd.stage.get()}) catch return,
        std.fmt.allocPrint(a, "--wait-pid={s}", .{pid}) catch return,
        std.fmt.allocPrint(a, "--target={s}", .{dir}) catch return,
        std.fmt.allocPrint(a, "--config={s}", .{main.app.cfg_path}) catch return,
    };
    var child = std.process.Child.init(&argv, a);
    child.spawn() catch |e| {
        setUpd(.failed, i18n.t(a, "settings.update_failed", &.{@errorName(e)}));
        layout();
        return;
    };
    main.quitForUpdate();
}
