{ pkgs }:
let
  develop = import ./. { inherit pkgs; };
  native = import ./llvm.nix { inherit pkgs; };
  render = enable: import ./agents.nix { inherit pkgs enable; };
  extra = [ "languageTools" "ruby" "systemverilog" "languageExtras" "publishing" ];
  all = render (develop.enable ++ extra);
  writing = render [ "publishing" ];
  editors = render [ "languageExtras" ];
  disabled = (builtins.fromJSON (render [ "python" ]).files.".config/agents/lsp/opencode-v1.json").lsp;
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
assert all.languages.clangd.command == "${native.clangTools}/bin/clangd";
assert all.languages.mlir.command == "${native.llvm.mlir}/bin/mlir-lsp-server";
assert all.languages.pdll.command == "${native.llvm.mlir}/bin/mlir-pdll-lsp-server";
assert all.languages.tablegen.command == "${native.llvm.mlir}/bin/tblgen-lsp-server";
assert legacyWeb.languages.typescript.command == "typescript-language-server";
assert legacyWeb.languages.typescript.args == [ "--stdio" ];
assert pkgs.lib.all (name: !(builtins.hasAttr name (render develop.enable).languages))
  [ "nixd" "ruby-lsp" "svls" "nil" "marksman" "sqls" "dockerfile" "just" "html" "css"
    "json" "texlab" "tinymist" "harper" ];
assert builtins.attrNames writing.languages == [ "harper" "texlab" "tinymist" ];
assert builtins.attrNames editors.languages == [ "css" "dockerfile" "html" "json" "just" "marksman" "nil" "sqls" ];
assert writing.languages.harper.extensionToLanguage.".md" == "markdown";
assert editors.languages.nil.extensionToLanguage.".nix" == "nix";
assert !(all.languages ? nil) && !(all.languages.harper.extensionToLanguage ? ".md");
assert all.languages == (render (pkgs.lib.reverseList (develop.enable ++ extra))).languages;
assert disabled.dockerfile.disabled && disabled.texlab.disabled && disabled.tinymist.disabled;
assert !(disabled ? marksman) && !(disabled ? harper) && !(disabled ? sqls);
assert builtins.attrNames (render [ "ruby" ]).languages == [ "ruby-lsp" ];
assert builtins.attrNames (render [ "systemverilog" ]).languages == [ "svls" ];
assert all.languages.sourcekit-lsp.command ==
  (if pkgs.stdenv.hostPlatform.isDarwin then "/usr/bin/xcrun" else "sourcekit-lsp");
assert pkgs.lib.all (pkg: pkgs.lib.meta.availableOn pkgs.stdenv.hostPlatform pkg)
  (pkgs.lib.concatMap (name: develop.groups.${name}) extra);
{
  inherit script;
  nil = editors.languages.nil;
  inherit (all) languages files;
}
