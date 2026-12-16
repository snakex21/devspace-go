//! Kontrola ucinania tekstu (tryb `--ui-check`): każde miejsce rysujące
//! tekst w prostokącie zgłasza tu, czy tekst się mieści. W zwykłym trybie
//! nic nie robi (jedno porównanie flagi). Wynik zbiera `gui_main.uiCheck`
//! — tekst dłuższy niż jego pole to błąd, nie wielokropek.

const std = @import("std");
const w = @import("win32.zig");

pub var enabled = false;
/// Wielokropek zamierzony (komórki „Pełnej listy”: pełna wartość jest
/// w podpowiedzi wiersza) — tekst z DT_END_ELLIPSIS nie jest wtedy błędem.
pub var allow_ellipsis = false;
/// Nazwa sprawdzanego ekranu (dopisywana do wpisów).
pub var screen: []const u8 = "";

pub const Entry = struct {
    screen: []const u8,
    text: [96]u8 = undefined,
    text_len: usize = 0,
    need: i32,
    have: i32,

    pub fn textSlice(e: *const Entry) []const u8 {
        return e.text[0..e.text_len];
    }
};

pub var entries: [256]Entry = undefined;
pub var count: usize = 0;

const DT_WORDBREAK: u32 = 0x10;
const DT_CALCRECT: u32 = 0x400;
const DT_NOPREFIX: u32 = 0x800;
const SIZE = extern struct { cx: i32 = 0, cy: i32 = 0 };
extern "gdi32" fn GetTextExtentPoint32W(?*anyopaque, [*]const u16, i32, *SIZE) callconv(.winapi) w.BOOL;
extern "user32" fn DrawTextW(?*anyopaque, [*]const u16, i32, *w.RECT, u32) callconv(.winapi) i32;

/// Tekst `text` (bieżąca czcionka `hdc`) ma się zmieścić w `r`: jedna
/// linia — szerokość; z zawijaniem — wysokość.
pub fn check(hdc: ?*anyopaque, text: []const u16, r: w.RECT, flags: u32) void {
    if (!enabled or text.len == 0) return;
    const have_w = r.right - r.left;
    var need: i32 = 0;
    var have: i32 = have_w;
    if (flags & DT_WORDBREAK != 0) {
        var cr: w.RECT = .{ .left = 0, .top = 0, .right = @max(have_w, 1), .bottom = 0 };
        _ = DrawTextW(hdc, text.ptr, @intCast(text.len), &cr, DT_WORDBREAK | DT_CALCRECT | DT_NOPREFIX);
        need = cr.bottom - cr.top;
        have = r.bottom - r.top;
    } else {
        // Wiele linii bez zawijania: najszersza linia.
        var it = std.mem.splitScalar(u16, text, '\n');
        while (it.next()) |line| {
            if (line.len == 0) continue;
            var sz: SIZE = .{};
            _ = GetTextExtentPoint32W(hdc, line.ptr, @intCast(line.len), &sz);
            need = @max(need, sz.cx);
        }
    }
    if (need > have) note(text, need, have);
}

/// Tekst łamany własnym kodem (`layout_win.breakLines` + ExtTextOutW, poza
/// DrawTextW i jego podmianą): wymiary z tego samego podziału, który jest
/// rysowany — najszersza linia i wysokość wszystkich linii.
pub fn checkBlock(text: []const u16, need_w: i32, have_w: i32, need_h: i32, have_h: i32) void {
    if (!enabled or text.len == 0) return;
    if (need_h > have_h) note(text, need_h, have_h) else if (need_w > have_w) note(text, need_w, have_w);
}

pub fn checkUtf8(hdc: ?*anyopaque, text: []const u8, r: w.RECT, flags: u32) void {
    if (!enabled) return;
    var wb: [512]u16 = undefined;
    const n = std.unicode.utf8ToUtf16Le(&wb, text[0..@min(text.len, wb.len)]) catch return;
    check(hdc, wb[0..n], r, flags);
}

pub fn note(text: []const u16, need: i32, have: i32) void {
    if (count >= entries.len) return;
    var e: Entry = .{ .screen = screen, .need = need, .have = have };
    var out: [96]u8 = undefined;
    var n: usize = 0;
    var it = std.unicode.Utf16LeIterator.init(text);
    while (it.nextCodepoint() catch null) |cp| {
        var b: [4]u8 = undefined;
        const l = std.unicode.utf8Encode(cp, &b) catch break;
        if (n + l > out.len) break;
        @memcpy(out[n..][0..l], b[0..l]);
        n += l;
    }
    @memcpy(e.text[0..n], out[0..n]);
    e.text_len = n;
    // Ten sam tekst na tym samym ekranie — raz.
    for (entries[0..count]) |*o| {
        if (std.mem.eql(u8, o.screen, e.screen) and std.mem.eql(u8, o.textSlice(), e.textSlice())) return;
    }
    entries[count] = e;
    count += 1;
}

// ---------------------------------------------------------------------------
// Każde wywołanie DrawTextW w programie (`--ui-check`)
// ---------------------------------------------------------------------------
//
// Miejsca rysujące tekst same (sekcje, karty Bench, Strojenie, przyciski
// i listy rozwijane w `skin.zig`) nie muszą pamiętać o `check`: w trybie
// kontroli wpis DrawTextW w tabeli importów programu wskazuje na
// `drawTextChecked`, które mierzy tekst w tym samym prostokącie i tą samą
// czcionką, a potem rysuje go wywołaniem oryginału. Tekst przycięty albo
// skrócony wielokropkiem to błąd, także gdy rysuje go kod bez `check`.
// Kontrolki systemowe (comctl32) mają własne importy — ich tekst sprawdza
// `gui_main.nativeCheckProc`.

const DT_SINGLELINE: u32 = 0x20;
const DT_NOCLIP: u32 = 0x100;
const DT_CALCRECT_: u32 = 0x400;
const DrawTextFn = *const fn (?*anyopaque, [*]const u16, i32, *w.RECT, u32) callconv(.winapi) i32;
var real_draw_text: ?DrawTextFn = null;

fn drawTextChecked(hdc: ?*anyopaque, text: [*]const u16, n: i32, r: *w.RECT, flags: u32) callconv(.winapi) i32 {
    const real = real_draw_text.?;
    if (enabled and flags & (DT_CALCRECT_ | DT_NOCLIP) == 0 and r.right > r.left and !(allow_ellipsis and flags & 0x8000 != 0)) {
        const len: usize = if (n < 0) std.mem.len(@as([*:0]const u16, @ptrCast(text))) else @intCast(n);
        const t = text[0..len];
        if (len > 0) {
            if (flags & DT_WORDBREAK != 0 and flags & DT_SINGLELINE == 0) {
                var cr: w.RECT = .{ .left = 0, .top = 0, .right = r.right - r.left, .bottom = 0 };
                _ = real(hdc, text, @intCast(len), &cr, (flags & ~@as(u32, 0x8000 | 0x4000 | 0x40000)) | DT_CALCRECT_);
                if (cr.bottom - cr.top > r.bottom - r.top) note(t, cr.bottom - cr.top, r.bottom - r.top);
            } else {
                // Jedna linia (albo kilka bez zawijania): najszersza linia,
                // z prefiksem `&` liczonym jak przy rysowaniu.
                var cr: w.RECT = .{ .left = 0, .top = 0, .right = 0, .bottom = 0 };
                _ = real(hdc, text, @intCast(len), &cr, (flags & ~@as(u32, 0x8000 | 0x4000 | 0x40000 | DT_WORDBREAK)) | DT_CALCRECT_);
                if (cr.right - cr.left > r.right - r.left) note(t, cr.right - cr.left, r.right - r.left);
            }
        }
    }
    return real(hdc, text, n, r, flags);
}

extern "kernel32" fn GetModuleHandleW(?[*:0]const u16) callconv(.winapi) ?*anyopaque;
extern "kernel32" fn GetProcAddress(*anyopaque, [*:0]const u8) callconv(.winapi) ?*const anyopaque;

/// Podmiana wpisu DrawTextW (user32) w tabeli importów programu — tylko
/// tryb `--ui-check`. `false` — wpisu nie znaleziono (kontrola tylko przez
/// jawne `check`).
pub fn hookDrawText() bool {
    const base: [*]u8 = @ptrCast(GetModuleHandleW(null) orelse return false);
    const k32 = GetModuleHandleW(std.unicode.utf8ToUtf16LeStringLiteral("kernel32.dll")) orelse return false;
    const VirtualProtect: *const fn (*anyopaque, usize, u32, *u32) callconv(.winapi) w.BOOL = @ptrCast(GetProcAddress(k32, "VirtualProtect") orelse return false);
    const rd32 = struct {
        fn f(p: [*]const u8, off: usize) u32 {
            return std.mem.readInt(u32, p[off..][0..4], .little);
        }
    }.f;
    const pe = rd32(base, 0x3C);
    const opt = pe + 24;
    if (std.mem.readInt(u16, base[opt..][0..2], .little) != 0x20B) return false; // PE32+
    const imp_rva = rd32(base, opt + 112 + 8); // katalog 1: importy
    if (imp_rva == 0) return false;
    var d: usize = imp_rva;
    while (rd32(base, d + 12) != 0) : (d += 20) {
        const name: [*:0]const u8 = @ptrCast(base + rd32(base, d + 12));
        if (!std.ascii.eqlIgnoreCase(std.mem.span(name), "user32.dll")) continue;
        const names_rva = if (rd32(base, d) != 0) rd32(base, d) else rd32(base, d + 16);
        const iat_rva = rd32(base, d + 16);
        var i: usize = 0;
        while (true) : (i += 1) {
            const thunk = std.mem.readInt(u64, base[names_rva + 8 * i ..][0..8], .little);
            if (thunk == 0) break;
            if (thunk >> 63 != 0) continue; // import po numerze
            const fname: [*:0]const u8 = @ptrCast(base + @as(usize, @intCast(thunk & 0x7FFF_FFFF)) + 2);
            if (!std.mem.eql(u8, std.mem.span(fname), "DrawTextW")) continue;
            const slot: *usize = @ptrCast(@alignCast(base + iat_rva + 8 * i));
            var old: u32 = 0;
            if (VirtualProtect(slot, 8, 0x04, &old) == 0) return false; // PAGE_READWRITE
            real_draw_text = @ptrFromInt(slot.*);
            slot.* = @intFromPtr(&drawTextChecked);
            _ = VirtualProtect(slot, 8, old, &old);
            return true;
        }
    }
    return false;
}

test "overflow: wyłączone — nic nie zapisuje" {
    enabled = false;
    count = 0;
    check(null, std.unicode.utf8ToUtf16LeStringLiteral("abc"), .{ .left = 0, .top = 0, .right = 0, .bottom = 0 }, 0);
    try std.testing.expectEqual(@as(usize, 0), count);
    enabled = true;
    defer enabled = false;
    note(std.unicode.utf8ToUtf16LeStringLiteral("Firmware"), 50, 40);
    note(std.unicode.utf8ToUtf16LeStringLiteral("Firmware"), 50, 40);
    try std.testing.expectEqual(@as(usize, 1), count);
    try std.testing.expectEqualStrings("Firmware", entries[0].textSlice());
    count = 0;
}

test "overflow: każde DrawTextW sprawdzane po podmianie importu" {
    if (@import("builtin").os.tag != .windows) return error.SkipZigTest;
    const CreateCompatibleDC = struct {
        extern "gdi32" fn CreateCompatibleDC(?*anyopaque) callconv(.winapi) ?*anyopaque;
        extern "gdi32" fn DeleteDC(?*anyopaque) callconv(.winapi) w.BOOL;
    };
    const hdc = CreateCompatibleDC.CreateCompatibleDC(null) orelse return error.SkipZigTest;
    defer _ = CreateCompatibleDC.DeleteDC(hdc);
    if (real_draw_text == null) try std.testing.expect(hookDrawText());
    enabled = true;
    defer enabled = false;
    count = 0;
    defer count = 0;
    const text = std.unicode.utf8ToUtf16LeStringLiteral("Erweiterte Einstellungen");
    // Mieści się — nic; za wąsko (wielokropek) — wpis.
    var wide: w.RECT = .{ .left = 0, .top = 0, .right = 2000, .bottom = 40 };
    _ = DrawTextW(hdc, text, text.len, &wide, DT_SINGLELINE | 0x8000);
    try std.testing.expectEqual(@as(usize, 0), count);
    var narrow_r: w.RECT = .{ .left = 0, .top = 0, .right = 20, .bottom = 40 };
    _ = DrawTextW(hdc, text, text.len, &narrow_r, DT_SINGLELINE | 0x8000);
    try std.testing.expectEqual(@as(usize, 1), count);
    // Pomiar (DT_CALCRECT) to nie rysowanie.
    count = 0;
    var cr: w.RECT = .{ .left = 0, .top = 0, .right = 20, .bottom = 40 };
    _ = DrawTextW(hdc, text, text.len, &cr, DT_SINGLELINE | DT_CALCRECT_);
    try std.testing.expectEqual(@as(usize, 0), count);
}
