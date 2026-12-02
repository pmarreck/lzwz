# PLAN

Open work is ordered by priority. Completed history lives in `docs/PLAN_LOG.md`; supporting evidence lives in `docs/plan_context/`.

## Next

- [ ] Add independently produced real TIFF and GIF fixtures with provenance and expected decoded bytes (context: docs/plan_context/real-format-corpus.md).

## Recently completed

- [x] Added a deterministic ReleaseFast exact-work scaling gate and external-history CPU/wall gate for `decode` across one-core and 12-core cohorts (evidence: `./test`, sandbox check, and six valid `UNBASELINED` records from `./bm --seed 15`; done 2026-12-02 18:25 EST).
- [x] Made `./build` and `./test` consume canonical Nix outputs while preserving fresh local test execution (evidence: `./test`, `./build`, and `nix build .#checks.x86_64-linux.test --no-link`; done 2026-12-02 18:07 EST).
- [x] Reconciled Validate commit `0277abb73` signed Bali measurements with current mutation vocabulary: the July dense `shotgun` result remains historical and corresponds to today’s `nuke` operator (evidence: docs/plan_context/migration-evidence.md; done 2026-12-02 17:58 EST).
