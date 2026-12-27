{
  description = "My personal NUR repository";
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    flake-parts = {
      url = "github:hercules-ci/flake-parts";
      inputs.nixpkgs-lib.follows = "nixpkgs";
    };
    nix-unit = {
      url = "github:nix-community/nix-unit";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    treefmt-nix = {
      url = "github:numtide/treefmt-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    vim-overlay.url = "github:kawarimidoll/vim-overlay";
    deno-overlay = {
      url = "github:haruki7049/deno-overlay";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    xremap-flake.url = "github:xremap/nix-flake";
    rust-overlay.url = "github:oxalica/rust-overlay";
    sara = {
      url = "github:cledouarec/sara";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    worktrunk = {
      url = "github:max-sixty/worktrunk";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.rust-overlay.follows = "rust-overlay";
    };
  };

  nixConfig = {
    extra-substituters = [
      "https://cache.nixos.org/"
      "https://nix-community.cachix.org"
      "https://yasunori0418.cachix.org"
    ];

    extra-trusted-public-keys = [
      "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
      "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
      "yasunori0418.cachix.org-1:mC1j+M5A6063OHaOB5bH2nS0BiCW/BJsSRiOWjLeV9o="
    ];
  };

  outputs =
    inputs@{ flake-parts, ... }:
    flake-parts.lib.mkFlake { inherit inputs; } {
      imports = [
        inputs.treefmt-nix.flakeModule
        inputs.nix-unit.modules.flake.default
        ./apps
      ];
      systems = [
        "aarch64-darwin"
        "aarch64-linux"
        "x86_64-linux"
      ];
      perSystem =
        {
          config,
          lib,
          pkgs,
          ...
        }:
        {
          legacyPackages = import ./default.nix { inherit pkgs inputs; };
          packages = lib.filterAttrs (_: lib.isDerivation) config.legacyPackages;

          devShells.default = pkgs.mkShell {
            # `bats --recursive apps` を手元で実行できるようにする。
            inputsFrom = [ config.checks.bats ];
            packages = with pkgs; [
              nvfetcher
              nix-update
              cachix
              config.nix-unit.package
            ];
          };

          # formatter と checks.treefmt を定義する。
          treefmt.imports = [ ./treefmt.nix ];

          # checks.nix-unit と tests.systems.<system> を定義する。
          # check は sandbox 内で flake を再評価するため、mkFlake の評価に必要な input を渡す。
          nix-unit = {
            inputs = {
              inherit (inputs)
                nixpkgs
                flake-parts
                treefmt-nix
                nix-unit
                ;
            };
            tests.lib = import ./lib/default_test.nix { inherit pkgs; };
          };
        };
    };
}
