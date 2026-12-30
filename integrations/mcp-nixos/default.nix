{ pkgs }:
let
  inherit (pkgs) lib;
  host = pkgs.stdenv.hostPlatform;
  lock = builtins.fromJSON (builtins.readFile ./wheels.json);
  wheels = lock.wheels.common // lock.wheels.${host.system};
  wheelhouse = pkgs.linkFarm "mcp-nixos-wheels-${lock.version}" (lib.mapAttrsToList (path: sha256: {
    name = builtins.baseNameOf path;
    path = pkgs.fetchurl { url = "https://files.pythonhosted.org${path}"; inherit sha256; };
  }) wheels);
  src = pkgs.fetchFromGitHub {
    owner = "utensils";
    repo = "mcp-nixos";
    tag = "v${lock.version}";
    hash = "sha256-d7jyohcj0hvMImn9MSUqrJhCR5WQqxcEyjWcLnApLFM=";
  };
in
pkgs.stdenvNoCC.mkDerivation {
  pname = "mcp-nixos";
  inherit (lock) version;
  inherit src;
  dontUnpack = true;
  nativeBuildInputs = [ pkgs.uv pkgs.makeWrapper ] ++ lib.optional host.isLinux pkgs.autoPatchelfHook;
  buildInputs = lib.optionals host.isLinux [ pkgs.stdenv.cc.cc.lib pkgs.zlib ];
  installPhase = ''
    runHook preInstall
    export HOME="$TMPDIR" UV_NO_CONFIG=1 UV_OFFLINE=1 UV_PYTHON_DOWNLOADS=never UV_NO_CACHE=1
    for env in libexec/mcp-nixos testenv; do
      uv venv --python ${pkgs.python313}/bin/python3 "$out/$env"
    done
    uv pip install --python "$out/libexec/mcp-nixos/bin/python" --no-index --only-binary :all: \
      --find-links ${wheelhouse} 'mcp-nixos==${lock.version}'
    uv pip check --python "$out/libexec/mcp-nixos/bin/python"
    uv pip install --python "$out/testenv/bin/python" --no-index --only-binary :all: \
      --find-links ${wheelhouse} 'mcp-nixos==${lock.version}' 'pytest>=9' 'pytest-asyncio>=1.1' 'pytest-cov>=6.2.1'
    uv pip check --python "$out/testenv/bin/python"
    makeWrapper "$out/libexec/mcp-nixos/bin/mcp-nixos" "$out/bin/mcp-nixos" \
      --unset PYTHONPATH --unset PYTHONHOME --set PYTHONNOUSERSITE 1
    runHook postInstall
  '';
  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    export HOME="$TMPDIR" PYTHONNOUSERSITE=1
    mkdir -p "$TMPDIR/tests-root"
    cp -R "$src/tests" "$TMPDIR/tests-root/tests"
    cp "$src/pyproject.toml" "$TMPDIR/tests-root/pyproject.toml"
    cd "$TMPDIR/tests-root"
    "$out/testenv/bin/python" -m pytest --ignore=tests/test_integration.py
    rm -rf "$out/testenv"
    runHook postInstallCheck
  '';
  meta = {
    description = "MCP server for NixOS, Home Manager and nix-darwin";
    homepage = "https://github.com/utensils/mcp-nixos";
    license = lib.licenses.mit;
    mainProgram = "mcp-nixos";
    platforms = [ "aarch64-darwin" "x86_64-linux" ];
    sourceProvenance = [ lib.sourceTypes.binaryBytecode lib.sourceTypes.binaryNativeCode ];
  };
}
