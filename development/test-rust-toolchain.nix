let
  render = options: import ./rust-toolchain.nix ({ system = "aarch64-darwin"; } // options);
  sample = options: (builtins.fromTOML (render options)).toolchain;
  mac = sample {};
  linux = sample { system = "x86_64-linux"; };
  invalid = options: !(builtins.tryEval (render options)).success;
in
assert mac.channel == "1.101.0" && mac.profile == "default";
assert builtins.elem "rust-src" mac.components && builtins.elem "llvm-tools-preview" linux.components;
assert builtins.elem "wasm32-wasip2" linux.targets && builtins.elem "wasm32-wasip2" mac.targets;
assert builtins.elem "x86_64-apple-darwin" mac.targets && !(builtins.elem "x86_64-apple-darwin" linux.targets);
assert builtins.elem "x86_64-unknown-linux-gnu" mac.targets && !(builtins.elem "x86_64-unknown-linux-gnu" linux.targets);
assert (sample { channel = "nightly-2026-12-15"; targets = []; }).targets == [];
assert invalid { channel = "stable"; } && invalid { channel = "nightly"; };
assert invalid { components = [ "a" "a" ]; } && invalid { targets = [ "--force" ]; };
true
