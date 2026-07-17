//! TIFF LZW profile tests.
//!
//! TIFF 6.0 §13: MSB-first, 9→12-bit codes, clear 256 / EOD 257 /
//! first 258, "early change" width growth (boundary 2^width - 1).
//! Legacy/"old-style" (libtiff LZWDecodeCompat): LSB-first with late
//! change (boundary 2^width). Vectors are hand-authored code sequences
//! with hand-derived expected output — independent of the decoder.

const std = @import("std");
const lzwz = @import("lzwz");
const h = @import("helpers.zig");

const talloc = std.testing.allocator;
const MSB = h.BitOrder.msb_first;
const LSB = h.BitOrder.lsb_first;

// ---- TIFF 6.0 (new-style) ----

test "TIFF 6.0: minimal valid stream (literal + EOD) decodes" {
    const src = try h.packUniform(talloc, MSB, 9, &.{ 65, 257 });
    defer talloc.free(src);
    var dest: [16]u8 = undefined;
    const r = try lzwz.decode(lzwz.Profile.tiff6(), src, &dest);
    try std.testing.expectEqualStrings("A", dest[0..r.decoded_len]);
}

test "TIFF 6.0: literal run + dictionary reuse decodes (ABCB -> AB reuse)" {
    // A B then 258("AB"): 65->A, 66->B(add258=AB), 258->AB(add259=BA), EOD.
    const src = try h.packUniform(talloc, MSB, 9, &.{ 65, 66, 258, 257 });
    defer talloc.free(src);
    var dest: [16]u8 = undefined;
    const r = try lzwz.decode(lzwz.Profile.tiff6(), src, &dest);
    try std.testing.expectEqualStrings("ABAB", dest[0..r.decoded_len]);
}

test "TIFF 6.0: clear code resets the dictionary" {
    const src = try h.packUniform(talloc, MSB, 9, &.{ 65, 256, 66, 257 });
    defer talloc.free(src);
    var dest: [16]u8 = undefined;
    const r = try lzwz.decode(lzwz.Profile.tiff6(), src, &dest);
    try std.testing.expectEqualStrings("AB", dest[0..r.decoded_len]);
}

// The headline discrepancy (ORACLE.md): valid data codes, no EOD.
test "TIFF 6.0: data codes with NO EOD terminator is IncompleteSource" {
    const src = try h.packUniform(talloc, MSB, 9, &.{ 65, 66 }); // no 257
    defer talloc.free(src);
    var dest: [16]u8 = undefined;
    try std.testing.expectError(lzwz.DecodeError.IncompleteSource, lzwz.decode(lzwz.Profile.tiff6(), src, &dest));
}

test "TIFF 6.0: early code-width change crosses 9->10 bits at boundary 2^9-1" {
    // Literals 0..253 (254 codes) add entries 258..510; adding 510 makes
    // next_code == 511 == 2^9-1 → early bump to 10 bits. The following
    // literal 0xAB MUST be read at 10 bits. A late-timing decoder would
    // misalign the bitstream here and produce wrong output.
    var codes: [256]h.Code = undefined;
    var i: u16 = 0;
    while (i < 254) : (i += 1) codes[i] = .{ .v = i, .w = 9 };
    codes[254] = .{ .v = 0xAB, .w = 10 };
    codes[255] = .{ .v = 257, .w = 10 }; // EOD at the new width
    const src = try h.pack(talloc, MSB, &codes);
    defer talloc.free(src);

    var dest: [512]u8 = undefined;
    const r = try lzwz.decode(lzwz.Profile.tiff6(), src, &dest);
    try std.testing.expectEqual(@as(usize, 255), r.decoded_len);
    for (0..254) |k| try std.testing.expectEqual(@as(u8, @intCast(k)), dest[k]);
    try std.testing.expectEqual(@as(u8, 0xAB), dest[254]);
}

// ---- TIFF legacy (old-style, LSB-first, late change) ----

test "TIFF legacy: minimal valid stream (LSB-first) decodes" {
    const src = try h.packUniform(talloc, LSB, 9, &.{ 65, 257 });
    defer talloc.free(src);
    var dest: [16]u8 = undefined;
    const r = try lzwz.decode(lzwz.Profile.tiffLegacy(), src, &dest);
    try std.testing.expectEqualStrings("A", dest[0..r.decoded_len]);
}

test "TIFF legacy: data codes with NO EOD terminator is IncompleteSource" {
    const src = try h.packUniform(talloc, LSB, 9, &.{ 65, 66 });
    defer talloc.free(src);
    var dest: [16]u8 = undefined;
    try std.testing.expectError(lzwz.DecodeError.IncompleteSource, lzwz.decode(lzwz.Profile.tiffLegacy(), src, &dest));
}

test "TIFF legacy: late code-width change crosses 9->10 bits at boundary 2^9" {
    // Literals 0..254 (255 codes) add entries 258..511; adding 511 makes
    // next_code == 512 == 2^9 → late bump to 10 bits. Distinct boundary
    // from the early rule above (one code later).
    var codes: [257]h.Code = undefined;
    var i: u16 = 0;
    while (i < 255) : (i += 1) codes[i] = .{ .v = i, .w = 9 };
    codes[255] = .{ .v = 0xAB, .w = 10 };
    codes[256] = .{ .v = 257, .w = 10 };
    const src = try h.pack(talloc, LSB, &codes);
    defer talloc.free(src);

    var dest: [512]u8 = undefined;
    const r = try lzwz.decode(lzwz.Profile.tiffLegacy(), src, &dest);
    try std.testing.expectEqual(@as(usize, 256), r.decoded_len);
    for (0..255) |k| try std.testing.expectEqual(@as(u8, @intCast(k)), dest[k]);
    try std.testing.expectEqual(@as(u8, 0xAB), dest[255]);
}
