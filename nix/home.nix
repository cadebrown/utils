{ config, pkgs, lib, ... }:
let
  cfg = config.workstation;
  profile = import ./profile.nix (cfg.profile // { inherit pkgs; inherit (cfg) excludedFiles; });
  login = ''
    . "${config.home.sessionVariablesPackage}/etc/profile.d/hm-session-vars.sh"
  '';
  files = profile.files // lib.optionalAttrs cfg.manageLoginFiles {
    ".profile" = login;
    ".zprofile" = login;
    ".bash_profile" = login + (profile.files.".bash_profile" or "");
  };
in {
  options.workstation = {
    enable = lib.mkEnableOption "the shared workstation profile";
    profile = lib.mkOption {
      type = lib.types.attrs;
      default = {};
      description = "Arguments to mkProfile, resolved against this Home Manager package set.";
    };
    manageLoginFiles = lib.mkEnableOption "POSIX, Zsh and Bash login files using Home Manager session variables";
    excludedFiles = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [];
      description = "Home-relative paths owned elsewhere during migration.";
    };
  };
  config = lib.mkIf cfg.enable (lib.mkMerge [
    (import ../integrations/history-service.nix { inherit pkgs lib; inherit (profile) history; })
    {
      assertions = [{
        assertion = !(profile.history.enabled && builtins.elem ".memex/config.toml" cfg.excludedFiles);
        message = "Automatic history indexing requires the managed local Memex configuration.";
      }];
      home.packages = profile.packages;
      home.sessionVariables = profile.sessionVariables;
      home.file = (lib.optionalAttrs (!(builtins.elem ".config/setup/environment" cfg.excludedFiles)) {
        ".config/setup/environment".source = profile.library;
      }) // (lib.mapAttrs (_: text: { inherit text; force = false; })
        (builtins.removeAttrs files cfg.excludedFiles))
        // (lib.mapAttrs (_: source: { inherit source; force = false; })
          (builtins.removeAttrs (profile.skillSources // profile.editorSources) cfg.excludedFiles));
      fonts.fontconfig.enable = true;
    }
  ]);
}
