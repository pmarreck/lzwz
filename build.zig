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

    // --- Tests ---
    const test_step = b.step("test", "Run all lzwz unit tests");

    // Root-module inline tests (refAllDecls sanity).
    const root_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/lzwz.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });
    test_step.dependOn(&b.addRunArtifact(root_tests).step);

    // Profile/behavior test files, each importing the public "lzwz" module.
    const test_files = [_][]const u8{
        "tests/core_test.zig",
        "tests/tiff_test.zig",
        "tests/pdf_test.zig",
        "tests/gif_test.zig",
        "tests/count_test.zig",
    };
    for (test_files) |tf| {
        const tmod = b.createModule(.{
            .root_source_file = b.path(tf),
            .target = target,
            .optimize = optimize,
        });
        tmod.addImport("lzwz", lzwz_mod);
        const t = b.addTest(.{ .root_module = tmod });
        test_step.dependOn(&b.addRunArtifact(t).step);
    }
}
