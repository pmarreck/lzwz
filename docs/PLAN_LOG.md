# PLAN LOG

Completed items retired from `PLAN.md`, preserved with their original section path.

- [x] [Completed] Ran `./test`, `./build`, and both Mechatron target derivations; published lzwz 0.3.0, verified `origin/yolo`, observed exact-commit Mechatron success in 34 seconds, and delivered durable pin/contract notes to `tiffz` and Validate. Recipient acknowledgment has not yet been claimed. Completed 2026-08-14 13:57 EDT.
- [x] [Completed] Documented the container-scoped `decodeExactExtentAllowMissingEnd` contract in `ORACLE.md`; independent exact extent, valid complete code transitions, and explicit warning status bound the exception while strict APIs remain strict. Completed 2026-08-14 13:55 EDT.
- [x] [Completed] Removed the stale hard-coded test count and advanced the public package version to 0.3.0 in both Zig and Nix metadata. Completed 2026-08-14 13:55 EDT.
- [x] [Completed] Replaced `eachDefaultSystem` with the supported Nix host set, added the exact-commit Mechatron Prime build/test manifest and canonical badge, and verified whole-flake evaluation plus both targets. Completed 2026-08-14 13:55 EDT.
- [x] [Completed] `decodeExactExtentAllowMissingEnd`: one shared state machine now reports explicit EOD versus clean zero-padded physical EOF at an exact decoded extent. Classifier tests reject short, overlong, and invalid-forward-code members; strict APIs remain strict. Required by tiffz warning 14. Completed 2026-08-05 01:47 EDT.
- [x] [Completed] `decodeExactExtent` (count-only exact-extent, v0.2.0): runs the SAME state machine as `decode` via a comptime output sink (BufferSink vs CountSink) — no second LZW impl. Validates `decoded_len == expected_len` with no destination buffer; `DecodedLengthMismatch` for over/under; preserves strict `IncompleteSource` (EOF before terminator even when count already equals expected). Red-then-green, 5 new tests, 29/29 pass. (2026-07-17 ~18:55 EST)
- [x] [Completed] Publish public GitHub repo `pmarreck/lzwz`, push `yolo`, report pin + package hash to the coordinating agent. (2026-07-17 ~18:22 EST)
- [x] [Completed] Implement the strict shared LZW decoder from `ORACLE.md`, TDD-first, with independent known-answer vectors. Red state observed (5 terminator-omission tests failed against the EOF-tolerant "initial" behavior with partial-output success), then made green by the one-line strict fix. 24/24 tests pass. (2026-07-17 ~18:17 EST)
- [x] [Completed] MIT scaffolding: `build.zig` (ReleaseFast default), `build.zig.zon` (no deps), `flake.nix` (zig-overlay 0.16, `packages.default` + `checks.build`/`checks.test`), `./build`, `./test`, LICENSE, README. Sandboxed `nix build` and `nix build .#checks.<sys>.test` both pass. (2026-07-17 ~18:17 EST)
- [x] [Completed] Declarative `Profile` (bit order, initial/max width, clear/end/first, growth timing) for TIFF 6.0, legacy TIFF, PDF `EarlyChange` 0/1, GIF. Caller-supplied bounded output; exact `Report` (decoded_len, bits_consumed, bytesConsumed, paddingBits, trailingBytes). Sole dictionary/code-width state machine in the core. (2026-07-17)

## Retired 2026-12-02

- [x] [Recently completed] `tiffz` imports `lzwz`, validates TIFF geometry, preserves warning 14, and pins lzwz 0.3.0 at tiffz commit `388dee45` (evidence: docs/plan_context/migration-evidence.md; done 2026-12-02 17:58 EST).
- [x] [Recently completed] Validate routes TIFF, PDF, and GIF through the shared core and removed its private decoders at Validate commit `924075817` (evidence: docs/plan_context/migration-evidence.md; done 2026-12-02 17:58 EST).
- [x] [Recently completed] Reconciled Validate commit `0277abb73` signed Bali measurements with current mutation vocabulary: the July dense `shotgun` result remains historical and corresponds to today’s `nuke` operator (evidence: docs/plan_context/migration-evidence.md; done 2026-12-02 17:58 EST).
