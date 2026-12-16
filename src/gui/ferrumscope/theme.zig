//! Wygląd okna w jednym miejscu: kolory (motyw) i odstępy.
//!
//! Odstępy są w pikselach przy 96 DPI, na siatce 4 px; okno skaluje je
//! funkcją `px()` do bieżącego DPI. Wysokości pól, wierszy i nagłówków NIE są
//! tu zapisane — wynikają z metryk czcionki (`Em` w `gui_main.zig`), więc
//! układ podąża za czcionką systemu i DPI.
//!
//! Kolory: COLORREF (0x00BBGGRR). Wszystkie kolory okna pochodzą z jednej
//! tabeli żetonów (`Tokens`) — dwa zestawy: jasny (`light`, akcent stalowy
//! niebieski) i ciemny (`dark`, akcent pomarańczowy). Bieżący zestaw to
//! `pal` (wskaźnik, zmienia go `apply`); poza tym plikiem nie ma literałów
//! kolorów. Wybór motywu: Jasny / Ciemny / Systemowy (`Mode`); systemowy
//! czyta `AppsUseLightTheme` z rejestru (brak wartości — Windows 7/8 — = jasny).

const std = @import("std");

/// Żetony kolorów motywu. Nazwy: rola, nie barwa.
pub const Tokens = struct {
    /// Tło strony (obszar treści).
    bg: u32,
    /// Tekst podstawowy.
    text: u32,
    /// Etykiety i tekst drugorzędny.
    muted: u32,
    /// Powierzchnia kart i kafelków.
    card_bg: u32,
    /// Tło pól (wartości tylko do odczytu, pola edycji, miniatury).
    value_bg: u32,
    /// Pasek nawigacji (lewa kolumna).
    nav_bg: u32,
    /// Linie: ramki kart i pól, linia pod nagłówkiem sekcji.
    rule: u32,
    /// Ramki kontrolek (przyciski drugorzędne, pola, listy rozwijane) —
    /// wyraźniejsze od linii podziału.
    edge: u32,
    /// Zaznaczona pozycja paska nawigacji.
    nav_sel: u32,
    /// Najechana pozycja nawigacji — wyraźnie słabsza niż wybrana
    /// (`nav_sel` + pasek akcentu), między tłem paska a wyborem.
    nav_hover: u32,
    /// Siatka wykresów — słabsza od linii.
    grid: u32,
    /// Akcent: główny przycisk, zaznaczenie, nagłówki wartości.
    accent: u32,
    /// Akcent po najechaniu / wciśnięciu.
    accent_hot: u32,
    /// Tekst na tle akcentu.
    on_accent: u32,
    /// Słabe tło akcentu (zaznaczona pozycja nawigacji, wybrany kafelek).
    accent_bg: u32,
    /// Tło kontrolki po najechaniu (przyciski drugorzędne, pozycje nawigacji).
    hover_bg: u32,
    /// Stany: dobry / ostrzeżenie / zły (tekst i tło plakietki).
    good: u32,
    good_bg: u32,
    warn: u32,
    warn_bg: u32,
    bad: u32,
    bad_bg: u32,
    /// Brak danych (szare kółko stanu), tekst nieaktywny.
    none: u32,
    /// Ramka obrazu podglądu testu.
    frame: u32,
    /// Tło podglądu renderowania (kubełki jeszcze nie policzone) — ciemne
    /// w obu motywach, jak w programach renderujących.
    preview_bg: u32,
    /// Jasna płytka pod logo producenta (logo są rysowane na jasnym tle)
    /// i tekst na niej.
    plate: u32,
    plate_rule: u32,
    plate_text: u32,
    /// Serie wykresu testu stabilności.
    s_clock: u32,
    s_load: u32,
    s_temp: u32,
    s_power: u32,
    /// Tło próbek z dławieniem na wykresie.
    throttle_bg: u32,
    /// Kolory ikon kategorii (pasek nawigacji, Podsumowanie, nagłówki grup).
    cats: Cats,
};

/// Kolor ikony na kategorię — rozpoznawalna barwa zamiast jednego szarego.
/// Grafika, nie tekst: kontrast ≥ 3:1 (WCAG 2.1 SC 1.4.11) z tłami, na
/// których stoi ikona (`cat_backgrounds`), w obu motywach.
pub const Cats = struct {
    summary: u32,
    cpu: u32,
    cache: u32,
    board: u32,
    memory: u32,
    gpu: u32,
    disk: u32,
    monitor: u32,
    devices: u32,
    audio: u32,
    network: u32,
    sensors: u32,
    crash: u32,
    bench: u32,
    tuning: u32,
};

pub fn rgb(r: u8, g: u8, b: u8) u32 {
    return @as(u32, b) << 16 | @as(u32, g) << 8 | r;
}

/// Jasny (wariant B makiet): białe tło, pasek nawigacji jasnoszary, akcent
/// stalowy niebieski #0F6CBD.
pub const light: Tokens = .{
    .bg = rgb(0xFF, 0xFF, 0xFF),
    .text = rgb(0x16, 0x20, 0x2C),
    .muted = rgb(0x5D, 0x6B, 0x7A),
    .card_bg = rgb(0xFF, 0xFF, 0xFF),
    .value_bg = rgb(0xF5, 0xF7, 0xFA),
    .nav_bg = rgb(0xF0, 0xF3, 0xF7),
    .rule = rgb(0xE3, 0xE7, 0xED),
    .edge = rgb(0xC9, 0xD1, 0xDB),
    .nav_sel = rgb(0xFF, 0xFF, 0xFF),
    .nav_hover = rgb(0xF7, 0xF9, 0xFB),
    .grid = rgb(0xEE, 0xF1, 0xF5),
    .accent = rgb(0x0F, 0x6C, 0xBD),
    .accent_hot = rgb(0x11, 0x5E, 0xA3),
    .on_accent = rgb(0xFF, 0xFF, 0xFF),
    .accent_bg = rgb(0xE5, 0xF0, 0xFB),
    .hover_bg = rgb(0xE8, 0xEC, 0xF1),
    .good = rgb(0x10, 0x7C, 0x10),
    .good_bg = rgb(0xE3, 0xF4, 0xE3),
    .warn = rgb(0xA8, 0x54, 0x00),
    .warn_bg = rgb(0xFF, 0xF1, 0xDB),
    .bad = rgb(0xC0, 0x20, 0x20),
    .bad_bg = rgb(0xFB, 0xE3, 0xE3),
    .none = rgb(0xA0, 0xA4, 0xAA),
    .frame = rgb(0x6B, 0x72, 0x7D),
    .preview_bg = rgb(0x16, 0x18, 0x1C),
    .plate = rgb(0xFF, 0xFF, 0xFF),
    .plate_rule = rgb(0xD0, 0xD0, 0xD0),
    .plate_text = rgb(0x40, 0x40, 0x40),
    .s_clock = rgb(0x0F, 0x6C, 0xBD),
    .s_load = rgb(0x10, 0x7C, 0x10),
    .s_temp = rgb(0xC0, 0x20, 0x20),
    .s_power = rgb(0xC8, 0x8C, 0x00),
    .throttle_bg = rgb(0xFF, 0xE4, 0xE4),
    .cats = .{
        .summary = rgb(0x0F, 0x6C, 0xBD),
        .cpu = rgb(0x1F, 0x5F, 0xC8),
        .cache = rgb(0x0B, 0x77, 0x80),
        .board = rgb(0x2E, 0x7D, 0x32),
        .memory = rgb(0x7B, 0x3F, 0xC4),
        .gpu = rgb(0xC8, 0x40, 0x18),
        .disk = rgb(0x9C, 0x5F, 0x00),
        .monitor = rgb(0x3F, 0x51, 0xB5),
        .devices = rgb(0x50, 0x65, 0x72),
        .audio = rgb(0xAD, 0x2F, 0x78),
        .network = rgb(0x02, 0x6F, 0xB0),
        .sensors = rgb(0xC6, 0x28, 0x28),
        .crash = rgb(0xB0, 0x1C, 0x1C),
        .bench = rgb(0xB8, 0x57, 0x00),
        .tuning = rgb(0x8E, 0x24, 0xAA),
    },
};

/// Ciemny (wariant C makiet jako ciemny motyw układu B): grafit, akcent
/// pomarańczowy #F08A24.
pub const dark: Tokens = .{
    .bg = rgb(0x14, 0x16, 0x19),
    .text = rgb(0xE8, 0xEA, 0xED),
    .muted = rgb(0x92, 0x9A, 0xA4),
    .card_bg = rgb(0x1C, 0x1F, 0x24),
    .value_bg = rgb(0x22, 0x26, 0x2C),
    .nav_bg = rgb(0x0F, 0x11, 0x13),
    .rule = rgb(0x2C, 0x31, 0x38),
    .edge = rgb(0x3A, 0x40, 0x48),
    .nav_sel = rgb(0x22, 0x26, 0x2C),
    .nav_hover = rgb(0x18, 0x1B, 0x1F),
    .grid = rgb(0x24, 0x28, 0x2E),
    .accent = rgb(0xF0, 0x8A, 0x24),
    .accent_hot = rgb(0xF5, 0x9E, 0x45),
    .on_accent = rgb(0x14, 0x16, 0x19),
    .accent_bg = rgb(0x3A, 0x2A, 0x1A),
    .hover_bg = rgb(0x2A, 0x2E, 0x35),
    .good = rgb(0x4C, 0xC2, 0x5A),
    .good_bg = rgb(0x17, 0x33, 0x1C),
    .warn = rgb(0xF0, 0xA8, 0x40),
    .warn_bg = rgb(0x3A, 0x2C, 0x14),
    .bad = rgb(0xF2, 0x6B, 0x6B),
    .bad_bg = rgb(0x3D, 0x1C, 0x1C),
    .none = rgb(0x6B, 0x72, 0x7D),
    .frame = rgb(0x3A, 0x40, 0x48),
    .preview_bg = rgb(0x0E, 0x0F, 0x11),
    .plate = rgb(0xEC, 0xEE, 0xF1),
    .plate_rule = rgb(0x3A, 0x40, 0x48),
    .plate_text = rgb(0x30, 0x34, 0x3A),
    .s_clock = rgb(0x4C, 0x9B, 0xE8),
    .s_load = rgb(0x4C, 0xC2, 0x5A),
    .s_temp = rgb(0xF2, 0x6B, 0x6B),
    .s_power = rgb(0xF0, 0xB4, 0x40),
    .throttle_bg = rgb(0x3D, 0x1C, 0x1C),
    .cats = .{
        .summary = rgb(0xF0, 0x8A, 0x24),
        .cpu = rgb(0x5A, 0xA2, 0xF0),
        .cache = rgb(0x3C, 0xC3, 0xC9),
        .board = rgb(0x66, 0xBB, 0x6A),
        .memory = rgb(0xB3, 0x88, 0xF5),
        .gpu = rgb(0xFF, 0x7A, 0x50),
        .disk = rgb(0xE0, 0xA3, 0x40),
        .monitor = rgb(0x8C, 0x9E, 0xFF),
        .devices = rgb(0x90, 0xA4, 0xAE),
        .audio = rgb(0xF0, 0x7B, 0xB8),
        .network = rgb(0x4F, 0xC3, 0xF7),
        .sensors = rgb(0xF2, 0x6B, 0x6B),
        .crash = rgb(0xF2, 0x6B, 0x6B),
        .bench = rgb(0xFF, 0xA0, 0x40),
        .tuning = rgb(0xCE, 0x7F, 0xE0),
    },
};

// ---------------------------------------------------------------------------
// Kontrast tekstu (WCAG 2.x)
// ---------------------------------------------------------------------------

/// Pary (tekst, tło) faktycznie używane w oknie. Każda musi mieć kontrast
/// co najmniej `min_text_contrast` (WCAG 2.1 SC 1.4.3, zwykły tekst) w obu
/// motywach. `none` (tekst nieaktywny) jest z definicji wyłączony z wymogu.
pub const text_pairs = [_][2][]const u8{
    .{ "text", "bg" },              .{ "text", "card_bg" },     .{ "text", "value_bg" },
    .{ "text", "nav_bg" },          .{ "text", "nav_sel" },     .{ "text", "nav_hover" },
    .{ "text", "hover_bg" },        .{ "text", "accent_bg" },   .{ "muted", "bg" },
    .{ "muted", "card_bg" },        .{ "muted", "value_bg" },   .{ "muted", "nav_bg" },
    .{ "muted", "nav_sel" },        .{ "muted", "nav_hover" },  .{ "muted", "hover_bg" },
    .{ "accent", "bg" },            .{ "accent", "card_bg" },   .{ "accent", "value_bg" },
    .{ "accent", "accent_bg" },     .{ "accent", "nav_sel" },   .{ "on_accent", "accent" },
    .{ "on_accent", "accent_hot" }, .{ "good", "bg" },          .{ "good", "good_bg" },
    .{ "good", "value_bg" },        .{ "warn", "bg" },          .{ "warn", "warn_bg" },
    .{ "warn", "value_bg" },        .{ "bad", "bg" },           .{ "bad", "bad_bg" },
    .{ "bad", "value_bg" },         .{ "plate_text", "plate" },
    // Zaznaczony / najechany wiersz listy czujników (`rowBack`): każdy ton tekstu wiersza.
    .{ "muted", "accent_bg" },      .{ "good", "accent_bg" },   .{ "warn", "accent_bg" },
    .{ "bad", "accent_bg" },        .{ "good", "hover_bg" },    .{ "warn", "hover_bg" },
    .{ "bad", "hover_bg" },
};

pub const min_text_contrast: f64 = 4.5;

fn channel(v: u32) f64 {
    const c = @as(f64, @floatFromInt(v & 0xFF)) / 255.0;
    return if (c <= 0.04045) c / 12.92 else std.math.pow(f64, (c + 0.055) / 1.055, 2.4);
}

/// Luminancja względna koloru COLORREF (WCAG 2.x).
pub fn luminance(c: u32) f64 {
    return 0.2126 * channel(c) + 0.7152 * channel(c >> 8) + 0.0722 * channel(c >> 16);
}

/// Współczynnik kontrastu 1…21.
pub fn contrast(a: u32, b: u32) f64 {
    const la = luminance(a);
    const lb = luminance(b);
    return (@max(la, lb) + 0.05) / (@min(la, lb) + 0.05);
}

pub const ContrastFail = struct { fg: []const u8, bg: []const u8, ratio: f64 };

/// Pary z `text_pairs` poniżej progu (do `out`); zwraca liczbę.
pub fn contrastFailures(t: *const Tokens, out: []ContrastFail) usize {
    var n: usize = 0;
    inline for (text_pairs) |p| {
        const r = contrast(@field(t, p[0]), @field(t, p[1]));
        if (r < min_text_contrast) {
            if (n < out.len) out[n] = .{ .fg = p[0], .bg = p[1], .ratio = r };
            n += 1;
        }
    }
    return n;
}

/// Tła pod ikonami kategorii: pasek nawigacji (zwykły, najechany, wybrany),
/// treść, nagłówek grupy listy.
pub const cat_backgrounds = [_][]const u8{ "bg", "card_bg", "value_bg", "nav_bg", "nav_sel", "nav_hover", "hover_bg", "accent_bg" };
pub const min_graphic_contrast: f64 = 3.0;

/// Najmniejszy kontrast ikony kategorii z jej tłami.
pub fn minCatContrast(t: *const Tokens) f64 {
    var lo: f64 = 21;
    inline for (std.meta.fields(Cats)) |c| {
        inline for (cat_backgrounds) |b| lo = @min(lo, contrast(@field(t.cats, c.name), @field(t, b)));
    }
    return lo;
}

test "theme: ikony kategorii — kontrast grafiki ≥ 3:1 w obu motywach" {
    try std.testing.expect(minCatContrast(&light) >= min_graphic_contrast);
    try std.testing.expect(minCatContrast(&dark) >= min_graphic_contrast);
}

test "theme: kontrast tekstu WCAG ≥ 4.5:1 w obu motywach" {
    try std.testing.expectApproxEqAbs(@as(f64, 21), contrast(rgb(0, 0, 0), rgb(255, 255, 255)), 1e-9);
    var buf: [8]ContrastFail = undefined;
    try std.testing.expectEqual(@as(usize, 0), contrastFailures(&light, &buf));
    try std.testing.expectEqual(@as(usize, 0), contrastFailures(&dark, &buf));
}

var current: Tokens = light;
/// Bieżący zestaw żetonów (`pal.accent` …). Zmienia go `apply`.
pub const pal: *const Tokens = &current;

/// Rola koloru tekstu zapisywana w stanie widoków zamiast samego koloru —
/// po zmianie motywu tekst dostaje kolor nowego zestawu.
pub const Tone = enum { text, muted, accent, good, warn, bad };

pub fn toneColor(t: Tone) u32 {
    return switch (t) {
        .text => pal.text,
        .muted => pal.muted,
        .accent => pal.accent,
        .good => pal.good,
        .warn => pal.warn,
        .bad => pal.bad,
    };
}

pub const Mode = enum { light, dark, system };

/// Czy bieżący motyw jest ciemny.
pub var is_dark: bool = false;

/// Ustawia zestaw żetonów dla trybu `mode` (system: `systemDark`).
pub fn apply(mode: Mode) void {
    is_dark = switch (mode) {
        .light => false,
        .dark => true,
        .system => systemDark(),
    };
    current = if (is_dark) dark else light;
}

extern "advapi32" fn RegGetValueW(?*anyopaque, ?[*:0]const u16, ?[*:0]const u16, u32, ?*u32, ?*anyopaque, ?*u32) callconv(.winapi) i32;

/// Tryb aplikacji w ustawieniach Windows 10/11 (`AppsUseLightTheme` = 0 →
/// ciemny). Windows 7/8 nie mają tej wartości — wtedy jasny.
pub fn systemDark() bool {
    const L = std.unicode.utf8ToUtf16LeStringLiteral;
    const HKCU: ?*anyopaque = @ptrFromInt(0x80000001);
    const RRF_RT_REG_DWORD: u32 = 0x10;
    var v: u32 = 1;
    var size: u32 = 4;
    if (RegGetValueW(HKCU, L("Software\\Microsoft\\Windows\\CurrentVersion\\Themes\\Personalize"), L("AppsUseLightTheme"), RRF_RT_REG_DWORD, null, &v, &size) != 0) return false;
    return v == 0;
}

/// Nazwa trybu w pliku ustawień i z powrotem.
pub fn modeName(m: Mode) []const u8 {
    return @tagName(m);
}

pub fn parseMode(s: []const u8) Mode {
    return std.meta.stringToEnum(Mode, s) orelse .system;
}

/// Odstępy (px przy 96 DPI, siatka 4 px).
pub const space = struct {
    /// Margines strony (od krawędzi zakładki do treści).
    pub const page: i32 = 12;
    /// Margines obszaru treści (od paska nawigacji i krawędzi okna).
    pub const content: i32 = 24;
    /// Między sekcjami (w pionie i między sekcjami obok siebie).
    pub const section: i32 = 16;
    /// Od linii nagłówka sekcji do pierwszego wiersza.
    pub const caption: i32 = 8;
    /// Między polami w kolumnie (pionowo).
    pub const row: i32 = 4;
    /// Między komórkami w wierszu i między przyciskami.
    pub const cell: i32 = 12;
    /// Od etykiety do pola.
    pub const label: i32 = 8;
    /// Wewnętrzny margines pola tekstowego i kafelka.
    pub const inset: i32 = 4;
    /// Margines tekstu przycisku (z każdej strony).
    pub const button: i32 = 12;
    /// Odstęp kafelków (mapa gniazd, pasek dysków, karty wyników).
    pub const tile: i32 = 8;
    /// Promień zaokrąglenia kafelków.
    pub const radius: i32 = 8;
    /// Szerokość znacznika pewności („Pokaż źródła”).
    pub const mark: i32 = 16;
    /// Średnica kółka stanu.
    pub const dot: i32 = 8;
    /// Próbka koloru serii w legendzie wykresu (szerokość × wysokość).
    pub const swatch_w: i32 = 14;
    pub const swatch_h: i32 = 3;
    /// Najmniejsza szerokość pola wartości (gdy tekstu jeszcze nie ma).
    pub const min_value: i32 = 48;
    /// Górna granica minimalnej szerokości pola liczonej z tekstu wartości —
    /// dłuższy tekst nie poszerza okna bez końca (pełna wartość w podpowiedzi).
    pub const max_value: i32 = 320;
    /// Kolumna plakietek po prawej.
    pub const badge_w: i32 = 152;
};

/// Proporcje czcionek względem czcionki okna (licznik / mianownik).
pub const type_scale = struct {
    pub const title_num: i32 = 4;
    pub const title_den: i32 = 3;
    /// Liczby na kartach wyników i w kafelkach stanu.
    pub const big_num: i32 = 2;
    pub const big_den: i32 = 1;
    /// Jednostki przy liczbach (MT/s, GB, °C) — mniejsze i wyciszone.
    pub const small_num: i32 = 6;
    pub const small_den: i32 = 7;
};
