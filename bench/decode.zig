const std = @import("std");
const builtin = @import("builtin");
const lzwz = @import("lzwz");

const compressed_len = 1585;
const decoded_len = 45312;
const sample_count = 5;
const expected_sha256 = [_]u8{
    0xae, 0x21, 0x45, 0x78, 0xda, 0xbe, 0xf2, 0x61,
    0x3e, 0x19, 0xc6, 0x52, 0x6e, 0x94, 0x6c, 0xce,
    0x65, 0x76, 0xef, 0xe7, 0xaf, 0x1b, 0xdd, 0x0c,
    0xb2, 0xcb, 0x8d, 0xd7, 0x3b, 0xd8, 0x59, 0xd0,
};

const BenchmarkError = error{
    InvalidArguments,
    InvalidSize,
    OracleMismatch,
};

const Samples = struct {
    operations: [sample_count]u64,
    cpu_ns: [sample_count]u64,
    wall_ns: [sample_count]u64,
};

fn loadFixture(buffer: *[compressed_len]u8) ![]const u8 {
    const text = std.mem.trim(u8, @embedFile("fixtures/sparkpost_pdf.hex"), " \t\r\n");
    const bytes = try std.fmt.hexToBytes(buffer, text);
    if (bytes.len != compressed_len) return BenchmarkError.OracleMismatch;
    return bytes;
}

fn verifyOutput(output: []const u8) BenchmarkError!void {
    if (output.len != decoded_len) return BenchmarkError.OracleMismatch;
    var actual: [32]u8 = undefined;
    std.crypto.hash.sha2.Sha256.hash(output, &actual, .{});
    if (!std.mem.eql(u8, &actual, &expected_sha256)) {
        return BenchmarkError.OracleMismatch;
    }
}

fn decodeAndVerify(compressed: []const u8, output: *[decoded_len]u8) !void {
    const report = try lzwz.decode(lzwz.Profile.pdf(true), compressed, output);
    try verifyOutput(output[0..report.decoded_len]);
}

fn parseSizes(text: []const u8, storage: *[16]usize) BenchmarkError![]const usize {
    var count: usize = 0;
    var parts = std.mem.splitScalar(u8, text, ',');
    while (parts.next()) |part| {
        if (count == storage.len or part.len == 0) return BenchmarkError.InvalidSize;
        const size = std.fmt.parseUnsigned(usize, part, 10) catch {
            return BenchmarkError.InvalidSize;
        };
        if (size == 0 or size > 1_000_000) return BenchmarkError.InvalidSize;
        storage[count] = size;
        count += 1;
    }
    if (count == 0) return BenchmarkError.InvalidSize;
    return storage[0..count];
}

fn measure(
    io: std.Io,
    compressed: []const u8,
    output: *[decoded_len]u8,
    repetitions: usize,
) !Samples {
    var samples: Samples = undefined;
    for (0..sample_count) |sample_index| {
        const wall_start: std.Io.Clock.Timestamp = .now(io, .awake);
        const cpu_start: std.Io.Clock.Timestamp = .now(io, .cpu_process);

        var total_decoded: usize = 0;
        for (0..repetitions) |_| {
            const report = try lzwz.decode(lzwz.Profile.pdf(true), compressed, output);
            total_decoded += report.decoded_len;
        }

        const cpu_end: std.Io.Clock.Timestamp = .now(io, .cpu_process);
        const wall_end: std.Io.Clock.Timestamp = .now(io, .awake);
        std.mem.doNotOptimizeAway(total_decoded);

        if (total_decoded != repetitions * decoded_len) {
            return BenchmarkError.OracleMismatch;
        }
        try verifyOutput(output);

        const cpu_ns = cpu_start.durationTo(cpu_end).raw.toNanoseconds();
        const wall_ns = wall_start.durationTo(wall_end).raw.toNanoseconds();
        if (cpu_ns <= 0 or wall_ns <= 0) return BenchmarkError.OracleMismatch;

        samples.operations[sample_index] = @intCast(total_decoded);
        samples.cpu_ns[sample_index] = @intCast(cpu_ns);
        samples.wall_ns[sample_index] = @intCast(wall_ns);
    }
    return samples;
}

fn writeValues(writer: *std.Io.Writer, values: *const [sample_count]u64) !void {
    try writer.writeByte('[');
    for (values, 0..) |value, index| {
        if (index != 0) try writer.writeByte(',');
        try writer.print("{d}", .{value});
    }
    try writer.writeByte(']');
}

fn writeRow(writer: *std.Io.Writer, size: usize, samples: *const Samples) !void {
    try writer.print("{{\"size\":{d},\"samples\":{{\"operations\":", .{size});
    try writeValues(writer, &samples.operations);
    try writer.writeAll(",\"cpu_ns\":");
    try writeValues(writer, &samples.cpu_ns);
    try writer.writeAll(",\"wall_ns\":");
    try writeValues(writer, &samples.wall_ns);
    try writer.writeAll("}}");
}

pub fn main(init: std.process.Init) !void {
    if (builtin.mode != .ReleaseFast) {
        std.debug.print("DEBUG BUILD refused: benchmark requires ReleaseFast\n", .{});
        return BenchmarkError.InvalidArguments;
    }

    const io = init.io;
    const args = try init.minimal.args.toSlice(init.arena.allocator());

    var compressed_buffer: [compressed_len]u8 = undefined;
    const compressed = try loadFixture(&compressed_buffer);
    var output: [decoded_len]u8 = undefined;

    if (args.len == 2 and std.mem.eql(u8, args[1], "--self-test")) {
        try decodeAndVerify(compressed, &output);
        return;
    }
    if (args.len != 4) return BenchmarkError.InvalidArguments;

    var size_storage: [16]usize = undefined;
    const sizes = try parseSizes(args[2], &size_storage);
    _ = args[1]; // Case identity is owned and recorded by performance-profile.
    _ = args[3]; // The committed fixture is deterministic; the seed is recorded upstream.

    for (0..3) |_| try decodeAndVerify(compressed, &output);

    var stdout_buffer: [8192]u8 = undefined;
    var stdout_writer = std.Io.File.stdout().writer(io, &stdout_buffer);
    const stdout = &stdout_writer.interface;
    try stdout.writeAll("performance-ready/v1\n");
    try stdout.flush();

    try stdout.writeAll(
        "{\"schema\":\"performance-measurement/v1\",\"correct\":true," ++
            "\"build_mode\":\"ReleaseFast\",\"allocator_coverage\":" ++
            "\"decoder uses fixed caller-owned stack buffers and no allocator; argv arena excluded\"," ++
            "\"size_unit\":\"complete 45312-byte fixture decodes\",\"rows\":[",
    );
    for (sizes, 0..) |size, index| {
        if (index != 0) try stdout.writeByte(',');
        const samples = try measure(io, compressed, &output, size);
        try writeRow(stdout, size, &samples);
    }
    try stdout.writeAll("]}\n");
    try stdout.flush();
}

test "benchmark fixture matches the independent qpdf oracle" {
    var compressed_buffer: [compressed_len]u8 = undefined;
    const compressed = try loadFixture(&compressed_buffer);
    var output: [decoded_len]u8 = undefined;
    try decodeAndVerify(compressed, &output);
}

test "benchmark oracle rejects corrupted or skipped output" {
    var compressed_buffer: [compressed_len]u8 = undefined;
    const compressed = try loadFixture(&compressed_buffer);
    var output: [decoded_len]u8 = undefined;
    const report = try lzwz.decode(lzwz.Profile.pdf(true), compressed, &output);
    output[report.decoded_len / 2] ^= 1;
    try std.testing.expectError(
        BenchmarkError.OracleMismatch,
        verifyOutput(output[0..report.decoded_len]),
    );
    try std.testing.expectError(BenchmarkError.OracleMismatch, verifyOutput(output[0..0]));
}

test "benchmark sizes are bounded positive decimal repetitions" {
    var storage: [16]usize = undefined;
    const sizes = try parseSizes("16,32,64", &storage);
    try std.testing.expectEqualSlices(usize, &.{ 16, 32, 64 }, sizes);
    try std.testing.expectError(BenchmarkError.InvalidSize, parseSizes("0", &storage));
    try std.testing.expectError(BenchmarkError.InvalidSize, parseSizes("1,nope", &storage));
}
