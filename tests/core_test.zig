//! Profile-agnostic proofs of the shared state machine. These use the
//! TIFF 6.0 / PDF code space (clear 256, EOD 257, first 258, 9-bit,
//! MSB-first) as a concrete carrier; the behaviors under test — KwKwK,
//! forward references, destination bounding, terminator strictness, and
//! the consumption/padding report — belong to the core, not the format.

const std = @import("std");
const lzwz = @import("lzwz");
const h = @import("helpers.zig");

const talloc = std.testing.allocator;
const MSB = h.BitOrder.msb_first;

test "core: KwKwK self-reference decodes prev-string + its first byte (spec: LZW cScSc case)" {
    // 65='A', then code 258 == next_code before it is added → KwKwK →
    // "A" + firstByte("A") = "AA"; total output "A"+"AA" = "AAA".
    const src = try h.packUniform(talloc, MSB, 9, &.{ 65, 258, 257 });
    defer talloc.free(src);
    var dest: [16]u8 = undefined;
    const r = try lzwz.decode(lzwz.Profile.tiff6(), src, &dest);
    try std.testing.expectEqualStrings("AAA", dest[0..r.decoded_len]);
}

test "core: forward reference past next_code is MalformedCode (spec: undefined code)" {
    // First data code 500 > next_code(258): a code no dictionary state
    // could have defined.
    const src = try h.packUniform(talloc, MSB, 9, &.{ 500, 257 });
    defer talloc.free(src);
    var dest: [16]u8 = undefined;
    try std.testing.expectError(lzwz.DecodeError.MalformedCode, lzwz.decode(lzwz.Profile.tiff6(), src, &dest));
}

test "core: KwKwK with no previous code is MalformedCode (spec: cScSc without c)" {
    // clear (256) sets prev_code = null; then 258 == next_code is an
    // invalid self-reference because there is no previous string.
    const src = try h.packUniform(talloc, MSB, 9, &.{ 256, 258, 257 });
    defer talloc.free(src);
    var dest: [16]u8 = undefined;
    try std.testing.expectError(lzwz.DecodeError.MalformedCode, lzwz.decode(lzwz.Profile.tiff6(), src, &dest));
}

test "core: destination exhaustion is DestTooSmall with no out-of-bounds write" {
    // "ABC" needs 3 bytes; give a 2-byte destination embedded in a
    // guarded buffer and prove the guard bytes are untouched.
    const src = try h.packUniform(talloc, MSB, 9, &.{ 65, 66, 67, 257 });
    defer talloc.free(src);
    var buf: [8]u8 = .{0xEE} ** 8;
    const dest = buf[0..2];
    try std.testing.expectError(lzwz.DecodeError.DestTooSmall, lzwz.decode(lzwz.Profile.tiff6(), src, dest));
    // Everything from index 2 onward is a guard and must be pristine.
    for (buf[2..]) |g| try std.testing.expectEqual(@as(u8, 0xEE), g);
}

test "core: report exposes decoded length, bit consumption, padding, and trailing bytes" {
    // "A" + EOD is two 9-bit codes = 18 bits = 3 whole bytes with 6 pad
    // bits in the last byte; append 2 trailing bytes after the stream.
    const stream = try h.packUniform(talloc, MSB, 9, &.{ 65, 257 });
    defer talloc.free(stream);
    try std.testing.expectEqual(@as(usize, 3), stream.len);
    var src: [5]u8 = .{0} ** 5;
    @memcpy(src[0..3], stream);

    var dest: [16]u8 = undefined;
    const r = try lzwz.decode(lzwz.Profile.tiff6(), &src, &dest);
    try std.testing.expectEqual(@as(usize, 1), r.decoded_len);
    try std.testing.expectEqual(@as(usize, 18), r.bits_consumed);
    try std.testing.expectEqual(@as(usize, 3), r.bytesConsumed());
    try std.testing.expectEqual(@as(usize, 6), r.paddingBits());
    try std.testing.expectEqual(@as(usize, 2), r.trailingBytes(src.len));
}

test "core: a partial final code is IncompleteSource, never a successful terminator" {
    // The 3-byte "A"+EOD stream truncated to 2 bytes leaves only 7 bits
    // after the first code — not enough for the EOD code. Reaching EOF
    // mid-code must report incompleteness, not success with partial output.
    const stream = try h.packUniform(talloc, MSB, 9, &.{ 65, 257 });
    defer talloc.free(stream);
    var dest: [16]u8 = undefined;
    try std.testing.expectError(lzwz.DecodeError.IncompleteSource, lzwz.decode(lzwz.Profile.tiff6(), stream[0..2], &dest));
}
