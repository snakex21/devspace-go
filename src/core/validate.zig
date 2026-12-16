//! JSON-schema validation of tool arguments, limited to the keywords the
//! tool schemas use (type, properties, required, additionalProperties, items).
//! Messages follow google/jsonschema-go as used by the Go MCP SDK, e.g.
//!   validating "arguments": validating root: required: missing properties: ["path"]

const std = @import("std");
const Value = std.json.Value;

/// Returns null when valid, otherwise the full error message.
pub fn validateArguments(a: std.mem.Allocator, schema: Value, args: Value) !?[]const u8 {
    if (try check(a, schema, args, "root")) |msg|
        return try std.fmt.allocPrint(a, "validating \"arguments\": {s}", .{msg});
    return null;
}

fn jsonType(v: Value) []const u8 {
    return switch (v) {
        .null => "null",
        .bool => "boolean",
        .integer => "integer",
        .float => |f| if (@floor(f) == f and @abs(f) < 9.007e15) "integer" else "number",
        .number_string => "number",
        .string => "string",
        .array => "array",
        .object => "object",
    };
}

fn typeMatches(want: []const u8, v: Value) bool {
    const have = jsonType(v);
    if (std.mem.eql(u8, want, have)) return true;
    return std.mem.eql(u8, want, "number") and std.mem.eql(u8, have, "integer");
}

/// Go's %v rendering of a decoded JSON value.
fn goValue(a: std.mem.Allocator, v: Value) ![]const u8 {
    return switch (v) {
        .null => "<nil>",
        .bool => |b| if (b) "true" else "false",
        .integer => |i| try std.fmt.allocPrint(a, "{d}", .{i}),
        .float => |f| try std.fmt.allocPrint(a, "{d}", .{f}),
        .number_string => |s| s,
        .string => |s| s,
        .array => |arr| blk: {
            var out: std.ArrayList(u8) = .empty;
            try out.append(a, '[');
            for (arr.items, 0..) |item, i| {
                if (i > 0) try out.append(a, ' ');
                try out.appendSlice(a, try goValue(a, item));
            }
            try out.append(a, ']');
            break :blk out.items;
        },
        .object => |obj| blk: {
            var keys: std.ArrayList([]const u8) = .empty;
            var it = obj.iterator();
            while (it.next()) |e| try keys.append(a, e.key_ptr.*);
            std.mem.sort([]const u8, keys.items, {}, struct {
                fn lt(_: void, x: []const u8, y: []const u8) bool {
                    return std.mem.lessThan(u8, x, y);
                }
            }.lt);
            var out: std.ArrayList(u8) = .empty;
            try out.appendSlice(a, "map[");
            for (keys.items, 0..) |k, i| {
                if (i > 0) try out.append(a, ' ');
                try out.print(a, "{s}:{s}", .{ k, try goValue(a, obj.get(k).?) });
            }
            try out.append(a, ']');
            break :blk out.items;
        },
    };
}

/// Go %q of a []string: ["a" "b"].
fn goQuotedList(a: std.mem.Allocator, items: []const []const u8) ![]const u8 {
    var out: std.ArrayList(u8) = .empty;
    try out.append(a, '[');
    for (items, 0..) |s, i| {
        if (i > 0) try out.append(a, ' ');
        try out.print(a, "{f}", .{std.json.fmt(s, .{})});
    }
    try out.append(a, ']');
    return out.items;
}

fn check(a: std.mem.Allocator, schema: Value, v: Value, path: []const u8) !?[]const u8 {
    const s = switch (schema) {
        .object => |o| o,
        else => return null,
    };
    if (s.get("type")) |t| {
        switch (t) {
            .string => |want| if (!typeMatches(want, v))
                return try std.fmt.allocPrint(a, "validating {s}: type: {s} has type \"{s}\", want \"{s}\"", .{ path, try goValue(a, v), jsonType(v), want }),
            .array => |wants| {
                var ok = false;
                var names: std.ArrayList(u8) = .empty;
                for (wants.items, 0..) |w, i| {
                    if (w != .string) continue;
                    if (typeMatches(w.string, v)) ok = true;
                    if (i > 0) try names.appendSlice(a, ", ");
                    try names.appendSlice(a, w.string);
                }
                if (!ok) return try std.fmt.allocPrint(a, "validating {s}: type: {s} has type \"{s}\", want one of \"{s}\"", .{ path, try goValue(a, v), jsonType(v), names.items });
            },
            else => {},
        }
    }
    switch (v) {
        .object => |obj| {
            if (s.get("properties")) |props| if (props == .object) {
                var it = props.object.iterator();
                while (it.next()) |e| {
                    const val = obj.get(e.key_ptr.*) orelse continue;
                    const sub = if (std.mem.eql(u8, path, "root"))
                        try std.fmt.allocPrint(a, "/properties/{s}", .{e.key_ptr.*})
                    else
                        try std.fmt.allocPrint(a, "{s}/properties/{s}", .{ path, e.key_ptr.* });
                    if (try check(a, e.value_ptr.*, val, sub)) |msg|
                        return try std.fmt.allocPrint(a, "validating {s}: {s}", .{ path, msg });
                }
            };
            if (s.get("required")) |req| if (req == .array) {
                var missing: std.ArrayList([]const u8) = .empty;
                for (req.array.items) |r| if (r == .string and obj.get(r.string) == null) try missing.append(a, r.string);
                if (missing.items.len > 0)
                    return try std.fmt.allocPrint(a, "validating {s}: required: missing properties: {s}", .{ path, try goQuotedList(a, missing.items) });
            };
            if (s.get("additionalProperties")) |ap| if (ap == .bool and !ap.bool) {
                var extra: std.ArrayList([]const u8) = .empty;
                const props: ?std.json.ObjectMap = if (s.get("properties")) |p| (if (p == .object) p.object else null) else null;
                var it = obj.iterator();
                while (it.next()) |e| {
                    if (props == null or props.?.get(e.key_ptr.*) == null) try extra.append(a, e.key_ptr.*);
                }
                if (extra.items.len > 0)
                    return try std.fmt.allocPrint(a, "validating {s}: unexpected additional properties {s}", .{ path, try goQuotedList(a, extra.items) });
            };
        },
        .array => |arr| if (s.get("items")) |items| {
            const sub = try std.fmt.allocPrint(a, "{s}/items", .{path});
            for (arr.items) |item| {
                if (try check(a, items, item, sub)) |msg|
                    return try std.fmt.allocPrint(a, "validating {s}: {s}", .{ path, msg });
            }
        },
        else => {},
    }
    return null;
}

test "messages match the Go SDK" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const schema = try std.json.parseFromSliceLeaky(Value, a,
        \\{"type":"object","properties":{"workspaceId":{"type":"string"},"path":{"type":"string"},"offset":{"type":"integer"},
        \\"edits":{"type":["null","array"],"items":{"type":"object","properties":{"oldText":{"type":"string"},"newText":{"type":"string"}},"required":["oldText","newText"],"additionalProperties":false}}},
        \\"required":["workspaceId","path"],"additionalProperties":false}
    , .{});
    const cases = [_][2][]const u8{
        .{ "{\"path\":\"x\"}", "validating \"arguments\": validating root: required: missing properties: [\"workspaceId\"]" },
        .{ "{\"workspaceId\":\"d\",\"path\":5}", "validating \"arguments\": validating root: validating /properties/path: type: 5 has type \"integer\", want \"string\"" },
        .{ "{\"workspaceId\":\"d\",\"path\":\"a\",\"extra\":1}", "validating \"arguments\": validating root: unexpected additional properties [\"extra\"]" },
        .{ "{\"workspaceId\":\"d\",\"path\":\"a\",\"offset\":1.5}", "validating \"arguments\": validating root: validating /properties/offset: type: 1.5 has type \"number\", want \"integer\"" },
        .{ "{\"workspaceId\":\"d\",\"path\":\"a\",\"offset\":\"x\"}", "validating \"arguments\": validating root: validating /properties/offset: type: x has type \"string\", want \"integer\"" },
        .{ "{\"workspaceId\":\"d\",\"path\":\"a\",\"edits\":[{\"oldText\":\"x\"}]}", "validating \"arguments\": validating root: validating /properties/edits: validating /properties/edits/items: required: missing properties: [\"newText\"]" },
        .{ "{\"workspaceId\":\"d\",\"path\":\"a\",\"edits\":\"no\"}", "validating \"arguments\": validating root: validating /properties/edits: type: no has type \"string\", want one of \"null, array\"" },
    };
    for (cases) |c| {
        const args = try std.json.parseFromSliceLeaky(Value, a, c[0], .{});
        const msg = (try validateArguments(a, schema, args)) orelse return error.TestExpectedError;
        try std.testing.expectEqualStrings(c[1], msg);
    }
    const ok = try std.json.parseFromSliceLeaky(Value, a, "{\"workspaceId\":\"d\",\"path\":\"a\",\"offset\":2}", .{});
    try std.testing.expect((try validateArguments(a, schema, ok)) == null);
}
