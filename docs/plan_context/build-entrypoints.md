# Canonical build and test entry points

The current `./build` and `./test` scripts compile through `nix develop -c zig build`. Current project policy requires `nix build` to construct artifacts and test prerequisites. A dev shell remains useful for focused compiler diagnostics but is not a second build backend.

`./build` must select the optimized package output and retain a project-local output link. `./test` must prepare exact test executables through Nix, then execute them locally so a cached derivation cannot masquerade as a fresh test run. The check derivation may run the same executables inside its sandbox for CI.
