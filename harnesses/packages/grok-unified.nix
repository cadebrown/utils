# https://docs.grok.com/build/whats-new
# Pin both versioned agent-host objects and compare their published .sha256
# files at upgrade time. Never run the interactive installer during activation.
{ pkgs }:
let
  inherit (pkgs) lib stdenvNoCC;
  version = "2.0.31";
  targets = {
    aarch64-darwin = {
      platform = "macos-aarch64";
      hash = "sha256-8rzaLg+lyaBgbT5S91/+CVbuLJmSZbvlJztCyeDL9cA=";
    };
    x86_64-linux = {
      platform = "linux-x86_64";
      hash = "sha256-CW3MJsYlx0XcBFdhtcowJcLJW5VPBJrx3ktK9uxih/w=";
    };
  };
  target = targets.${stdenvNoCC.hostPlatform.system} or
    (throw "The unified Grok CLI needs a reviewed target");
  native = stdenvNoCC.buildPlatform.canExecute stdenvNoCC.hostPlatform;
in stdenvNoCC.mkDerivation {
  pname = "grok-build";
  inherit version;
  src = pkgs.fetchurl {
    url = "https://x.ai/cli/unified/agent-host-${version}-${target.platform}";
    inherit (target) hash;
  };
  strictDeps = true;
  dontUnpack = true;
  dontBuild = true;
  # Keep the signed Mach-O and the static PIE with its embedded runtime intact.
  dontFixup = true;
  nativeBuildInputs = [ pkgs.makeWrapper pkgs.installShellFiles ];

  installPhase = ''
    runHook preInstall
    install -Dm755 "$src" "$out/libexec/agent-host"
    ln -s agent-host "$out/libexec/grok"
    makeWrapper "$out/libexec/grok" "$out/bin/grok" \
      --set GROK_DISABLE_AUTOUPDATER 1
    ln -s grok "$out/bin/agent"

    ${lib.optionalString native ''
      export HOME="$TMPDIR/completions" GROK_HOME="$TMPDIR/completions/.grok"
      mkdir -p "$HOME"
      for shell in bash zsh fish; do
        "$out/bin/grok" completions "$shell" > "grok.$shell"
        test -s "grok.$shell"
        installShellCompletion --cmd grok "--$shell" "grok.$shell"
      done
    ''}
    runHook postInstall
  '';

  doInstallCheck = native;
  installCheckPhase = ''
    runHook preInstallCheck
    export HOME="$TMPDIR/verification" GROK_HOME="$TMPDIR/verification/.grok"
    mkdir -p "$HOME"
    cmp "$out/libexec/agent-host" "$src"
    test "$out/bin/agent" -ef "$out/bin/grok"
    test ! -e "$out/bin/cursor-agent"
    for name in grok agent; do
      output=$("$out/bin/$name" --version)
      [[ "$output" == "grok ${version} "*"[unified]" ]]
    done
    "$out/bin/grok" --help > help.txt
    grep -F -- '--prompt-file' help.txt
    "$out/bin/grok" login --help > login.txt
    grep -F -- '--device-auth' login.txt
    "$out/bin/grok" about --help > about.txt
    grep -F -- '--json' about.txt
    runHook postInstallCheck
  '';

  meta = {
    description = "Grok Build unified terminal and embedded agent host";
    homepage = "https://docs.grok.com/build/overview";
    license = lib.licenses.unfree;
    platforms = builtins.attrNames targets;
    mainProgram = "grok";
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
}
