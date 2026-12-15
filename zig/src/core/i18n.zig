//! Translations. Reuses the Go version's locale files (49 languages, embedded
//! by build.zig as the `go_locales` module) plus a small overlay with the
//! strings only the Zig version has (src/core/locales/<lang>.json).
//! Missing keys fall back to English, then to the key itself (as in Go).
//!
//! Format strings use Go's verbs; `t` supports %s and %d with string args.

const std = @import("std");
const go_locales = @import("go_locales");

const overlay = [_]struct { []const u8, []const u8 }{
    .{ "en", @embedFile("locales/en.json") },
    .{ "pl", @embedFile("locales/pl.json") },
};

var arena_state: std.heap.ArenaAllocator = .init(std.heap.page_allocator);
var mutex: std.Thread.Mutex = .{};
var current: ?std.json.ObjectMap = null;
var english: ?std.json.ObjectMap = null;
var current_lang: []const u8 = "en";
var lang_buf: [8]u8 = undefined;

fn load(lang: []const u8) ?std.json.ObjectMap {
    const a = arena_state.allocator();
    var map: ?std.json.ObjectMap = null;
    for (go_locales.files) |f| if (std.mem.eql(u8, f[0], lang)) {
        const v = std.json.parseFromSliceLeaky(std.json.Value, a, stripBom(f[1]), .{}) catch break;
        if (v == .object) if (v.object.get("strings")) |s| if (s == .object) {
            map = s.object;
        };
    };
    for (overlay) |f| if (std.mem.eql(u8, f[0], lang)) {
        const v = std.json.parseFromSliceLeaky(std.json.Value, a, f[1], .{}) catch break;
        if (v != .object) break;
        if (map == null) map = std.json.ObjectMap.init(a);
        var it = v.object.iterator();
        while (it.next()) |e| map.?.put(e.key_ptr.*, e.value_ptr.*) catch {};
    };
    return map;
}

fn stripBom(s: []const u8) []const u8 {
    return if (std.mem.startsWith(u8, s, "\xEF\xBB\xBF")) s[3..] else s;
}

/// "auto" uses the Windows display language.
pub fn init(lang0: []const u8) void {
    mutex.lock();
    defer mutex.unlock();
    var buf: [8]u8 = undefined;
    const want = if (lang0.len == 0 or std.ascii.eqlIgnoreCase(lang0, "auto")) systemLang(&buf) else lang0;
    english = english orelse load("en");
    if (load(want)) |m| {
        current = m;
        const n = @min(want.len, lang_buf.len);
        @memcpy(lang_buf[0..n], want[0..n]);
        current_lang = lang_buf[0..n];
    } else {
        current = english;
        current_lang = "en";
    }
}

/// Codes of every language with a translation file, sorted.
pub fn languages(buf: [][]const u8) []const []const u8 {
    var n: usize = 0;
    for (go_locales.files) |f| {
        if (n == buf.len) break;
        buf[n] = f[0];
        n += 1;
    }
    return buf[0..n];
}

pub fn activeLang() []const u8 {
    return current_lang;
}

extern "kernel32" fn GetUserDefaultLocaleName([*]u16, c_int) callconv(.winapi) c_int;

fn systemLang(buf: *[8]u8) []const u8 {
    var w: [85]u16 = undefined;
    const n = GetUserDefaultLocaleName(&w, w.len);
    if (n < 3) return "en";
    for (0..2) |i| buf[i] = std.ascii.toLower(@truncate(w[i]));
    return buf[0..2];
}

/// The translated text for `key` (static; valid for the process lifetime).
pub fn get(key: []const u8) []const u8 {
    mutex.lock();
    defer mutex.unlock();
    if (current == null and english == null) {
        english = load("en");
        current = english;
    }
    if (current) |m| if (m.get(key)) |v| if (v == .string and v.string.len > 0) return v.string;
    if (english) |m| if (m.get(key)) |v| if (v == .string) return v.string;
    return key;
}

/// Translates and fills Go-style %s / %d verbs with `args` in order.
pub fn t(a: std.mem.Allocator, key: []const u8, args: []const []const u8) []const u8 {
    const f = get(key);
    if (args.len == 0) return f;
    var out: std.ArrayList(u8) = .empty;
    var i: usize = 0;
    var next: usize = 0;
    while (i < f.len) : (i += 1) {
        if (f[i] == '%' and i + 1 < f.len) {
            const v = f[i + 1];
            if (v == '%') {
                out.append(a, '%') catch return f;
                i += 1;
                continue;
            }
            if (v == 's' or v == 'd' or v == 'v' or v == 'q') {
                const arg = if (next < args.len) args[next] else "";
                next += 1;
                if (v == 'q') out.print(a, "\"{s}\"", .{arg}) catch return f else out.appendSlice(a, arg) catch return f;
                i += 1;
                continue;
            }
        }
        out.append(a, f[i]) catch return f;
    }
    return out.items;
}

test "go locales and overlay" {
    init("pl");
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    try std.testing.expect(!std.mem.eql(u8, get("tunnel.reason.ngrok_limit"), "tunnel.reason.ngrok_limit"));
    try std.testing.expect(std.mem.indexOf(u8, get("tunnel.reason.ngrok_limit"), "ngrok") != null);
    try std.testing.expectEqualStrings("zig.missing.key", get("zig.missing.key"));
    try std.testing.expect(!std.mem.eql(u8, get("console.local_address"), "console.local_address"));
    init("en");
    try std.testing.expectEqualStrings("Starting ngrok tunnel...", t(a, "tunnel.starting", &.{"ngrok"}));
    init("xx");
    try std.testing.expectEqualStrings("en", activeLang());
}
