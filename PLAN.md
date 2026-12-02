# PLAN

Open work is ordered by priority. Completed history lives in `docs/PLAN_LOG.md`; supporting evidence lives in `docs/plan_context/`.

## Next

- Nothing currently queued.

## Recently completed

- [x] Added independently produced real TIFF and GIF LZW streams with source/tool provenance and libtiff/giflib decoded-byte SHA oracles (evidence: `tests/fixtures/real/README.md` and `./test`; done 2026-12-02 18:34 EST).
- [x] Added a deterministic ReleaseFast exact-work scaling gate and external-history CPU/wall gate for `decode` across one-core and 12-core cohorts (evidence: `./test`, sandbox check, and six valid `UNBASELINED` records from `./bm --seed 15`; done 2026-12-02 18:25 EST).
- [x] Made `./build` and `./test` consume canonical Nix outputs while preserving fresh local test execution (evidence: `./test`, `./build`, and `nix build .#checks.x86_64-linux.test --no-link`; done 2026-12-02 18:07 EST).
