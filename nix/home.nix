{ config, pkgs, lib, ... }:
let
  cfg = config.workstation;
  profile = import ./profile.nix (cfg.profile // { inherit pkgs; });
in {
  options.workstation = {
    enable = lib.mkEnableOption "the shared workstation profile";
    profile = lib.mkOption {
      type = lib.types.attrs;
      default = {};
      description = "Arguments to mkProfile, resolved against this Home Manager package set.";
    };
    excludedFiles = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [];
      description = "Home-relative paths owned elsewhere during migration.";
    };
  };
  config = lib.mkIf cfg.enable {
    home.packages = profile.packages;
    home.file = lib.mapAttrs (_: text: { inherit text; force = false; })
      (builtins.removeAttrs profile.files cfg.excludedFiles);
    fonts.fontconfig.enable = true;
  };
}
