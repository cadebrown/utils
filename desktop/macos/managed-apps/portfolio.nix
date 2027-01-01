# Installer files are separate targets. Selecting this module never mounts a
# disk, registers an app, runs an installer or touches an existing account.
{ pkgs, select ? null, unityChannel ? "stable" }:
let
  inherit (pkgs) lib;
  channels = import ./unity-editors.nix;
  catalog = (import ./vendor-pins.nix) // { unity-editor = channels.${unityChannel}; };
  names = if select == null then builtins.attrNames catalog else select;
  selected = builtins.genericClosure {
    startSet = map (key: { inherit key; }) names;
    operator = item: map (key: { inherit key; }) (catalog.${item.key}.requires or []);
  };
  pins = lib.genAttrs (map (item: item.key) selected) (name: catalog.${name});
  validName = name: builtins.all
    (part: builtins.match "[A-Za-z0-9][A-Za-z0-9 ._+-]*" part != null)
    (lib.splitString "/" name);
  validId = id: builtins.match "[a-zA-Z0-9][a-zA-Z0-9.-]*" id != null;
  valid = app:
    builtins.match "https://[^[:space:]]+" app.url != null
    && builtins.match "[0-9a-f]{64}" app.sha256 != null
    && builtins.match "[A-Z0-9]{10}" app.team != null
    && validId app.id
    && (!(app ? receipt) || (validId app.receipt.id && app.receipt.version != ""
      && (!(app.receipt ? role) || (app.receipt.role == "alternative" && app ? standaloneName))))
    && (!(app ? standaloneName) || validName app.standaloneName)
    && (!(app ? registration) || builtins.match "[A-Za-z0-9.-]+[.]plist" app.registration != null)
    && builtins.all (path:
      lib.hasPrefix "~/Library/Application Support/" path && lib.hasSuffix ".app" path
      && validName (lib.removePrefix "~/" path)) (app.secondaryPaths or [])
    && (!(app ? pkg) || builtins.match "[A-Za-z0-9][A-Za-z0-9 ._+-]*[.]pkg" app.pkg != null)
    && (!(app ? pkgHash) || builtins.match "[0-9a-f]{64}" app.pkgHash != null)
    && (!(app ? installerId) || validId app.installerId)
    && (!(app ? optionalComponent) || (
      app ? pkgHash && app ? receipt && validId app.optionalComponent.id
      && app.choiceId != app.optionalComponent.choiceId))
    && builtins.elem app.format [ "zip" "dmg" "pkg" ]
    && validName app.name
    && app.version != "";
  manifest = pkgs.writeText "mac-app-pins.json" (builtins.toJSON pins);
  command = pkgs.writeShellApplication {
    name = "workstation-mac-apps";
    runtimeInputs = [ pkgs.jq ];
    text = ''
      readonly manifest=${manifest}
      ${builtins.readFile ./portfolio.sh}
    '';
    meta = {
      description = "Review signed Mac app releases and stage individual verified installers";
      platforms = [ "aarch64-darwin" ];
    };
  };
  unity = import ./unity-cli.nix { inherit pkgs; hub = pins.unity-hub; };
in
assert pkgs.stdenv.hostPlatform.system == "aarch64-darwin";
assert builtins.hasAttr unityChannel channels;
assert builtins.all (name: builtins.hasAttr name catalog) names;
assert builtins.length names == builtins.length (lib.unique names);
assert builtins.all valid (builtins.attrValues pins);
{
  inherit pins manifest;
  # Generic system-app validation accepts unique bundle IDs with a short
  # version and a flat /Applications destination. Use the portfolio checks
  # for Steam's bootstrap build and for versioned editor and suite folders.
  systemApps = builtins.map (app: { inherit (app) name id version team; }
      // lib.optionalAttrs (app ? secondaryPaths) { inherit (app) secondaryPaths; })
    (builtins.filter (app: !(app.bootstrapOnly or false)
      && !(lib.hasInfix "/" app.name)) (builtins.attrValues pins));
  installers = lib.mapAttrs (_: app: pkgs.fetchurl {
    inherit (app) url sha256;
  }) pins;
  packages = [ command ] ++ lib.optional (pins ? unity-hub) unity;
}
