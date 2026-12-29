{ pkgs }:
let
  develop = import ./. { inherit pkgs; };
  render = enable: import ./agents.nix { inherit pkgs enable; };
  extra = [ "languageTools" "ruby" "systemverilog" ];
  all = render (develop.enable ++ extra);
  legacyWeb = import ./agents.nix {
    pkgs = pkgs // { typescript.version = "6.0.0"; };
    enable = [ "web" ];
  };
  subset = render [ "python" "python" ];
  java = pkgs.lib.findFirst (p: p.name == "jdtls-project")
    (throw "Missing project launcher") develop.groups.java;
  # Exercise the real launcher body against a local jdtls argument recorder.
  script = builtins.replaceStrings
    [ "${pkgs.coreutils}/bin/" "${pkgs.jdt-language-server}/bin/" ] [ "" "" ] java.text;
in
assert (render [ ]).files == { };
assert (render [ "webExtras" "rustExtras" ]).languages == { };
assert !(builtins.tryEval (builtins.deepSeq (render [ "unknown" ]).files true)).success;
assert subset == render [ "python" ];
assert builtins.attrNames subset.languages == [ "ruff" "ty" ];
assert legacyWeb.languages.typescript.command == "typescript-language-server";
assert legacyWeb.languages.typescript.args == [ "--stdio" ];
assert pkgs.lib.all (name: !(builtins.hasAttr name (render develop.enable).languages))
  [ "nixd" "ruby-lsp" "svls" ];
assert builtins.attrNames (render [ "ruby" ]).languages == [ "ruby-lsp" ];
assert builtins.attrNames (render [ "systemverilog" ]).languages == [ "svls" ];
assert all.languages.sourcekit-lsp.command ==
  (if pkgs.stdenv.hostPlatform.isDarwin then "/usr/bin/xcrun" else "sourcekit-lsp");
assert pkgs.lib.all (pkg: pkgs.lib.meta.availableOn pkgs.stdenv.hostPlatform pkg)
  (pkgs.lib.concatMap (name: develop.groups.${name}) extra);
{
  inherit script;
  inherit (all) languages files;
}
