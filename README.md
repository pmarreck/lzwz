# lzwz

[![Mechatron Prime CI](https://img.shields.io/endpoint?url=https%3A%2F%2Fthelio-nixos.tail66c90.ts.net%2Fbadges%2Flzwz.json&style=for-the-badge)](https://thelio-nixos.tail66c90.ts.net/mechatron-prime/)

A strict, bounded, allocation-free **LZW decoding core** in pure Zig — one
dictionary/code-width state machine shared by the distinct wire-format
profiles (TIFF 6.0, legacy TIFF, PDF `LZWDecode`, GIF). It centralizes the
dictionary behavior while making each format's bit order, code-width
growth, and terminator contract explicit.

First consumers: TIFF (`tiffz`), PDF, and GIF deep validation in Mecha
Validate.

## Why it exists

Every prior copy of this logic claimed that an incomplete LZW stream is an
error, but each decode loop effectively did:

```zig
const code = reader.readCode(width) orelse break; // silently succeeds at EOF
```

…so they reported **success with partial output** when physical EOF
occurred before the required EOD/EOI terminator. `lzwz` makes that failure
mode impossible: reaching EOF before the terminator — including a partial
final code — is `error.IncompleteSource`, never a success. A decoder has
not validated a stream merely by reaching EOF.

## Design

- **Pure, in-memory:** no filesystem, clock, global mutable state, or
  implicit allocator. The **caller supplies the output buffer**.
- **One state machine:** dictionary growth, KwKwK handling, variable code
  width, and terminator handling live only in `decode`. Format adapters
  pick a `Profile` and decide what to do with the decoded bytes — they do
  not duplicate any of it.
- **Declarative profiles:** every wire-format decision is an explicit
  field. There are no hidden format defaults.
- **Exact report:** `decode` returns decoded byte count plus the source
  bit consumption, from which byte/padding/trailing accounting derives so
  an adapter can enforce its own container rule on bytes *after* the
  terminator (TIFF strip padding, PDF EOD marker, etc.).

### Profiles

| Profile | Bit order | Initial width / codes | Width growth |
| --- | --- | --- | --- |
| `Profile.tiff6()`        | MSB-first | 9; clear 256, EOD 257, first 258 | early (`2^width - 1`) |
| `Profile.tiffLegacy()`   | LSB-first | 9; same codes | late (`2^width`) |
| `Profile.pdf(early)`     | MSB-first | 9; same codes | `early ? 2^width-1 : 2^width` (PDF default `EarlyChange = 1`) |
| `Profile.gif(min_code_size)` | LSB-first | `min_code_size + 1`; clear `2^m`, EOI `2^m+1`, first `2^m+2` | late, capped at 12 bits |

## API

```zig
const lzwz = @import("lzwz");

var out: [45312]u8 = undefined; // caller-owned, bounded
const report = try lzwz.decode(lzwz.Profile.pdf(true), compressed, &out);

report.decoded_len            // bytes written to out
report.bits_consumed          // source bits consumed incl. terminator
report.bytesConsumed()        // whole source bytes touched
report.paddingBits()          // unused bits in the final byte
report.trailingBytes(src.len) // bytes after the terminator's byte
```

`decode` returns `error{ MalformedCode, IncompleteSource, DestTooSmall }`:

- `MalformedCode` — invalid forward reference (code past the next table
  index) or invalid KwKwK state (self-reference with no previous code).
- `IncompleteSource` — physical EOF before the mandatory EOD/EOI, including
  a partial final code.
- `DestTooSmall` — the destination buffer is too small; no out-of-bounds
  write occurs (bounds are checked before every write).

### Count-only exact-extent decode

When you need to prove a decoded byte count without materializing (or being
forced to allocate) the output — e.g. validating a GIF frame whose declared
`width * height` may be ~4.3 GiB while your input is capped far below that —
use the count-only entry point. It runs the *same* state machine as `decode`
but only counts bytes and takes no destination buffer:

```zig
const report = try lzwz.decodeExactExtent(lzwz.Profile.gif(min_code_size), src, width * height);
// report.decoded_len == width * height, guaranteed on success.
```

Success requires the decoded length to equal `expected_len` exactly. Output
beyond it is rejected mid-stream (no full-length work, no allocation); output
below it is rejected at the terminator — both `error.DecodedLengthMismatch`.
`MalformedCode` and the strict `IncompleteSource` are preserved: physical EOF
before the terminator is `IncompleteSource` **even when the running count
already equals `expected_len`** — only a required terminator proves complete
input. It never returns `DestTooSmall`.

Container adapters with an explicit legacy-compatibility policy may instead
call `decodeExactExtentAllowMissingEnd`. It accepts a missing terminator only
when every complete code transition is valid and the decoded count is exact.
The returned `EndStatus` distinguishes an explicit end code from
`clean_eof_without_end`; short, overlong, and malformed inputs remain errors.
Residual sub-code bits cannot be classified without the missing end marker, so
the container's independently derived exact extent is the safety bound. The
strict APIs above are unchanged.

## Build & test

```sh
./test          # run the complete Zig unit suite
./build         # ReleaseFast static library -> .nix-out/build/lib/liblzwz.a
./build --debug # Debug static library -> .nix-out/build-debug/lib/liblzwz.a
nix build       # sandboxed library artifact -> result/lib/liblzwz.a
nix build .#checks.<system>.test   # sandboxed CI test derivation
```

Requires Zig 0.16.0 (pinned via `flake.nix` + zig-overlay). No Zig
dependencies. The wrappers build through Nix, and the underlying `zig build`
never touches the network, which keeps this a clean source for downstream Nix
fixed-output dependencies.

## Performance gate

`./bm` builds a pinned ReleaseFast Zig adapter and the shared
`performance-profile` engine through Nix, then measures the independently
verified real PDF fixture. It records exact decoded work plus CPU and wall time
for separate one-core and 12-core cohorts. Measurement history must live outside
the repository:

```sh
mkdir -p "$HOME/.local/state/performance-history"
export PERFORMANCE_HISTORY_URL="file://$HOME/.local/state/performance-history"
./bm --seed 15
```

A new cohort exits 3 as `UNBASELINED`; this is expected. Inspect the printed
record and exact work shape before explicitly accepting its run ID:

```sh
.nix-out/performance-profile/bin/performance-profile history --config profiling.json
.nix-out/performance-profile/bin/performance-profile accept --config profiling.json \
  --run '<reviewed-run-id>' --reason 'Reviewed decoder work and scaling'
```

No build, test, or benchmark command approves a baseline automatically.

## Consuming from another Zig project (Nix fixed-output)

`build.zig.zon`:

```zig
.lzwz = .{
    .url = "git+https://github.com/pmarreck/lzwz#<commit>",
    .hash = "<zig package hash>",
},
```

`build.zig`: `const lzwz = b.dependency("lzwz", .{...}).module("lzwz");`
then `your_module.addImport("lzwz", lzwz);`.

## Deferred audit decisions

Per the acceptance contract, `lzwz` does **not** invent new strictness
during this extraction beyond the mandatory terminator. Two items are left
as explicit audit decisions, to be tightened only with independent
compatibility evidence:

1. **Initial clear code.** A leading clear code is accepted but not
   *required* (real TIFF/PDF/GIF encoders emit one, but the state machine
   starts in a valid post-clear state regardless).
2. **Trailing pad bits.** Nonzero padding bits after the terminator are
   reported (`paddingBits`) but not rejected; the container format decides.
   The GIF `min_code_size = 1` corner uses the mainstream `>= 2^width`
   growth check rather than a special case.

## License

MIT © 2026 Peter Marreck
