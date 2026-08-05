//! lzwz — strict, bounded, allocation-free LZW decoding core.
//!
//! One dictionary/code-width state machine, parameterized by a
//! declarative `Profile` that makes every wire-format decision explicit
//! (bit order, initial code width, clear/end/first codes, code-width
//! growth timing). Format adapters (TIFF, PDF, GIF) select a profile and
//! decide what to do with the decoded bytes; they never duplicate bit
//! reading, dictionary growth, KwKwK handling, or terminator handling.
//!
//! Contract highlights (see ORACLE.md):
//!   - Pure in-memory: no filesystem, clock, global mutable state, or
//!     implicit allocator. The caller supplies the output buffer.
//!   - An EOD/EOI terminator is MANDATORY. Reaching physical EOF before
//!     the terminator is `error.IncompleteSource`, never a success. A
//!     decoder has NOT validated a stream merely by reaching EOF.
//!   - `decode` returns an exact `Report`: decoded byte count plus the
//!     compressed-stream bit consumption, from which byte/padding/
//!     trailing accounting derives so an adapter can enforce its own
//!     container rule on bytes AFTER the terminator.

const std = @import("std");

/// Bit-packing direction within each byte of the code stream.
pub const BitOrder = enum {
    /// Most-significant bit first (TIFF 6.0, PDF LZWDecode).
    msb_first,
    /// Least-significant bit first (GIF, legacy/"old-style" TIFF).
    lsb_first,
};

/// Code-width growth timing. LZW readers bump the read width one code
/// *before* the current width's table would fill ("early", boundary
/// `2^width - 1`) or exactly *when* it fills ("late", boundary
/// `2^width`). TIFF 6.0 and PDF `EarlyChange=1` are early; GIF, legacy
/// TIFF, and PDF `EarlyChange=0` are late.
pub const WidthGrowth = enum { early, late };

/// Errors distinguished per ORACLE.md: malformed codes, incomplete
/// source before the required terminator, and too-small destination.
pub const DecodeError = error{
    /// A code is an invalid forward reference (> next table index) or an
    /// invalid KwKwK state (self-reference with no previous code).
    MalformedCode,
    /// Physical EOF was reached before the mandatory EOD/EOI terminator
    /// could be read in full (includes a partial final code).
    IncompleteSource,
    /// The caller-supplied destination buffer is too small; no
    /// out-of-bounds write occurs.
    DestTooSmall,
    /// (Count-only path only.) The decoded byte count did not equal the
    /// exact `expected_len` — either the stream produced more bytes than
    /// requested (caught mid-stream, no full buffer materialized) or fewer
    /// bytes before its terminator. Never returned by `decode`.
    DecodedLengthMismatch,
};

/// Exact result of a successful decode.
pub const Report = struct {
    /// Number of decoded bytes written to the destination buffer.
    decoded_len: usize,
    /// Total source bits consumed, up to and including the EOD/EOI
    /// terminator code. All byte/padding accounting derives from this.
    bits_consumed: usize,

    /// Whole source bytes touched (ceil of `bits_consumed`/8). The last
    /// of these may be only partially consumed — see `paddingBits`.
    pub fn bytesConsumed(self: Report) usize {
        return (self.bits_consumed + 7) / 8;
    }

    /// Unused padding bits in the final partially-consumed byte, 0 if the
    /// terminator ended on a byte boundary. The container format decides
    /// whether nonzero padding bits are acceptable.
    pub fn paddingBits(self: Report) usize {
        const rem = self.bits_consumed % 8;
        return if (rem == 0) 0 else 8 - rem;
    }

    /// Source bytes remaining AFTER the terminator's byte, given the full
    /// source length. The container format decides whether trailing bytes
    /// are acceptable (e.g. TIFF strip padding, PDF EOD marker/whitespace).
    pub fn trailingBytes(self: Report, src_len: usize) usize {
        const consumed = self.bytesConsumed();
        return if (src_len > consumed) src_len - consumed else 0;
    }
};

/// How an exact-extent compatibility decode ended. Strict callers continue
/// using `decode` or `decodeExactExtent`, which always require `end_code`.
pub const EndStatus = enum {
    end_code,
    clean_eof_without_end,
};

/// Exact report plus the independently observable termination condition.
pub const CompatibilityReport = struct {
    report: Report,
    end_status: EndStatus,
};

/// The largest table index the 12-bit code space can address. Codes are
/// 0..4095; index 4096 is "table full" and never written.
const MAX_ENTRIES: u16 = 4096;

/// A declarative wire-format profile. Every field is explicit — there are
/// no hidden format defaults. Construct via the named helpers below.
pub const Profile = struct {
    bit_order: BitOrder,
    /// Initial code width in bits (9 for TIFF/PDF; `min_code_size + 1`
    /// for GIF).
    initial_code_width: u4,
    /// Maximum code width in bits (12 for every current profile).
    max_code_width: u4,
    /// Reserved code that resets the dictionary.
    clear_code: u16,
    /// Reserved end-of-data / end-of-information terminator code.
    end_code: u16,
    /// First assignable dictionary code (one past the reserved codes).
    first_code: u16,
    width_growth: WidthGrowth,

    /// TIFF 6.0 §13: MSB-first, 9-bit initial, clear 256 / EOD 257 /
    /// first 258, early code-width change (boundary `2^width - 1`).
    pub fn tiff6() Profile {
        return .{
            .bit_order = .msb_first,
            .initial_code_width = 9,
            .max_code_width = 12,
            .clear_code = 256,
            .end_code = 257,
            .first_code = 258,
            .width_growth = .early,
        };
    }

    /// Legacy/"old-style" TIFF LZW: LSB-first packing with late
    /// code-width change (boundary `2^width`). libtiff's LZWDecodeCompat
    /// path; same reserved codes as TIFF 6.0.
    pub fn tiffLegacy() Profile {
        return .{
            .bit_order = .lsb_first,
            .initial_code_width = 9,
            .max_code_width = 12,
            .clear_code = 256,
            .end_code = 257,
            .first_code = 258,
            .width_growth = .late,
        };
    }

    /// PDF `LZWDecode` filter (PDF 1.7 §7.4.4): MSB-first, 9-bit initial,
    /// clear 256 / EOD 257 / first 258. `early_change` selects the
    /// code-width growth timing; the PDF default is `EarlyChange = 1`
    /// (early), so pass `true` for the default filter.
    pub fn pdf(early_change: bool) Profile {
        return .{
            .bit_order = .msb_first,
            .initial_code_width = 9,
            .max_code_width = 12,
            .clear_code = 256,
            .end_code = 257,
            .first_code = 258,
            .width_growth = if (early_change) .early else .late,
        };
    }

    /// GIF (89a) image LZW: LSB-first, initial width `min_code_size + 1`,
    /// clear `2^min_code_size`, EOI `clear + 1`, first `clear + 2`, late
    /// code-width change capped at 12 bits. `min_code_size` is the value
    /// from the image's LZW-minimum-code-size byte (GIF allows 2..8 in
    /// practice; the adapter is responsible for range-checking it).
    pub fn gif(min_code_size: u4) Profile {
        const clear: u16 = @as(u16, 1) << min_code_size;
        return .{
            .bit_order = .lsb_first,
            .initial_code_width = @as(u4, min_code_size) + 1,
            .max_code_width = 12,
            .clear_code = clear,
            .end_code = clear + 1,
            .first_code = clear + 2,
            .width_growth = .late,
        };
    }
};

/// Dictionary entry — LZW strings are stored as prefix chains so a full
/// decode is allocation-free: `(prefix, suffix, length)` where `prefix`
/// indexes the entry for all-but-the-last byte. Emitting walks the chain
/// backwards in O(length); the whole table is O(entries) memory.
const Entry = struct {
    prefix: ?u16,
    suffix: u8,
    length: u16,
};

/// Variable-width code reader over a byte slice. Reads whole codes only:
/// `readCode` returns `null` iff fewer than `width` bits remain, which
/// the state machine treats as physical EOF.
const BitReader = struct {
    data: []const u8,
    byte_pos: usize = 0,
    bit_pos: u3 = 0,
    order: BitOrder,

    fn remainingBits(self: *const BitReader) usize {
        return self.data.len * 8 - (self.byte_pos * 8 + self.bit_pos);
    }

    fn readCode(self: *BitReader, width: u4) ?u16 {
        if (self.remainingBits() < width) return null;
        return switch (self.order) {
            .msb_first => self.readMsb(width),
            .lsb_first => self.readLsb(width),
        };
    }

    /// Prove the sub-code tail at physical EOF is only zero byte padding.
    /// Nonzero residual bits may be a truncated next code and stay incomplete.
    fn remainingBitsAreZero(self: *const BitReader) bool {
        if (self.byte_pos >= self.data.len) return true;

        const current = self.data[self.byte_pos];
        const remaining_in_byte: u4 = 8 - @as(u4, self.bit_pos);
        const current_mask: u8 = switch (self.order) {
            .msb_first => if (self.bit_pos == 0)
                0xff
            else
                @as(u8, @intCast((@as(u16, 1) << remaining_in_byte) - 1)),
            .lsb_first => if (self.bit_pos == 0)
                0xff
            else
                @as(u8, 0xff) << self.bit_pos,
        };
        if ((current & current_mask) != 0) return false;
        for (self.data[self.byte_pos + 1 ..]) |byte| {
            if (byte != 0) return false;
        }
        return true;
    }

    fn readMsb(self: *BitReader, width: u4) u16 {
        var result: u16 = 0;
        var needed: u4 = width;
        while (needed > 0) {
            const cur = self.data[self.byte_pos];
            const in_byte: u4 = @intCast(8 - @as(u4, self.bit_pos));
            const take: u4 = @min(in_byte, needed);
            const shift: u3 = @intCast(in_byte - take);
            const mask: u8 = @as(u8, @intCast((@as(u16, 1) << take) - 1)) << shift;
            const extracted: u8 = (cur & mask) >> shift;
            result = (result << take) | extracted;
            needed -= take;
            const new_bit: u4 = @as(u4, self.bit_pos) + take;
            if (new_bit >= 8) {
                self.byte_pos += 1;
                self.bit_pos = 0;
            } else {
                self.bit_pos = @intCast(new_bit);
            }
        }
        return result;
    }

    fn readLsb(self: *BitReader, width: u4) u16 {
        var result: u32 = 0;
        var filled: u4 = 0;
        while (filled < width) {
            const cur = self.data[self.byte_pos];
            const in_byte: u4 = @intCast(8 - @as(u4, self.bit_pos));
            const take: u4 = @min(in_byte, width - filled);
            const extracted: u8 = (cur >> self.bit_pos) & @as(u8, @intCast((@as(u16, 1) << take) - 1));
            result |= @as(u32, extracted) << filled;
            filled += take;
            const new_bit: u4 = @as(u4, self.bit_pos) + take;
            if (new_bit >= 8) {
                self.byte_pos += 1;
                self.bit_pos = 0;
            } else {
                self.bit_pos = @intCast(new_bit);
            }
        }
        return @intCast(result);
    }
};

/// Output policy that writes decoded bytes into a caller-supplied buffer.
/// Used by `decode`.
const BufferSink = struct {
    dest: []u8,

    inline fn emitCode(self: *BufferSink, dict: *const [MAX_ENTRIES]Entry, code: u16, pos: usize) DecodeError!usize {
        return emitString(dict, code, self.dest, pos);
    }
    inline fn emitByte(self: *BufferSink, byte: u8, pos: usize) DecodeError!usize {
        if (pos >= self.dest.len) return DecodeError.DestTooSmall;
        self.dest[pos] = byte;
        return pos + 1;
    }
    inline fn finish(self: *const BufferSink, total: usize) DecodeError!void {
        _ = self;
        _ = total;
    }
};

/// Output policy that only COUNTS decoded bytes and enforces an exact
/// expected length, without a destination buffer. Used by
/// `decodeExactExtent` so a caller can validate `decoded_len == N` (e.g.
/// a GIF frame's width*height) without materializing — and without being
/// forced to allocate — a possibly-enormous output.
const CountSink = struct {
    expected_len: usize,

    // Invariant: `pos <= expected_len` on entry (emits never let it pass),
    // so `expected_len - pos` is overflow-safe on every target.
    inline fn emitCode(self: *CountSink, dict: *const [MAX_ENTRIES]Entry, code: u16, pos: usize) DecodeError!usize {
        const len = dict[code].length;
        if (len > self.expected_len - pos) return DecodeError.DecodedLengthMismatch;
        return pos + len;
    }
    inline fn emitByte(self: *CountSink, byte: u8, pos: usize) DecodeError!usize {
        _ = byte;
        if (pos >= self.expected_len) return DecodeError.DecodedLengthMismatch;
        return pos + 1;
    }
    inline fn finish(self: *const CountSink, total: usize) DecodeError!void {
        if (total != self.expected_len) return DecodeError.DecodedLengthMismatch;
    }
};

/// The single LZW state machine, parameterized by an output policy (sink):
/// dictionary growth, KwKwK, variable code width, and the strict terminator
/// live here exactly once. `decode` and `decodeExactExtent` differ only in
/// their sink — there is no second LZW implementation.
///
/// complexity: O(n) in the decoded byte count.
const EndPolicy = enum { require_end, allow_clean_eof };

fn decodeGeneric(
    comptime SinkT: type,
    sink: *SinkT,
    profile: Profile,
    src: []const u8,
    end_policy: EndPolicy,
) DecodeError!CompatibilityReport {
    const clear = profile.clear_code;
    const end = profile.end_code;
    const first = profile.first_code;
    const early_adj: u32 = if (profile.width_growth == .early) 1 else 0;

    var dict: [MAX_ENTRIES]Entry = undefined;
    var lit: u16 = 0;
    while (lit < clear) : (lit += 1) {
        dict[lit] = .{ .prefix = null, .suffix = @intCast(lit), .length = 1 };
    }

    var next_code: u16 = first;
    var code_width: u4 = profile.initial_code_width;
    var reader = BitReader{ .data = src, .order = profile.bit_order };
    var prev_code: ?u16 = null;
    var di: usize = 0;
    var bits_consumed: usize = 0;

    while (true) {
        // STRICT TERMINATOR (ORACLE.md §"discrepancy"): the pre-lzwz
        // decoders effectively did `readCode(...) orelse break`, silently
        // succeeding at physical EOF before EOD/EOI. Reaching EOF here —
        // including a partial final code — means the mandatory terminator
        // was never read, which is incompleteness, not success. This holds
        // even for the count-only path when the count already equals the
        // expected length: only the terminator proves complete input.
        const code = reader.readCode(code_width) orelse {
            if (end_policy == .allow_clean_eof and reader.remainingBitsAreZero()) {
                try sink.finish(di);
                return .{
                    .report = .{ .decoded_len = di, .bits_consumed = bits_consumed },
                    .end_status = .clean_eof_without_end,
                };
            }
            return DecodeError.IncompleteSource;
        };
        bits_consumed += code_width;

        if (code == clear) {
            next_code = first;
            code_width = profile.initial_code_width;
            prev_code = null;
            continue;
        }
        if (code == end) break;

        // A data code must already be in the table (`< next_code`) or be
        // the very entry about to be added (`== next_code`, KwKwK). Any
        // higher value is an invalid forward reference.
        if (code > next_code) return DecodeError.MalformedCode;

        var k: u8 = undefined; // first byte of the string just emitted
        if (code == next_code) {
            // KwKwK: the code names the not-yet-added entry, whose string
            // is (string of prev) + (first byte of prev).
            const pc = prev_code orelse return DecodeError.MalformedCode;
            const fb = firstByte(&dict, pc);
            di = try sink.emitCode(&dict, pc, di);
            di = try sink.emitByte(fb, di);
            k = fb;
        } else {
            di = try sink.emitCode(&dict, code, di);
            k = firstByte(&dict, code);
        }

        // Add (prev + k) as the next entry, then apply the width-growth
        // rule. No entry is added on the first code after a clear/start
        // (prev_code == null) or once the table is full.
        if (prev_code) |pc| {
            if (next_code < MAX_ENTRIES) {
                dict[next_code] = .{ .prefix = pc, .suffix = k, .length = dict[pc].length + 1 };
                next_code += 1;
                const boundary: u32 = (@as(u32, 1) << code_width) - early_adj;
                if (next_code >= boundary and code_width < profile.max_code_width) {
                    code_width += 1;
                }
            }
        }
        prev_code = code;
    }

    try sink.finish(di);
    return .{
        .report = .{ .decoded_len = di, .bits_consumed = bits_consumed },
        .end_status = .end_code,
    };
}

/// Decode an LZW code stream under `profile` from `src` into the
/// caller-supplied `dest`, returning an exact `Report`. Never returns
/// `DecodedLengthMismatch` (that is the count-only path's error).
pub fn decode(profile: Profile, src: []const u8, dest: []u8) DecodeError!Report {
    var sink = BufferSink{ .dest = dest };
    return (try decodeGeneric(BufferSink, &sink, profile, src, .require_end)).report;
}

/// Count-only exact-extent decode: run the full LZW state machine but only
/// COUNT decoded bytes, requiring the total to equal `expected_len`
/// exactly. Takes no destination buffer, so a caller can prove a decoded
/// length (e.g. a GIF frame's width*height) and terminator-completeness
/// without allocating — or being exposed to — a possibly-enormous output.
///
/// Returns the same successful `Report` as `decode` when the length is
/// exact. Preserves `MalformedCode` and the strict `IncompleteSource`
/// (physical EOF before the terminator is incomplete even when the count
/// already equals `expected_len`). Output beyond `expected_len` is caught
/// mid-stream (no full-length work); output below it is caught at the
/// terminator; either is `DecodedLengthMismatch`. Never returns
/// `DestTooSmall`.
pub fn decodeExactExtent(profile: Profile, src: []const u8, expected_len: usize) DecodeError!Report {
    var sink = CountSink{ .expected_len = expected_len };
    return (try decodeGeneric(CountSink, &sink, profile, src, .require_end)).report;
}

/// Count decoded bytes through the shared state machine and tolerate a missing
/// end code only at clean zero-padded physical EOF and the exact caller-supplied
/// extent. This exists for container adapters with an explicit legacy warning
/// policy; strict callers should keep using `decodeExactExtent`.
pub fn decodeExactExtentAllowMissingEnd(
    profile: Profile,
    src: []const u8,
    expected_len: usize,
) DecodeError!CompatibilityReport {
    var sink = CountSink{ .expected_len = expected_len };
    return decodeGeneric(CountSink, &sink, profile, src, .allow_clean_eof);
}

/// Emit the string for `code` into `dest` at `pos`, bounds-checked before
/// any write so a too-small destination never writes out of bounds.
fn emitString(dict: *const [MAX_ENTRIES]Entry, code: u16, dest: []u8, pos: usize) DecodeError!usize {
    const len = dict[code].length;
    if (len > dest.len - pos) return DecodeError.DestTooSmall;
    var p = pos + len;
    var cur = code;
    while (true) {
        p -= 1;
        dest[p] = dict[cur].suffix;
        if (dict[cur].prefix) |pf| {
            cur = pf;
        } else break;
    }
    return pos + len;
}

/// First byte of the string a code represents (root of its prefix chain).
fn firstByte(dict: *const [MAX_ENTRIES]Entry, code: u16) u8 {
    var cur = code;
    while (dict[cur].prefix) |pf| cur = pf;
    return dict[cur].suffix;
}

test {
    // Pull in the sibling test files when this module is the test root
    // (i.e. `zig test src/lzwz.zig`); the build's dedicated test step also
    // compiles them directly with the "lzwz" import.
    std.testing.refAllDecls(@This());
}
