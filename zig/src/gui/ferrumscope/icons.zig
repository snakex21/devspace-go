//! Ikony liniowe rysowane GDI: projekt na siatce 16 × 16 jednostek, skalowany
//! do rozmiaru w pikselach (16 px przy 96 DPI — rozmiar podaje wywołujący,
//! z czcionki / DPI). Grubość linii: 1 px na każde 16 px rozmiaru. Kolor
//! z motywu (wywołujący podaje żeton). Bez bitmap i zasobów: ostre przy
//! każdym DPI, kolor zmienia się razem z motywem.

const std = @import("std");
const w = @import("win32.zig");
const gdi = @import("gdi.zig");
const theme = @import("theme.zig");

pub const Icon = enum(u8) {
    none,
    cpu,
    cache,
    board,
    memory,
    gpu,
    disk,
    sensors,
    bench,
    about,
    refresh,
    back,
    chevron_right,
    chevron_left,
    chevron_down,
    chevron_up,
    play,
    stop,
    export_,
    import_,
    devices,
    monitor,
    audio,
    network,
    bluetooth,
    usb,
    keyboard,
    mouse,
    gamepad,
    camera,
    printer,
    chip,
    summary,
    crash,
    tuning,
};

const POINT = w.POINT;
extern "gdi32" fn MoveToEx(?*anyopaque, i32, i32, ?*POINT) callconv(.winapi) i32;
extern "gdi32" fn LineTo(?*anyopaque, i32, i32) callconv(.winapi) i32;
extern "gdi32" fn Polyline(?*anyopaque, [*]const POINT, i32) callconv(.winapi) i32;
extern "gdi32" fn Polygon(?*anyopaque, [*]const POINT, i32) callconv(.winapi) i32;
extern "gdi32" fn Ellipse(?*anyopaque, i32, i32, i32, i32) callconv(.winapi) i32;
extern "gdi32" fn Rectangle(?*anyopaque, i32, i32, i32, i32) callconv(.winapi) i32;
extern "gdi32" fn RoundRect(?*anyopaque, i32, i32, i32, i32, i32, i32) callconv(.winapi) i32;
extern "gdi32" fn Arc(?*anyopaque, i32, i32, i32, i32, i32, i32, i32, i32) callconv(.winapi) i32;
extern "gdi32" fn SelectObject(?*anyopaque, ?*anyopaque) callconv(.winapi) ?*anyopaque;
extern "gdi32" fn GetStockObject(i32) callconv(.winapi) ?*anyopaque;

const NULL_BRUSH: i32 = 5;

/// Płótno: lewy górny róg i rozmiar ikony; współrzędne w jednostkach siatki.
const Pen = struct {
    hdc: ?*anyopaque,
    x: i32,
    y: i32,
    size: i32,

    fn px(p: Pen, v: f32) i32 {
        return @intFromFloat(@round(v * @as(f32, @floatFromInt(p.size)) / 16.0));
    }
    fn pt(p: Pen, x: f32, y: f32) POINT {
        return .{ .x = p.x + p.px(x), .y = p.y + p.px(y) };
    }
    fn line(p: Pen, x1: f32, y1: f32, x2: f32, y2: f32) void {
        const a = p.pt(x1, y1);
        const b = p.pt(x2, y2);
        _ = MoveToEx(p.hdc, a.x, a.y, null);
        _ = LineTo(p.hdc, b.x, b.y);
    }
    fn poly(p: Pen, comptime n: usize, xy: [n][2]f32) void {
        var pts: [n]POINT = undefined;
        for (xy, 0..) |q, i| pts[i] = p.pt(q[0], q[1]);
        _ = Polyline(p.hdc, &pts, n);
    }
    fn rect(p: Pen, x1: f32, y1: f32, x2: f32, y2: f32) void {
        const a = p.pt(x1, y1);
        const b = p.pt(x2, y2);
        _ = Rectangle(p.hdc, a.x, a.y, b.x + 1, b.y + 1);
    }
    fn round(p: Pen, x1: f32, y1: f32, x2: f32, y2: f32, r: f32) void {
        const a = p.pt(x1, y1);
        const b = p.pt(x2, y2);
        _ = RoundRect(p.hdc, a.x, a.y, b.x + 1, b.y + 1, p.px(2 * r), p.px(2 * r));
    }
    fn circle(p: Pen, cx: f32, cy: f32, r: f32) void {
        const a = p.pt(cx - r, cy - r);
        const b = p.pt(cx + r, cy + r);
        _ = Ellipse(p.hdc, a.x, a.y, b.x + 1, b.y + 1);
    }
    /// Łuk okręgu (cx, cy, r) od punktu (sx, sy) do (ex, ey), przeciwnie do
    /// ruchu wskazówek zegara (domyślny kierunek GDI).
    fn arc(p: Pen, cx: f32, cy: f32, r: f32, sx: f32, sy: f32, ex: f32, ey: f32) void {
        const a = p.pt(cx - r, cy - r);
        const b = p.pt(cx + r, cy + r);
        const s = p.pt(sx, sy);
        const e = p.pt(ex, ey);
        _ = Arc(p.hdc, a.x, a.y, b.x + 1, b.y + 1, s.x, s.y, e.x, e.y);
    }
};

/// Kolor kategorii ikony w bieżącym motywie (`theme.Cats`); null — ikona
/// pomocnicza (strzałki, przyciski), rysowana kolorem podanym przez wywołującego.
pub fn tint(icon: Icon) ?u32 {
    const c = &theme.pal.cats;
    return switch (icon) {
        .summary => c.summary,
        .cpu, .chip => c.cpu,
        .cache => c.cache,
        .board => c.board,
        .memory => c.memory,
        .gpu => c.gpu,
        .disk => c.disk,
        .monitor => c.monitor,
        .devices, .usb, .keyboard, .mouse, .gamepad, .camera, .printer => c.devices,
        .audio => c.audio,
        .network, .bluetooth => c.network,
        .sensors => c.sensors,
        .crash => c.crash,
        .bench => c.bench,
        .tuning => c.tuning,
        else => null,
    };
}

/// Kolor ikony kategorii, inaczej `fallback`.
pub fn tintOr(icon: Icon, fallback: u32) u32 {
    return tint(icon) orelse fallback;
}

/// Grubość linii ikony o rozmiarze `size` px.
pub fn strokeWidth(size: i32) i32 {
    return @max(1, @divTrunc(size + 8, 16));
}

/// Rysuje ikonę w kwadracie (x, y, size) kolorem `color`.
pub fn draw(hdc: ?*anyopaque, icon: Icon, x: i32, y: i32, size: i32, color: u32) void {
    if (icon == .none) return;
    const sw = strokeWidth(size);
    // 1 px: pióro DC (bez obiektu GDI); szersze — trwałe z pamięci podręcznej.
    const op = if (sw == 1) gdi.selectDcPen(hdc, color) else SelectObject(hdc, gdi.pen(0, sw, color));
    const ob = SelectObject(hdc, GetStockObject(NULL_BRUSH));
    defer {
        _ = SelectObject(hdc, ob);
        _ = SelectObject(hdc, op);
    }
    const p: Pen = .{ .hdc = hdc, .x = x, .y = y, .size = size };
    switch (icon) {
        .none => {},
        .cpu => {
            p.round(4, 4, 12, 12, 1);
            p.rect(6.5, 6.5, 9.5, 9.5);
            for ([_]f32{ 6, 10 }) |c| {
                p.line(c, 1.5, c, 4);
                p.line(c, 12, c, 14.5);
                p.line(1.5, c, 4, c);
                p.line(12, c, 14.5, c);
            }
        },
        .cache => {
            p.poly(5, .{ .{ 8, 2 }, .{ 14, 5 }, .{ 8, 8 }, .{ 2, 5 }, .{ 8, 2 } });
            p.poly(3, .{ .{ 2, 8 }, .{ 8, 11 }, .{ 14, 8 } });
            p.poly(3, .{ .{ 2, 11 }, .{ 8, 14 }, .{ 14, 11 } });
        },
        .board => {
            p.round(2, 2, 14, 14, 1.5);
            p.rect(4.5, 4.5, 8, 8);
            p.line(10, 5, 11.5, 5);
            p.line(10, 7.5, 11.5, 7.5);
            p.line(4.5, 11, 11.5, 11);
        },
        .memory => {
            p.round(1.5, 4.5, 14.5, 11, 1);
            p.rect(3.5, 6.5, 5.5, 9);
            p.rect(7, 6.5, 9, 9);
            p.rect(10.5, 6.5, 12.5, 9);
            for ([_]f32{ 3.5, 6, 10, 12.5 }) |c| p.line(c, 11, c, 13);
        },
        .gpu => {
            p.round(1.5, 3.5, 14.5, 12, 1);
            p.circle(10, 7.75, 2.25);
            p.rect(3.5, 6, 6, 9.5);
            p.line(3.5, 12, 3.5, 14);
            p.line(3.5, 14, 8, 14);
        },
        .disk => {
            p.round(2, 2, 14, 14, 2);
            p.circle(8, 7.5, 3.5);
            p.circle(8, 7.5, 0.75);
            p.line(4.5, 12, 6, 12);
        },
        .sensors => {
            p.round(6, 1.5, 10, 10, 2);
            p.circle(8, 12, 2.75);
            p.line(8, 5, 8, 11);
            p.line(11.5, 3.5, 13.5, 3.5);
            p.line(11.5, 6, 13.5, 6);
        },
        .bench => {
            p.arc(8, 10, 6.5, 14.5, 10, 1.5, 10);
            p.line(8, 10, 11, 6);
            p.circle(8, 10, 1);
            p.line(1.5, 12.5, 14.5, 12.5);
        },
        .about => {
            p.circle(8, 8, 6.5);
            p.line(8, 7, 8, 11.5);
            p.circle(8, 4.75, 0.5);
        },
        .refresh => {
            p.arc(8, 8, 5.5, 12, 4, 13.5, 6.5);
            p.poly(3, .{ .{ 13.5, 2.5 }, .{ 13.5, 6.5 }, .{ 9.5, 6.5 } });
        },
        .back => p.poly(3, .{ .{ 10, 3.5 }, .{ 5.5, 8 }, .{ 10, 12.5 } }),
        .chevron_right => p.poly(3, .{ .{ 6, 3.5 }, .{ 10.5, 8 }, .{ 6, 12.5 } }),
        .chevron_left => p.poly(3, .{ .{ 10, 3.5 }, .{ 5.5, 8 }, .{ 10, 12.5 } }),
        .chevron_down => p.poly(3, .{ .{ 3.5, 6 }, .{ 8, 10.5 }, .{ 12.5, 6 } }),
        .chevron_up => p.poly(3, .{ .{ 3.5, 10 }, .{ 8, 5.5 }, .{ 12.5, 10 } }),
        .play => p.poly(4, .{ .{ 5, 3 }, .{ 13, 8 }, .{ 5, 13 }, .{ 5, 3 } }),
        .stop => p.round(4, 4, 12, 12, 1),
        .export_ => {
            p.line(8, 2, 8, 10);
            p.poly(3, .{ .{ 4.5, 5.5 }, .{ 8, 2 }, .{ 11.5, 5.5 } });
            p.poly(4, .{ .{ 2.5, 9 }, .{ 2.5, 13.5 }, .{ 13.5, 13.5 }, .{ 13.5, 9 } });
        },
        .import_ => {
            p.line(8, 2, 8, 10);
            p.poly(3, .{ .{ 4.5, 6.5 }, .{ 8, 10 }, .{ 11.5, 6.5 } });
            p.poly(4, .{ .{ 2.5, 9 }, .{ 2.5, 13.5 }, .{ 13.5, 13.5 }, .{ 13.5, 9 } });
        },
        .crash => {
            p.poly(4, .{ .{ 8, 1.5 }, .{ 14.5, 13.5 }, .{ 1.5, 13.5 }, .{ 8, 1.5 } });
            p.line(8, 5.5, 8, 9.5);
            p.circle(8, 11.5, 0.5);
        },
        .tuning => {
            // Trzy suwaki z gałkami na różnych wysokościach.
            for ([_][2]f32{ .{ 3.5, 10 }, .{ 8, 5 }, .{ 12.5, 9 } }) |k| {
                p.line(k[0], 1.5, k[0], k[1] - 2);
                p.line(k[0], k[1] + 2, k[0], 14.5);
                p.circle(k[0], k[1], 2);
            }
        },
        .summary => {
            p.round(1.5, 1.5, 7, 7, 1);
            p.round(9, 1.5, 14.5, 7, 1);
            p.round(1.5, 9, 7, 14.5, 1);
            p.round(9, 9, 14.5, 14.5, 1);
        },
        .devices => {
            p.round(1.5, 3, 10.5, 10.5, 1);
            p.line(4, 13, 8, 13);
            p.line(6, 10.5, 6, 13);
            p.round(11.5, 5, 14.5, 13.5, 1);
        },
        .monitor => {
            p.round(1.5, 2.5, 14.5, 11, 1);
            p.line(8, 11, 8, 13.5);
            p.line(5, 13.5, 11, 13.5);
        },
        .audio => {
            p.poly(7, .{ .{ 2, 6 }, .{ 5, 6 }, .{ 9, 2.5 }, .{ 9, 13.5 }, .{ 5, 10 }, .{ 2, 10 }, .{ 2, 6 } });
            p.arc(9, 8, 3, 11, 11, 11, 5);
            p.arc(9, 8, 5.5, 12.5, 13, 12.5, 3);
        },
        .network => {
            p.rect(6, 1.5, 10, 5);
            p.rect(1.5, 11, 5.5, 14.5);
            p.rect(10.5, 11, 14.5, 14.5);
            p.line(8, 5, 8, 8);
            p.line(3.5, 8, 12.5, 8);
            p.line(3.5, 8, 3.5, 11);
            p.line(12.5, 8, 12.5, 11);
        },
        .bluetooth => p.poly(6, .{ .{ 4, 5 }, .{ 12, 11 }, .{ 8, 14.5 }, .{ 8, 1.5 }, .{ 12, 5 }, .{ 4, 11 } }),
        .usb => {
            p.line(8, 1.5, 8, 14);
            p.poly(3, .{ .{ 6, 3.5 }, .{ 8, 1.5 }, .{ 10, 3.5 } });
            p.poly(3, .{ .{ 8, 10 }, .{ 4, 7.5 }, .{ 4, 5.5 } });
            p.poly(3, .{ .{ 8, 8.5 }, .{ 12, 6.5 }, .{ 12, 4.5 } });
            p.circle(8, 13, 1.5);
        },
        .keyboard => {
            p.round(1, 4, 15, 12.5, 1);
            for ([_]f32{ 3.5, 6, 8.5, 11, 13 }) |c| p.line(c, 6.5, c + 0.5, 6.5);
            for ([_]f32{ 4.5, 7, 9.5, 12 }) |c| p.line(c, 8.5, c + 0.5, 8.5);
            p.line(5, 10.5, 11, 10.5);
        },
        .mouse => {
            p.round(4, 1.5, 12, 14.5, 4);
            p.line(8, 1.5, 8, 6);
            p.line(4, 6, 12, 6);
        },
        .gamepad => {
            p.round(1.5, 4.5, 14.5, 12, 3);
            p.line(3.5, 8.25, 6.5, 8.25);
            p.line(5, 6.75, 5, 9.75);
            p.circle(10.5, 7.25, 0.75);
            p.circle(12, 9.25, 0.75);
        },
        .camera => {
            p.round(1.5, 4.5, 14.5, 13, 1);
            p.poly(4, .{ .{ 5, 4.5 }, .{ 6.5, 2.5 }, .{ 9.5, 2.5 }, .{ 11, 4.5 } });
            p.circle(8, 8.75, 2.5);
        },
        .printer => {
            p.rect(4.5, 1.5, 11.5, 5.5);
            p.round(1.5, 5.5, 14.5, 11.5, 1);
            p.rect(4.5, 9.5, 11.5, 14.5);
        },
        .chip => {
            p.rect(4, 4, 12, 12);
            for ([_]f32{ 6, 8, 10 }) |c| {
                p.line(c, 2, c, 4);
                p.line(c, 12, c, 14);
            }
        },
    }
}

test "icons: grubość linii rośnie z rozmiarem" {
    try std.testing.expectEqual(@as(i32, 1), strokeWidth(16));
    try std.testing.expectEqual(@as(i32, 2), strokeWidth(24));
    try std.testing.expectEqual(@as(i32, 2), strokeWidth(32));
}
