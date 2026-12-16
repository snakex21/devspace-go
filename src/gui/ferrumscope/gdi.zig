//! Rysowanie bez tworzenia obiektów GDI w każdym WM_PAINT.
//!
//!  * Wypełnienia i ramki jednym kolorem: pędzel DC (GetStockObject(DC_BRUSH)
//!    + SetDCBrushColor) — obiekt systemowy, nic się nie tworzy ani nie zwalnia.
//!  * Pędzle potrzebne poza DC (np. wynik WM_CTLCOLOR*) i pióra o grubości /
//!    stylu innym niż 1 px ciągłe: mała pamięć podręczna — ten sam kolor
//!    i styl to ten sam obiekt przez cały czas życia programu (liczba obiektów
//!    ograniczona rozmiarem tablicy; przy zapełnieniu najstarszy wpis jest
//!    zastępowany).

const std = @import("std");
const w = @import("win32.zig");

const DC_BRUSH: i32 = 18;
const DC_PEN: i32 = 19;

extern "gdi32" fn GetStockObject(i32) callconv(.winapi) ?*anyopaque;
extern "gdi32" fn SetDCBrushColor(?*anyopaque, u32) callconv(.winapi) u32;
extern "gdi32" fn SetDCPenColor(?*anyopaque, u32) callconv(.winapi) u32;
extern "gdi32" fn CreatePen(i32, i32, u32) callconv(.winapi) ?*anyopaque;
extern "gdi32" fn SelectObject(?*anyopaque, ?*anyopaque) callconv(.winapi) ?*anyopaque;
extern "user32" fn FillRect(?*anyopaque, *const w.RECT, ?*anyopaque) callconv(.winapi) i32;
extern "user32" fn FrameRect(?*anyopaque, *const w.RECT, ?*anyopaque) callconv(.winapi) i32;

/// Wypełnia prostokąt kolorem (COLORREF) pędzlem DC.
pub fn fillRect(hdc: ?*anyopaque, r: w.RECT, color: u32) void {
    _ = SetDCBrushColor(hdc, color);
    _ = FillRect(hdc, &r, GetStockObject(DC_BRUSH));
}

/// Obsługa WM_ERASEBKGND: cały obszar klienta okna kolorem `color`
/// (klasy okien nie mają pędzla tła — kolor zależy od motywu).
pub fn eraseBkgnd(hwnd: w.HWND, wp: w.WPARAM, color: u32) w.LRESULT {
    var rc: w.RECT = undefined;
    _ = w.GetClientRect(hwnd, &rc);
    fillRect(@ptrFromInt(wp), rc, color);
    return 1;
}

/// Ramka grubości `width` px do wewnątrz prostokąta.
pub fn frameRect(hdc: ?*anyopaque, r: w.RECT, color: u32, width: i32) void {
    _ = SetDCBrushColor(hdc, color);
    const br = GetStockObject(DC_BRUSH);
    var rr = r;
    var k: i32 = 0;
    while (k < width and rr.right > rr.left and rr.bottom > rr.top) : (k += 1) {
        _ = FrameRect(hdc, &rr, br);
        rr.left += 1;
        rr.top += 1;
        rr.right -= 1;
        rr.bottom -= 1;
    }
}

/// Pióro DC (1 px, ciągłe) w kolorze `color`, wybrane do `hdc`. Zwraca
/// poprzednie pióro (do przywrócenia).
pub fn selectDcPen(hdc: ?*anyopaque, color: u32) ?*anyopaque {
    _ = SetDCPenColor(hdc, color);
    return SelectObject(hdc, GetStockObject(DC_PEN));
}

/// Pędzel DC w kolorze `color`, wybrany do `hdc` (np. wypełnienie
/// RoundRect). Zwraca poprzedni pędzel (do przywrócenia).
pub fn selectDcBrush(hdc: ?*anyopaque, color: u32) ?*anyopaque {
    _ = SetDCBrushColor(hdc, color);
    return SelectObject(hdc, GetStockObject(DC_BRUSH));
}

const Slot = struct { key: u64 = 0, obj: ?*anyopaque = null };

fn Cache(comptime n: usize) type {
    return struct {
        slots: [n]Slot = @splat(.{}),
        next: usize = 0,
        created: usize = 0,

        fn get(c: *@This(), key: u64, make: anytype, args: anytype) ?*anyopaque {
            for (c.slots) |s| {
                if (s.obj != null and s.key == key) return s.obj;
            }
            const obj: *anyopaque = @ptrCast(@call(.auto, make, args) orelse return null);
            const slot = &c.slots[c.next];
            if (slot.obj) |old| _ = w.DeleteObject(old);
            slot.* = .{ .key = key, .obj = obj };
            c.next = (c.next + 1) % n;
            c.created += 1;
            return obj;
        }
    };
}

var brushes: Cache(48) = .{};
// Pióra szersze niż 1 px (ikony, wykresy): kolory obu motywów × grubości
// ikon przy różnych DPI mieszczą się z zapasem.
var pens: Cache(64) = .{};

/// Pędzel w kolorze `color` — trwały, nie zwalniać.
pub fn brush(color: u32) ?w.HBRUSH {
    return @ptrCast(brushes.get(color, w.CreateSolidBrush, .{color}));
}

/// Pióro (styl PS_*, grubość px, kolor) — trwałe, nie zwalniać; przed
/// zastąpieniem w pamięci podręcznej musi być odznaczone z DC (wszystkie
/// miejsca użycia przywracają poprzednie pióro w obrębie jednego rysowania).
pub fn pen(style: i32, width: i32, color: u32) ?*anyopaque {
    const key = (@as(u64, @as(u32, @bitCast(style))) << 48) ^ (@as(u64, @as(u32, @bitCast(width))) << 32) ^ color;
    return pens.get(key, CreatePen, .{ style, width, color });
}

/// Ile obiektów utworzono od startu (test: stała po rozgrzaniu).
pub fn createdCount() usize {
    return brushes.created + pens.created;
}

test "gdi: ten sam kolor i styl — ten sam obiekt, bez nowych obiektów" {
    const b1 = brush(0x00123456);
    const b2 = brush(0x00123456);
    try std.testing.expect(b1 != null and b1 == b2);
    const p1 = pen(0, 3, 0x00FF0000);
    try std.testing.expect(p1 != null and p1 == pen(0, 3, 0x00FF0000));
    try std.testing.expect(p1 != pen(2, 3, 0x00FF0000));
    const n = createdCount();
    for (0..1000) |_| {
        _ = brush(0x00123456);
        _ = pen(0, 3, 0x00FF0000);
    }
    try std.testing.expectEqual(n, createdCount());
}
