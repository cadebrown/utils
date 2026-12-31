# Search, local data work and on-demand clients. Selection never runs a client.
{ pkgs, ... }:
let
  inherit (pkgs) lib;
  darwin = pkgs.stdenv.hostPlatform.isDarwin;

  # The bundled nlohmann/json 3.12.0 requests char_traits<unsigned char>
  # even for vector output. Backport upstream's two output-adapter changes
  # to avoid that nonstandard type on libc++ while keeping -Werror.
  terminal = if darwin && pkgs.eternal-terminal.version == "7.1.1" then
    pkgs.eternal-terminal.overrideAttrs (old: {
      patches = (old.patches or []) ++ [
        (pkgs.fetchpatch {
          name = "json-output-char-traits.patch";
          url = "https://github.com/nlohmann/json/commit/e5a89d671f3627dbe2dac0dd481c01ea037c21e2.patch";
          stripLen = 1;
          extraPrefix = "external_imported/json/";
          includes = [ "external_imported/json/include/nlohmann/detail/output/output_adapters.hpp" ];
          hunks = [ 3 4 ];
          # The preceding class changed on the upstream development branch.
          postFetch = ''
            substituteInPlace "$out" --replace-fail 'output_adapter_t<CharType> oa;' 'StringType& str;'
          '';
          hash = "sha256-OdB+2ROmAtfscXxQlcnt/mWdPDJg+ckVgb4ykVBY5xM=";
        })
      ];
      postPatch = (old.postPatch or "") + ''
        substituteInPlace external_imported/json/include/nlohmann/detail/output/output_adapters.hpp \
          --replace-fail '#include <string>' '#include <type_traits>
        #include <string>'
      '';
    })
  else pkgs.eternal-terminal;

  # Preserve native names for the GNU replacements below. The underlying
  # package still supplies its version, recipe and documentation.
  commands = package: names:
    let
      pname = lib.getName package;
      version = lib.getVersion package;
    in pkgs.runCommand "${pname}-${version}" {
      inherit pname version;
      meta = removeAttrs package.meta [ "outputsToInstall" "mainProgram" ];
      passthru.workstationReference = package;
      passthru.exportedCommands = lib.attrNames names;
    } (''
      mkdir -p "$out/bin"
    '' + lib.concatStringsSep "\n" (lib.mapAttrsToList (to: from: ''
      test -x "${lib.getBin package}/bin/${from}"
      ln -s "${lib.getBin package}/bin/${from}" "$out/bin/${to}"
    '') names));

  unix = with pkgs; [
    gettext rsync wget xh lz4 xz zstd xdelta pigz pv parallel moreutils
    dos2unix rlwrap watch sd hexyl ripgrep-all tealdeer rm-improved
    universal-ctags (import ../../editors/neovim { inherit pkgs; }) carapace
    (commands _7zz { "7z" = "7zz"; "7zz" = "7zz"; })
  ] ++ (if darwin then [
    mas coreutils-prefixed
    (commands diffutils { gdiff = "diff"; gcmp = "cmp"; gdiff3 = "diff3"; gsdiff = "sdiff"; })
    (commands findutils { gfind = "find"; gxargs = "xargs"; })
    (commands gawk { gawk = "gawk"; })
    (commands getopt { ggetopt = "getopt"; })
    (commands gnugrep { ggrep = "grep"; })
    (commands gnupatch { gpatch = "patch"; })
    (commands gnused { gsed = "sed"; })
    (commands gnutar { gtar = "tar"; })
    (commands time { gtime = "time"; })
  ] else [
    coreutils diffutils findutils gawk getopt gnugrep gnupatch gnused gnutar time
  ]);

  workflowTools = with pkgs; [
    abduco autossh dtach terminal shpool
    (commands ntfy-sh { ntfy = "ntfy"; })
    git-absorb git-filter-repo jujutsu lazygit gh-dash gh-poi gh-stack
    gnupg pre-commit prek entire
    comma devenv nix-index nix-output-monitor nix-tree nurl nvd
  ];

  documents = with pkgs; [
    cloc scc csvlens fx gnuplot gron jc numbat glow markitdown mkdocs rich-cli
    excalidraw-cli svgbob typstyle py-spy
  ];

  clients = with pkgs; [
    awscli2 buf capnproto protobuf flatbuffers grpcurl doggo dyff iperf3
    (import ./portable-modal.nix { inherit pkgs; }) opentofu tflint
    go-containerregistry regclient devcontainer docker-credential-helpers
    jfrog-cli kind kubectl kubeconform kubernetes-helm helmfile kustomize
    lazydocker podman-tui stern
  ];
in {
  description = "Shell utilities, Git helpers, documents, data and infrastructure clients.";
  workflow = "Search archives with rga, inspect a CSV with csvlens and preview local Markdown with glow. Use nvd to compare Nix closures. On macOS choose gfind, gsed, ggrep and gtar for GNU flags. GNU parallel owns parallel. The 7z and 7zz commands use the same archiver. Use Podman by default and check the selected context before using a container, cluster or cloud client. Start engines on demand. Leave hook installation, session capture, credentials and notifications to explicit choices.";
  packages = unix ++ workflowTools ++ documents ++ clients;
  external = [
    "Sign in to the selected cloud or registry account separately. Check the target project and region."
    "The command-not-found index and local documentation cache may need a manual refresh."
    "Use gh release download for release assets. A general GitHub tree downloader is not bundled."
    "Use excalidraw for local PNG rendering. The separate excalidraw-render, hyperframes and dap commands are not supplied by this selection."
  ] ++ lib.optional (!darwin) "mas is available only on macOS.";
}
