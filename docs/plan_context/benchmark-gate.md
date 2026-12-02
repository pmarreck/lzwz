# Decode benchmark gate

Build a separate `./bm` path that always benchmarks ReleaseFast code and never adds wall-clock timing to `./test`.

The gate must measure both scaling and constant-factor cost over deterministic valid streams. Scaling evidence should distinguish linear work from accidental superlinear growth without trusting a single elapsed-time threshold. Constant-factor comparisons need recorded CPU and wall time, enough repetitions to expose noise, and an explicit baseline-update procedure. The benchmark must prove it is not running a Debug build.

The implementation should reuse the public decoder API and independent encoded vectors. Benchmark-only code must not create a second LZW encoder or decoder state machine.
