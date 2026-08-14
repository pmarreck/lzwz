# LZWZ Oracle — strict shared decoder contract

`lzwz` is the one pure-Zig LZW decoding engine consumed by `tiffz` and
Validate.  This is an acceptance contract, not implementation notes: tests
must prove every requirement below before consumers are migrated.

## The discrepancy being corrected

All current copies claim that an incomplete LZW code stream is an error, but
their decode loops effectively do this:

```zig
const code = reader.readCode(width) orelse break;
```

They consequently report success when physical EOF occurs before the required
EOD/EOI code:

| Current implementation | Advertised outcome | Actual outcome |
| --- | --- | --- |
| `validate/src/core/lzw_decoder.zig` (PDF) | `UnexpectedEndOfData` | successful partial output |
| `validate/src/core/tiff_lzw_decoder.zig` (TIFF fallback) | `UnexpectedEndOfData` | successful partial output |
| `tiffz/src/compressions/lzw.zig` | `SourceTooShort` | successful partial output |

The same failure mode must be impossible in the common core and must have a
regression for every public profile.  A decoder has **not** validated an LZW
stream merely because it reached physical EOF.

## Public model

The core must contain the one dictionary/code-width state machine.  Format
adapters may select a declarative profile and decide what to do with decoded
bytes, but may not duplicate bit reading, dictionary growth, KwKwK handling,
or terminator handling.

- Pure in-memory Zig; no filesystem, clock, global mutable state, or implicit
  allocator.
- Caller supplies the output buffer.  Decode returns an exact report including
  decoded byte count and compressed-stream consumption/padding information.
- Error values distinguish at least malformed codes, incomplete source before
  required terminator, and too-small destination.
- A profile makes explicit bit order, initial code width, clear/end codes,
  first dictionary code, and code-width growth timing.  Hidden format defaults
  are forbidden.

Required profiles:

| Profile | Bit order | Initial width / codes | Width growth |
| --- | --- | --- | --- |
| TIFF 6.0 | MSB-first | 9; clear 256, EOD 257, first 258 | TIFF early change: boundary `2^width - 1` |
| TIFF legacy | LSB-first | same codes | legacy/later boundary `2^width` |
| PDF `LZWDecode` | MSB-first | 9; clear 256, EOD 257, first 258 | explicit PDF `EarlyChange` 0 or 1 (default 1) |
| GIF | LSB-first | `min_code_size + 1`; clear/end/first derived from it | GIF growth rule, capped at 12 bits |

An EOD/EOI terminator is mandatory in all profiles.  If it cannot be read in
full before physical EOF, return the incomplete-source error.  Once EOD/EOI
is seen, do not silently consume data after it: report remaining bytes and
padding so the format adapter can enforce its own container rule.  Do not
invent a new strict rule for initial-clear or trailing-pad-bit values during
this extraction; record those as separate audit decisions with compatibility
evidence.

## Count-only exact-extent entry point

Some adapters must prove a decoded byte count without materializing the
output.  A GIF Image Descriptor may declare `width * height` approaching
4.3 GiB while the validator caps input at ~100 MiB; allocating a full output
merely to count it would be a decompression-bomb / OOM regression.

The core therefore exposes a second public entry point that runs the **same**
dictionary/code-width state machine as the buffered decode — no second LZW
implementation — but only counts emitted bytes and takes no destination
buffer:

```zig
pub fn decodeExactExtent(profile: Profile, src: []const u8, expected_len: usize) DecodeError!Report
```

Contract:

- Success requires the decoded byte count to equal `expected_len` exactly,
  returning the same `Report` the buffered decode would.
- Output beyond `expected_len` is rejected mid-stream (no full-length work,
  no allocation) with a distinct `DecodedLengthMismatch`; output below it is
  rejected at the terminator with the same error.
- `MalformedCode` and the strict `IncompleteSource` are preserved.  Physical
  EOF before the terminator is `IncompleteSource` **even when the running
  count already equals `expected_len`** — only a required terminator proves
  complete LZW input.

## Container-scoped missing-end compatibility

Some containers have a legacy warning policy for members whose independently
derived decoded extent is exact but whose end code is absent. Such adapters may
call `decodeExactExtentAllowMissingEnd`; the strict `decode` and
`decodeExactExtent` contracts above remain unchanged.

This compatibility entry point runs the same decoder state machine and returns
an `EndStatus` that distinguishes an explicit end code from
`clean_eof_without_end`. Acceptance requires all of these conditions:

1. The caller supplies an exact expected length derived independently from the
   container geometry or equivalent trusted metadata.
2. Decoded output reaches that length exactly. Short and overlong output are
   `DecodedLengthMismatch`.
3. Every complete code transition is valid. Invalid forward references and
   invalid KwKwK states remain `MalformedCode`.
4. Physical EOF occurs cleanly between complete codes. A partial final code
   remains `IncompleteSource`.

The missing end marker prevents classification of residual sub-code bits as
padding. The independently derived exact extent is therefore the safety bound,
and the adapter must preserve the returned missing-end status as an explicit
compatibility warning rather than silently reporting a strict success.

## Required red-to-green tests

Before implementation, add a test for each profile that contains valid data
codes but omits EOD/EOI.  Each must fail against the old/initial code and pass
only when it returns the incomplete-source error.  Also prove:

1. Minimal valid streams with an explicit terminator decode successfully.
2. A partial final code is incomplete, never a successful terminator.
3. Invalid forward references and invalid KwKwK state are malformed.
4. Destination exhaustion is an error with no out-of-bounds write.
5. Each width-growth rule crosses its first boundary correctly.
6. Existing real PDF `EarlyChange=1` regression data still decodes exactly.
7. A deterministic format-specific good corpus passes after migration.

The test naming and comments must identify the corresponding specification
variant.  Tests must use independent known code vectors / format fixtures;
they must not derive both encoder and expected answer from the decoder under
test.

## Migration acceptance

1. `tiffz` imports `lzwz` and removes `src/compressions/lzw.zig`; its TIFF
   6.0 and legacy warnings remain precise.
2. Validate imports `lzwz` for PDF and GIF and deletes
   `src/core/lzw_decoder.zig`, `src/core/tiff_lzw_decoder.zig`, and the
   private GIF dictionary/bitstream decoder.  TIFF deep validation goes only
   through `tiffz` — no fallback path.
3. Preserve Validate's public error classification/messages unless the new
   strict terminal-marker finding genuinely changes a corrupt file from PASS
   to FAIL.
4. `tiffz` additionally compares each decoded TIFF strip/tile length to the
   exact extent declared by its image geometry where that calculation is
   unambiguous.  Unsupported geometry must be explicitly diagnosed, not
   guessed.
5. Full green suites are required for `lzwz`, `tiffz`, and Validate; then run
   signed sniper/bolter/shotgun measurements for `bali.tif` and record the
   evidence without claiming that a syntactically valid bit flip is detectable
   absent a checksum.

## Non-goals for the first migration

- Re-encoding/compression.
- A broad reader-compatibility downgrade.  A documented mainstream-reader
  exception may become a specific WARN only after independent evidence.
- Silently keeping two LZW dictionary engines as a temporary compatibility
  path.  The migration either uses `lzwz` or is incomplete.
