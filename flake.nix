{
  inputs = {
    flake-parts.url = "github:hercules-ci/flake-parts";
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    pre-commit-hooks-nix.url = "github:cachix/pre-commit-hooks.nix";
    pre-commit-hooks-nix.inputs.nixpkgs.follows = "nixpkgs";
    rust-overlay.url = "github:oxalica/rust-overlay";
    crane.url = "github:ipetkov/crane";
  };

  outputs = inputs:
    inputs.flake-parts.lib.mkFlake {inherit inputs;} {
      systems = ["x86_64-linux" "aarch64-linux" "x86_64-darwin" "aarch64-darwin"];

      imports = [
        inputs.pre-commit-hooks-nix.flakeModule
      ];

      perSystem = {
        config,
        pkgs,
        lib,
        ...
      }: let
        rust-pkgs = inputs.rust-overlay.overlays.default (pkgs // rust-pkgs) pkgs;

        rust = rust-pkgs.rust-bin.stable.latest.default;

        crane = (inputs.crane.mkLib pkgs).overrideToolchain rust;
        craneArgs = {
          pname = "aoc-cli";
          version = "unstable-2025-11-30";
          src = crane.cleanCargoSource (crane.path ./.);
          strictDeps = true;
        };
        cargoArtifacts = crane.buildDepsOnly (craneArgs
          // {
            cargoExtraArgs = "--workspace";
          });
      in {
        packages = rec {
          aoc-cli = crane.buildPackage (craneArgs
            // {
              inherit cargoArtifacts;
              meta.mainProgram = "aoc";
            });
          default = aoc-cli;
          rust-toolchain = rust;
        };

        pre-commit.settings.tools =
          lib.mapAttrs
          (_: lib.mkForce)
          {
            inherit (pkgs) alejandra;
            cargo = rust;
          };
        pre-commit.settings.hooks = {
          alejandra.enable = true;
          deadnix.enable = true;
          nil.enable = true;
          # cargo-check.enable = true;
        };

        devShells.default = pkgs.mkShell {
          packages = [rust pkgs.cargo-edit];
          shellHook = ''
            ${config.pre-commit.installationScript}
          '';
        };

        checks = {
          clippy = crane.cargoClippy (craneArgs
            // {
              inherit cargoArtifacts;
              cargoExtraArgs = "--workspace";
              cargoClippyExtraArgs = "--all-targets -- --deny warnings";
            });

          rustfmt = crane.cargoFmt (craneArgs
            // {
              cargoExtraArgs = "--all";
            });
        };

        formatter = pkgs.alejandra;
      };
    };
}
