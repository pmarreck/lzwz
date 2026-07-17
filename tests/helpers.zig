//! Independent LZW code packer for known-answer tests.
//!
//! This encoder is deliberately SEPARATE from the decoder under test: the
//! test vectors pin a hand-authored code sequence AND a hand-derived
//! expected output, so a passing test cannot be an artifact of the
//! decoder validating its own encoder (ORACLE.md §"Required tests").

const std = @import("std");
const lzwz = @import("lzwz");

pub const BitOrder = lzwz.BitOrder;

/// One code paired with the bit width it is written at (widths vary as
/// the dictionary grows, so each vector states widths explicitly).
pub const Code = struct { v: u16, w: u4 };

/// Write `value` as `width` bits into a zero-initialized `buf` at bit
/// offset `*bit_pos`, in the given order.
pub fn writeBits(order: BitOrder, buf: []u8, bit_pos: *usize, value: u16, width: u4) void {
    switch (order) {
        .msb_first => writeMsb(buf, bit_pos, value, width),
        .lsb_first => writeLsb(buf, bit_pos, value, width),
    }
}

fn writeMsb(buf: []u8, bit_pos: *usize, value: u16, width: u4) void {
    var remaining: u4 = width;
    while (remaining > 0) {
        const byte_idx = bit_pos.* / 8;
        const bit_in_byte: u3 = @intCast(7 - (bit_pos.* % 8));
        const free_in_byte: u4 = @as(u4, bit_in_byte) + 1;
        const take: u4 = @min(remaining, free_in_byte);
        const shift_src: u4 = remaining - take;
        const chunk: u8 = @intCast((value >> shift_src) & ((@as(u16, 1) << take) - 1));
        const shift_dst: u3 = @intCast(free_in_byte - take);
        buf[byte_idx] |= chunk << shift_dst;
        bit_pos.* += take;
        remaining -= take;
    }
}

fn writeLsb(buf: []u8, bit_pos: *usize, value: u16, width: u4) void {
    var remaining: u4 = width;
    var v: u16 = value;
    while (remaining > 0) {
        const byte_idx = bit_pos.* / 8;
        const bit_in_byte: u3 = @intCast(bit_pos.* % 8);
        const free_in_byte: u4 = 8 - @as(u4, bit_in_byte);
        const take: u4 = @min(remaining, free_in_byte);
        const chunk: u8 = @intCast(v & ((@as(u16, 1) << take) - 1));
        buf[byte_idx] |= chunk << bit_in_byte;
        v >>= take;
        bit_pos.* += take;
        remaining -= take;
    }
}

/// Pack a list of (code, width) pairs into a freshly allocated byte
/// slice. Caller frees. Trailing bits of the final byte are zero padding.
pub fn pack(alloc: std.mem.Allocator, order: BitOrder, codes: []const Code) ![]u8 {
    var total_bits: usize = 0;
    for (codes) |c| total_bits += c.w;
    const nbytes = (total_bits + 7) / 8;
    const buf = try alloc.alloc(u8, nbytes);
    @memset(buf, 0);
    var bp: usize = 0;
    for (codes) |c| writeBits(order, buf, &bp, c.v, c.w);
    return buf;
}

/// Convenience: pack uniform-width codes (the common 9-bit-throughout
/// case for small TIFF/PDF vectors).
pub fn packUniform(alloc: std.mem.Allocator, order: BitOrder, width: u4, values: []const u16) ![]u8 {
    const codes = try alloc.alloc(Code, values.len);
    defer alloc.free(codes);
    for (values, 0..) |v, i| codes[i] = .{ .v = v, .w = width };
    return pack(alloc, order, codes);
}
