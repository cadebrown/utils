# Keep Microsoft's agent CLI and its exact Playwright runtime in one derivation.
{ pkgs }:
let
  version = "0.1.27";
  runtime = "1.67.0-alpha-2026-12-17";
  package = name: file: hash: pkgs.fetchurl {
    url = "https://registry.npmjs.org/${name}/-/${file}.tgz";
    inherit hash;
  };
  cli = package "@playwright/cli" "cli-${version}"
    "sha512-DME+yOl1kdojXje+0sOSUUNaH+/tcRD2mfOCpvS1S0vgRf+UMuq4u8phMCUUNLcfEk/S1e+Ho47S8y4OUgFm5Q==";
  playwright = package "playwright" "playwright-${runtime}"
    "sha512-jj00ij7YPDBogv8AoxQwwf88fpXatfeDM/BJ3D7u+9i9/jQzvKJVvdqh7a8O7yQqmS2YpthvQRnwX2NPIKaYng==";
  core = package "playwright-core" "playwright-core-${runtime}"
    "sha512-LymChEMSLzy078m76/4pJppfkzZvLmxzh/B0HGxWD/c5sKZgFidW+FWrKTZLhgws1l+83xIWSbbBuKeoZ9bzgA==";
in pkgs.stdenvNoCC.mkDerivation {
  pname = "playwright-cli";
  inherit version;
  dontUnpack = true;
  nativeBuildInputs = [ pkgs.makeWrapper ];
  installPhase = ''
    runHook preInstall
    mkdir -p "$out/libexec/playwright-cli/node_modules/"{playwright,playwright-core} "$out/bin" "$out/share/doc"
    tar -xzf ${cli} -C "$out/libexec/playwright-cli" --strip-components=1
    tar -xzf ${playwright} -C "$out/libexec/playwright-cli/node_modules/playwright" --strip-components=1
    tar -xzf ${core} -C "$out/libexec/playwright-cli/node_modules/playwright-core" --strip-components=1
    ln -s "$out/libexec/playwright-cli/skills/playwright-cli" "$out/share/doc/playwright-cli"
    makeWrapper ${pkgs.nodejs_26}/bin/node "$out/bin/playwright-cli" \
      --set NO_UPDATE_NOTIFIER 1 --add-flags "$out/libexec/playwright-cli/playwright-cli.js"
    runHook postInstall
  '';
  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    export HOME="$TMPDIR"
    "$out/bin/playwright-cli" --help > "$TMPDIR/help"
    grep -q 'playwright-cli' "$TMPDIR/help"
    test -s "$out/share/doc/playwright-cli/SKILL.md"
    runHook postInstallCheck
  '';
  meta = {
    description = "Microsoft Playwright CLI for agent-driven browser tasks";
    homepage = "https://github.com/microsoft/playwright-cli";
    license = pkgs.lib.licenses.asl20;
    mainProgram = "playwright-cli";
    platforms = [ "aarch64-darwin" "x86_64-linux" ];
  };
}
