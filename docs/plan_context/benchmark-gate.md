# Decode benchmark gate

Build a separate `./bm` path that always benchmarks ReleaseFast code and never adds wall-clock timing to `./test`.

The gate measures both scaling and constant-factor cost over the committed Sparkpost PDF `LZWDecode` stream. qpdf independently established the 45,312-byte output and SHA-256 oracle. The adapter validates both outside each timed region, uses five in-process samples, and reports exact decoded bytes as work. ReleaseFast is enforced by the Nix package and refused at adapter runtime otherwise.

`profiling.json` declares separate one-core and 12-core cohorts. Exact-work cases require a 2x ratio for every adjacent doubling, so complexity evidence does not depend on scheduler load or a noisy timing threshold. Fixed-size CPU and wall cases compare constant-factor cost against explicitly approved external history. The first valid observation is deliberately `UNBASELINED`; review its work shape and raw samples, then approve only its printed run ID with a reason. Changing the fixture, definition, sizes, adapter, source tree, or hardware cohort creates a new identity instead of silently moving the baseline.

SIMD checkpoint: the decoder's code width, dictionary insertion, prefix-chain expansion, and next code all depend on the preceding code. That dependency-ordered state machine is the dominant work in this gate, so SIMD changes are deferred unless profiling isolates an independent byte-copy or hash hot path. The benchmark itself remains single-threaded in both CPU-affinity cohorts.

The implementation should reuse the public decoder API and independent encoded vectors. Benchmark-only code must not create a second LZW encoder or decoder state machine.
