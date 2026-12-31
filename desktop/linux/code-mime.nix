# NixOS fallback associations, lower priority than a user's mimeapps.list.
# Keep ambiguous audiovisual, project, directory and executable types out.
{ lib }:
let
  sourceTypes = builtins.fromJSON (builtins.readFile ../../editors/openers/text-types.json);
  supplemental = map (suffix: "text/x-workstation-${suffix}")
    ([ "ts" ] ++ builtins.attrNames sourceTypes);
  documents = [
    "text/plain" "text/csv" "text/tab-separated-values" "text/markdown"
    "text/x-markdown" "text/x-rst" "text/asciidoc" "text/org" "text/x-tex"
    "text/x-bibtex" "text/x-log" "text/x-diff" "text/x-patch" "text/vnd.typst"
    "text/xml" "application/xml" "application/xml-dtd" "application/xslt+xml"
    "application/json" "application/json5" "application/x-ndjson" "application/x-ipynb+json"
    "application/toml" "text/x-toml" "application/yaml" "text/yaml" "text/x-yaml"
    "text/x-java-properties" "text/x-systemd-unit" "text/x-dbus-service"
    "application/graphql" "application/sql" "text/x-sql" "text/x-protobuf"
    "text/x-nix" "text/x-makefile" "text/x-cmake" "text/x-dockerfile"
    "text/x-terraform" "text/x-hcl" "text/x-kdl" "text/x-ron" "text/x-starlark"
    "text/x-csrc" "text/x-chdr" "text/x-c++src" "text/x-c++hdr" "text/x-objcsrc"
    "text/x-objc++src" "text/x-cuda" "text/x-llvm" "text/x-mlir" "text/x-tablegen"
    "text/x-pdll" "text/x-glsl" "text/x-verilog" "text/x-systemverilog" "text/x-vhdl"
    "text/x-svsrc" "text/x-svhdr" "text/x-fortran" "text/x-adasrc" "text/x-pascal"
    "text/rust" "text/x-rust" "text/x-go" "text/x-swift" "text/x-zig" "text/x-nim"
    "text/x-java" "text/x-kotlin" "text/x-scala" "text/x-csharp" "text/x-groovy"
    "text/x-gradle" "text/x-haskell" "text/x-literate-haskell" "text/x-ocaml"
    "text/x-elixir" "text/x-erlang" "text/x-lean" "text/x-clojure" "text/x-scheme"
    "text/x-common-lisp" "text/x-emacs-lisp" "text/x-python" "application/x-python"
    "text/julia" "text/x-julia" "text/x-r-source" "text/x-lua" "application/x-perl"
    "application/x-ruby" "application/x-php" "application/x-shellscript" "text/x-shellscript"
    "application/x-fishscript" "application/x-nuscript" "text/x-awk" "text/x-sed"
    "application/x-powershell" "text/javascript" "application/javascript"
    "application/x-javascript" "application/typescript" "text/typescript" "text/jsx"
    "text/tsx" "text/css" "text/x-scss" "text/x-sass" "text/x-less" "text/x-vue"
    "text/x-svelte" "application/vnd.dart" "application/x-gdscript"
  ];
  defaults = lib.genAttrs (documents ++ supplemental) (_: lib.mkDefault "code.desktop");
in {
  # Some desktop resolvers require an explicit association in addition to a default.
  addedAssociations = defaults;
  defaultApplications = defaults;
}
