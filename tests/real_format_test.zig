//! Independent real-format payloads extracted from TIFF and GIF containers.
//! See fixtures/real/README.md for source hashes, tools, and license details.

const std = @import("std");
const lzwz = @import("lzwz");

fn expectSha256(expected_hex: []const u8, bytes: []const u8) !void {
    var expected: [32]u8 = undefined;
    _ = try std.fmt.hexToBytes(&expected, expected_hex);
    var actual: [32]u8 = undefined;
    std.crypto.hash.sha2.Sha256.hash(bytes, &actual, .{});
    try std.testing.expectEqualSlices(u8, &expected, &actual);
}

test "real TIFF 6.0 libtiff strip matches independently decoded RGB bytes" {
    const source_hex = std.mem.trim(
        u8,
        @embedFile("fixtures/real/tiff-predictor1-strip.hex"),
        " \t\r\n",
    );
    var source_buffer: [3837]u8 = undefined;
    const source = try std.fmt.hexToBytes(&source_buffer, source_hex);
    try expectSha256(
        "99de09c3b104464c74a25193d883b245053fa3cebb15eaa864ee338a2d3bf881",
        source,
    );

    var decoded: [3072]u8 = undefined;
    const report = try lzwz.decode(lzwz.Profile.tiff6(), source, &decoded);
    try std.testing.expectEqual(decoded.len, report.decoded_len);
    try expectSha256(
        "35f323fdad117a6aa11a008af50b1e7740759d9f76497ab83e051833dc9bd874",
        decoded[0..report.decoded_len],
    );
}

test "real GIF large-code stream matches giflib raster indices" {
    const source_hex = std.mem.trim(
        u8,
        @embedFile("fixtures/real/gif-large-codes-image.hex"),
        " \t\r\n",
    );
    var source_buffer: [6259]u8 = undefined;
    const source = try std.fmt.hexToBytes(&source_buffer, source_hex);
    try expectSha256(
        "73e578a1f26fb6a4b5d64189202f5af72f69bd5715294a095c64e649a9dc9050",
        source,
    );

    var decoded: [10000]u8 = undefined;
    const report = try lzwz.decode(lzwz.Profile.gif(7), source, &decoded);
    try std.testing.expectEqual(decoded.len, report.decoded_len);
    try expectSha256(
        "1a8fa850a102e9b9f50119c3d26d3394a18f9b608ae64f6f13a18a3178ede1dc",
        decoded[0..report.decoded_len],
    );
}
