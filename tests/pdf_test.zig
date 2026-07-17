//! PDF LZWDecode profile tests.
//!
//! PDF 1.7 §7.4.4: MSB-first, 9→12-bit codes, clear 256 / EOD 257 /
//! first 258. The `EarlyChange` parameter selects width-growth timing;
//! the filter default is 1 (early). The real-world regression vector at
//! the bottom is an external oracle: a /LZWDecode SMask stream whose
//! expected bytes are pinned by qpdf's SHA-256, not by this decoder.

const std = @import("std");
const lzwz = @import("lzwz");
const h = @import("helpers.zig");

const talloc = std.testing.allocator;
const MSB = h.BitOrder.msb_first;

test "PDF LZWDecode: minimal valid stream (literal + EOD) decodes" {
    const src = try h.packUniform(talloc, MSB, 9, &.{ 65, 257 });
    defer talloc.free(src);
    var dest: [16]u8 = undefined;
    const r = try lzwz.decode(lzwz.Profile.pdf(true), src, &dest);
    try std.testing.expectEqualStrings("A", dest[0..r.decoded_len]);
}

test "PDF LZWDecode: data codes with NO EOD terminator is IncompleteSource" {
    const src = try h.packUniform(talloc, MSB, 9, &.{ 65, 66 }); // no 257
    defer talloc.free(src);
    var dest: [16]u8 = undefined;
    try std.testing.expectError(lzwz.DecodeError.IncompleteSource, lzwz.decode(lzwz.Profile.pdf(true), src, &dest));
}

test "PDF LZWDecode EarlyChange=1: crosses 9->10 bits at boundary 2^9-1" {
    var codes: [256]h.Code = undefined;
    var i: u16 = 0;
    while (i < 254) : (i += 1) codes[i] = .{ .v = i, .w = 9 };
    codes[254] = .{ .v = 0xAB, .w = 10 };
    codes[255] = .{ .v = 257, .w = 10 };
    const src = try h.pack(talloc, MSB, &codes);
    defer talloc.free(src);

    var dest: [512]u8 = undefined;
    const r = try lzwz.decode(lzwz.Profile.pdf(true), src, &dest);
    try std.testing.expectEqual(@as(usize, 255), r.decoded_len);
    for (0..254) |k| try std.testing.expectEqual(@as(u8, @intCast(k)), dest[k]);
    try std.testing.expectEqual(@as(u8, 0xAB), dest[254]);
}

test "PDF LZWDecode EarlyChange=0: crosses 9->10 bits one code later (boundary 2^9)" {
    var codes: [257]h.Code = undefined;
    var i: u16 = 0;
    while (i < 255) : (i += 1) codes[i] = .{ .v = i, .w = 9 };
    codes[255] = .{ .v = 0xAB, .w = 10 };
    codes[256] = .{ .v = 257, .w = 10 };
    const src = try h.pack(talloc, MSB, &codes);
    defer talloc.free(src);

    var dest: [512]u8 = undefined;
    const r = try lzwz.decode(lzwz.Profile.pdf(false), src, &dest);
    try std.testing.expectEqual(@as(usize, 256), r.decoded_len);
    for (0..255) |k| try std.testing.expectEqual(@as(u8, @intCast(k)), dest[k]);
    try std.testing.expectEqual(@as(u8, 0xAB), dest[255]);
}

// ---- External-oracle regression (ORACLE.md required test #6) ----
//
// A real /LZWDecode stream from sparkpost-invoice-INV00660896.pdf,
// object 17 (a 472x96 grayscale /SMask image): 1,585 compressed bytes →
// 45,312 decoded bytes, crossing all three width boundaries under the
// PDF default EarlyChange=1. The expected content is fixed by qpdf's
// SHA-256, an oracle wholly independent of this implementation.
test "PDF LZWDecode: real EarlyChange=1 SMask stream decodes to qpdf's SHA-256" {
    const raw_hex =
        "803f9fcff81412050383c260eff864361d0f87c2a25138a45613068b466351b8e4760b1e90486452" ++
        "3924964d0b93ca6552b9649a0d1884456213399cb62d309b4e639389d4f67d3f91cf28143a25025f" ++
        "179bcd2950ca2d0a8b3da753ea55396546a957ac46a8f289952e954dacd42c363b2476ad65b453e1" ++
        "b1fae452bd5fa259ed31eb95ceed6abbde6a75bb65badf35b8dea4b75c16165b84c3626414c98df6" ++
        "277fc050f118ac76532d55cbe66498c9855b2110b066a3393d169625a4d3666f98dc7e7e1da1d4e9" ++
        "f63b39ded36d0bd5e7b5d6bc0edf2bbedf6a3817adcd2777c2a0f0f91c3c372f9969e2d778fb0dbf" ++
        "3b9f79eb75eb304e8dfba7bde0f6babe2d2f775bdfc972bc9b4ecfaea5bccef1b77d4db7b7dd61fb" ++
        "7df43f1e97cfc0811fd00c0501c0902c0d03c1104c15039ff05c1d07c2108c2509c290ac2106c2d0" ++
        "cc350dc390ec150c43100c43031ff12c4d13c511443d05c4715c5d09c5b17c6519c6915c631ac711" ++
        "cc750141b104071bc7914c8514c767f48122c6723c9125c990f49526ca128c3f1147f04c872bc4d2" ++
        "2c9f294332dcb92fcc11e4c331cc32cc8d2ac112c4b12d4c9274db37cc92f4e139c5d1f4c534cd52" ++
        "1cd93a42d394f93fc6d4050524ca93bc193cc853dd070bd1746d09475210a47b42d2912511224773" ++
        "f51b4d5234ec194f54107ced4ac0b4bd311d53941d5350d4155d594052733d0d4b54d3355157d4b5" ++
        "c5752b5775ed475950f5ac4b455775757b5558f5d57f255855b473634f96859368da750d63335635" ++
        "2d9b694236e4e16f5ab36dc170c9b6bcd160d85625957258b7653d65cad6ddd55c5c7774b97aded3" ++
        "dc47665e54cd937c5f372e03475e13c59b79d5f806072461585d1f7dde383dfd63e1b8759f8b5058" ++
        "2dd15ae115662b8c4698fe410e6355a5d389d7d91d37954e992db58956f8a6596466738d87606719" ++
        "7e4f98e539acff9167d1852b7e6618be65a0e5ba44cb974096de8159dd7a55bfa94bf9be2183677a" ++
        "367baa4e3ae5efa1e23acc71a7c99b26bd516cf286ad73e4d8e65176ed3306cdb8cd1abe375363b6" ++
        "b6e9aaef725e991fdfb9e6e1beed5c256fbfc83a2ec77ff0dc2f1ba36edb6ef1b7ea3c7e19cb643b" ++
        "5ea1a6f03ad707cc705d04ebb06b1b77437a745ca7530ef111173bc5e8fd5c6bb9ee973737c0715d" ++
        "9f19d9775de4dd9c689b177badf7d17f69b8db1b6675d373dcaf8bd1f9f0df5b2375fe1f3fe8f59e" ++
        "c435e9e9dbcd5bed503f0685ee7ab90f77f17a5f4525d26ef4bfbd77fd5f4fe3b47c9dcfcdd8fe7f" ++
        "5ff3b4781b0f988047f40180500e0240580d0107fc0781502e0640d81d03e00c0982104e0a41582d" ++
        "05e0c41981704a0d41d83d07e1041f8250707f42480a3fe144298550ae15c2181909a174318210c2" ++
        "1943586d0de0d4348710ee1e43b81308e1441184b01e1644588b0f621c488910ea2544d89d086264" ++
        "4f8a514e0dc498491462345985312e2a4368a31763046181118a3246584700e2c45a8b317232c228" ++
        "db1be334708e513a33c028d31aa23c3d8bf1ce17c7c8fd1d23fc8186b1d62140a8f111a364828672" ++
        "2a4648391b23e0cc8489311243c2c913242434989352464dc9d81b24a3bc958b71ea4f4068f72965" ++
        "44a795123e5041b9450aa4bcab9552ae4dcb396920a56c8695f28e1e4b69152fa5bc8d981306384a" ++
        "38af2ba5dcc382f32a3f4cc98933667ca597325264cb195334660cce9b118220c939bd09e64cda82" ++
        "738a62cdb9693927344f9bb31e5d4d594936674cd79e32b242cf594d3866b4d29e727a744fb8f534" ++
        "e7bcee97b3127ecfe9d541a5fcf69432be7ccfca1126282d0f8bd42a644bba1b27688d12a0746a39" ++
        "43fa293b68b4ef96f4668e437a49496374dea1728a8bcb5a512e297c6d98d1a28ad0ca4539e98c7f" ++
        "a4f4e60c5009c140a1f504a791f29dd4382b4fa044f8a6f2caa351da9b1768f52aa6b4b2a5cf2a9f" ++
        "1c6abc54a911a2a551ba47566ac56089b4ce3b55392b4b64d545ac538eb5d07aa54829b55ea715b6" ++
        "a8574ac747e6a521ae5532bb453ad55f62155b8ed576a0cf0b015bac3c38b05046c258aa85626bbd" ++
        "9091d62e12d8da4d63ec9555b33082ca4e1aff596c359bb0b68a1759db2d44ed0da4b516aa0f551a" ++
        "670eacf568a216b2cbdb483b6ba9a570aa95eeab5b6b4b6fad6d78a035ead1d73b81142e3c39b854" ++
        "fee258eb53726dbdd0a7b72ea4d40b9d57ee95c1bb304c8080";

    var raw_buf: [1585]u8 = undefined;
    const raw = try std.fmt.hexToBytes(&raw_buf, raw_hex);
    try std.testing.expectEqual(@as(usize, 1585), raw.len);

    var dest: [45312]u8 = undefined;
    const r = try lzwz.decode(lzwz.Profile.pdf(true), raw, &dest);
    try std.testing.expectEqual(@as(usize, 45312), r.decoded_len);

    var hash: [32]u8 = undefined;
    std.crypto.hash.sha2.Sha256.hash(dest[0..r.decoded_len], &hash, .{});
    const expected = [_]u8{
        0xae, 0x21, 0x45, 0x78, 0xda, 0xbe, 0xf2, 0x61,
        0x3e, 0x19, 0xc6, 0x52, 0x6e, 0x94, 0x6c, 0xce,
        0x65, 0x76, 0xef, 0xe7, 0xaf, 0x1b, 0xdd, 0x0c,
        0xb2, 0xcb, 0x8d, 0xd7, 0x3b, 0xd8, 0x59, 0xd0,
    };
    try std.testing.expectEqualSlices(u8, &expected, &hash);
}
