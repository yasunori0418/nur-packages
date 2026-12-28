{
  description = "My personal NUR repository";
  # 実体は .tack/pins.toml。利用側の follows と nix-unit の --override-input を受けるための空の宣言。
  inputs = {
    empty = {
      url = "file:///dev/null";
      flake = false;
    };
    deno-overlay.follows = "empty";
    flake-parts.follows = "empty";
    nix-unit.follows = "empty";
    nixpkgs.follows = "empty";
    rust-overlay.follows = "empty";
    sara.follows = "empty";
    treefmt-nix.follows = "empty";
    vim-overlay.follows = "empty";
    worktrunk.follows = "empty";
    xremap-flake.follows = "empty";
  };

  nixConfig = {
    extra-substituters = [
      "https://cache.nixos.org/"
      "https://nix-community.cachix.org"
      "https://yasunori0418.cachix.org"
      "https://cache.manic.systems"
    ];

    extra-trusted-public-keys = [
      "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
      "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
      "yasunori0418.cachix.org-1:mC1j+M5A6063OHaOB5bH2nS0BiCW/BJsSRiOWjLeV9o="
      "cache.manic.systems-1:s6OZanN8Us8vRi0jVivP3qlMn0cYHBjBALKrNe5nH8s="
    ];
  };

  outputs =
    { self, ... }@args:
    let
      pins =
        removeAttrs
          ((import ./.tack) {
            overrides = args.tackOverrides or { };
            flakeInputs = args;
          })
          [
            "_meta"
            "_patched"
            "__functor"
          ];
      inputs = pins // {
        # flake-parts の inputs' は self.inputs を参照する。
        self = self // {
          inputs = pins;
        };
      };
    in
    inputs.flake-parts.lib.mkFlake { inherit inputs; } {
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
          inputs',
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
              # nixpkgs の tack 2.0.0 は flakeInputs に対応せず、入れ子の評価で無限再帰する。
              inputs'.tack.packages.tack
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
              "flake-parts/nixpkgs-lib" = inputs.nixpkgs;
              "nix-unit/nixpkgs" = inputs.nixpkgs;
              "nix-unit/treefmt-nix" = inputs.treefmt-nix;
              "nix-unit/nix-github-actions" = inputs.nixpkgs; # 取得を防ぐための仮の値。評価されない。
              "treefmt-nix/nixpkgs" = inputs.nixpkgs;
            };
            tests.lib = import ./lib/default_test.nix { inherit pkgs; };
          };
        };
    };
}
