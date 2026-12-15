//! DPI okna bez twardych importów z Windows 10 1607.
//!
//! `GetDpiForWindow`, `GetSystemMetricsForDpi`, `AdjustWindowRectExForDpi`
//! i `SystemParametersInfoForDpi` istnieją dopiero od Windows 10 1607.
//! Zaimportowane wprost blokowałyby start programu na Windows 7/8/8.1
//! (loader odmawia uruchomienia przy brakującym symbolu), więc są ładowane
//! przez `GetProcAddress` przy pierwszym użyciu.
//!
//! Zastępstwa na starszych systemach:
//! * DPI okna — `GetDpiForMonitor` (shcore, Windows 8.1+, wczytywane tak samo),
//!   a bez niego DPI systemu z `GetDeviceCaps(LOGPIXELSY)`;
//! * metryki, ramka okna i czcionki systemu — wersje bez „ForDpi” (podają
//!   wartości dla DPI systemu), przeskalowane do żądanego DPI.
//!
//! Manifest (`ferrumscope-gui.manifest`) ustawia świadomość DPI deklaratywnie
//! (`PerMonitorV2, PerMonitor` / `true/pm`), więc nie potrzeba wywołań
//! `SetProcessDpiAwareness*`; starsze systemy biorą z niego „system aware”.

const std = @import("std");
const w = @import("win32.zig");

const HMODULE = *anyopaque;
extern "kernel32" fn GetModuleHandleW(?[*:0]const u16) callconv(.winapi) ?HMODULE;
extern "kernel32" fn GetProcAddress(HMODULE, [*:0]const u8) callconv(.winapi) ?*const anyopaque;
extern "user32" fn GetDC(?w.HWND) callconv(.winapi) ?*anyopaque;
extern "user32" fn ReleaseDC(?w.HWND, ?*anyopaque) callconv(.winapi) i32;
extern "user32" fn GetSystemMetrics(i32) callconv(.winapi) i32;
extern "user32" fn AdjustWindowRectEx(*w.RECT, u32, w.BOOL, u32) callconv(.winapi) w.BOOL;
extern "user32" fn SystemParametersInfoW(u32, u32, ?*anyopaque, u32) callconv(.winapi) w.BOOL;
extern "user32" fn MonitorFromWindow(w.HWND, u32) callconv(.winapi) ?*anyopaque;
extern "gdi32" fn GetDeviceCaps(?*anyopaque, i32) callconv(.winapi) i32;

const LOGPIXELSY: i32 = 90;
const MONITOR_DEFAULTTONEAREST: u32 = 2;
const MDT_EFFECTIVE_DPI: u32 = 0;

const GetDpiForWindowFn = *const fn (w.HWND) callconv(.winapi) u32;
const GetSystemMetricsForDpiFn = *const fn (i32, u32) callconv(.winapi) i32;
const AdjustWindowRectExForDpiFn = *const fn (*w.RECT, u32, w.BOOL, u32, u32) callconv(.winapi) w.BOOL;
const SystemParametersInfoForDpiFn = *const fn (u32, u32, ?*anyopaque, u32, u32) callconv(.winapi) w.BOOL;
const GetDpiForMonitorFn = *const fn (?*anyopaque, u32, *u32, *u32) callconv(.winapi) i32;

const Api = struct {
    get_dpi_for_window: ?GetDpiForWindowFn = null,
    metrics_for_dpi: ?GetSystemMetricsForDpiFn = null,
    adjust_for_dpi: ?AdjustWindowRectExForDpiFn = null,
    spi_for_dpi: ?SystemParametersInfoForDpiFn = null,
    dpi_for_monitor: ?GetDpiForMonitorFn = null,
    system_dpi: u32 = 96,
};

var api: Api = .{};
var once = std.once(load);

fn proc(comptime F: type, h: ?HMODULE, comptime name: [:0]const u8) ?F {
    const m = h orelse return null;
    const p = GetProcAddress(m, name.ptr) orelse return null;
    return @ptrCast(@alignCast(p));
}

fn load() void {
    const user32 = GetModuleHandleW(std.unicode.utf8ToUtf16LeStringLiteral("user32.dll"));
    api.get_dpi_for_window = proc(GetDpiForWindowFn, user32, "GetDpiForWindow");
    api.metrics_for_dpi = proc(GetSystemMetricsForDpiFn, user32, "GetSystemMetricsForDpi");
    api.adjust_for_dpi = proc(AdjustWindowRectExForDpiFn, user32, "AdjustWindowRectExForDpi");
    api.spi_for_dpi = proc(SystemParametersInfoForDpiFn, user32, "SystemParametersInfoForDpi");
    if (api.get_dpi_for_window == null) {
        const shcore = @import("sysdll.zig").load("shcore.dll");
        api.dpi_for_monitor = proc(GetDpiForMonitorFn, shcore, "GetDpiForMonitor");
    }
    const dc = GetDC(null);
    defer _ = ReleaseDC(null, dc);
    const d = GetDeviceCaps(dc, LOGPIXELSY);
    api.system_dpi = if (d > 0) @intCast(d) else 96;
}

fn get() *const Api {
    once.call();
    return &api;
}

/// DPI systemu (to, dla którego wersje bez „ForDpi” podają wartości).
pub fn systemDpi() u32 {
    return get().system_dpi;
}

/// Przeskalowanie wartości podanej dla DPI systemu do `dpi` (zaokrąglenie
/// jak w `MulDiv`).
pub fn scale(v: i32, dpi: u32) i32 {
    return scaleFrom(v, get().system_dpi, dpi);
}

fn scaleFrom(v: i32, sys: u32, dpi: u32) i32 {
    const num: i64 = @as(i64, v) * dpi;
    const half: i64 = sys / 2;
    return @intCast(if (num >= 0) @divTrunc(num + half, sys) else @divTrunc(num - half, sys));
}

/// DPI okna: `GetDpiForWindow` (10 1607+), potem `GetDpiForMonitor`
/// (8.1+), na końcu DPI systemu.
pub fn forWindow(hwnd: w.HWND) u32 {
    const a = get();
    if (a.get_dpi_for_window) |f| {
        const d = f(hwnd);
        if (d != 0) return d;
    }
    if (a.dpi_for_monitor) |f| {
        var x: u32 = 0;
        var y: u32 = 0;
        if (f(MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST), MDT_EFFECTIVE_DPI, &x, &y) >= 0 and y != 0) return y;
    }
    return a.system_dpi;
}

/// `GetSystemMetricsForDpi` albo `GetSystemMetrics` przeskalowane.
pub fn metric(index: i32, dpi: u32) i32 {
    if (get().metrics_for_dpi) |f| return f(index, dpi);
    return scale(GetSystemMetrics(index), dpi);
}

/// `AdjustWindowRectExForDpi` albo `AdjustWindowRectEx` z ramką
/// przeskalowaną z DPI systemu do `dpi`.
pub fn adjustWindowRect(r: *w.RECT, style: u32, menu: w.BOOL, ex_style: u32, dpi: u32) w.BOOL {
    if (get().adjust_for_dpi) |f| return f(r, style, menu, ex_style, dpi);
    var o: w.RECT = .{ .left = 0, .top = 0, .right = 0, .bottom = 0 };
    const ok = AdjustWindowRectEx(&o, style, menu, ex_style);
    if (ok == 0) return ok;
    r.left += scale(o.left, dpi);
    r.top += scale(o.top, dpi);
    r.right += scale(o.right, dpi);
    r.bottom += scale(o.bottom, dpi);
    return ok;
}

fn scaleFont(lf: *w.LOGFONTW, dpi: u32) void {
    lf.lfHeight = scale(lf.lfHeight, dpi);
    lf.lfWidth = scale(lf.lfWidth, dpi);
}

/// `SPI_GETNONCLIENTMETRICS` dla `dpi`: `SystemParametersInfoForDpi` albo
/// wersja systemowa z czcionkami i rozmiarami przeskalowanymi do `dpi`.
pub fn nonClientMetrics(ncm: *w.NONCLIENTMETRICSW, dpi: u32) bool {
    const size: u32 = @sizeOf(w.NONCLIENTMETRICSW);
    if (get().spi_for_dpi) |f| return f(w.SPI_GETNONCLIENTMETRICS, size, ncm, 0, dpi) != 0;
    if (SystemParametersInfoW(w.SPI_GETNONCLIENTMETRICS, size, ncm, 0) == 0) return false;
    if (dpi == get().system_dpi) return true;
    inline for (.{ "lfCaptionFont", "lfSmCaptionFont", "lfMenuFont", "lfStatusFont", "lfMessageFont" }) |name| scaleFont(&@field(ncm, name), dpi);
    inline for (.{ "iBorderWidth", "iScrollWidth", "iScrollHeight", "iCaptionWidth", "iCaptionHeight", "iSmCaptionWidth", "iSmCaptionHeight", "iMenuWidth", "iMenuHeight", "iPaddedBorderWidth" }) |name| @field(ncm, name) = scale(@field(ncm, name), dpi);
    return true;
}

test "dpi: skalowanie z DPI systemu" {
    try std.testing.expectEqual(@as(i32, 18), scaleFrom(12, 96, 144));
    try std.testing.expectEqual(@as(i32, -18), scaleFrom(-12, 96, 144));
    try std.testing.expectEqual(@as(i32, 17), scaleFrom(17, 96, 96));
    try std.testing.expectEqual(@as(i32, 15), scaleFrom(15, 120, 120));
    try std.testing.expectEqual(@as(i32, 12), scaleFrom(15, 120, 96));
}
