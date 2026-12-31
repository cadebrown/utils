# Rustup understands this TOML in an explicit enrollment directory. It is
# deliberately not installed at the user's home or a parent of their projects.
{ system, channel ? "1.101.0", profile ? "default",
  components ? [ "rust-src" "rust-analyzer" "llvm-tools-preview" ],
  targets ? [
    "wasm32-unknown-unknown" "wasm32-wasip1" "wasm32-wasip2" "aarch64-linux-android"
    "aarch64-unknown-linux-gnu" "x86_64-unknown-linux-musl"
  ] ++ (if system == "aarch64-darwin" then [
    "x86_64-unknown-linux-gnu" "x86_64-apple-darwin"
  ] else [])
}:
let
  valid = item: builtins.isString item && builtins.match "[A-Za-z0-9][A-Za-z0-9._+-]*" item != null;
  check = items:
    builtins.isList items && builtins.all valid items &&
    builtins.length items == builtins.length (builtins.attrNames
      (builtins.listToAttrs (map (name: { inherit name; value = true; }) items)));
in
assert builtins.isString channel && builtins.match "([0-9]+[.][0-9]+[.][0-9]+|(nightly|beta)-[0-9]{4}-[0-9]{2}-[0-9]{2})" channel != null
  || throw "Select an exact Rust release or dated toolchain";
assert builtins.elem profile [ "minimal" "default" "complete" ];
assert check components && check targets;
''
  [toolchain]
  channel = ${builtins.toJSON channel}
  profile = ${builtins.toJSON profile}
  components = ${builtins.toJSON components}
  targets = ${builtins.toJSON targets}
''
