# treefmt.nix
{ pkgs, ... }:
{
  # Used to find the project root
  projectRootFile = "flake.nix";
  settings.global.excludes = [ ".tack/default.nix" ];
  programs = {
    nixfmt = {
      enable = true;
      package = pkgs.nixfmt;
    };
    statix = {
      enable = true;
      excludes = [
        ".direnv"
      ];
    };
    prettier = {
      enable = true;
      package = pkgs.prettier;
    };
  };
}
