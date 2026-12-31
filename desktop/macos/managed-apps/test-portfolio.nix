# Evaluate on any platform without importing a host configuration.
{ pkgs }:
let
  full = import ./portfolio.nix { inherit pkgs; };
  narrow = import ./portfolio.nix { inherit pkgs; select = [ "etcher" ]; };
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
assert !builtins.elem full.pins.unity-editor.id ids;
assert full.pins.fl-studio.pkg == "Install FL Studio.pkg";
assert ollama.src.outPath == full.installers.ollama.outPath;
assert ollama.version == full.pins.ollama.version;
true
