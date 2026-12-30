{ pkgs, maxItems ? 1000, hours ? 72, excludedBundles ? [ "com.1password.1password" ], ... }:
let
  valid = builtins.isInt maxItems && maxItems > 0 && maxItems <= 1000
    && builtins.isInt hours && hours > 0 && hours <= 72
    && builtins.isList excludedBundles
    && builtins.all (x: builtins.isString x && builtins.match "[A-Za-z0-9.-]+" x != null) excludedBundles;
  clipboard = pkgs.stdenv.mkDerivation {
    pname = "workstation-clipboard";
    version = "1.0.0";
    src = ./Clipboard.swift;
    dontUnpack = true;
    nativeBuildInputs = [ pkgs.swift ];
    buildPhase = ''
      swiftc -parse-as-library "$src" -framework AppKit -framework ImageIO -o workstation-clipboard
    '';
    installPhase = ''
      mkdir -p "$out/bin"
      cp workstation-clipboard "$out/bin/"
    '';
  };
in
assert valid || throw "clipboard limits must be positive and at most 1000 items and 72 hours; bundle IDs must be valid strings";
{
  packages = [ clipboard ];
  command = "${clipboard}/bin/workstation-clipboard";
  homeManager = { ... }: {
    launchd.agents.workstation-clipboard = {
      enable = true;
      config = {
        ProgramArguments = [ "${clipboard}/bin/workstation-clipboard" "--serve" (toString maxItems) (toString hours) ] ++ excludedBundles;
        RunAtLoad = true;
        KeepAlive = true;
        ProcessType = "Interactive";
      };
    };
  };
}
