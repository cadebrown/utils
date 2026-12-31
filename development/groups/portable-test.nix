# Evaluation exercises the whole selection, including platform restrictions and
# licenses. The optional native check below links commands without starting them.
{ pkgs, verifyLinks ? false }:
let
  inherit (pkgs) lib;
  host = pkgs.stdenv.hostPlatform;
  group = import ./portable.nix { inherit pkgs; };
  inherit (group) packages;
  names = map lib.getName packages;
  modal = lib.findFirst (pkg: lib.getName pkg == "modal") null packages;
  terminal = lib.findFirst (pkg: lib.getName pkg == "eternal-terminal") null packages;
  required = [
    "7zz" "awscli2" "buf" "carapace" "coreutils" "csvlens" "devcontainer"
    "entire" "excalidraw-cli" "gh-dash" "git-absorb" "git-filter-repo" "go-containerregistry"
    "jujutsu" "kubectl" "lazygit" "lz4" "markitdown" "moreutils" "nix-index"
    "nix-output-monitor" "ntfy-sh" "opentofu" "parallel" "podman-tui" "prek" "protobuf"
    "py-spy" "ripgrep-all" "tealdeer" "typstyle" "wget" "xh" "zstd"
  ];
  merged = pkgs.buildEnv {
    name = "portable-command-check";
    paths = packages;
    pathsToLink = [ "/bin" ];
    ignoreCollisions = false;
  };
  # Require at least one executable from each selected package. Map aliases,
  # suites and tools without a main program explicitly.
  suites = {
    capnproto = [ "capnp" ];
    coreutils = if host.isDarwin then [ "gtimeout" ] else [ "timeout" ];
    diffutils = [ "cmp" "diff" ];
    docker-credential-helpers = [
      "docker-credential-pass"
      (if host.isDarwin then "docker-credential-osxkeychain" else "docker-credential-secretservice")
    ];
    findutils = [ "find" "xargs" ];
    gawk = [ "gawk" "awk" ];
    gettext = [ "gettext" ];
    go-containerregistry = [ "crane" "gcrane" ];
    markitdown = [ "markitdown" ];
    moreutils = [ "sponge" ];
    regclient = [ "regctl" ];
    scc = [ "scc" ];
    xz = [ "xz" ];
  };
  commands = lib.concatMap (pkg:
    pkg.exportedCommands or (suites.${lib.getName pkg} or [ pkg.meta.mainProgram ])
  ) packages;
in
assert builtins.length (lib.unique names) == builtins.length names;
assert builtins.length (lib.unique commands) == builtins.length commands;
assert builtins.all (name: builtins.isString name && name != "") commands;
assert builtins.all (name: builtins.elem name names) required;
assert builtins.elem "mas" names == host.isDarwin;
assert terminal != null && terminal.doCheck && terminal.doInstallCheck;
assert terminal.disabledTests == pkgs.eternal-terminal.disabledTests;
assert host.isLinux -> terminal.drvPath == pkgs.eternal-terminal.drvPath;
assert builtins.elem "et" commands;
assert modal != null && lib.versionAtLeast modal.version "1.7.1";
assert modal.doInstallCheck && builtins.elem "modal" modal.pythonImportsCheck;
assert builtins.all (pkg: lib.meta.availableOn host pkg && !(pkg.meta.broken or false)) packages;
assert builtins.all (pkg: builtins.isString pkg.drvPath) packages;
assert !(builtins.elem "fetch" names);
assert !(builtins.elem "ntfy" names);
assert (lib.findFirst (p: lib.getName p == "ntfy-sh") null packages).exportedCommands == [ "ntfy" ];
assert !(builtins.elem "docker" names || builtins.elem "podman" names);
assert (pkgs.parallel.meta.priority or lib.meta.defaultPriority) < pkgs.moreutils.meta.priority;
if !verifyLinks then true else pkgs.runCommand "portable-commands" { passthru.expectedCommands = commands; } ''
  for tool in ${lib.escapeShellArgs commands}; do
    if ! test -x "${merged}/bin/$tool"; then
      echo "Expected command missing: $tool" >&2
      exit 1
    fi
  done
  test "${merged}/bin/7z" -ef "${merged}/bin/7zz"
  test "${merged}/bin/parallel" -ef "${pkgs.parallel}/bin/parallel"
  touch "$out"
''
