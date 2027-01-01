{ pkgs }:
let
  packages = enable: import ./default.nix { inherit pkgs enable; };
  names = xs: map (p: p.pname) xs;
  system = pkgs.stdenv.hostPlatform.system;
  mac = system == "aarch64-darwin";
  kimi = builtins.head (packages [ "kimi" ]);
  devin = builtins.head (packages [ "devin" ]);
  editors = (import ../. {
    inherit pkgs;
    packageNames = [ "code-cursor" "cursor-cli" "grok-build" "antigravity-cli" ];
  }).packages;
  editor = builtins.elemAt editors 0;
  cursor = builtins.elemAt editors 1;
  grok = builtins.elemAt editors 2;
  agy = builtins.elemAt editors 3;
  fixedHash = p: builtins.match "[0-9a-f]{64}" p.src.outputHash != null;
  bad = builtins.tryEval (builtins.length (packages [ "unknown" ]));
  unsupportedPkgs = pkgs // { stdenv = pkgs.stdenv // { hostPlatform = pkgs.stdenv.hostPlatform // { system = "aarch64-linux"; }; }; };
  unsupported = builtins.tryEval (builtins.length (import ./default.nix { pkgs = unsupportedPkgs; enable = [ "kimi" ]; }));
in
assert packages [ ] == [ ];
assert names (pkgs.lib.take 4 editors) == [ "cursor" "cursor-cli" "grok-build" "antigravity-cli" ];
assert builtins.map (client: client.meta.mainProgram) (pkgs.lib.take 4 editors)
  == [ "grok-build" "cursor-agent" "grok" "agy" ];
assert !mac || editor.meta.mainDarwinApp == "Grok Build.app";
assert pkgs.lib.versionAtLeast editor.version "3.37.9";
assert pkgs.lib.versionAtLeast cursor.version "0-unstable-2026-12-29";
assert pkgs.lib.versionAtLeast grok.version "1.0.122";
assert pkgs.lib.versionAtLeast agy.version "1.6.7";
assert grok.meta.priority == (pkgs.lib.lowPrio pkgs.grok-build).meta.priority;
assert grok.meta.priority > (cursor.meta.priority or pkgs.lib.meta.defaultPriority);
assert (import ./editor-clis.nix { pkgs = unsupportedPkgs; }) == {};
assert names (packages [ "kimi" "kimi" ]) == [ "kimi-code" ];
assert names (packages [ "kimi" "devin" ]) == [ "kimi-code" "devin-cli" ];
assert fixedHash kimi && fixedHash devin;
assert kimi.src.url == "https://code.kimi.ai/kimi-code/binaries/${kimi.version}/kimi-code-${if mac then "darwin-arm64" else "linux-x64"}";
assert devin.src.url == "https://static.devin.ai/cli/${devin.version}/devin-${devin.version}-${if mac then "aarch64-apple-darwin" else "x86_64-unknown-linux"}.tar.gz";
assert pkgs.lib.hasInfix "--set KIMI_CODE_NO_AUTO_UPDATE 1" kimi.installPhase;
assert pkgs.lib.hasInfix "share/licenses/kimi-code/LICENSE" kimi.installPhase;
assert kimi.meta.license.free && !devin.meta.license.free;
assert !bad.success;
assert !unsupported.success;
true
