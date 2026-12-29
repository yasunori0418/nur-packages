# tack → nix-update → nix fmt を一括で回すローカル更新用の app。
{
  perSystem =
    { pkgs, ... }:
    let
      update-packages = pkgs.writeShellApplication {
        name = "update-packages";
        runtimeInputs = with pkgs; [
          tack
          nix-update
          git
          nix
          jq
          yq-go
        ];
        text = builtins.readFile ./update-packages.sh;
      };
    in
    {
      apps.update-packages = {
        type = "app";
        program = "${update-packages}/bin/update-packages";
        meta.description = "Run tack update then nix-update --version=skip for all packages with vendor/npm/pnpm hashes";
      };
    };
}
