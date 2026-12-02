{
  description = "lzwz - strict, bounded, allocation-free LZW decoding core for TIFF, PDF, and GIF profiles (pure Zig)";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    flake-utils.url = "github:numtide/flake-utils";
    zig-overlay = {
      url = "github:mitchellh/zig-overlay";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    performance-profiling.url = "github:pmarreck/performance_profiling/ecf713b81a74a51f76719bf9debc44fe23a0b331";
  };

  outputs = { self, nixpkgs, flake-utils, zig-overlay, performance-profiling }:
    flake-utils.lib.eachSystem [
      "x86_64-linux"
      "aarch64-linux"
      "aarch64-darwin"
    ] (system:
      let
        pkgs = nixpkgs.legacyPackages.${system};
        zig = zig-overlay.packages.${system}."0.16.0";
        isDarwin = pkgs.stdenv.isDarwin;
        pname = "lzwz";
        version = "0.3.0";

        # lzwz has NO Zig dependencies (pure, self-contained), so there is
        # no fixed-output dep derivation to stage — `zig build` never
        # touches the network. This keeps it a clean, sandbox-friendly
        # source for downstream Nix fixed-output consumers (tiffz, Validate).
        commonNativeInputs = [ zig ]
          ++ pkgs.lib.optionals isDarwin [ pkgs.darwin.cctools pkgs.apple-sdk ];

        buildPackage = optimize: pkgs.stdenv.mkDerivation {
          inherit pname version;
          src = self;
          nativeBuildInputs = commonNativeInputs;
          dontConfigure = true;
          buildPhase = ''
            export HOME="$TMPDIR"
            export ZIG_GLOBAL_CACHE_DIR=$TMPDIR/zig-cache
            mkdir -p $ZIG_GLOBAL_CACHE_DIR
            zig build --prefix $out -Doptimize=${optimize}
          '';
          dontInstall = true;
          dontFixup = true;
        };

        testExecutables = pkgs.stdenv.mkDerivation {
          name = "${pname}-test-executables-${version}";
          src = self;
          nativeBuildInputs = commonNativeInputs;
          dontConfigure = true;
          buildPhase = ''
            export HOME="$TMPDIR"
            export ZIG_GLOBAL_CACHE_DIR=$TMPDIR/zig-cache
            mkdir -p $ZIG_GLOBAL_CACHE_DIR
            zig build test-binaries --prefix $out -Doptimize=ReleaseSafe
          '';
          dontInstall = true;
          dontFixup = true;
        };

        benchmarkPackage = pkgs.stdenv.mkDerivation {
          name = "${pname}-benchmark-${version}";
          src = self;
          nativeBuildInputs = commonNativeInputs;
          dontConfigure = true;
          buildPhase = ''
            export HOME="$TMPDIR"
            export ZIG_GLOBAL_CACHE_DIR=$TMPDIR/zig-cache
            mkdir -p $ZIG_GLOBAL_CACHE_DIR
            zig build benchmark --prefix $out -Doptimize=ReleaseFast
          '';
          dontInstall = true;
          dontFixup = true;
        };
      in
      {
        devShells.default = pkgs.mkShell {
          buildInputs = [
            zig
            pkgs.hyperfine
            pkgs.ripgrep
            pkgs.fd
            performance-profiling.packages.${system}.default
          ];
        };

        # Static library artifacts (the public API is the "lzwz" Zig module).
        packages = {
          default = buildPackage "ReleaseFast";
          debug = buildPackage "Debug";
          test-executables = testExecutables;
          benchmark = benchmarkPackage;
          performance-profile = performance-profiling.packages.${system}.default;
        };

        # Mechatron Prime evaluates these. `build` compiles the
        # library; `test` RUNS the full Zig unit suite.
        checks = {
          build = self.packages.${system}.default;
          test = pkgs.stdenv.mkDerivation {
            name = "${pname}-test";
            src = self;
            nativeBuildInputs = [ pkgs.bash pkgs.coreutils pkgs.findutils pkgs.ripgrep ];
            dontConfigure = true;
            buildPhase = ''
              export TERM=dumb
              test_count=0
              for test_bin in ${testExecutables}/bin/*; do
                test -x "$test_bin"
                "$test_bin"
                test_count=$((test_count + 1))
              done
              test "$test_count" -gt 0

              ${benchmarkPackage}/bin/lzwz-benchmark --self-test

              for cli_test in tests/cli/*; do
                if test -f "$cli_test" && test -x "$cli_test"; then
                  PERFORMANCE_PROFILE="${performance-profiling.packages.${system}.default}/bin/performance-profile" \
                    bash "$cli_test"
                fi
              done
            '';
            installPhase = ''
              mkdir -p $out
              echo "tests passed" > $out/result
            '';
            dontFixup = true;
          };
          benchmark = benchmarkPackage;
        };
      });
}
