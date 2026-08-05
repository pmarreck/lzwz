//! Count-only exact-extent API tests (`decodeExactExtent`).
//!
//! Validate's GIF deep validator must prove two invariants without
//! materializing the decoded frame (a declared width*height can be ~4.3
//! GiB while the validator caps input at 100 MiB — allocating output to
//! count it would be a decompression-bomb/OOM regression):
//!   1. physical EOF before EOI is IncompleteSource; and
//!   2. the decoded byte count equals an exact expected length.
//! `decodeExactExtent` runs the SAME state machine as `decode` but counts
//! instead of writing, taking no destination buffer.
//!
//! Vectors use GIF min_code_size=2 (clear 4 / EOI 5 / first 6, width 3),
//! LSB-first, with hand-derived lengths — independent of the decoder.

const std = @import("std");
const lzwz = @import("lzwz");
const h = @import("helpers.zig");

const talloc = std.testing.allocator;
const LSB = h.BitOrder.lsb_first;

fn gif2() lzwz.Profile {
    return lzwz.Profile.gif(2);
}

// CLEAR, literal 1, literal 2, EOI  →  "12" (2 bytes), all codes 3 bits.
const clear_1_2_eoi = [_]h.Code{
    .{ .v = 4, .w = 3 }, // CLEAR
    .{ .v = 1, .w = 3 },
    .{ .v = 2, .w = 3 },
    .{ .v = 5, .w = 3 }, // EOI
};

test "decodeExactExtent: CLEAR + literals + EOI reaching exactly expected length succeeds" {
    const src = try h.pack(talloc, LSB, &clear_1_2_eoi);
    defer talloc.free(src);
    const r = try lzwz.decodeExactExtent(gif2(), src, 2);
    try std.testing.expectEqual(@as(usize, 2), r.decoded_len);
}

test "decodeExactExtent: missing EOI is IncompleteSource even when the count already equals expected" {
    // CLEAR + one literal, no EOI. The literal makes the count reach 1 ==
    // expected, but the mandatory terminator was never read. Chosen
    // byte-clean (6 bits → 1 byte, 2 leftover < the 3-bit code width) so the
    // next read is a genuine physical EOF rather than a spurious code formed
    // from zero-padding. Terminator strictness dominates the count.
    const src = try h.pack(talloc, LSB, &.{
        .{ .v = 4, .w = 3 }, // CLEAR
        .{ .v = 1, .w = 3 }, // literal 1
    });
    defer talloc.free(src);
    try std.testing.expectError(lzwz.DecodeError.IncompleteSource, lzwz.decodeExactExtent(gif2(), src, 1));
}

test "decodeExactExtentAllowMissingEnd: clean zero-padding EOF at exact extent is classified separately" {
    // CLEAR + one literal, no EOI. The two unused high bits in the packed
    // byte are zero padding, so the physical EOF is clean and the exact
    // one-byte extent independently prevents accepting truncated output.
    const src = try h.pack(talloc, LSB, &.{
        .{ .v = 4, .w = 3 },
        .{ .v = 1, .w = 3 },
    });
    defer talloc.free(src);

    const r = try lzwz.decodeExactExtentAllowMissingEnd(gif2(), src, 1);
    try std.testing.expectEqual(@as(usize, 1), r.report.decoded_len);
    try std.testing.expectEqual(lzwz.EndStatus.clean_eof_without_end, r.end_status);
}

test "decodeExactExtentAllowMissingEnd: explicit end remains distinguishable" {
    const src = try h.pack(talloc, LSB, &clear_1_2_eoi);
    defer talloc.free(src);

    const r = try lzwz.decodeExactExtentAllowMissingEnd(gif2(), src, 2);
    try std.testing.expectEqual(lzwz.EndStatus.end_code, r.end_status);
}

test "decodeExactExtentAllowMissingEnd: exact-extent classifier rejects short overlong and malformed input" {
    const short = try h.pack(talloc, LSB, &.{
        .{ .v = 4, .w = 3 },
        .{ .v = 1, .w = 3 },
    });
    defer talloc.free(short);
    try std.testing.expectError(
        lzwz.DecodeError.DecodedLengthMismatch,
        lzwz.decodeExactExtentAllowMissingEnd(gif2(), short, 2),
    );

    const overlong = try h.pack(talloc, LSB, &.{
        .{ .v = 4, .w = 3 },
        .{ .v = 1, .w = 3 },
        .{ .v = 2, .w = 3 },
    });
    defer talloc.free(overlong);
    try std.testing.expectError(
        lzwz.DecodeError.DecodedLengthMismatch,
        lzwz.decodeExactExtentAllowMissingEnd(gif2(), overlong, 1),
    );

    const malformed = try h.pack(talloc, LSB, &.{
        .{ .v = 4, .w = 3 },
        .{ .v = 7, .w = 3 }, // forward reference: next assignable is 6
    });
    defer talloc.free(malformed);
    try std.testing.expectError(
        lzwz.DecodeError.MalformedCode,
        lzwz.decodeExactExtentAllowMissingEnd(gif2(), malformed, 1),
    );

    // Residual nonzero bits are accepted only after every complete code was
    // valid and the independent exact extent was reached. They may be a
    // partial missing EOI, which cannot be distinguished from byte padding.
    var dirty = try talloc.dupe(u8, short);
    defer talloc.free(dirty);
    dirty[dirty.len - 1] |= 0x80;
    const dirty_result = try lzwz.decodeExactExtentAllowMissingEnd(gif2(), dirty, 1);
    try std.testing.expectEqual(lzwz.EndStatus.clean_eof_without_end, dirty_result.end_status);
}

test "decodeExactExtent: EOI before the expected length is DecodedLengthMismatch" {
    const src = try h.pack(talloc, LSB, &clear_1_2_eoi);
    defer talloc.free(src);
    // Stream decodes to 2 bytes; caller asserts 3.
    try std.testing.expectError(lzwz.DecodeError.DecodedLengthMismatch, lzwz.decodeExactExtent(gif2(), src, 3));
}

test "decodeExactExtent: exceeding the expected length is DecodedLengthMismatch (no caller-sized buffer)" {
    // CLEAR,1,2,3,EOI decodes to "123" (3 bytes). With expected_len=2 the
    // overflow is caught mid-stream at the third literal — no destination is
    // ever allocated (the API takes only a length), so a declared-huge frame
    // cannot force an allocation.
    const src = try h.pack(talloc, LSB, &.{
        .{ .v = 4, .w = 3 }, // CLEAR
        .{ .v = 1, .w = 3 },
        .{ .v = 2, .w = 3 },
        .{ .v = 3, .w = 3 }, // pushes count past 2
        .{ .v = 5, .w = 4 }, // EOI (width bumped after 3rd entry); never reached
    });
    defer talloc.free(src);
    try std.testing.expectError(lzwz.DecodeError.DecodedLengthMismatch, lzwz.decodeExactExtent(gif2(), src, 2));
}

test "decodeExactExtent: report matches decode() exactly for a valid stream (same state machine)" {
    // Differential/metamorphic proof that the count-only path and the
    // byte-writing path share one state machine: identical Report.
    const src = try h.pack(talloc, LSB, &clear_1_2_eoi);
    defer talloc.free(src);

    var dest: [16]u8 = undefined;
    const full = try lzwz.decode(gif2(), src, &dest);
    const counted = try lzwz.decodeExactExtent(gif2(), src, full.decoded_len);

    try std.testing.expectEqual(full.decoded_len, counted.decoded_len);
    try std.testing.expectEqual(full.bits_consumed, counted.bits_consumed);
}
