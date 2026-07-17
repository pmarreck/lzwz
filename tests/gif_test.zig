//! GIF image LZW profile tests.
//!
//! GIF89a: LSB-first, initial width `min_code_size + 1`, clear
//! `2^min_code_size`, EOI `clear + 1`, first `clear + 2`, late width
//! growth (boundary `2^width`) capped at 12 bits. These vectors use
//! `min_code_size = 2` (clear 4 / EOI 5 / first 6, initial width 3) with
//! hand-derived expected output.

const std = @import("std");
const lzwz = @import("lzwz");
const h = @import("helpers.zig");

const talloc = std.testing.allocator;
const LSB = h.BitOrder.lsb_first;

fn gif2() lzwz.Profile {
    return lzwz.Profile.gif(2);
}

test "GIF: minimal valid stream (literal + EOI) decodes" {
    // 1 (literal), 5 (EOI), both 3 bits.
    const src = try h.pack(talloc, LSB, &.{ .{ .v = 1, .w = 3 }, .{ .v = 5, .w = 3 } });
    defer talloc.free(src);
    var dest: [16]u8 = undefined;
    const r = try lzwz.decode(gif2(), src, &dest);
    try std.testing.expectEqualSlices(u8, &.{1}, dest[0..r.decoded_len]);
}

test "GIF: data codes with NO EOI terminator is IncompleteSource" {
    // 1, 2 (both literals, 3 bits), no EOI.
    const src = try h.pack(talloc, LSB, &.{ .{ .v = 1, .w = 3 }, .{ .v = 2, .w = 3 } });
    defer talloc.free(src);
    var dest: [16]u8 = undefined;
    try std.testing.expectError(lzwz.DecodeError.IncompleteSource, lzwz.decode(gif2(), src, &dest));
}

test "GIF: KwKwK self-reference decodes prev-string + its first byte" {
    // 1 (literal, emits "1"), then 6 == next_code → KwKwK → prev-string
    // "1" + firstByte("1") = "11", then EOI. Total output "1"+"11" = {1,1,1}.
    const src = try h.pack(talloc, LSB, &.{
        .{ .v = 1, .w = 3 },
        .{ .v = 6, .w = 3 },
        .{ .v = 5, .w = 3 },
    });
    defer talloc.free(src);
    var dest: [16]u8 = undefined;
    const r = try lzwz.decode(gif2(), src, &dest);
    try std.testing.expectEqualSlices(u8, &.{ 1, 1, 1 }, dest[0..r.decoded_len]);
}

test "GIF: late code-width change crosses 3->4 bits at boundary 2^3" {
    // 1,2,3 (3 bits): add entries 6,7; adding 7 makes next_code == 8 ==
    // 2^3 → bump to 4 bits. Then 0 and EOI(5) read at 4 bits. A wrong
    // (early) boundary would misalign after the third code. Output {1,2,3,0}.
    const src = try h.pack(talloc, LSB, &.{
        .{ .v = 1, .w = 3 },
        .{ .v = 2, .w = 3 },
        .{ .v = 3, .w = 3 },
        .{ .v = 0, .w = 4 },
        .{ .v = 5, .w = 4 },
    });
    defer talloc.free(src);
    var dest: [16]u8 = undefined;
    const r = try lzwz.decode(gif2(), src, &dest);
    try std.testing.expectEqualSlices(u8, &.{ 1, 2, 3, 0 }, dest[0..r.decoded_len]);
}
