// Optional Windows x64 helper. No network code, private key, DF object,
// user-selected binary or script loader. Bind only the host's Lua 5.3 API.
const std = @import("std");
const W = std.os.windows;
const K = W.kernel32;
const Ed = std.crypto.sign.Ed25519;
const witness = @import("witness.zig");

const L = *opaque {};
const Fn = *const fn (L) callconv(.C) c_int;
const Text = [*:0]const u8;
var lua_type: *const fn (L, c_int) callconv(.C) c_int = undefined;
var string: *const fn (L, c_int, *usize) callconv(.C) ?[*]const u8 = undefined;
var pushnil: *const fn (L) callconv(.C) void = undefined;
var pushboolean: *const fn (L, c_int) callconv(.C) void = undefined;
var pushinteger: *const fn (L, i64) callconv(.C) void = undefined;
var pushstring: *const fn (L, Text) callconv(.C) Text = undefined;
var pushclosure: *const fn (L, Fn, c_int) callconv(.C) void = undefined;
var createtable: *const fn (L, c_int, c_int) callconv(.C) void = undefined;
var setfield: *const fn (L, c_int, Text) callconv(.C) void = undefined;

fn bytes(l: L, n: c_int) ?[]const u8 {
    // lua_tolstring also coerces numbers. Only real strings belong on the wire.
    if (lua_type(l, n) != 4) return null;
    var len: usize = 0;
    const p = string(l, n, &len) orelse return null;
    return p[0..len];
}

fn decode(comptime n: usize, s: []const u8) ?[n]u8 {
    if (s.len != n * 2) return null;
    for (s) |c| if (!std.ascii.isDigit(c) and (c < 'a' or c > 'f')) return null;
    var out: [n]u8 = undefined;
    _ = std.fmt.hexToBytes(&out, s) catch return null;
    return out;
}

fn validSignature(l: L) bool {
    const pubkey = decode(32, bytes(l, 1) orelse return false) orelse return false;
    const data = bytes(l, 2) orelse return false;
    const sig = decode(64, bytes(l, 3) orelse return false) orelse return false;
    const key = Ed.PublicKey.fromBytes(pubkey) catch return false;
    const signature = Ed.Signature.fromBytes(sig);
    // Strict Ed25519: also reject small-order and mixed-order A and R.
    for ([_][32]u8{ pubkey, signature.r }) |encoded| {
        const point = Ed.Curve.fromBytes(encoded) catch return false;
        point.rejectUnexpectedSubgroup() catch return false;
    }
    signature.verify(data, key) catch return false;
    return true;
}

fn verify(l: L) callconv(.C) c_int {
    pushboolean(l, @intFromBool(validSignature(l)));
    return 1;
}

fn fail(l: L, code: Text) c_int {
    pushnil(l);
    _ = pushstring(l, code);
    return 2;
}

fn random(l: L) callconv(.C) c_int {
    var nonce: [32]u8 = undefined;
    W.RtlGenRandom(&nonce) catch return fail(l, "entropy_unavailable");
    const hex = std.fmt.bytesToHex(nonce, .lower) ++ .{0};
    _ = pushstring(l, @ptrCast(&hex));
    return 1;
}

fn disk(l: L, comptime argc: usize) c_int {
    const base = bytes(l, 1) orelse return fail(l, "ledger_io");
    const previous = if (argc >= 2) bytes(l, 2) orelse return fail(l, "ledger_io") else null;
    const extra = if (argc == 3) bytes(l, 3) orelse return fail(l, "ledger_io") else null;
    witness.run(base, previous, extra) catch |err| return fail(l, @errorName(err));
    pushboolean(l, 1);
    return 1;
}

fn lock(l: L) callconv(.C) c_int {
    return disk(l, 1);
}
fn check(l: L) callconv(.C) c_int {
    return disk(l, 2);
}
fn commit(l: L) callconv(.C) c_int {
    return disk(l, 3);
}

fn method(l: L, name: Text, f: Fn) void {
    pushclosure(l, f, 0);
    setfield(l, -2, name);
}

export fn luaopen_awrelay(l: L) callconv(.C) c_int {
    const lua = K.GetModuleHandleW(std.unicode.utf8ToUtf16LeStringLiteral("lua53.dll")) orelse return 0;
    inline for (.{
        .{ &lua_type, "?lua_type@@YAHPEAUlua_State@@H@Z" },
        .{ &string, "?lua_tolstring@@YAPEBDPEAUlua_State@@HPEA_K@Z" },
        .{ &pushnil, "?lua_pushnil@@YAXPEAUlua_State@@@Z" },
        .{ &pushboolean, "?lua_pushboolean@@YAXPEAUlua_State@@H@Z" },
        .{ &pushinteger, "?lua_pushinteger@@YAXPEAUlua_State@@_J@Z" },
        .{ &pushstring, "?lua_pushstring@@YAPEBDPEAUlua_State@@PEBD@Z" },
        .{ &pushclosure, "?lua_pushcclosure@@YAXPEAUlua_State@@P6AH0@ZH@Z" },
        .{ &createtable, "?lua_createtable@@YAXPEAUlua_State@@HH@Z" },
        .{ &setfield, "?lua_setfield@@YAXPEAUlua_State@@HPEBD@Z" },
    }) |symbol| {
        symbol[0].* = @ptrCast(K.GetProcAddress(lua, symbol[1]) orelse return 0);
    }
    createtable(l, 0, 6);
    pushinteger(l, 1);
    setfield(l, -2, "api");
    method(l, "verify", verify);
    method(l, "random", random);
    method(l, "lock", lock);
    method(l, "check", check);
    method(l, "commit", commit);
    return 1;
}
