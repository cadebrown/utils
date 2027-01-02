# Pin Chrome DevTools MCP so agent sessions never fetch it with npx.
{ pkgs }:
let
  version = "1.17.0";
  src = pkgs.fetchurl {
    url = "https://registry.npmjs.org/chrome-devtools-mcp/-/chrome-devtools-mcp-${version}.tgz";
    hash = "sha256-wdc528GzNFveQIXM5tke1N5Md8wIDQIBln7tlBvZoAM=";
  };
in
pkgs.stdenvNoCC.mkDerivation {
  pname = "chrome-devtools-mcp";
  inherit version;
  dontUnpack = true;
  nativeBuildInputs = [ pkgs.makeWrapper ];
  installPhase = ''
    runHook preInstall
    mkdir -p "$out/libexec/chrome-devtools-mcp" "$out/bin" "$out/share/doc/chrome-devtools-mcp"
    tar -xzf ${src} -C "$out/libexec/chrome-devtools-mcp" --strip-components=1
    makeWrapper ${pkgs.nodejs}/bin/node "$out/bin/chrome-devtools-mcp" \
      --set CHROME_DEVTOOLS_MCP_NO_UPDATE_CHECKS 1 \
      --set CHROME_DEVTOOLS_MCP_NO_USAGE_STATISTICS 1 \
      --add-flags "$out/libexec/chrome-devtools-mcp/out/Default/gen/src/bin/chrome-devtools-mcp.js"
    if [ -d "$out/libexec/chrome-devtools-mcp/skills" ]; then
      ln -s "$out/libexec/chrome-devtools-mcp/skills" "$out/share/doc/chrome-devtools-mcp/skills"
    fi
    runHook postInstall
  '';
  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    export HOME="$TMPDIR"
    "$out/bin/chrome-devtools-mcp" --version > "$TMPDIR/version"
    grep -qx '${version}' "$TMPDIR/version"
    "$out/bin/chrome-devtools-mcp" --help > "$TMPDIR/help"
    grep -q -- '--browserUrl' "$TMPDIR/help"
    runHook postInstallCheck
  '';
  meta = {
    description = "Chrome DevTools MCP server";
    homepage = "https://github.com/ChromeDevTools/chrome-devtools-mcp";
    license = pkgs.lib.licenses.bsd3;
    mainProgram = "chrome-devtools-mcp";
    platforms = pkgs.lib.platforms.unix;
  };
}
