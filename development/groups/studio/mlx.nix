{ pkgs, acceleration, mlxMacOSMajor ? 15 }:
let
  inherit (pkgs) lib python3;
  ps = python3.pkgs;
  extras = with ps; [ pillow datasets tqdm lm-eval ];
  cpu = python3.withPackages (p: [ p.mlx p.mlx-lm ] ++ extras);
  # The Nixpkgs MLX build disables Metal. The upstream wheels ship compiled
  # kernels and look for libmlx alongside the extension via @loader_path/lib.
  release = import ./mlx-wheels.nix mlxMacOSMajor;
  wheels = map pkgs.fetchurl release.wheels;
  metal = acceleration == "metal";
  runtime = python3.withPackages (p: with p; [
    jinja2 numpy protobuf pyyaml sentencepiece transformers
  ] ++ extras);
  installer = python3.withPackages (p: [ p.installer ]);
in
assert lib.assertMsg (!metal || python3.pythonVersion == "3.14") "Refresh the MLX wheel for this Python ABI";
pkgs.runCommand "mlx-lm-${if metal then release.lmVersion else ps.mlx-lm.version}" {
  nativeBuildInputs = [ pkgs.makeWrapper ];
  passthru = lib.optionalAttrs metal {
    inherit (release) mlxVersion minimumMacOS;
  };
  meta = {
    homepage = "https://github.com/ml-explore/mlx-lm";
    license = lib.licenses.mit;
    mainProgram = "mlx_lm";
    platforms = [ "aarch64-darwin" ];
  } // lib.optionalAttrs metal {
    description = "MLX LM with MLX ${release.mlxVersion} Metal kernels for macOS ${toString release.minimumMacOS} or newer";
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
} ((if metal then ''
  ${lib.concatMapStringsSep "\n" (w: ''ln -s ${w} ${w.name}'') wheels}
  ${installer.interpreter} -m installer --prefix "$out" --executable ${runtime.interpreter} \
    --no-compile-bytecode --validate-record all ./*.whl
  site="$out/${python3.sitePackages}"
  test -f "$site/mlx/lib/mlx.metallib"
  test -f "$site/mlx/lib/libmlx.dylib"
  test -f "$site/mlx-${release.mlxVersion}.dist-info/METADATA"
  test -f "$site/mlx_metal-${release.mlxVersion}.dist-info/METADATA"
  test -f "$site/mlx_lm-${release.lmVersion}.dist-info/METADATA"
  for tool in "$out"/bin/mlx*; do
    wrapProgram "$tool" --prefix PYTHONPATH : "$site"
  done
  makeWrapper ${runtime.interpreter} "$out/bin/mlx-python" --prefix PYTHONPATH : "$site"
'' else ''
  mkdir -p "$out/bin"
  ln -s ${cpu.interpreter} "$out/bin/mlx-python"
  for tool in ${cpu}/bin/mlx*; do
    ln -s "$tool" "$out/bin/"
  done
'') + ''
  test -x "$out/bin/mlx-python"
  test -x "$out/bin/mlx_lm.generate"
'')
