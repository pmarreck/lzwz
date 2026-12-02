# PLAN

Open work is ordered by priority. Completed history lives in `docs/PLAN_LOG.md`; supporting evidence lives in `docs/plan_context/`.

## Next

- [ ] Add a deterministic ReleaseFast scaling and constant-factor benchmark gate for `decode` (context: docs/plan_context/benchmark-gate.md).
- [ ] Add independently produced real TIFF and GIF fixtures with provenance and expected decoded bytes (context: docs/plan_context/real-format-corpus.md).

## Recently completed

- [x] Made `./build` and `./test` consume canonical Nix outputs while preserving fresh local test execution (evidence: `./test`, `./build`, and `nix build .#checks.x86_64-linux.test --no-link`; done 2026-12-02 18:07 EST).
- [x] Validate routes TIFF, PDF, and GIF through the shared core and removed its private decoders at Validate commit `924075817` (evidence: docs/plan_context/migration-evidence.md; done 2026-12-02 17:58 EST).
- [x] Reconciled Validate commit `0277abb73` signed Bali measurements with current mutation vocabulary: the July dense `shotgun` result remains historical and corresponds to today’s `nuke` operator (evidence: docs/plan_context/migration-evidence.md; done 2026-12-02 17:58 EST).
