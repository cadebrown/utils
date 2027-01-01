# Evaluate on any platform without importing a host configuration.
{ pkgs }:
let
  full = import ./portfolio.nix { inherit pkgs; };
  narrow = import ./portfolio.nix { inherit pkgs; select = [ "etcher" ]; };
  suite = import ./portfolio.nix { inherit pkgs; select = [ "cinema4d" ]; };
  empty = import ./portfolio.nix { inherit pkgs; select = []; };
  invalid = select: !(builtins.tryEval
    (builtins.deepSeq (import ./portfolio.nix { inherit pkgs select; }).pins true)).success;
  ids = map (p: p.id) full.systemApps;
  ollama = import ./ollama.nix { inherit pkgs; };
in
assert builtins.attrNames full.installers == builtins.attrNames full.pins;
assert builtins.all (n: builtins.match "[a-z0-9-]+" n != null) (builtins.attrNames full.pins);
assert builtins.attrNames narrow.pins == [ "etcher" ];
assert builtins.attrNames narrow.installers == [ "etcher" ];
assert builtins.attrNames suite.installers == [ "cinema4d" "maxon-app" ];
assert builtins.elem full.pins.maxon-app.id ids;
assert full.pins.maxon-app.id != full.pins.maxon-app.installerId;
assert full.pins.maxon-app.signedDisk;
assert full.pins.cinema4d.registration == "MaxonCinema4D${full.pins.cinema4d.version}.plist";
assert builtins.any (app: app.id == full.pins.instantview.id &&
  app.secondaryPaths == full.pins.instantview.secondaryPaths) full.systemApps;
assert builtins.length narrow.systemApps == 1;
assert builtins.length full.packages == 2;
assert builtins.length narrow.packages == 1;
assert empty.systemApps == [] && empty.pins == {};
assert invalid [ "unlisted" ] && invalid [ "etcher" "etcher" ];
assert builtins.length ids == builtins.length (pkgs.lib.unique ids);
assert !builtins.elem full.pins.steam.id ids && full.pins.steam.bootstrapOnly;
assert builtins.elem full.pins.fl-studio.id ids;
assert !builtins.elem full.pins.cinema4d.id ids;
assert full.pins.etcher.previousName == "balenaEtcher";
assert full.pins.drive.pkg == "GoogleDrive.pkg";
assert full.pins.unity-editor.format == "pkg";
assert full.pins.unity-editor.pkg == "Unity-${full.pins.unity-editor.version}.pkg";
assert full.pins.unity-editor.build == full.pins.unity-editor.version;
assert full.pins.unity-editor.receipt.version != full.pins.unity-editor.version;
assert full.pins.unity-editor.choiceId != full.pins.unity-editor.receipt.id;
assert full.pins.unity-editor.standaloneName == "Unity/Unity-${full.pins.unity-editor.version}/Unity";
assert !builtins.elem full.pins.unity-editor.id ids;
assert full.pins.fl-studio.pkg == "Install FL Studio.pkg";
assert full.pins.fl-studio.receipt.id != full.pins.fl-studio.optionalComponent.id;
assert ollama.src.outPath == full.installers.ollama.outPath;
assert ollama.version == full.pins.ollama.version;
true
