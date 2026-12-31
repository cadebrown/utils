# These checks import source files directly. Resolve only the locked input,
# without copying target/, .git/ or unrelated worktree files to the store.
let
  lock = builtins.path {
    name = "workstation-test-lock";
    path = ../.;
    filter = file: type: type == "regular" &&
      builtins.elem (baseNameOf file) [ "flake.nix" "flake.lock" ];
  };
in (builtins.getFlake (builtins.unsafeDiscardStringContext lock)).inputs.nixpkgs
