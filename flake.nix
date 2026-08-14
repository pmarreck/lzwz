{
  description = "lzwz - strict, bounded, allocation-free LZW decoding core for TIFF, PDF, and GIF profiles (pure Zig)";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    flake-utils.url = "github:numtide/flake-utils";
    zig-overlay = {
      url = "github:mitchellh/zig-overlay";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = { self, nixpkgs, flake-utils, zig-overlay }:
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
      in
      {
        devShells.default = pkgs.mkShell {
          buildInputs = [ zig pkgs.hyperfine pkgs.ripgrep pkgs.fd ];
        };

        # Static library artifact (the public API is the "lzwz" Zig module).
        packages.default = pkgs.stdenv.mkDerivation {
          inherit pname version;
          src = self;
          nativeBuildInputs = commonNativeInputs;
          dontConfigure = true;
          buildPhase = ''
            export HOME="$TMPDIR"
            export ZIG_GLOBAL_CACHE_DIR=$TMPDIR/zig-cache
            mkdir -p $ZIG_GLOBAL_CACHE_DIR
            zig build --prefix $out -Doptimize=ReleaseFast
          '';
          dontInstall = true;
          dontFixup = true;
        };

        # Mechatron Prime evaluates these. `build` compiles the
        # library; `test` RUNS the full Zig unit suite.
        checks = {
          build = self.packages.${system}.default;
          test = pkgs.stdenv.mkDerivation {
            name = "${pname}-test";
            src = self;
            nativeBuildInputs = commonNativeInputs;
            dontConfigure = true;
            buildPhase = ''
              export HOME="$TMPDIR"
              export ZIG_GLOBAL_CACHE_DIR=$TMPDIR/zig-cache
              mkdir -p $ZIG_GLOBAL_CACHE_DIR
              export TERM=dumb
              timeout 600 zig build test || { echo "Tests failed or timed out"; exit 1; }
            '';
            installPhase = ''
              mkdir -p $out
              echo "tests passed" > $out/result
            '';
            dontFixup = true;
          };
        };
      });
}
