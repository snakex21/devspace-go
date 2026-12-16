//! TOML subset parser and line-preserving editor for `devspace.toml`.
//!
//! The settings file is edited both by hand and by the GUI, so the editor
//! never re-serializes the whole document: `set` and `remove` splice new text
//! into the original bytes, and everything else (comments, ordering, spacing,
//! unknown keys, CRLF vs LF, a UTF-8 BOM) stays byte-identical.
//!
//! Supported subset of TOML 1.0 (anything else is an error naming the line):
//! - `# comments` (full-line and trailing) and blank lines
//! - `[table]` and `[table.sub]` headers
//! - bare keys (A-Za-z0-9_-) and quoted keys ("..." or '...')
//! - values: basic strings with escapes, literal strings, decimal integers
//!   (optional sign, `_` separators), booleans, and arrays of those scalars
//!   (may span lines, contain comments and a trailing comma)
//!
//! Not supported: inline tables, floats, dates/times, multi-line strings,
//! dotted keys, arrays of tables, nested arrays. Duplicate keys and tables
//! are errors, as in TOML.
//!
//! Table names are stored as their decoded segments joined with '.', so the
//! top-level table is "" and `[tunnel.sub]` is "tunnel.sub".

const std = @import("std");
const Allocator = std.mem.Allocator;

pub const Value = union(enum) {
    string: []const u8,
    integer: i64,
    boolean: bool,
    array: []const Value,
};

/// Filled in by `parseDiag` when parsing fails. `message` is a static string.
pub const Diagnostic = struct {
    line: usize = 0,
    message: []const u8 = "",
};

pub const ParseError = error{ InvalidToml, OutOfMemory };
/// `InvalidValue`: nested array, invalid UTF-8 or empty table name segment.
pub const EditError = ParseError || error{InvalidValue};

/// One `key = value` statement. All offsets are byte offsets into `Document.text`.
pub const Entry = struct {
    table: []const u8,
    key: []const u8,
    value: Value,
    /// Start of the line holding the key (including indentation).
    line_start: usize,
    value_start: usize,
    value_end: usize,
    /// Just past the newline that ends the entry (or the end of the text).
    line_end: usize,
};

pub const Table = struct {
    name: []const u8,
    /// Start of the header line (for the top-level table: after the BOM).
    header_start: usize,
    /// Just past the header line's newline.
    header_end: usize,
    /// `line_end` of the table's last entry, null when the table has none.
    entries_end: ?usize = null,
};

const bom = "\xEF\xBB\xBF";

pub const Document = struct {
    arena: std.heap.ArenaAllocator,
    /// The full original text, BOM included.
    text: []const u8,
    entries: []const Entry,
    /// tables[0] is always the top-level table "".
    tables: []const Table,

    pub fn parse(gpa: Allocator, text: []const u8) ParseError!Document {
        return parseDiag(gpa, text, null);
    }

    pub fn parseDiag(gpa: Allocator, text: []const u8, diag: ?*Diagnostic) ParseError!Document {
        var arena = std.heap.ArenaAllocator.init(gpa);
        errdefer arena.deinit();
        const a = arena.allocator();
        const owned = try a.dupe(u8, text);
        var p: Parser = .{ .text = owned, .arena = a, .diag = diag };
        try p.run();
        return .{ .arena = arena, .text = owned, .entries = p.entries.items, .tables = p.tables.items };
    }

    pub fn deinit(self: *Document) void {
        self.arena.deinit();
        self.* = undefined;
    }

    /// The current text. Valid until the next edit or `deinit`.
    pub fn render(self: *const Document) []const u8 {
        return self.text;
    }

    pub fn toOwnedText(self: *const Document, gpa: Allocator) Allocator.Error![]u8 {
        return gpa.dupe(u8, self.text);
    }

    pub fn findEntry(self: *const Document, table: []const u8, key: []const u8) ?*const Entry {
        for (self.entries) |*e| {
            if (std.mem.eql(u8, e.table, table) and std.mem.eql(u8, e.key, key)) return e;
        }
        return null;
    }

    pub fn findTable(self: *const Document, name: []const u8) ?*const Table {
        for (self.tables) |*t| {
            if (std.mem.eql(u8, t.name, name)) return t;
        }
        return null;
    }

    /// Returned slices point into the document and are valid until the next edit.
    pub fn get(self: *const Document, table: []const u8, key: []const u8) ?Value {
        return if (self.findEntry(table, key)) |e| e.value else null;
    }

    pub fn getString(self: *const Document, table: []const u8, key: []const u8) ?[]const u8 {
        const v = self.get(table, key) orelse return null;
        return if (v == .string) v.string else null;
    }

    pub fn getInt(self: *const Document, table: []const u8, key: []const u8) ?i64 {
        const v = self.get(table, key) orelse return null;
        return if (v == .integer) v.integer else null;
    }

    pub fn getBool(self: *const Document, table: []const u8, key: []const u8) ?bool {
        const v = self.get(table, key) orelse return null;
        return if (v == .boolean) v.boolean else null;
    }

    /// Returns null when the key is missing or not an array of strings.
    /// The outer slice is owned by the caller; the strings point into the document.
    pub fn getStringArray(self: *const Document, gpa: Allocator, table: []const u8, key: []const u8) Allocator.Error!?[]const []const u8 {
        const v = self.get(table, key) orelse return null;
        if (v != .array) return null;
        for (v.array) |item| if (item != .string) return null;
        const out = try gpa.alloc([]const u8, v.array.len);
        for (v.array, out) |item, *s| s.* = item.string;
        return out;
    }

    fn newline(self: *const Document) []const u8 {
        const i = std.mem.indexOfScalar(u8, self.text, '\n') orelse return "\n";
        return if (i > 0 and self.text[i - 1] == '\r') "\r\n" else "\n";
    }

    /// Sets `table.key` to `value`. An existing value is replaced in place (only
    /// its byte span changes). A missing key is appended after the table's last
    /// entry, with `comment` (if any) as `# ...` line(s) above it. A missing
    /// table is appended at the end of the file after a blank line.
    pub fn set(self: *Document, table: []const u8, key: []const u8, value: Value, comment: ?[]const u8) EditError!void {
        try checkValue(value);
        if (!std.unicode.utf8ValidateSlice(key) or !std.unicode.utf8ValidateSlice(table)) return error.InvalidValue;
        const gpa = self.arena.child_allocator;
        const nl = self.newline();
        const text = self.text;
        const start = bomLen(text);
        var out: std.ArrayList(u8) = .empty;
        defer out.deinit(gpa);

        if (self.findEntry(table, key)) |e| {
            try out.appendSlice(gpa, text[0..e.value_start]);
            try writeValue(&out, gpa, value, e.value_start - lineStartOf(text, e.value_start), nl);
            try out.appendSlice(gpa, text[e.value_end..]);
        } else if (self.findTable(table)) |t| {
            var at: usize = undefined;
            var blank_after = false;
            if (t.entries_end) |end| {
                at = end;
            } else if (t.name.len > 0) {
                at = t.header_end;
            } else if (self.tables.len > 1) {
                // Empty top level: go above the first header and its comment block.
                at = commentBlockStart(text, self.tables[1].header_start, start);
                blank_after = true;
            } else {
                at = text.len;
            }
            try out.appendSlice(gpa, text[0..at]);
            if (at == text.len and at > start and text[at - 1] != '\n') try out.appendSlice(gpa, nl);
            try writeEntry(&out, gpa, key, value, comment, nl);
            if (blank_after) try out.appendSlice(gpa, nl);
            try out.appendSlice(gpa, text[at..]);
        } else {
            try out.appendSlice(gpa, text);
            if (text.len > start) {
                if (text[text.len - 1] != '\n') try out.appendSlice(gpa, nl);
                const s = out.items;
                if (!std.mem.endsWith(u8, s, "\n\n") and !std.mem.endsWith(u8, s, "\n\r\n")) try out.appendSlice(gpa, nl);
            }
            try out.append(gpa, '[');
            var it = std.mem.splitScalar(u8, table, '.');
            var first = true;
            while (it.next()) |seg| {
                if (seg.len == 0) return error.InvalidValue;
                if (!first) try out.append(gpa, '.');
                first = false;
                try writeKey(&out, gpa, seg);
            }
            try out.append(gpa, ']');
            try out.appendSlice(gpa, nl);
            try writeEntry(&out, gpa, key, value, comment, nl);
        }
        try self.replaceText(out.items);
    }

    /// Removes the entry's whole line(s). Comments above it are kept.
    /// Returns false when the key does not exist.
    pub fn remove(self: *Document, table: []const u8, key: []const u8) EditError!bool {
        const e = self.findEntry(table, key) orelse return false;
        const gpa = self.arena.child_allocator;
        const new = try std.mem.concat(gpa, u8, &.{ self.text[0..e.line_start], self.text[e.line_end..] });
        defer gpa.free(new);
        try self.replaceText(new);
        return true;
    }

    fn replaceText(self: *Document, new: []const u8) ParseError!void {
        const doc = try Document.parse(self.arena.child_allocator, new);
        self.deinit();
        self.* = doc;
    }
};

// ---------------------------------------------------------------- parser

const Parser = struct {
    text: []const u8,
    pos: usize = 0,
    arena: Allocator,
    diag: ?*Diagnostic,
    entries: std.ArrayList(Entry) = .empty,
    tables: std.ArrayList(Table) = .empty,

    fn fail(p: *Parser, at: usize, msg: []const u8) ParseError {
        if (p.diag) |d| d.* = .{ .line = lineOf(p.text, at), .message = msg };
        return error.InvalidToml;
    }

    fn peek(p: *const Parser) ?u8 {
        return if (p.pos < p.text.len) p.text[p.pos] else null;
    }

    fn skipWs(p: *Parser) void {
        while (p.pos < p.text.len and (p.text[p.pos] == ' ' or p.text[p.pos] == '\t')) p.pos += 1;
    }

    fn skipComment(p: *Parser) void {
        while (p.pos < p.text.len and p.text[p.pos] != '\n' and p.text[p.pos] != '\r') p.pos += 1;
    }

    /// Skips trailing spaces and an optional comment, then consumes the newline.
    fn endLine(p: *Parser, msg: []const u8) ParseError!void {
        p.skipWs();
        if (p.peek() == '#') p.skipComment();
        const c = p.peek() orelse return;
        if (c == '\n') {
            p.pos += 1;
        } else if (c == '\r' and p.pos + 1 < p.text.len and p.text[p.pos + 1] == '\n') {
            p.pos += 2;
        } else return p.fail(p.pos, msg);
    }

    fn run(p: *Parser) ParseError!void {
        // Validate UTF-8 line by line so the error can name the line.
        var line_start: usize = 0;
        while (line_start <= p.text.len) {
            const end = std.mem.indexOfScalarPos(u8, p.text, line_start, '\n') orelse p.text.len;
            if (!std.unicode.utf8ValidateSlice(p.text[line_start..end])) return p.fail(line_start, "invalid UTF-8");
            line_start = end + 1;
        }

        if (std.mem.startsWith(u8, p.text, bom)) p.pos = bom.len;
        try p.tables.append(p.arena, .{ .name = "", .header_start = p.pos, .header_end = p.pos });
        var cur: usize = 0;
        while (p.pos < p.text.len) {
            const start = p.pos;
            p.skipWs();
            const c = p.peek() orelse break;
            switch (c) {
                '#', '\n', '\r' => try p.endLine("unexpected carriage return"),
                '[' => {
                    try p.header(start);
                    cur = p.tables.items.len - 1;
                },
                else => try p.entry(start, cur),
            }
        }
    }

    fn header(p: *Parser, line_start: usize) ParseError!void {
        p.pos += 1;
        if (p.peek() == '[') return p.fail(p.pos, "arrays of tables ([[...]]) are not supported");
        var name: std.ArrayList(u8) = .empty;
        while (true) {
            p.skipWs();
            try name.appendSlice(p.arena, try p.key());
            p.skipWs();
            const c = p.peek() orelse 0;
            if (c == '.') {
                p.pos += 1;
                try name.append(p.arena, '.');
            } else if (c == ']') {
                p.pos += 1;
                break;
            } else return p.fail(p.pos, "expected ']' to close the table header");
        }
        try p.endLine("expected end of line after the table header");
        for (p.tables.items[1..]) |t| {
            if (std.mem.eql(u8, t.name, name.items)) return p.fail(line_start, "table defined twice");
        }
        try p.tables.append(p.arena, .{ .name = name.items, .header_start = line_start, .header_end = p.pos });
    }

    fn entry(p: *Parser, line_start: usize, cur: usize) ParseError!void {
        const k = try p.key();
        p.skipWs();
        if (p.peek() == '.') return p.fail(p.pos, "dotted keys are not supported");
        if (p.peek() != '=') return p.fail(p.pos, "expected '=' after the key");
        p.pos += 1;
        p.skipWs();
        const value_start = p.pos;
        const v = try p.value(false);
        const value_end = p.pos;
        try p.endLine("expected end of line after the value");

        const table = &p.tables.items[cur];
        for (p.entries.items) |e| {
            if (std.mem.eql(u8, e.table, table.name) and std.mem.eql(u8, e.key, k)) return p.fail(line_start, "duplicate key");
        }
        try p.entries.append(p.arena, .{
            .table = table.name,
            .key = k,
            .value = v,
            .line_start = line_start,
            .value_start = value_start,
            .value_end = value_end,
            .line_end = p.pos,
        });
        table.entries_end = p.pos;
    }

    fn key(p: *Parser) ParseError![]const u8 {
        const c = p.peek() orelse 0;
        if (c == '"') return p.basicString();
        if (c == '\'') return p.literalString();
        const start = p.pos;
        while (p.pos < p.text.len and isBare(p.text[p.pos])) p.pos += 1;
        if (p.pos == start) return p.fail(p.pos, "expected a key");
        return p.text[start..p.pos];
    }

    fn value(p: *Parser, in_array: bool) ParseError!Value {
        const missing = if (in_array) "expected a value in the array" else "expected a value after '='";
        const c = p.peek() orelse return p.fail(p.pos, missing);
        return switch (c) {
            '"' => .{ .string = try p.basicString() },
            '\'' => .{ .string = try p.literalString() },
            '[' => if (in_array) p.fail(p.pos, "nested arrays are not supported") else .{ .array = try p.array() },
            '{' => p.fail(p.pos, "inline tables are not supported"),
            '+', '-', '0'...'9' => .{ .integer = try p.integer() },
            't', 'f' => blk: {
                const rest = p.text[p.pos..];
                inline for (.{ "true", "false" }) |word| {
                    if (std.mem.startsWith(u8, rest, word) and (rest.len == word.len or !isBare(rest[word.len]))) {
                        p.pos += word.len;
                        break :blk .{ .boolean = word.len == 4 };
                    }
                }
                break :blk p.fail(p.pos, missing);
            },
            else => p.fail(p.pos, missing),
        };
    }

    fn integer(p: *Parser) ParseError!i64 {
        const start = p.pos;
        while (p.pos < p.text.len) : (p.pos += 1) {
            switch (p.text[p.pos]) {
                '0'...'9', 'a'...'z', 'A'...'Z', '_', '+', '-', '.', ':' => {},
                else => break,
            }
        }
        const tok = p.text[start..p.pos];
        const body = if (tok[0] == '+' or tok[0] == '-') tok[1..] else tok;
        if (body.len >= 2 and body[0] == '0' and std.mem.indexOfScalar(u8, "xob", body[1]) != null)
            return p.fail(start, "only decimal integers are supported");
        if (std.mem.indexOfAny(u8, body, ".eE") != null or std.mem.eql(u8, body, "inf") or std.mem.eql(u8, body, "nan"))
            return p.fail(start, "floats are not supported");
        if (std.mem.indexOfAny(u8, body, ":-T") != null) return p.fail(start, "dates and times are not supported");
        if (body.len == 0) return p.fail(start, "invalid integer");
        if (body[0] == '0' and body.len > 1) return p.fail(start, "leading zeros are not allowed");

        // Digits with single underscores strictly between them.
        var buf: [24]u8 = undefined;
        var n: usize = 0;
        if (tok[0] == '-') {
            buf[0] = '-';
            n = 1;
        }
        for (body, 0..) |c, i| {
            if (c == '_') {
                const ok = i > 0 and i + 1 < body.len and std.ascii.isDigit(body[i - 1]) and std.ascii.isDigit(body[i + 1]);
                if (!ok) return p.fail(start, "invalid integer");
                continue;
            }
            if (!std.ascii.isDigit(c)) return p.fail(start, "invalid integer");
            if (n == buf.len) return p.fail(start, "integer out of range");
            buf[n] = c;
            n += 1;
        }
        return std.fmt.parseInt(i64, buf[0..n], 10) catch p.fail(start, "integer out of range");
    }

    fn array(p: *Parser) ParseError![]const Value {
        const open = p.pos;
        p.pos += 1;
        var items: std.ArrayList(Value) = .empty;
        while (true) {
            p.skipArrayFill();
            const c = p.peek() orelse return p.fail(open, "unterminated array");
            if (c == ']') {
                p.pos += 1;
                break;
            }
            try items.append(p.arena, try p.value(true));
            p.skipArrayFill();
            const d = p.peek() orelse return p.fail(open, "unterminated array");
            if (d == ',') {
                p.pos += 1;
            } else if (d == ']') {
                p.pos += 1;
                break;
            } else return p.fail(p.pos, "expected ',' or ']' in the array");
        }
        return items.items;
    }

    /// Whitespace, newlines and comments allowed between array items.
    fn skipArrayFill(p: *Parser) void {
        while (true) {
            p.skipWs();
            const c = p.peek() orelse return;
            if (c == '#') {
                p.skipComment();
            } else if (c == '\n') {
                p.pos += 1;
            } else if (c == '\r' and p.pos + 1 < p.text.len and p.text[p.pos + 1] == '\n') {
                p.pos += 2;
            } else return;
        }
    }

    fn basicString(p: *Parser) ParseError![]const u8 {
        const open = p.pos;
        if (std.mem.startsWith(u8, p.text[p.pos..], "\"\"\"")) return p.fail(open, "multi-line strings are not supported");
        p.pos += 1;
        var out: std.ArrayList(u8) = .empty;
        while (true) {
            const c = p.peek() orelse return p.fail(open, "unterminated string");
            switch (c) {
                '"' => {
                    p.pos += 1;
                    return out.items;
                },
                '\n', '\r' => return p.fail(open, "unterminated string"),
                '\\' => try p.escape(&out),
                else => {
                    if (isControl(c)) return p.fail(p.pos, "control characters in strings must be escaped");
                    try out.append(p.arena, c);
                    p.pos += 1;
                },
            }
        }
    }

    fn escape(p: *Parser, out: *std.ArrayList(u8)) ParseError!void {
        const at = p.pos;
        p.pos += 1;
        const e = p.peek() orelse return p.fail(at, "invalid escape sequence");
        p.pos += 1;
        const simple: ?u8 = switch (e) {
            'b' => 8,
            't' => '\t',
            'n' => '\n',
            'f' => 12,
            'r' => '\r',
            '"' => '"',
            '\\' => '\\',
            else => null,
        };
        if (simple) |s| return out.append(p.arena, s);
        const digits: usize = switch (e) {
            'u' => 4,
            'U' => 8,
            else => return p.fail(at, "invalid escape sequence"),
        };
        if (p.pos + digits > p.text.len) return p.fail(at, "invalid Unicode escape");
        const hex = p.text[p.pos..][0..digits];
        for (hex) |h| if (!std.ascii.isHex(h)) return p.fail(at, "invalid Unicode escape");
        const cp = std.fmt.parseInt(u32, hex, 16) catch unreachable;
        if (cp > 0x10FFFF or (cp >= 0xD800 and cp <= 0xDFFF)) return p.fail(at, "invalid Unicode escape");
        var buf: [4]u8 = undefined;
        const len = std.unicode.utf8Encode(@intCast(cp), &buf) catch unreachable;
        try out.appendSlice(p.arena, buf[0..len]);
        p.pos += digits;
    }

    fn literalString(p: *Parser) ParseError![]const u8 {
        const open = p.pos;
        if (std.mem.startsWith(u8, p.text[p.pos..], "'''")) return p.fail(open, "multi-line strings are not supported");
        p.pos += 1;
        const start = p.pos;
        while (true) {
            const c = p.peek() orelse return p.fail(open, "unterminated string");
            if (c == '\'') {
                p.pos += 1;
                return p.text[start .. p.pos - 1];
            }
            if (c == '\n' or c == '\r') return p.fail(open, "unterminated string");
            if (isControl(c)) return p.fail(p.pos, "control characters are not allowed in literal strings");
            p.pos += 1;
        }
    }
};

// ---------------------------------------------------------------- helpers

fn isBare(c: u8) bool {
    return std.ascii.isAlphanumeric(c) or c == '_' or c == '-';
}

fn isControl(c: u8) bool {
    return (c < 0x20 and c != '\t') or c == 0x7F;
}

fn bomLen(text: []const u8) usize {
    return if (std.mem.startsWith(u8, text, bom)) bom.len else 0;
}

fn lineOf(text: []const u8, at: usize) usize {
    return 1 + std.mem.count(u8, text[0..@min(at, text.len)], "\n");
}

fn lineStartOf(text: []const u8, pos: usize) usize {
    return if (std.mem.lastIndexOfScalar(u8, text[0..pos], '\n')) |i| i + 1 else 0;
}

/// Start of the run of `#` comment lines directly above `pos` (not crossing `min`).
fn commentBlockStart(text: []const u8, pos: usize, min: usize) usize {
    var at = pos;
    while (at > min) {
        const ls = @max(lineStartOf(text, at - 1), min);
        const line = std.mem.trim(u8, text[ls..at], " \t\r\n");
        if (line.len == 0 or line[0] != '#') break;
        at = ls;
    }
    return at;
}

fn checkValue(v: Value) error{InvalidValue}!void {
    switch (v) {
        .string => |s| if (!std.unicode.utf8ValidateSlice(s)) return error.InvalidValue,
        .integer, .boolean => {},
        .array => |items| for (items) |item| {
            if (item == .array) return error.InvalidValue;
            try checkValue(item);
        },
    }
}

fn writeKey(out: *std.ArrayList(u8), gpa: Allocator, k: []const u8) Allocator.Error!void {
    const bare = k.len > 0 and for (k) |c| {
        if (!isBare(c)) break false;
    } else true;
    if (bare) return out.appendSlice(gpa, k);
    try writeBasicString(out, gpa, k);
}

/// Literal '...' when possible (readable Windows paths), else basic "..." with escapes.
fn writeString(out: *std.ArrayList(u8), gpa: Allocator, s: []const u8) Allocator.Error!void {
    const literal_ok = for (s) |c| {
        if (c == '\'' or isControl(c)) break false;
    } else true;
    if (!literal_ok) return writeBasicString(out, gpa, s);
    try out.append(gpa, '\'');
    try out.appendSlice(gpa, s);
    try out.append(gpa, '\'');
}

fn writeBasicString(out: *std.ArrayList(u8), gpa: Allocator, s: []const u8) Allocator.Error!void {
    try out.append(gpa, '"');
    for (s) |c| switch (c) {
        '"' => try out.appendSlice(gpa, "\\\""),
        '\\' => try out.appendSlice(gpa, "\\\\"),
        '\n' => try out.appendSlice(gpa, "\\n"),
        '\t' => try out.appendSlice(gpa, "\\t"),
        '\r' => try out.appendSlice(gpa, "\\r"),
        8 => try out.appendSlice(gpa, "\\b"),
        12 => try out.appendSlice(gpa, "\\f"),
        else => if (isControl(c)) try out.print(gpa, "\\u{X:0>4}", .{c}) else try out.append(gpa, c),
    };
    try out.append(gpa, '"');
}

/// `column` is where the value starts on its line; arrays that would reach
/// 80 columns are written one item per line.
fn writeValue(out: *std.ArrayList(u8), gpa: Allocator, v: Value, column: usize, nl: []const u8) Allocator.Error!void {
    switch (v) {
        .string => |s| try writeString(out, gpa, s),
        .integer => |n| try out.print(gpa, "{d}", .{n}),
        .boolean => |b| try out.appendSlice(gpa, if (b) "true" else "false"),
        .array => |items| {
            const start = out.items.len;
            try out.append(gpa, '[');
            for (items, 0..) |item, i| {
                if (i > 0) try out.appendSlice(gpa, ", ");
                try writeValue(out, gpa, item, 0, nl);
            }
            try out.append(gpa, ']');
            if (column + out.items.len - start < 80) return;
            out.shrinkRetainingCapacity(start);
            try out.append(gpa, '[');
            try out.appendSlice(gpa, nl);
            for (items) |item| {
                try out.appendSlice(gpa, "    ");
                try writeValue(out, gpa, item, 0, nl);
                try out.append(gpa, ',');
                try out.appendSlice(gpa, nl);
            }
            try out.append(gpa, ']');
        },
    }
}

fn writeEntry(out: *std.ArrayList(u8), gpa: Allocator, k: []const u8, v: Value, comment: ?[]const u8, nl: []const u8) Allocator.Error!void {
    if (comment) |c| {
        var it = std.mem.splitScalar(u8, c, '\n');
        while (it.next()) |line| {
            try out.appendSlice(gpa, "# ");
            try out.appendSlice(gpa, std.mem.trimRight(u8, line, "\r"));
            try out.appendSlice(gpa, nl);
        }
    }
    const line_start = out.items.len;
    try writeKey(out, gpa, k);
    try out.appendSlice(gpa, " = ");
    try writeValue(out, gpa, v, out.items.len - line_start, nl);
    try out.appendSlice(gpa, nl);
}

// ---------------------------------------------------------------- tests

const testing = std.testing;

const sample =
    \\# DevSpace settings. Zażółć gęślą jaźń.
    \\port = 7676                    # local MCP server
    \\roots = ['C:\Users\me']        # folders; the first is the default
    \\language = 'auto'
    \\
    \\[access]
    \\mode = 'full'   # full | roots | off
    \\remote = true
    \\
    \\# Tunnel settings (komentarz po polsku: łódź)
    \\[tunnel]
    \\provider = "auto"
    \\ngrok_domain = ''
    \\extra = [
    \\    'a', # first
    \\    "b",
    \\]
    \\
;

fn toCrlf(s: []const u8) ![]u8 {
    return std.mem.replaceOwned(u8, testing.allocator, s, "\n", "\r\n");
}

/// Parses `src`, applies `edit`, and checks the result equals `src` with
/// `needle` replaced by `replacement` (i.e. nothing else changed).
fn expectEdit(src: []const u8, needle: []const u8, replacement: []const u8, comptime edit: fn (*Document) anyerror!void) !void {
    var doc = try Document.parse(testing.allocator, src);
    defer doc.deinit();
    try edit(&doc);
    const expected = try std.mem.replaceOwned(u8, testing.allocator, src, needle, replacement);
    defer testing.allocator.free(expected);
    try testing.expectEqualStrings(expected, doc.render());
}

test "parse and render without edits is byte-identical (LF, CRLF, BOM)" {
    const crlf = try toCrlf(sample);
    defer testing.allocator.free(crlf);
    const with_bom = try std.mem.concat(testing.allocator, u8, &.{ bom, crlf });
    defer testing.allocator.free(with_bom);
    for ([_][]const u8{ sample, crlf, with_bom, "", "a = 1", bom }) |src| {
        var doc = try Document.parse(testing.allocator, src);
        defer doc.deinit();
        try testing.expectEqualStrings(src, doc.render());
    }
}

test "lookup and typed helpers" {
    var doc = try Document.parse(testing.allocator, sample);
    defer doc.deinit();
    try testing.expectEqual(@as(?i64, 7676), doc.getInt("", "port"));
    try testing.expectEqualStrings("auto", doc.getString("", "language").?);
    try testing.expectEqualStrings("full", doc.getString("access", "mode").?);
    try testing.expectEqual(@as(?bool, true), doc.getBool("access", "remote"));
    try testing.expectEqualStrings("auto", doc.getString("tunnel", "provider").?);
    try testing.expectEqualStrings("", doc.getString("tunnel", "ngrok_domain").?);
    try testing.expect(doc.get("tunnel", "missing") == null);
    try testing.expect(doc.getInt("access", "mode") == null);

    const extra = (try doc.getStringArray(testing.allocator, "tunnel", "extra")).?;
    defer testing.allocator.free(extra);
    try testing.expectEqual(@as(usize, 2), extra.len);
    try testing.expectEqualStrings("b", extra[1]);
    const roots = (try doc.getStringArray(testing.allocator, "", "roots")).?;
    defer testing.allocator.free(roots);
    try testing.expectEqualStrings("C:\\Users\\me", roots[0]);
}

test "values: integers, escapes, quoted keys, sub-tables, Polish text" {
    const src =
        \\a = -1_000
        \\b = +5
        \\c = 0
        \\d = 9223372036854775807
        \\e = -9223372036854775808
        \\s = "tab\there \u0105 \U0001F600 \"q\" \\"
        \\"quoted key" = 'Zażółć'
        \\arr = [ 1, true , 'x', ]
        \\[a."b c".d]
        \\k = 'v'
        \\
    ;
    var doc = try Document.parse(testing.allocator, src);
    defer doc.deinit();
    try testing.expectEqual(@as(?i64, -1000), doc.getInt("", "a"));
    try testing.expectEqual(@as(?i64, 5), doc.getInt("", "b"));
    try testing.expectEqual(@as(?i64, 0), doc.getInt("", "c"));
    try testing.expectEqual(@as(?i64, std.math.maxInt(i64)), doc.getInt("", "d"));
    try testing.expectEqual(@as(?i64, std.math.minInt(i64)), doc.getInt("", "e"));
    try testing.expectEqualStrings("tab\there ą 😀 \"q\" \\", doc.getString("", "s").?);
    try testing.expectEqualStrings("Zażółć", doc.getString("", "quoted key").?);
    const arr = doc.get("", "arr").?.array;
    try testing.expectEqual(@as(usize, 3), arr.len);
    try testing.expect(arr[1].boolean);
    try testing.expectEqualStrings("v", doc.getString("a.b c.d", "k").?);
}

test "set existing value changes only its span" {
    try expectEdit(sample, "ngrok_domain = ''", "ngrok_domain = 'name.ngrok-free.dev'", struct {
        fn f(d: *Document) !void {
            try d.set("tunnel", "ngrok_domain", .{ .string = "name.ngrok-free.dev" }, "ignored for existing keys");
        }
    }.f);
    // Trailing comment and its alignment are kept.
    try expectEdit(sample, "port = 7676 ", "port = 8080 ", struct {
        fn f(d: *Document) !void {
            try d.set("", "port", .{ .integer = 8080 }, null);
        }
    }.f);
    // A multi-line array is replaced by a short one-line array.
    try expectEdit(sample, "extra = [\n    'a', # first\n    \"b\",\n]", "extra = ['z', 'ł']", struct {
        fn f(d: *Document) !void {
            try d.set("tunnel", "extra", .{ .array = &.{ .{ .string = "z" }, .{ .string = "ł" } } }, null);
        }
    }.f);
}

test "set existing value keeps CRLF and BOM" {
    const crlf = try toCrlf(sample);
    defer testing.allocator.free(crlf);
    const src = try std.mem.concat(testing.allocator, u8, &.{ bom, crlf });
    defer testing.allocator.free(src);
    try expectEdit(src, "remote = true", "remote = false", struct {
        fn f(d: *Document) !void {
            try d.set("access", "remote", .{ .boolean = false }, null);
        }
    }.f);
    // Appending a key uses the file's CRLF style.
    try expectEdit(src, "remote = true\r\n", "remote = true\r\n# seconds\r\ntimeout = 30\r\n", struct {
        fn f(d: *Document) !void {
            try d.set("access", "timeout", .{ .integer = 30 }, "seconds");
        }
    }.f);
}

test "append keys to existing tables" {
    // After the table's last entry, before the blank line and the next table's comment.
    try expectEdit(sample, "remote = true\n", "remote = true\n# seconds\ntimeout = 30\n", struct {
        fn f(d: *Document) !void {
            try d.set("access", "timeout", .{ .integer = 30 }, "seconds");
        }
    }.f);
    try expectEdit(sample, "language = 'auto'\n", "language = 'auto'\nverbose = true\n", struct {
        fn f(d: *Document) !void {
            try d.set("", "verbose", .{ .boolean = true }, null);
        }
    }.f);
    // Table without entries: right after its header. File without final newline.
    var doc = try Document.parse(testing.allocator, "[a]\n# about b\n[b]\n\n[c]");
    defer doc.deinit();
    try doc.set("a", "x", .{ .integer = 1 }, null);
    try doc.set("c", "y", .{ .integer = 2 }, null);
    try doc.set("", "top", .{ .string = "t" }, "line one\nline two");
    try testing.expectEqualStrings(
        "# line one\n# line two\ntop = 't'\n\n[a]\nx = 1\n# about b\n[b]\n\n[c]\ny = 2\n",
        doc.render(),
    );
}

test "append missing tables at the end" {
    try expectEdit(sample, "    \"b\",\n]\n", "    \"b\",\n]\n\n[logs]\n# log level\nlevel = 'info'\n", struct {
        fn f(d: *Document) !void {
            try d.set("logs", "level", .{ .string = "info" }, "log level");
        }
    }.f);
    var doc = try Document.parse(testing.allocator, "a = 1");
    defer doc.deinit();
    try doc.set("x.my table", "k", .{ .boolean = false }, null);
    try doc.set("x.my table", "n", .{ .integer = -3 }, null);
    try testing.expectEqualStrings("a = 1\n\n[x.\"my table\"]\nk = false\nn = -3\n", doc.render());
    try testing.expectEqual(@as(?i64, -3), doc.getInt("x.my table", "n"));

    var empty = try Document.parse(testing.allocator, "");
    defer empty.deinit();
    try empty.set("t", "k", .{ .integer = 1 }, null);
    try testing.expectEqualStrings("[t]\nk = 1\n", empty.render());
}

test "remove entries" {
    try expectEdit(sample, "mode = 'full'   # full | roots | off\n", "", struct {
        fn f(d: *Document) !void {
            try testing.expect(try d.remove("access", "mode"));
        }
    }.f);
    try expectEdit(sample, "extra = [\n    'a', # first\n    \"b\",\n]\n", "", struct {
        fn f(d: *Document) !void {
            try testing.expect(try d.remove("tunnel", "extra"));
            try testing.expect(!try d.remove("tunnel", "extra"));
            try testing.expect(!try d.remove("nope", "x"));
        }
    }.f);
}

test "string quoting: Windows paths and special characters" {
    var doc = try Document.parse(testing.allocator, "a = 1\nb = 2\nc = 3\n");
    defer doc.deinit();
    try doc.set("", "a", .{ .string = "D:\\Projekty" }, null);
    try doc.set("", "b", .{ .string = "D:\\Projekty\\a'b" }, null);
    try doc.set("", "c", .{ .string = "line\nnext\t\x01 \"q\" ż" }, null);
    try testing.expectEqualStrings(
        "a = 'D:\\Projekty'\nb = \"D:\\\\Projekty\\\\a'b\"\nc = \"line\\nnext\\t\\u0001 \\\"q\\\" ż\"\n",
        doc.render(),
    );
    try testing.expectEqualStrings("D:\\Projekty\\a'b", doc.getString("", "b").?);
    try testing.expectEqualStrings("line\nnext\t\x01 \"q\" ż", doc.getString("", "c").?);
    try testing.expectError(error.InvalidValue, doc.set("", "a", .{ .string = "\xff" }, null));
    try testing.expectError(error.InvalidValue, doc.set("", "a", .{ .array = &.{.{ .array = &.{} }} }, null));
}

test "long arrays are written one item per line" {
    const path: Value = .{ .string = "C:\\Users\\someone\\Projects\\folder" };
    var doc = try Document.parse(testing.allocator, "roots = []\r\n");
    defer doc.deinit();
    try doc.set("", "roots", .{ .array = &.{ path, path, path } }, null);
    const p = "    'C:\\Users\\someone\\Projects\\folder',\r\n";
    try testing.expectEqualStrings("roots = [\r\n" ++ p ++ p ++ p ++ "]\r\n", doc.render());
    const back = (try doc.getStringArray(testing.allocator, "", "roots")).?;
    defer testing.allocator.free(back);
    try testing.expectEqual(@as(usize, 3), back.len);
}

test "errors name the line" {
    const cases = [_]struct { []const u8, usize, []const u8 }{
        .{ "a = \n", 1, "expected a value after '='" },
        .{ "a = hello\n", 1, "expected a value after '='" },
        .{ "x = 1\r\ny = {}\r\n", 2, "inline tables are not supported" },
        .{ "pi = 3.14\n", 1, "floats are not supported" },
        .{ "d = 1979-05-27\n", 1, "dates and times are not supported" },
        .{ "h = 0xFF\n", 1, "only decimal integers are supported" },
        .{ "z = 012\n", 1, "leading zeros are not allowed" },
        .{ "u = 1__0\n", 1, "invalid integer" },
        .{ "n = 9223372036854775808\n", 1, "integer out of range" },
        .{ "s = \"\"\"x\"\"\"\n", 1, "multi-line strings are not supported" },
        .{ "a.b = 1\n", 1, "dotted keys are not supported" },
        .{ "a = 1\n# c\na = 2\n", 3, "duplicate key" },
        .{ "[[t]]\n", 1, "arrays of tables ([[...]]) are not supported" },
        .{ "[t]\n[t]\n", 2, "table defined twice" },
        .{ "[t\n", 1, "expected ']' to close the table header" },
        .{ "a = [1, [2]]\n", 1, "nested arrays are not supported" },
        .{ "a = 'x\n", 1, "unterminated string" },
        .{ "a = 1 b\n", 1, "expected end of line after the value" },
        .{ "a = [\n1,\n2\n", 1, "unterminated array" },
        .{ "a = [1 2]\n", 1, "expected ',' or ']' in the array" },
        .{ "a = \"\\q\"\n", 1, "invalid escape sequence" },
        .{ "a = \"\\uD800\"\n", 1, "invalid Unicode escape" },
        .{ "\n\n# x\n\n\n\nkey\n", 7, "expected '=' after the key" },
        .{ "= 1\n", 1, "expected a key" },
        .{ "a = 'ok'\nb = '\xff'\n", 2, "invalid UTF-8" },
    };
    for (cases) |c| {
        var diag: Diagnostic = .{};
        try testing.expectError(error.InvalidToml, Document.parseDiag(testing.allocator, c[0], &diag));
        testing.expectEqualStrings(c[2], diag.message) catch |err| {
            std.debug.print("input: {s}\n", .{c[0]});
            return err;
        };
        try testing.expectEqual(c[1], diag.line);
    }
}
