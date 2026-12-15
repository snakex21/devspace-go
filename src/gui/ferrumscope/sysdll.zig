//! Jedno miejsce ładowania bibliotek systemowych w czasie działania.
//!
//! Zawsze z System32, nigdy z katalogu programu ani CWD (DLL planting):
//! 1. `LoadLibraryExW(nazwa, LOAD_LIBRARY_SEARCH_SYSTEM32)`;
//! 2. gdy system nie zna tej flagi — Windows 7 bez KB2533623 odpowiada
//!    `ERROR_INVALID_PARAMETER` — pełna ścieżka `GetSystemDirectoryW()\nazwa`
//!    z `LOAD_WITH_ALTERED_SEARCH_PATH` (zależności DLL też najpierw
//!    z System32). Ścieżka bezwzględna nie przeszukuje innych katalogów,
//!    więc zastępstwo jest tak samo odporne na podłożenie biblioteki.
//!
//! Wyjątek: `comctl32.dll` (bench_view.taskDialog) — wersja 6 przychodzi
//! z kontekstu aktywacji manifestu (WinSxS), nie z System32, i jest już
//! załadowana importem; tam zostaje `LoadLibraryW` po samej nazwie.

const std = @import("std");
const builtin = @import("builtin");

pub const HMODULE = *anyopaque;

const LOAD_LIBRARY_SEARCH_SYSTEM32: u32 = 0x00000800;
const LOAD_LIBRARY_SEARCH_DLL_LOAD_DIR: u32 = 0x00000100;
const LOAD_WITH_ALTERED_SEARCH_PATH: u32 = 0x00000008;
const ERROR_INVALID_PARAMETER: u32 = 87;

const k32 = if (builtin.os.tag == .windows) struct {
    extern "kernel32" fn LoadLibraryExW([*:0]const u16, ?*anyopaque, u32) callconv(.winapi) ?HMODULE;
    extern "kernel32" fn GetLastError() callconv(.winapi) u32;
    extern "kernel32" fn GetSystemDirectoryW(?[*]u16, u32) callconv(.winapi) u32;
} else struct {};

/// Tylko testy: udaje system bez `LOAD_LIBRARY_SEARCH_SYSTEM32`.
pub var test_no_search_flags: bool = false;

/// Ładuje bibliotekę z System32 (nazwa pliku, bez ścieżki). `null`, gdy
/// pliku nie ma albo to nie Windows.
pub fn load(comptime name: []const u8) ?HMODULE {
    return loadW(std.unicode.utf8ToUtf16LeStringLiteral(name));
}

pub fn loadW(name: [:0]const u16) ?HMODULE {
    if (builtin.os.tag != .windows) return null;
    const simulate = builtin.is_test and test_no_search_flags;
    if (!simulate) {
        if (k32.LoadLibraryExW(name.ptr, null, LOAD_LIBRARY_SEARCH_SYSTEM32)) |h| return h;
        if (k32.GetLastError() != ERROR_INVALID_PARAMETER) return null;
    }
    return loadFromSystemDir(name);
}

/// NVIDIA standard (non-DCH) driver installs NVML in Program Files.
/// Use the Windows shell folder, not a user-controlled environment
/// variable or PATH. Never search CWD; dependencies use DLL directory
/// and System32. On older Windows, fail closed for this optional DLL.
pub fn loadNvml() ?HMODULE {
    if (builtin.os.tag != .windows or builtin.cpu.arch != .x86_64) return null;
    if (load("nvml.dll")) |h| return h;
    const shell = load("shell32.dll") orelse return null;
    defer _ = std.os.windows.kernel32.FreeLibrary(@ptrCast(@alignCast(shell)));
    const Fn = *const fn (?*anyopaque, i32, ?*anyopaque, u32, [*]u16) callconv(.winapi) i32;
    const proc = std.os.windows.kernel32.GetProcAddress(@ptrCast(@alignCast(shell)), "SHGetFolderPathW") orelse return null;
    const folder: Fn = @ptrCast(proc);
    var root: [260]u16 = @splat(0);
    // CSIDL_PROGRAM_FILES = 0x26; current directory, 64-bit process.
    if (folder(null, 0x26, null, 0, &root) < 0) return null;
    var path: [600]u16 = undefined;
    const full = nvmlPath(&path, std.mem.sliceTo(&root, 0)) orelse return null;
    return k32.LoadLibraryExW(full.ptr, null, LOAD_LIBRARY_SEARCH_DLL_LOAD_DIR | LOAD_LIBRARY_SEARCH_SYSTEM32);
}

fn nvmlPath(buf: []u16, root: []const u16) ?[:0]const u16 {
    if (root.len < 3 or root[0] > 127 or !std.ascii.isAlphabetic(@intCast(root[0])) or root[1] != ':' or root[2] != '\\') return null;
    // The shell returns an absolute installation directory, no dot
    // components. Reject embedded NUL or forward slashes defensively.
    if (std.mem.indexOfAny(u16, root, &.{0, '/'}) != null) return null;
    var it = std.mem.splitScalar(u16, root[3..], '\\');
    while (it.next()) |part| {
        if (std.mem.eql(u16, part, &.{'.'}) or std.mem.eql(u16, part, &.{'.','.'})) return null;
    }
    const prefix = if (root[root.len-1]=='\\') root[0..root.len-1] else root;
    const suffix=std.unicode.utf8ToUtf16LeStringLiteral("\\NVIDIA Corporation\\NVSMI\\nvml.dll");
    const n=prefix.len+suffix.len;
    if(n>=buf.len) return null;
    @memcpy(buf[0..prefix.len],prefix);
    @memcpy(buf[prefix.len..n],suffix);
    buf[n]=0;
    return buf[0..n :0];
}

test "NVML path is a fixed suffix under an absolute Windows installation directory" {
    const t=std.testing;
    var buf:[600]u16=undefined;
    const good=nvmlPath(&buf,std.unicode.utf8ToUtf16LeStringLiteral("D:\\Program Files")).?;
    try t.expectEqualSlices(u16,std.unicode.utf8ToUtf16LeStringLiteral("D:\\Program Files\\NVIDIA Corporation\\NVSMI\\nvml.dll"),good);
    try t.expect(nvmlPath(&buf,std.unicode.utf8ToUtf16LeStringLiteral("relative"))==null);
    try t.expect(nvmlPath(&buf,std.unicode.utf8ToUtf16LeStringLiteral("C:\\Program Files\\..\\Temp"))==null);
}

/// `GetSystemDirectoryW()` + `\` + nazwa, jako ścieżka bezwzględna.
fn loadFromSystemDir(name: [:0]const u16) ?HMODULE {
    var buf: [600]u16 = undefined;
    const n = systemPath(&buf, name) orelse return null;
    return k32.LoadLibraryExW(buf[0..n :0].ptr, null, LOAD_WITH_ALTERED_SEARCH_PATH);
}

/// Pełna ścieżka w `buf` (z zerem na końcu); zwraca długość bez zera.
fn systemPath(buf: []u16, name: []const u16) ?usize {
    if (std.mem.indexOfAny(u16, name, &.{ '\\', '/', ':' }) != null) return null;
    const cap: u32 = @intCast(buf.len);
    const n = k32.GetSystemDirectoryW(buf.ptr, cap);
    if (n == 0 or n + 1 + name.len + 1 > buf.len) return null;
    buf[n] = '\\';
    @memcpy(buf[n + 1 ..][0..name.len], name);
    buf[n + 1 + name.len] = 0;
    return n + 1 + name.len;
}

test "sysdll: zastępstwo bez LOAD_LIBRARY_SEARCH_SYSTEM32 ładuje z System32" {
    if (builtin.os.tag != .windows) return error.SkipZigTest;
    const GetModuleFileNameW = struct {
        extern "kernel32" fn GetModuleFileNameW(?HMODULE, [*]u16, u32) callconv(.winapi) u32;
    }.GetModuleFileNameW;
    test_no_search_flags = true;
    defer test_no_search_flags = false;

    const h = load("version.dll") orelse return error.TestUnexpectedResult;
    var got: [600]u16 = undefined;
    const gn = GetModuleFileNameW(h, &got, got.len);
    var want: [600]u16 = undefined;
    const wn = systemPath(&want, std.unicode.utf8ToUtf16LeStringLiteral("version.dll")).?;
    try std.testing.expect(gn > 0);
    const a = std.testing.allocator;
    const g8 = try std.unicode.utf16LeToUtf8Alloc(a, got[0..gn]);
    defer a.free(g8);
    const w8 = try std.unicode.utf16LeToUtf8Alloc(a, want[0..wn]);
    defer a.free(w8);
    try std.testing.expect(std.ascii.eqlIgnoreCase(g8, w8));

    // Brak pliku i nazwa ze ścieżką — null w obu drogach.
    try std.testing.expect(load("ferrumscope-nie-ma-takiej.dll") == null);
    try std.testing.expect(load("..\\kernel32.dll") == null);
    test_no_search_flags = false;
    try std.testing.expect(load("ferrumscope-nie-ma-takiej.dll") == null);
    try std.testing.expect(load("version.dll") != null);
}
