const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});

    // Default to ReleaseFast per project convention. `-Doptimize=Debug`
    // still works when explicitly requested.
    const optimize = b.option(
        std.builtin.OptimizeMode,
        "optimize",
        "Optimization mode (default: ReleaseFast)",
    ) orelse .ReleaseFast;

    // Public module for downstream Zig consumers: `dep.module("lzwz")`.
    const lzwz_mod = b.addModule("lzwz", .{
        .root_source_file = b.path("src/lzwz.zig"),
        .target = target,
        .optimize = optimize,
    });

    // A concrete static-library artifact so `nix build` / `zig build` has
    // an installable output. The public API is the Zig module above.
    const lib = b.addLibrary(.{
        .name = "lzwz",
        .linkage = .static,
        .root_module = lzwz_mod,
    });
    b.installArtifact(lib);

    const benchmark_mod = b.createModule(.{
        .root_source_file = b.path("bench/decode.zig"),
        .target = target,
        .optimize = optimize,
    });
    benchmark_mod.addImport("lzwz", lzwz_mod);
    const benchmark = b.addExecutable(.{
        .name = "lzwz-benchmark",
        .root_module = benchmark_mod,
    });
    const benchmark_step = b.step(
        "benchmark",
        "Install the decoder benchmark adapter",
    );
    benchmark_step.dependOn(&b.addInstallArtifact(benchmark, .{}).step);

    // --- Tests ---
    const test_step = b.step("test", "Run all lzwz unit tests");
    const test_binaries_step = b.step(
        "test-binaries",
        "Install all lzwz unit-test executables without running them",
    );

    // Root-module inline tests (refAllDecls sanity).
    const root_tests = b.addTest(.{
        .name = "lzwz-root-test",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/lzwz.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });
    test_step.dependOn(&b.addRunArtifact(root_tests).step);
    test_binaries_step.dependOn(&b.addInstallArtifact(root_tests, .{}).step);

    // Profile/behavior test files, each importing the public "lzwz" module.
    const test_files = [_]struct { name: []const u8, path: []const u8 }{
        .{ .name = "lzwz-core-test", .path = "tests/core_test.zig" },
        .{ .name = "lzwz-tiff-test", .path = "tests/tiff_test.zig" },
        .{ .name = "lzwz-pdf-test", .path = "tests/pdf_test.zig" },
        .{ .name = "lzwz-gif-test", .path = "tests/gif_test.zig" },
        .{ .name = "lzwz-count-test", .path = "tests/count_test.zig" },
        .{ .name = "lzwz-real-format-test", .path = "tests/real_format_test.zig" },
        .{ .name = "lzwz-benchmark-test", .path = "bench/decode.zig" },
    };
    for (test_files) |tf| {
        const tmod = b.createModule(.{
            .root_source_file = b.path(tf.path),
            .target = target,
            .optimize = optimize,
        });
        tmod.addImport("lzwz", lzwz_mod);
        const t = b.addTest(.{ .name = tf.name, .root_module = tmod });
        test_step.dependOn(&b.addRunArtifact(t).step);
        test_binaries_step.dependOn(&b.addInstallArtifact(t, .{}).step);
    }
}
