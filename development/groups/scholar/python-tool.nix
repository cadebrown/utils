{ pkgs, name, command }:
let
  inherit (pkgs) lib;
  host = pkgs.stdenv.hostPlatform;
  lock = builtins.fromJSON (builtins.readFile ./wheels.json);
  version = lock.versions.${name};
  select = group: group.common // group.${name};
  wheels = select lock.wheels.common // select lock.wheels.${host.system};
  wheelhouse = pkgs.linkFarm "${name}-wheels-${version}" (lib.mapAttrsToList (path: sha256: {
    name = builtins.baseNameOf path;
    path = pkgs.fetchurl { url = "https://files.pythonhosted.org${path}"; inherit sha256; };
  }) wheels);
in
pkgs.stdenvNoCC.mkDerivation {
  pname = name;
  inherit version;
  dontUnpack = true;
  nativeBuildInputs = [ pkgs.uv pkgs.makeWrapper ] ++ lib.optional host.isLinux pkgs.autoPatchelfHook;
  buildInputs = lib.optionals host.isLinux [ pkgs.stdenv.cc.cc.lib pkgs.zlib ];
  installPhase = ''
    runHook preInstall
    export HOME="$TMPDIR" UV_NO_CONFIG=1 UV_OFFLINE=1 UV_PYTHON_DOWNLOADS=never UV_NO_CACHE=1
    uv venv --python ${pkgs.python313}/bin/python3 "$out/libexec/${name}"
    uv pip install --python "$out/libexec/${name}/bin/python" --no-index --only-binary :all: \
      --find-links ${wheelhouse} '${name}==${version}'
    uv pip check --python "$out/libexec/${name}/bin/python"
    makeWrapper "$out/libexec/${name}/bin/${command}" "$out/bin/${command}" \
      --unset PYTHONPATH --unset PYTHONHOME --set PYTHONNOUSERSITE 1
    runHook postInstall
  '';
  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    export HOME="$TMPDIR" LITELLM_LOCAL_MODEL_COST_MAP=True
    "$out/bin/${command}" --help >/dev/null
    runHook postInstallCheck
  '';
  meta = {
    mainProgram = command;
    license = lib.licenses.asl20;
    platforms = [ "aarch64-darwin" "x86_64-linux" ];
    sourceProvenance = [ lib.sourceTypes.binaryBytecode lib.sourceTypes.binaryNativeCode ];
  };
}
