{ pkgs, acceleration ? "cpu", mounts ? [], gpuLabel ? "", extras ? false, ... }:
let
  gpu = acceleration == "cuda";
  base = builtins.readFile ./btop.conf;
  text = if gpu then builtins.replaceStrings [ "cpu mem net proc" ] [ "cpu mem net proc gpu0" ] base else base;
in
assert builtins.all (m: builtins.match "/[A-Za-z0-9._/-]*" m != null) mounts;
assert builtins.match "[A-Za-z0-9 ._+-]*" gpuLabel != null;
{
  packages = [ (pkgs.btop.override { cudaSupport = gpu; }) ]
    ++ pkgs.lib.optional extras pkgs.glances
    ++ pkgs.lib.optional (extras && pkgs.stdenv.hostPlatform.isDarwin)
      (import ./macprof.nix { inherit pkgs; })
    ++ pkgs.lib.optional (extras && gpu && pkgs.stdenv.hostPlatform.isLinux)
      (pkgs.nvitop or pkgs.python3Packages.nvitop);
  files.".config/btop/btop.conf" = text
    + pkgs.lib.optionalString (mounts != []) "disks_filter = \"${builtins.concatStringsSep " " mounts}\"\n"
    + pkgs.lib.optionalString (gpu && gpuLabel != "") "custom_gpu_name0 = \"${gpuLabel}\"\n";
}
