{
  description = "A flake enabling tooling for clash-formal-playground";
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    clash-compiler.url = "github:clash-lang/clash-compiler";
    clash-protocols-src = {
      url = "github:clash-lang/clash-protocols";
      flake = false;
    };
    clash-cores = {
      url = "github:clash-lang/clash-cores";
      inputs.clash-compiler.follows = "clash-compiler";
      inputs.clash-protocols-src.follows = "clash-protocols-src";
    };
    ecpprog.url = "github:diegodiv/ecpprog";
  };
  outputs = { nixpkgs, ecpprog, flake-utils, clash-compiler, clash-cores, ... }:
    flake-utils.lib.eachDefaultSystem (system:
      let
        # The GHC version you would like to use
        # This has to be be one of the supported versions of clash-compiler
        compiler-version = "ghc9124";

        pkgs = import nixpkgs {
          inherit system;
        };

        # Import the normal and Haskell package set from clash-compiler
        clash-pkgs = ((import clash-compiler.inputs.nixpkgs {
          inherit system;
        }).extend clash-compiler.overlays.${compiler-version})."clashPackages-${compiler-version}";

        # Patch programs to be the correct version we want
        overlay = final: prev:
          let
            clash-cores-pkgs = clash-cores.overlays.${system}.default final prev;
          in
          clash-cores-pkgs // {
            clash-cores = pkgs.haskell.lib.dontCheck clash-cores-pkgs.clash-cores;

            clash-prelude = pkgs.haskell.lib.dontCheck prev.clash-prelude;

            clash-shockwaves = pkgs.haskell.lib.dontCheck (final.callHackageDirect {
              pkg = "clash-shockwaves";
              ver = "1.0.1";
              sha256 = "sha256-EeZ6lm83Uv/oO5LnDvC7Ii9rA10jLU0Xdj3IcWHv/n8=";
            } {});

            clash-ila = prev.developPackage {
              root = ./ila;
              overrides = _: _: final;
            };
          };

        ila-cli = import ./ila-cli/Cargo.nix {
          nixpkgs = nixpkgs;
          pkgs = pkgs;
        };

        # General packages from nixpkgs
        hs-pkgs = clash-pkgs.extend overlay;
      in
      {
        devShells.default = hs-pkgs.shellFor {
          packages = p: [
            p.clash-ila
          ];

          nativeBuildInputs =
            [
              # For interacting with the OrangeCrab board.
              pkgs.yosys
              pkgs.trellis
              pkgs.nextpnr
              pkgs.gnumake

              # Haskell stuff
              hs-pkgs.cabal-install
              hs-pkgs.haskell-language-server

              # Rust subproject
              pkgs.cargo
              pkgs.rustc
              pkgs.clippy

              # Surfer to view VCD
              pkgs.surfer

              # Program the FPGA
              ecpprog.defaultPackage.${system}
            ]
          ;
        };
        packages = {
          clash-ila = hs-pkgs.clash-ila;
          ila-cli = ila-cli;

          default = hs-pkgs.clash-ila;
        };
        apps.default = {
          type = "app";
          program = "${ila-cli.rootCrate.build}/bin/ila-cli";
        };
      });
}
