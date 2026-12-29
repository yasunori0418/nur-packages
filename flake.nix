{
  description = "My personal NUR repository";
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
      # 依存は flake の inputs ではなく .tack/pins.toml で管理する。
      # tackOverrides は、tack を使う利用側からの follows を受け取る。
      pins =
        removeAttrs
          ((import ./.tack) {
            overrides = args.tackOverrides or { };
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
              # .tack/default.nix と版を揃えるため、nixpkgs 版ではなく上流の pin を使う。
              inputs'.tack.packages.tack
            ];
          };

          # formatter と checks.treefmt を定義する。
          treefmt.imports = [ ./treefmt.nix ];

          # checks.nix-unit と tests.systems.<system> を定義する。
          # check は sandbox 内で flake を再評価する。flake の inputs が無く依存を --override-input で
          # 渡せないため、tack が pin を取得できるようネットワークを許可する。
          nix-unit = {
            allowNetwork = true;
            tests.lib = import ./lib/default_test.nix { inherit pkgs; };
          };
        };
    };
}
