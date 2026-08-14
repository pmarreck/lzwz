---
purpose: Track lzwz work items — the strict shared LZW decoder and its migration.
audience: both
maintained_by: agent
---

# LZWZ — Plan

## In progress

- [ ] (none — lzwz 0.3.0 pins are delivered; sibling acknowledgment and repins
      remain external)

## Completed

- [x] Ran `./test`, `./build`, and both Mechatron target derivations; published
      lzwz 0.3.0, verified `origin/yolo`, observed exact-commit Mechatron success
      in 34 seconds, and delivered durable pin/contract notes to `tiffz` and
      Validate. Recipient acknowledgment has not yet been claimed. Completed
      2026-08-14 13:57 EDT.
- [x] Documented the container-scoped `decodeExactExtentAllowMissingEnd`
      contract in `ORACLE.md`; independent exact extent, valid complete code
      transitions, and explicit warning status bound the exception while strict
      APIs remain strict. Completed 2026-08-14 13:55 EDT.
- [x] Removed the stale hard-coded test count and advanced the public package
      version to 0.3.0 in both Zig and Nix metadata. Completed 2026-08-14 13:55
      EDT.
- [x] Replaced `eachDefaultSystem` with the supported Nix host set, added the
      exact-commit Mechatron Prime build/test manifest and canonical badge, and
      verified whole-flake evaluation plus both targets. Completed 2026-08-14
      13:55 EDT.
- [x] `decodeExactExtentAllowMissingEnd`: one shared state machine now reports
      explicit EOD versus clean zero-padded physical EOF at an exact decoded
      extent. Classifier tests reject short, overlong, and invalid-forward-code
      members; strict APIs remain strict. Required by
      tiffz warning 14. Completed 2026-08-05 01:47 EDT.

- [x] `decodeExactExtent` (count-only exact-extent, v0.2.0): runs the SAME
      state machine as `decode` via a comptime output sink (BufferSink vs
      CountSink) — no second LZW impl. Validates `decoded_len == expected_len`
      with no destination buffer; `DecodedLengthMismatch` for over/under;
      preserves strict `IncompleteSource` (EOF before terminator even when
      count already equals expected). Red-then-green, 5 new tests, 29/29 pass.
      (2026-07-17 ~18:55 EST)
- [x] Publish public GitHub repo `pmarreck/lzwz`, push `yolo`, report pin +
      package hash to the coordinating agent. (2026-07-17 ~18:22 EST)

- [x] Implement the strict shared LZW decoder from `ORACLE.md`, TDD-first,
      with independent known-answer vectors. Red state observed (5
      terminator-omission tests failed against the EOF-tolerant "initial"
      behavior with partial-output success), then made green by the one-line
      strict fix. 24/24 tests pass. (2026-07-17 ~18:17 EST)
- [x] MIT scaffolding: `build.zig` (ReleaseFast default), `build.zig.zon`
      (no deps), `flake.nix` (zig-overlay 0.16, `packages.default` +
      `checks.build`/`checks.test`), `./build`, `./test`, LICENSE, README.
      Sandboxed `nix build` and `nix build .#checks.<sys>.test` both pass.
      (2026-07-17 ~18:17 EST)
- [x] Declarative `Profile` (bit order, initial/max width, clear/end/first,
      growth timing) for TIFF 6.0, legacy TIFF, PDF `EarlyChange` 0/1, GIF.
      Caller-supplied bounded output; exact `Report` (decoded_len,
      bits_consumed, bytesConsumed, paddingBits, trailingBytes). Sole
      dictionary/code-width state machine in the core. (2026-07-17)

## Migration queue (owned by the coordinating agent, not lzwz)

- [ ] `tiffz` imports `lzwz`, deletes `src/compressions/lzw.zig`; TIFF 6.0 +
      legacy warnings stay precise; strip/tile length vs image geometry check.
- [ ] Validate imports `lzwz` for PDF + GIF; deletes `lzw_decoder.zig`,
      `tiff_lzw_decoder.zig`, and the private GIF decoder; TIFF deep
      validation goes only through `tiffz` (no fallback path).
- [ ] Full green suites for lzwz + tiffz + Validate; signed
      sniper/bolter/shotgun measurements for `bali.tif`.

## Follow-ups / nice-to-have

- [ ] `./bm` scaling-ratio + constant-factor perf gate (MFIC metamorphic;
      `// complexity: O(n)` claim already on `decode`). Deferred so the
      correctness suite stays free of wall-clock timing.
- [ ] A deterministic per-format "good corpus" of real fixtures (TIFF strip,
      GIF frame) once the devshell fixture toolchain is wired — complements
      the hand-authored KATs and the qpdf-oracle PDF vector.

## Key findings

- The real Sparkpost `EarlyChange=1` /LZWDecode SMask stream (qpdf SHA-256
  oracle) **passes under the strict terminator rule** — it carries a proper
  EOD(257). So strict decoding catches truncation without rejecting valid
  real-world files. This is the migration-safety evidence for PDF.
