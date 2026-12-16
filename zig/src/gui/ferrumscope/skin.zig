//! Płaskie kontrolki w kolorach motywu (układ B: przyciski główne
//! i drugorzędne, linki, pozycje nawigacji, segmenty, pola wyboru, listy
//! rozwijane, pola liczbowe, nagłówki tabel).
//!
//! Kontrolki zostają systemowymi kontrolkami (klawiatura, fokus, czytniki
//! ekranu / UI Automation działają jak dotąd) — zmienia się tylko rysowanie:
//!  * przyciski i pola wyboru: NM_CUSTOMDRAW (comctl32 v6) — rodzic woła
//!    `onNotify`, kontrolka jest rysowana tu w całości (CDRF_SKIPDEFAULT);
//!  * listy rozwijane, pola edycji z ramką, strzałki pól liczbowych, listy
//!    (nagłówek): podklasa (SetWindowSubclass) rysująca zamknięty stan /
//!    ramkę / nagłówek; rozwinięta lista bierze kolory z WM_CTLCOLORLISTBOX.
//!
//! Rola przycisku (`Role`) jest zapisana we właściwości okna; bez niej wynika
//! ze stylu (pole wyboru → `check`, BS_DEFPUSHBUTTON → `primary`, push-like
//! radio → `segment`, reszta → `secondary`). Wymiary (promień, pole wyboru,
//! ikona) wynikają z wysokości kontrolki i metryk czcionki — bez stałych.

const std = @import("std");
const w = @import("win32.zig");
const gdi = @import("gdi.zig");
const overflow = @import("overflow.zig");
const theme = @import("theme.zig");
const icons = @import("icons.zig");
pub const Icon = icons.Icon;

const pal = theme.pal;
const L = std.unicode.utf8ToUtf16LeStringLiteral;

pub const Role = enum(u8) {
    auto,
    /// Główna akcja ekranu: wypełnienie akcentem.
    primary,
    /// Zwykły przycisk: tło strony, ramka.
    secondary,
    /// Tekst w kolorze akcentu bez tła (Wstecz, Ustawienia zaawansowane).
    link,
    /// Pozycja paska nawigacji (ikona + nazwa, zaznaczenie).
    nav,
    /// Segment przełącznika (Profil: Szybki / Standardowy / Długi).
    segment,
    /// Pole wyboru.
    check,
};

/// Położenie segmentu w grupie (zaokrąglone są tylko skrajne rogi).
pub const Edge = enum(u8) { single, first, middle, last };

const prop_role = L("FerrumSkinRole");
const prop_icon = L("FerrumSkinIcon");
const prop_edge = L("FerrumSkinEdge");
const prop_bold = L("FerrumSkinBold");
const prop_card = L("FerrumSkinCard");

extern "user32" fn SetPropW(w.HWND, [*:0]const u16, ?*anyopaque) callconv(.winapi) w.BOOL;
extern "user32" fn GetPropW(w.HWND, [*:0]const u16) callconv(.winapi) ?*anyopaque;
extern "user32" fn GetClassNameW(w.HWND, [*]u16, i32) callconv(.winapi) i32;
extern "user32" fn GetWindowTextW(w.HWND, [*]u16, i32) callconv(.winapi) i32;
extern "user32" fn GetWindowLongW(w.HWND, i32) callconv(.winapi) i32;
extern "user32" fn DrawTextW(?*anyopaque, [*]const u16, i32, *w.RECT, u32) callconv(.winapi) i32;
extern "user32" fn IsWindowEnabled(w.HWND) callconv(.winapi) w.BOOL;
extern "user32" fn GetFocus() callconv(.winapi) ?w.HWND;
extern "user32" fn GetWindowDC(?w.HWND) callconv(.winapi) ?*anyopaque;
extern "user32" fn ReleaseDC(?w.HWND, ?*anyopaque) callconv(.winapi) i32;
extern "user32" fn GetWindowRect(w.HWND, *w.RECT) callconv(.winapi) w.BOOL;
extern "user32" fn GetSystemMetrics(i32) callconv(.winapi) i32;
extern "user32" fn BeginPaint(w.HWND, *PAINTSTRUCT) callconv(.winapi) ?*anyopaque;
extern "user32" fn EndPaint(w.HWND, *const PAINTSTRUCT) callconv(.winapi) w.BOOL;
extern "user32" fn RedrawWindow(w.HWND, ?*const w.RECT, ?*anyopaque, u32) callconv(.winapi) w.BOOL;
extern "user32" fn EnumChildWindows(w.HWND, *const fn (w.HWND, w.LPARAM) callconv(.winapi) w.BOOL, w.LPARAM) callconv(.winapi) w.BOOL;
extern "user32" fn GetCursorPos(*w.POINT) callconv(.winapi) w.BOOL;
extern "gdi32" fn SelectObject(?*anyopaque, ?*anyopaque) callconv(.winapi) ?*anyopaque;
extern "gdi32" fn SetBkMode(?*anyopaque, i32) callconv(.winapi) i32;
extern "gdi32" fn RoundRect(?*anyopaque, i32, i32, i32, i32, i32, i32) callconv(.winapi) i32;
extern "gdi32" fn GetTextMetricsW(?*anyopaque, *TEXTMETRICW) callconv(.winapi) w.BOOL;
extern "gdi32" fn MoveToEx(?*anyopaque, i32, i32, ?*w.POINT) callconv(.winapi) i32;
extern "gdi32" fn LineTo(?*anyopaque, i32, i32) callconv(.winapi) i32;
extern "gdi32" fn Polyline(?*anyopaque, [*]const w.POINT, i32) callconv(.winapi) i32;
extern "comctl32" fn SetWindowSubclass(w.HWND, *const SubclassProc, usize, usize) callconv(.winapi) w.BOOL;
extern "comctl32" fn DefSubclassProc(w.HWND, u32, w.WPARAM, w.LPARAM) callconv(.winapi) w.LRESULT;

const SubclassProc = fn (w.HWND, u32, w.WPARAM, w.LPARAM, usize, usize) callconv(.winapi) w.LRESULT;

const PAINTSTRUCT = extern struct {
    hdc: ?*anyopaque,
    fErase: w.BOOL,
    rcPaint: w.RECT,
    fRestore: w.BOOL,
    fIncUpdate: w.BOOL,
    rgbReserved: [32]u8,
};

const TEXTMETRICW = extern struct {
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

const HDITEMW = extern struct {
    mask: u32 = 0,
    cxy: i32 = 0,
    pszText: ?[*]u16 = null,
    hbm: ?*anyopaque = null,
    cchTextMax: i32 = 0,
    fmt: i32 = 0,
    lParam: isize = 0,
    iImage: i32 = 0,
    iOrder: i32 = 0,
    type: u32 = 0,
    pvFilter: ?*anyopaque = null,
    state: u32 = 0,
};

const CDDS_POSTPAINT: u32 = 0x0000_0002;
const CDRF_SKIPDEFAULT: w.LRESULT = 0x04;
const CDRF_NOTIFYPOSTPAINT: w.LRESULT = 0x10;
const CDIS_SELECTED: u32 = 0x0001;
const CDIS_DISABLED: u32 = 0x0004;
const CDIS_FOCUS: u32 = 0x0010;
const CDIS_HOT: u32 = 0x0040;
const CDIS_SHOWKEYBOARDCUES: u32 = 0x0200;
const BST_CHECKED: usize = 1;
const NULL_BRUSH: i32 = 5;
const DT_CENTER: u32 = 0x1;
const DT_RIGHT: u32 = 0x2;
const DT_VCENTER: u32 = 0x4;
const DT_SINGLELINE: u32 = 0x20;
const DT_NOPREFIX: u32 = 0x800;
const DT_END_ELLIPSIS: u32 = 0x8000;
const DT_HIDEPREFIX: u32 = 0x0010_0000;
const WM_PAINT: u32 = 0x000F;
const WM_ERASEBKGND: u32 = 0x0014;
const WM_NCPAINT: u32 = 0x0085;
const WM_SETFOCUS: u32 = 0x0007;
const WM_KILLFOCUS: u32 = 0x0008;
const WM_ENABLE: u32 = 0x000A;
const WM_MOUSEMOVE: u32 = 0x0200;
const WM_MOUSELEAVE: u32 = 0x02A3;
const WM_PRINTCLIENT: u32 = 0x0318;
const CB_GETCURSEL: u32 = 0x0147;
const CB_GETLBTEXT: u32 = 0x0148;
const CB_GETLBTEXTLEN: u32 = 0x0149;
const CB_GETDROPPEDSTATE: u32 = 0x0157;
const HDM_GETITEMCOUNT: u32 = 0x1200;
const HDM_GETITEMRECT: u32 = 0x1207;
const HDM_GETITEMW: u32 = 0x120B;
const HDI_TEXT: u32 = 0x2;
const HDI_FORMAT: u32 = 0x4;
const HDF_RIGHT: i32 = 0x1;
const HDF_CENTER: i32 = 0x2;
const LVM_GETHEADER: u32 = 0x101F;
const RDW_INVALIDATE: u32 = 0x1;
const RDW_FRAME: u32 = 0x400;
const GWL_STYLE: i32 = -16;
const GWL_EXSTYLE: i32 = -20;
const WS_EX_CLIENTEDGE: u32 = 0x200;
const SM_CXEDGE: i32 = 45;
const SM_CXVSCROLL: i32 = 2;

/// Identyfikator podklas tego modułu (jeden na okno; ponowne wywołanie
/// SetWindowSubclass z tą samą parą proc/id niczego nie dubluje).
const subclass_id: usize = 0x4653_4B4E; // „FSKN”

// ---------------------------------------------------------------------------
// Role i ikony
// ---------------------------------------------------------------------------

pub fn setRole(h: ?w.HWND, r: Role) void {
    const hh = h orelse return;
    _ = SetPropW(hh, prop_role, @ptrFromInt(@as(usize, @intFromEnum(r)) + 1));
}

extern "user32" fn GetWindow(w.HWND, u32) callconv(.winapi) ?w.HWND;
extern "user32" fn GetAncestor(w.HWND, u32) callconv(.winapi) ?w.HWND;
extern "user32" fn SetFocus(?w.HWND) callconv(.winapi) ?w.HWND;
const WM_KEYDOWN: u32 = 0x0100;
const WM_CHANGEUISTATE: u32 = 0x0127;
const BM_CLICK: u32 = 0x00F5;

/// Pozycje paska nawigacji: strzałki góra/dół (lewo/prawo) przechodzą do
/// sąsiedniej pozycji (z zawinięciem) i ją wybierają, jak w kontrolce kart;
/// pierwsze użycie klawiatury włącza ramkę fokusu.
pub fn navKeys(h: ?w.HWND) void {
    const hh = h orelse return;
    _ = SetWindowSubclass(hh, navKeyProc, subclass_id, 0);
}

fn navKeyProc(h: w.HWND, msg: u32, wp: w.WPARAM, lp: w.LPARAM, _: usize, _: usize) callconv(.winapi) w.LRESULT {
    if (msg == WM_KEYDOWN) {
        const fwd = switch (wp) {
            0x26, 0x25 => false, // VK_UP, VK_LEFT
            0x28, 0x27 => true, // VK_DOWN, VK_RIGHT
            else => return DefSubclassProc(h, msg, wp, lp),
        };
        if (GetAncestor(h, 2)) |root| _ = w.SendMessageW(root, WM_CHANGEUISTATE, 2 | (1 << 16), 0); // GA_ROOT; UIS_CLEAR, UISF_HIDEFOCUS
        var cur = h;
        // Rodzeństwo w kolejności tworzenia; pomija okna innych ról.
        for (0..64) |_| {
            const next = GetWindow(cur, if (fwd) 2 else 3) orelse GetWindow(cur, if (fwd) 0 else 1) orelse break; // GW_HWNDNEXT/PREV, zawinięcie: GW_HWNDFIRST/LAST
            if (next == h) break;
            cur = next;
            if (roleOf(cur) != .nav) continue;
            _ = SetFocus(cur);
            _ = w.SendMessageW(cur, BM_CLICK, 0, 0);
            break;
        }
        return 0;
    }
    return DefSubclassProc(h, msg, wp, lp);
}

pub fn setIcon(h: ?w.HWND, icon: Icon) void {
    const hh = h orelse return;
    _ = SetPropW(hh, prop_icon, @ptrFromInt(@as(usize, @intFromEnum(icon)) + 1));
}

pub fn setEdge(h: ?w.HWND, e: Edge) void {
    const hh = h orelse return;
    _ = SetPropW(hh, prop_edge, @ptrFromInt(@as(usize, @intFromEnum(e)) + 1));
}

/// Kontrolka leży na karcie/kafelku (tło `card_bg` zamiast tła strony).
pub fn setOnCard(h: ?w.HWND) void {
    const hh = h orelse return;
    _ = SetPropW(hh, prop_card, @ptrFromInt(1));
}

/// Kontrolka leży na tle strony (np. link w nagłówku sekcji).
pub fn setOnPage(h: ?w.HWND) void {
    const hh = h orelse return;
    _ = RemovePropW(hh, prop_card);
}
extern "user32" fn RemovePropW(w.HWND, [*:0]const u16) callconv(.winapi) ?*anyopaque;

/// Czcionka półgruba dla zaznaczonej pozycji nawigacji / segmentu.
pub fn setBoldFont(h: ?w.HWND, font: ?*anyopaque) void {
    const hh = h orelse return;
    _ = SetPropW(hh, prop_bold, font);
}

fn propEnum(comptime E: type, h: w.HWND, name: [*:0]const u16) ?E {
    const v = @intFromPtr(GetPropW(h, name));
    if (v == 0) return null;
    return std.meta.intToEnum(E, v - 1) catch null;
}

fn roleOf(h: w.HWND) Role {
    if (propEnum(Role, h, prop_role)) |r| if (r != .auto) return r;
    const style: u32 = @bitCast(GetWindowLongW(h, GWL_STYLE));
    const kind = style & 0xF;
    const pushlike = style & 0x1000 != 0;
    return switch (kind) {
        2, 3, 5, 6 => .check, // (AUTO)CHECKBOX, (AUTO)3STATE
        4, 9 => if (pushlike) .segment else .check, // (AUTO)RADIOBUTTON
        1 => .primary, // BS_DEFPUSHBUTTON
        else => if (pushlike) .segment else .secondary,
    };
}

fn isClass(h: w.HWND, comptime name: []const u8) bool {
    var b: [32]u16 = undefined;
    const n: usize = @intCast(@max(GetClassNameW(h, &b, b.len), 0));
    const want = L(name);
    if (n != want.len) return false;
    for (b[0..n], want) |a, c| {
        if (std.ascii.toLower(@truncate(a)) != std.ascii.toLower(@truncate(c)) or a > 127) return false;
    }
    return true;
}

// ---------------------------------------------------------------------------
// Pomocnicze rysowanie
// ---------------------------------------------------------------------------

fn fontOf(h: w.HWND) ?*anyopaque {
    return @ptrFromInt(@as(usize, @bitCast(w.SendMessageW(h, w.WM_GETFONT, 0, 0))));
}

/// Wysokość tekstu czcionki wybranej w `hdc`.
fn textHeight(hdc: ?*anyopaque) i32 {
    var tm: TEXTMETRICW = undefined;
    if (GetTextMetricsW(hdc, &tm) == 0) return 16;
    return tm.tmHeight;
}

/// Rozmiar ikony obok tekstu: wysokość tekstu zaokrąglona w górę do parzystej
/// (16 px przy 96 DPI i czcionce 9 pt, 24 px przy 144 DPI).
pub fn iconSize(text_h: i32) i32 {
    return (text_h + 1) & ~@as(i32, 1);
}

/// Promień zaokrąglenia z wysokości kontrolki (ok. 1/8).
pub fn radiusFor(height: i32) i32 {
    return @max(2, @divTrunc(height, 8));
}

/// Prostokąt z zaokrąglonymi rogami: wypełnienie `fill` i ramka `edge`
/// (null = bez ramki, kolor wypełnienia).
pub fn roundBox(hdc: ?*anyopaque, r: w.RECT, radius: i32, fill: u32, edge: ?u32) void {
    // Pióro i pędzel DC — bez obiektów GDI na rysowanie.
    const op = gdi.selectDcPen(hdc, edge orelse fill);
    const ob = gdi.selectDcBrush(hdc, fill);
    _ = RoundRect(hdc, r.left, r.top, r.right, r.bottom, 2 * radius, 2 * radius);
    _ = SelectObject(hdc, ob);
    _ = SelectObject(hdc, op);
}

fn drawLabel(hdc: ?*anyopaque, text: []const u16, r: w.RECT, color: u32, fmt: u32) void {
    if (text.len == 0) return;
    var rr = r;
    _ = w.SetTextColor(hdc, color);
    _ = SetBkMode(hdc, 1);
    overflow.check(hdc, text, r, DT_SINGLELINE);
    _ = DrawTextW(hdc, text.ptr, @intCast(text.len), &rr, fmt | DT_SINGLELINE | DT_VCENTER | DT_END_ELLIPSIS);
}

fn textWidth(hdc: ?*anyopaque, text: []const u16) i32 {
    if (text.len == 0) return 0;
    var r: w.RECT = .{ .left = 0, .top = 0, .right = 0, .bottom = 0 };
    _ = DrawTextW(hdc, text.ptr, @intCast(text.len), &r, DT_SINGLELINE | DT_NOPREFIX | 0x400); // DT_CALCRECT — jak przy rysowaniu
    return r.right - r.left;
}

// ---------------------------------------------------------------------------
// Przyciski (NM_CUSTOMDRAW)
// ---------------------------------------------------------------------------

/// Wołane przez rodzica przy WM_NOTIFY. Zwraca wynik, gdy to rysowanie
/// przycisku (wtedy rodzic zwraca go od razu), albo null.
pub fn onNotify(lparam: w.LPARAM) ?w.LRESULT {
    if (lparam == 0) return null;
    const hdr: *const w.NMHDR = @ptrFromInt(@as(usize, @bitCast(lparam)));
    if (hdr.code != w.NM_CUSTOMDRAW) return null;
    const h = hdr.hwndFrom orelse return null;
    if (!isClass(h, "Button")) return null;
    const nm: *const w.NMCUSTOMDRAW = @ptrFromInt(@as(usize, @bitCast(lparam)));
    if (nm.dwDrawStage != w.CDDS_PREPAINT) return w.CDRF_DODEFAULT;
    // Grupy (BS_GROUPBOX) zostają systemowe.
    const style: u32 = @bitCast(GetWindowLongW(h, GWL_STYLE));
    if (style & 0xF == w.BS_GROUPBOX) return w.CDRF_DODEFAULT;
    drawButton(h, nm.hdc, nm.rc, nm.uItemState);
    return CDRF_SKIPDEFAULT;
}

fn drawButton(h: w.HWND, hdc: ?*anyopaque, rc: w.RECT, state: u32) void {
    const role = roleOf(h);
    const icon = propEnum(Icon, h, prop_icon) orelse .none;
    const checked = @as(usize, @bitCast(w.SendMessageW(h, w.BM_GETCHECK, 0, 0))) == BST_CHECKED;
    const hot = state & CDIS_HOT != 0;
    const pressed = state & CDIS_SELECTED != 0;
    const disabled = state & CDIS_DISABLED != 0 or IsWindowEnabled(h) == 0;
    const focus = state & CDIS_FOCUS != 0 and state & CDIS_SHOWKEYBOARDCUES != 0;
    var tb: [256]u16 = undefined;
    const tn: usize = @intCast(@max(GetWindowTextW(h, &tb, tb.len), 0));
    const text = tb[0..tn];
    const bold: ?*anyopaque = GetPropW(h, prop_bold);
    const font = if ((role == .nav or role == .segment) and checked and bold != null) bold else fontOf(h);
    const of = SelectObject(hdc, font);
    defer _ = SelectObject(hdc, of);
    const th = textHeight(hdc);
    const isz = iconSize(th);
    const gap = @divTrunc(th, 2);
    const height = rc.bottom - rc.top;
    const radius = radiusFor(height);
    const surface = if (role == .nav) pal.nav_bg else if (GetPropW(h, prop_card) != null) pal.card_bg else pal.bg;
    gdi.fillRect(hdc, rc, surface);

    switch (role) {
        .primary, .secondary, .segment, .auto => {
            var fill: u32 = surface;
            var edge: ?u32 = pal.edge;
            var fg: u32 = pal.text;
            if (role == .primary) {
                fill = if (pressed or hot) pal.accent_hot else pal.accent;
                edge = null;
                fg = pal.on_accent;
            } else if (role == .segment and checked) {
                fill = pal.accent_bg;
                edge = pal.accent;
                fg = pal.accent;
            } else if (pressed) {
                fill = pal.rule;
            } else if (hot) {
                fill = pal.hover_bg;
            }
            if (disabled) {
                fill = if (role == .primary) pal.rule else pal.bg;
                fg = pal.none;
            }
            var box = rc;
            if (role == .segment) {
                // Sąsiednie segmenty dzielą krawędź (1 px na siebie).
                const e = propEnum(Edge, h, prop_edge) orelse .single;
                if (e == .middle or e == .last) box.left -= radius;
                if (e == .middle or e == .first) box.right += radius;
            }
            roundBox(hdc, box, radius, fill, edge);
            if (role == .segment) {
                const e = propEnum(Edge, h, prop_edge) orelse .single;
                if (e == .middle or e == .last) gdi.fillRect(hdc, .{ .left = rc.left, .top = rc.top, .right = rc.left + 1, .bottom = rc.bottom }, if (checked) pal.accent else pal.edge);
            }
            // Ikona + tekst wyśrodkowane razem.
            const tw = textWidth(hdc, text);
            const total = tw + if (icon != .none) isz + gap else 0;
            var x = rc.left + @divTrunc(rc.right - rc.left - total, 2);
            if (icon != .none) {
                icons.draw(hdc, icon, x, rc.top + @divTrunc(height - isz, 2), isz, fg);
                x += isz + gap;
            }
            drawLabel(hdc, text, .{ .left = x, .top = rc.top, .right = rc.right, .bottom = rc.bottom }, fg, DT_NOPREFIX);
            if (focus) {
                const inset = @max(2, @divTrunc(radius, 2));
                gdi.frameRect(hdc, .{ .left = rc.left + inset, .top = rc.top + inset, .right = rc.right - inset, .bottom = rc.bottom - inset }, if (role == .primary) pal.on_accent else pal.accent, 1);
            }
        },
        .link => {
            const fg = if (disabled) pal.none else if (hot or pressed) pal.accent_hot else pal.accent;
            var x = rc.left;
            if (icon != .none) {
                icons.draw(hdc, icon, x, rc.top + @divTrunc(height - isz, 2), isz, fg);
                x += isz + @divTrunc(gap, 2);
            }
            drawLabel(hdc, text, .{ .left = x, .top = rc.top, .right = rc.right, .bottom = rc.bottom }, fg, DT_NOPREFIX);
            if (focus) gdi.frameRect(hdc, rc, pal.accent, 1);
        },
        .nav => {
            var box = rc;
            const m = @divTrunc(gap, 2);
            box.left += m;
            box.right -= m;
            if (checked) {
                roundBox(hdc, box, radius, pal.nav_sel, null);
                // Pasek akcentu przy lewej krawędzi.
                const bw = icons.strokeWidth(isz) + 1;
                const bh = @divTrunc(height, 2);
                roundBox(hdc, .{ .left = box.left, .top = rc.top + @divTrunc(height - bh, 2), .right = box.left + bw, .bottom = rc.top + @divTrunc(height - bh, 2) + bh }, @divTrunc(bw, 2), pal.accent, null);
            } else if (hot or pressed) {
                roundBox(hdc, box, radius, pal.nav_hover, null);
            }
            const x = box.left + gap;
            // Ikona kategorii w jej kolorze (wybór: tło i pasek akcentu).
            icons.draw(hdc, icon, x, rc.top + @divTrunc(height - isz, 2), isz, icons.tintOr(icon, if (checked) pal.accent else pal.muted));
            drawLabel(hdc, text, .{ .left = x + isz + gap, .top = rc.top, .right = box.right - m, .bottom = rc.bottom }, if (disabled) pal.none else pal.text, DT_NOPREFIX);
            if (focus) gdi.frameRect(hdc, box, pal.accent, 1);
        },
        .check => {
            const bs = checkBoxSize(th);
            const by = rc.top + @divTrunc(height - bs, 2);
            const box: w.RECT = .{ .left = rc.left, .top = by, .right = rc.left + bs, .bottom = by + bs };
            const r = @max(2, @divTrunc(bs, 5));
            if (checked) {
                roundBox(hdc, box, r, if (disabled) pal.none else if (hot) pal.accent_hot else pal.accent, null);
                // Znacznik: dwa odcinki, grubość jak linia ikony.
                const sw = icons.strokeWidth(isz);
                const op = if (sw == 1) gdi.selectDcPen(hdc, pal.on_accent) else SelectObject(hdc, gdi.pen(0, sw, pal.on_accent));
                const pts = [_]w.POINT{
                    .{ .x = box.left + @divTrunc(bs * 4, 16), .y = box.top + @divTrunc(bs * 8, 16) },
                    .{ .x = box.left + @divTrunc(bs * 7, 16), .y = box.top + @divTrunc(bs * 11, 16) },
                    .{ .x = box.left + @divTrunc(bs * 12, 16), .y = box.top + @divTrunc(bs * 5, 16) },
                };
                _ = Polyline(hdc, &pts, pts.len);
                _ = SelectObject(hdc, op);
            } else {
                roundBox(hdc, box, r, if (hot) pal.hover_bg else pal.value_bg, if (hot) pal.accent else pal.edge);
            }
            const tx = box.right + gap;
            drawLabel(hdc, text, .{ .left = tx, .top = rc.top, .right = rc.right, .bottom = rc.bottom }, if (disabled) pal.none else pal.text, DT_NOPREFIX);
            if (focus) {
                const tw = @min(textWidth(hdc, text), rc.right - tx);
                gdi.frameRect(hdc, .{ .left = tx - 1, .top = rc.top, .right = tx + tw + 1, .bottom = rc.bottom }, pal.accent, 1);
            }
        },
    }
}

/// Bok kwadratu pola wyboru z wysokości tekstu (ok. 7/8, parzysty).
pub fn checkBoxSize(text_h: i32) i32 {
    return @divTrunc(text_h * 7, 8) & ~@as(i32, 1);
}

/// Szerokość pola wyboru z tekstem `text_w` (kwadrat + odstęp + tekst).
pub fn checkWidth(text_h: i32, text_w: i32) i32 {
    return checkBoxSize(text_h) + @divTrunc(text_h, 2) + text_w + 2;
}

// ---------------------------------------------------------------------------
// Podklasy: lista rozwijana, pole edycji, strzałki, nagłówek listy
// ---------------------------------------------------------------------------

fn comboProc(h: w.HWND, msg: u32, wp: w.WPARAM, lp: w.LPARAM, _: usize, _: usize) callconv(.winapi) w.LRESULT {
    switch (msg) {
        WM_PAINT, WM_PRINTCLIENT => {
            var ps: PAINTSTRUCT = undefined;
            const own = wp == 0;
            const hdc = if (own) BeginPaint(h, &ps) else @as(?*anyopaque, @ptrFromInt(wp));
            defer if (own) {
                _ = EndPaint(h, &ps);
            };
            paintCombo(h, hdc);
            return 0;
        },
        WM_ERASEBKGND => return 1,
        WM_SETFOCUS, WM_KILLFOCUS, WM_ENABLE => {
            const r = DefSubclassProc(h, msg, wp, lp);
            _ = RedrawWindow(h, null, null, RDW_INVALIDATE);
            return r;
        },
        else => {},
    }
    return DefSubclassProc(h, msg, wp, lp);
}

fn paintCombo(h: w.HWND, hdc: ?*anyopaque) void {
    var rc: w.RECT = undefined;
    _ = w.GetClientRect(h, &rc);
    const enabled = IsWindowEnabled(h) != 0;
    const focused = GetFocus() == h or w.SendMessageW(h, CB_GETDROPPEDSTATE, 0, 0) != 0;
    const of = SelectObject(hdc, fontOf(h));
    defer _ = SelectObject(hdc, of);
    gdi.fillRect(hdc, rc, pal.bg);
    roundBox(hdc, rc, radiusFor(rc.bottom - rc.top), pal.value_bg, if (focused) pal.accent else pal.edge);
    // Strzałka w miejscu systemowej (szerokość paska przewijania), tekst
    // z marginesem pola — szerokości list liczone dla kontrolki systemowej
    // pasują bez zmian.
    const th = textHeight(hdc);
    const isz = @min(iconSize(th), GetSystemMetrics(SM_CXVSCROLL)) & ~@as(i32, 1);
    const pad = @max(2, @divTrunc(th, 4));
    var tb: [256]u16 = undefined;
    var text: []const u16 = &.{};
    const sel = w.SendMessageW(h, CB_GETCURSEL, 0, 0);
    if (sel >= 0) {
        const n = w.SendMessageW(h, CB_GETLBTEXTLEN, @intCast(sel), 0);
        if (n >= 0 and n < tb.len) {
            const got = w.SendMessageW(h, CB_GETLBTEXT, @intCast(sel), @bitCast(@intFromPtr(&tb)));
            if (got > 0) text = tb[0..@intCast(got)];
        }
    }
    const arrow_x = rc.right - @divTrunc(GetSystemMetrics(SM_CXVSCROLL) + isz, 2);
    drawLabel(hdc, text, .{ .left = rc.left + pad, .top = rc.top, .right = arrow_x - @divTrunc(pad, 2), .bottom = rc.bottom }, if (enabled) pal.text else pal.none, DT_NOPREFIX);
    icons.draw(hdc, .chevron_down, arrow_x, rc.top + @divTrunc(rc.bottom - rc.top - isz, 2), isz, pal.muted);
}

fn editProc(h: w.HWND, msg: u32, wp: w.WPARAM, lp: w.LPARAM, _: usize, _: usize) callconv(.winapi) w.LRESULT {
    switch (msg) {
        WM_NCPAINT => {
            // Ramka WS_EX_CLIENTEDGE (2 px): zewnętrzny piksel linią, reszta
            // tłem pola; fokus — akcent. Najpierw obsługa domyślna (paski
            // przewijania, jeśli są), potem ramka na wierzch.
            _ = DefSubclassProc(h, msg, wp, lp);
            var wr: w.RECT = undefined;
            _ = GetWindowRect(h, &wr);
            const r: w.RECT = .{ .left = 0, .top = 0, .right = wr.right - wr.left, .bottom = wr.bottom - wr.top };
            const hdc = GetWindowDC(h);
            const e = @max(1, GetSystemMetrics(SM_CXEDGE));
            const focused = GetFocus() == h;
            gdi.frameRect(hdc, r, if (focused) pal.accent else pal.edge, 1);
            if (e > 1) gdi.frameRect(hdc, .{ .left = 1, .top = 1, .right = r.right - 1, .bottom = r.bottom - 1 }, if (focused) pal.accent else pal.value_bg, 1);
            if (e > 2) gdi.frameRect(hdc, .{ .left = 2, .top = 2, .right = r.right - 2, .bottom = r.bottom - 2 }, pal.value_bg, e - 2);
            _ = ReleaseDC(h, hdc);
            return 0;
        },
        WM_SETFOCUS, WM_KILLFOCUS => {
            const res = DefSubclassProc(h, msg, wp, lp);
            _ = RedrawWindow(h, null, null, RDW_INVALIDATE | RDW_FRAME);
            return res;
        },
        else => {},
    }
    return DefSubclassProc(h, msg, wp, lp);
}

fn updownProc(h: w.HWND, msg: u32, wp: w.WPARAM, lp: w.LPARAM, _: usize, _: usize) callconv(.winapi) w.LRESULT {
    switch (msg) {
        WM_PAINT => {
            var ps: PAINTSTRUCT = undefined;
            const hdc = BeginPaint(h, &ps);
            defer _ = EndPaint(h, &ps);
            var rc: w.RECT = undefined;
            _ = w.GetClientRect(h, &rc);
            gdi.fillRect(hdc, rc, pal.bg);
            roundBox(hdc, rc, radiusFor(rc.right - rc.left), pal.value_bg, pal.edge);
            const mid = @divTrunc(rc.top + rc.bottom, 2);
            gdi.fillRect(hdc, .{ .left = rc.left, .top = mid, .right = rc.right, .bottom = mid + 1 }, pal.edge);
            const half = mid - rc.top;
            const isz = @min(rc.right - rc.left - 2, half) & ~@as(i32, 1);
            const x = rc.left + @divTrunc(rc.right - rc.left - isz, 2);
            icons.draw(hdc, .chevron_up, x, rc.top + @divTrunc(half - isz, 2), isz, pal.muted);
            icons.draw(hdc, .chevron_down, x, mid + @divTrunc(rc.bottom - mid - isz, 2), isz, pal.muted);
            return 0;
        },
        WM_ERASEBKGND => return 1,
        else => {},
    }
    return DefSubclassProc(h, msg, wp, lp);
}

fn listProc(h: w.HWND, msg: u32, wp: w.WPARAM, lp: w.LPARAM, _: usize, _: usize) callconv(.winapi) w.LRESULT {
    if (msg == w.WM_NOTIFY and lp != 0) {
        const hdr: *const w.NMHDR = @ptrFromInt(@as(usize, @bitCast(lp)));
        const header: ?w.HWND = @ptrFromInt(@as(usize, @bitCast(w.SendMessageW(h, LVM_GETHEADER, 0, 0))));
        if (hdr.code == w.NM_CUSTOMDRAW and header != null and hdr.hwndFrom == header) {
            const nm: *const w.NMCUSTOMDRAW = @ptrFromInt(@as(usize, @bitCast(lp)));
            return headerDraw(header.?, nm);
        }
    }
    return DefSubclassProc(h, msg, wp, lp);
}

/// Łączny margines tekstu nagłówka listy (po połowie z każdej strony).
pub fn headerPad(th: i32) i32 {
    return th;
}

fn headerDraw(hh: w.HWND, nm: *const w.NMCUSTOMDRAW) w.LRESULT {
    switch (nm.dwDrawStage) {
        w.CDDS_PREPAINT => {
            gdi.fillRect(nm.hdc, nm.rc, pal.value_bg);
            return w.CDRF_NOTIFYITEMDRAW | CDRF_NOTIFYPOSTPAINT;
        },
        w.CDDS_ITEMPREPAINT => {
            const r = nm.rc;
            // Kolumna zwinięta (szerokość 0 — za wąskie okno): nic do rysowania.
            if (r.right <= r.left) return CDRF_SKIPDEFAULT;
            gdi.fillRect(nm.hdc, r, pal.value_bg);
            gdi.fillRect(nm.hdc, .{ .left = r.right - 1, .top = r.top + @divTrunc(r.bottom - r.top, 4), .right = r.right, .bottom = r.bottom - @divTrunc(r.bottom - r.top, 4) }, pal.edge);
            var tb: [128]u16 = undefined;
            tb[0] = 0; // HDM_GETITEMW może zawieść — wtedy pusty tekst
            var it: HDITEMW = .{ .mask = HDI_TEXT | HDI_FORMAT, .pszText = &tb, .cchTextMax = tb.len };
            _ = w.SendMessageW(hh, HDM_GETITEMW, nm.dwItemSpec, @bitCast(@intFromPtr(&it)));
            const n = std.mem.indexOfScalar(u16, &tb, 0) orelse 0;
            const of = SelectObject(nm.hdc, fontOf(hh));
            defer _ = SelectObject(nm.hdc, of);
            const pad = @divTrunc(headerPad(textHeight(nm.hdc)), 2);
            const fmt: u32 = if (it.fmt & HDF_RIGHT != 0) DT_RIGHT else if (it.fmt & HDF_CENTER != 0) DT_CENTER else 0;
            drawLabel(nm.hdc, tb[0..n], .{ .left = r.left + pad, .top = r.top, .right = r.right - pad, .bottom = r.bottom }, pal.muted, fmt | DT_NOPREFIX);
            return CDRF_SKIPDEFAULT;
        },
        CDDS_POSTPAINT => {
            // Obszar za ostatnią kolumną i linia pod nagłówkiem.
            var rc: w.RECT = undefined;
            _ = w.GetClientRect(hh, &rc);
            const count = w.SendMessageW(hh, HDM_GETITEMCOUNT, 0, 0);
            var right: i32 = 0;
            var i: isize = 0;
            while (i < count) : (i += 1) {
                var ir: w.RECT = undefined;
                if (w.SendMessageW(hh, HDM_GETITEMRECT, @intCast(i), @bitCast(@intFromPtr(&ir))) != 0) right = @max(right, ir.right);
            }
            if (right < rc.right) gdi.fillRect(nm.hdc, .{ .left = right, .top = rc.top, .right = rc.right, .bottom = rc.bottom }, pal.value_bg);
            gdi.fillRect(nm.hdc, .{ .left = rc.left, .top = rc.bottom - 1, .right = rc.right, .bottom = rc.bottom }, pal.rule);
            return w.CDRF_DODEFAULT;
        },
        else => return w.CDRF_DODEFAULT,
    }
}

// ---------------------------------------------------------------------------
// Zastosowanie do drzewa okien
// ---------------------------------------------------------------------------

fn applyOne(h: w.HWND, _: w.LPARAM) callconv(.winapi) w.BOOL {
    if (isClass(h, "ComboBox")) {
        _ = SetWindowSubclass(h, comboProc, subclass_id, 0);
    } else if (isClass(h, "Edit")) {
        const ex: u32 = @bitCast(GetWindowLongW(h, GWL_EXSTYLE));
        if (ex & WS_EX_CLIENTEDGE != 0) _ = SetWindowSubclass(h, editProc, subclass_id, 0);
    } else if (isClass(h, "msctls_updown32")) {
        _ = SetWindowSubclass(h, updownProc, subclass_id, 0);
    } else if (isClass(h, "SysListView32")) {
        _ = SetWindowSubclass(h, listProc, subclass_id, 0);
        // Paski przewijania listy: ciemne w ciemnym motywie (Windows 10
        // 1809+; starsze systemy nie znają nazwy i zostają przy „Explorer”).
        _ = w.SetWindowTheme(h, if (theme.is_dark) L("DarkMode_Explorer") else L("Explorer"), null);
        _ = w.SendMessageW(h, 0x1001, 0, pal.bg); // LVM_SETBKCOLOR
        _ = w.SendMessageW(h, 0x1024, 0, pal.text); // LVM_SETTEXTCOLOR
        _ = w.SendMessageW(h, 0x1026, 0, pal.bg); // LVM_SETTEXTBKCOLOR
    }
    return 1;
}

/// Podklasy i kolory dla wszystkich potomków `root` (idempotentne — wołane
/// po utworzeniu kontrolek i po zmianie motywu).
pub fn applyTree(root: ?w.HWND) void {
    const r = root orelse return;
    _ = EnumChildWindows(r, applyOne, 0);
}

/// Podpowiedzi (tooltips_class32): kolory motywu zamiast stylu systemu.
pub fn tooltip(tip: ?w.HWND) void {
    const t = tip orelse return;
    _ = w.SetWindowTheme(t, L(""), L(""));
    _ = w.SendMessageW(t, 0x0413, pal.value_bg, 0); // TTM_SETTIPBKCOLOR
    _ = w.SendMessageW(t, 0x0414, pal.text, 0); // TTM_SETTIPTEXTCOLOR
}

test "skin: wymiary z metryk czcionki" {
    try std.testing.expectEqual(@as(i32, 16), iconSize(15));
    try std.testing.expectEqual(@as(i32, 24), iconSize(23));
    try std.testing.expectEqual(@as(i32, 12), checkBoxSize(15));
    try std.testing.expectEqual(@as(i32, 20), checkBoxSize(23));
    try std.testing.expect(radiusFor(26) >= 2);
}
