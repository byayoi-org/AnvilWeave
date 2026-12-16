// Cross-process lock and append-only witness for AW remote operations.
// API callers pass the installation root. All child names are fixed here.
// A valid witness detects truncation, not a malicious editor of every file.
const std = @import("std");
const W = std.os.windows;
const K = W.kernel32;
const File = std.fs.File;
const Sha256 = std.crypto.hash.sha2.Sha256;

const log_name = "anvilweave-remote-v1.log";
const tip_name = "anvilweave-remote-v1.tip";
const lock_name = ".anvilweave-remote-v1.lock";
const limit = 8 * 1024 * 1024;
const Failure = error{ ledger_busy, ledger_changed, ledger_full, ledger_corrupt, ledger_io };
const Path = [4096:0]u16;

fn path(root: []const u16, name: []const u8) Failure!Path {
    if (root.len + name.len + 1 >= 4096) return error.ledger_io;
    var p: Path = undefined;
    @memcpy(p[0..root.len], root);
    p[root.len] = '\\';
    for (name, 0..) |c, i| p[root.len + i + 1] = c;
    p[root.len + name.len + 1] = 0;
    return p;
}

fn canonical(base: []const u8, buf: *Path) Failure![]const u16 {
    // Local drive roots only. Do not turn a directory parameter into a UNC request.
    if (base.len < 3 or base.len > 4000 or !std.ascii.isAlphabetic(base[0]) or
        base[1] != ':' or (base[2] != '\\' and base[2] != '/') or
        std.mem.indexOfAny(u8, base[2..], "\x00:") != null) return error.ledger_io;
    var input: Path = undefined;
    const n = std.unicode.utf8ToUtf16Le(&input, base) catch return error.ledger_io;
    input[n] = 0;
    for (input[0..n]) |*ch| {
        if (ch.* == '/') ch.* = '\\';
    }
    var len = K.GetFullPathNameW(&input, buf.len, buf, null);
    if (len < 3 or len >= buf.len) return error.ledger_io;
    while (len > 2 and buf[len - 1] == '\\') len -= 1;
    return buf[0..len];
}

const Mode = enum { read, create, lock };
fn open(p: *const Path, mode: Mode) Failure!?File {
    const access: u32 = if (mode == .read) W.GENERIC_READ else W.GENERIC_READ | W.GENERIC_WRITE;
    const share: u32 = if (mode == .read) W.FILE_SHARE_READ else 0;
    const disposition: u32 = switch (mode) {
        .read => W.OPEN_EXISTING,
        .create => W.CREATE_NEW,
        .lock => W.OPEN_ALWAYS,
    };
    const handle = K.CreateFileW(p, access, share, null, disposition, W.FILE_FLAG_OPEN_REPARSE_POINT, null);
    if (handle == W.INVALID_HANDLE_VALUE) {
        const why = K.GetLastError();
        if (mode == .read and why == .FILE_NOT_FOUND) return null;
        if (why == .SHARING_VIOLATION or why == .LOCK_VIOLATION) return error.ledger_busy;
        if (why == .DISK_FULL or why == .HANDLE_DISK_FULL) return error.ledger_full;
        return error.ledger_io;
    }
    const file = File{ .handle = handle };
    errdefer file.close();
    var tag: W.FILE_ATTRIBUTE_TAG_INFO = undefined;
    if (K.GetFileInformationByHandleEx(handle, .FileAttributeTagInfo, &tag, @sizeOf(W.FILE_ATTRIBUTE_TAG_INFO)) == 0 or
        tag.FileAttributes & (W.FILE_ATTRIBUTE_DIRECTORY | W.FILE_ATTRIBUTE_REPARSE_POINT) != 0) return error.ledger_io;
    return file;
}

fn write(file: File, data: []const u8) Failure!void {
    file.writeAll(data) catch |err| switch (err) {
        error.NoSpaceLeft => return error.ledger_full,
        else => return error.ledger_io,
    };
}

fn flush(file: File) Failure!void {
    if (K.FlushFileBuffers(file.handle) == 0) return error.ledger_io;
}

// Never close successful lock handles. Windows releases them at process exit,
// even if the Lua environment is reset or the game terminates unexpectedly.
const Lock = struct { root: Path, len: usize, marker: File };
var holders: [16]Lock = undefined;
var count: usize = 0;
var mutex: std.Thread.Mutex = .{};

fn acquire(root: []const u16, create: bool) Failure!File {
    for (holders[0..count]) |*held| {
        if (std.os.windows.eqlIgnoreCaseWTF16(root, held.root[0..held.len])) return held.marker;
    }
    if (!create or count == holders.len) return error.ledger_busy;
    const f = (try open(&try path(root, lock_name), .lock)) orelse return error.ledger_io;
    holders[count] = .{ .root = undefined, .len = root.len, .marker = f };
    @memcpy(holders[count].root[0..root.len], root);
    count += 1;
    return f;
}

fn digest(a: []const u8, b: []const u8) [32]u8 {
    var h = Sha256.init(.{});
    h.update(a);
    h.update(b);
    return h.finalResult();
}

// Return true for the first append. A nonempty lock file records that this
// directory has already been initialized, including after losing both files.
fn check(root: []const u16, marker: File, expected: []const u8, extra: []const u8) Failure!bool {
    const initialized = (marker.getEndPos() catch return error.ledger_io) != 0;
    const log = try open(&try path(root, log_name), .read);
    defer if (log) |f| f.close();
    const tip = try open(&try path(root, tip_name), .read);
    defer if (tip) |f| f.close();
    if (log == null and tip == null and !initialized) {
        if (expected.len + extra.len > 0) return error.ledger_changed;
        return true;
    }
    if (log == null or tip == null) return error.ledger_corrupt;
    const size = log.?.getEndPos() catch return error.ledger_io;
    if (size > limit) return error.ledger_full;
    var stored: [32]u8 = undefined;
    if ((tip.?.getEndPos() catch return error.ledger_io) != stored.len or
        (tip.?.readAll(&stored) catch return error.ledger_io) != stored.len) return error.ledger_corrupt;
    var matches = expected.len + extra.len == size;
    var h = Sha256.init(.{});
    var buf: [16384]u8 = undefined;
    var offset: usize = 0;
    while (offset < size) {
        const part = buf[0..@min(buf.len, size - offset)];
        if ((log.?.readAll(part) catch return error.ledger_io) != part.len) return error.ledger_corrupt;
        h.update(part);
        if (matches and extra.len == 0 and !std.mem.eql(u8, expected[offset..][0..part.len], part)) matches = false;
        offset += part.len;
    }
    if (!std.mem.eql(u8, &stored, &h.finalResult())) return error.ledger_corrupt;
    if (!matches or (extra.len > 0 and !std.mem.eql(u8, &stored, &digest(expected, extra)))) return error.ledger_changed;
    return !initialized;
}

fn stage(root: []const u16, first: []const u8, second: []const u8) Failure!Path {
    var nonce: [16]u8 = undefined;
    W.RtlGenRandom(&nonce) catch return error.ledger_io;
    const name = ".aw-remote-" ++ std.fmt.bytesToHex(nonce, .lower) ++ ".tmp";
    const p = try path(root, name);
    const f = (try open(&p, .create)) orelse return error.ledger_io;
    errdefer _ = K.DeleteFileW(&p);
    defer f.close();
    try write(f, first);
    try write(f, second);
    try flush(f);
    return p;
}

pub fn run(base: []const u8, expected: ?[]const u8, append: ?[]const u8) Failure!void {
    if (!mutex.tryLock()) return error.ledger_busy;
    defer mutex.unlock();
    var buf: Path = undefined;
    const root = try canonical(base, &buf);
    const marker = try acquire(root, expected == null);
    const previous = expected orelse return;
    if (previous.len > limit) return error.ledger_full;
    const first = try check(root, marker, previous, "");
    const extra = append orelse return;
    if (extra.len == 0) return error.ledger_io;
    if (extra.len > limit - previous.len) return error.ledger_full;
    const log = try path(root, log_name);
    const tip = try path(root, tip_name);
    const new_log = try stage(root, previous, extra);
    defer _ = K.DeleteFileW(&new_log);
    const new_tip = try stage(root, &digest(previous, extra), "");
    defer _ = K.DeleteFileW(&new_tip);
    // Both complete files are flushed before replacing either. No single
    // volume operation commits both names. Any mismatch blocks recovery.
    if (first) {
        try write(marker, "1");
        try flush(marker);
    }
    const flags = W.MOVEFILE_REPLACE_EXISTING | W.MOVEFILE_WRITE_THROUGH;
    if (K.MoveFileExW(&new_log, &log, flags) == 0) return error.ledger_io;
    if (K.MoveFileExW(&new_tip, &tip, flags) == 0) return error.ledger_io;
    _ = try check(root, marker, previous, extra);
}
