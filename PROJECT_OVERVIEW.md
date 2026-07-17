# LZWZ

`lzwz` is a strict, bounded, allocation-free LZW decoding core for distinct
wire-format profiles.  It centralizes dictionary behavior while making each
format's bit order, code-width growth, and terminator contract explicit.

Its first consumers are TIFF (`tiffz`), PDF, and GIF deep validation in
Mecha Validate.

## Terminology

- **Profile** — a declarative description of one LZW wire format: bit order
  (MSB/LSB-first), initial and maximum code width, the reserved clear/end
  codes, the first assignable dictionary code, and the code-width growth
  timing. Provided for TIFF 6.0, legacy ("old-style") TIFF, PDF `LZWDecode`
  (`EarlyChange` 0/1), and GIF (parameterized by `min_code_size`).
- **Terminator (EOD/EOI)** — the mandatory end-of-data / end-of-information
  code. It is the *only* proof that LZW input is complete.
- **Early vs late width growth** — whether the read width bumps at boundary
  `2^width - 1` (early: TIFF 6.0, PDF `EarlyChange=1`) or `2^width` (late:
  legacy TIFF, GIF, PDF `EarlyChange=0`).
- **KwKwK** — the LZW self-reference case where a code names the entry about
  to be added; its string is (previous string) + (first byte of previous
  string).
- **Report** — the exact decode result: decoded byte count plus source bit
  consumption, from which whole-bytes-consumed, padding bits, and trailing
  bytes derive.

## Non-negotiable contract

Reaching physical EOF before the mandatory EOD/EOI terminator — including a
partial final code, and even when the preceding data codes are ordinary and
valid — is `error.IncompleteSource`, **never** a successful (PASS) decode.
This is the discrepancy the whole project corrects: the four prior
implementations advertised an incomplete-source error but treated EOF as
success. Each profile retains a red-then-green missing-terminator regression.

## Ultimate goal

Be the single LZW dictionary engine across the fleet: `tiffz` and Validate
import `lzwz` and delete their private decoders, so there is exactly one
place where LZW correctness (and its terminator strictness) is defined and
tested.
