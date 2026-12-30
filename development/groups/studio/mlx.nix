{ pkgs, acceleration }:
let
  inherit (pkgs) lib python3;
  ps = python3.pkgs;
  extras = with ps; [ pillow datasets tqdm lm-eval ];
  cpu = python3.withPackages (p: [ p.mlx p.mlx-lm ] ++ extras);
  # The Nixpkgs MLX build disables Metal. The upstream wheels ship compiled
  # kernels and look for libmlx alongside the extension via @loader_path/lib.
  wheels = [
    (pkgs.fetchurl {
      url = "https://files.pythonhosted.org/packages/99/2f/ed874a2de4ad30b47f27960373880aa24b53d8963ea81125e12e460340c2/mlx-0.32.4-cp314-cp314-macosx_14_0_arm64.whl";
      hash = "sha256-8ebvRB4eLOVBWQIqj6VZf46k96zyeHUgScT3dLvQUB0=";
    })
    (pkgs.fetchurl {
      url = "https://files.pythonhosted.org/packages/77/24/7e5b7ed5d28abacab4577c7a8dd1fca6e9058504f5f95ae4333c09420e2e/mlx_metal-0.32.4-py3-none-macosx_14_0_arm64.whl";
      hash = "sha256-gBmy22IlmSZ9ZswWiy8Nv1r5KXkKbDs5E+AOq8QqeUc=";
    })
    (pkgs.fetchurl {
      url = "https://files.pythonhosted.org/packages/d1/4f/000eefdeb41388782b47e7f39904cf2d9e7e49a60df5e172097c358dba8e/mlx_lm-0.32.2-py3-none-any.whl";
      hash = "sha256-XAmRJIz/9YclA9dPRm0lMt2Mt/s2cMub56BtcwXa3AQ=";
    })
  ];
  metal = acceleration == "metal";
  runtime = python3.withPackages (p: with p; [
    jinja2 numpy protobuf pyyaml sentencepiece transformers
  ] ++ extras);
  installer = python3.withPackages (p: [ p.installer ]);
in
assert lib.assertMsg (!metal || python3.pythonVersion == "3.14") "Refresh the MLX wheel for this Python ABI";
pkgs.runCommand "mlx-lm-${if metal then "0.32.2" else ps.mlx-lm.version}" {
  nativeBuildInputs = [ pkgs.makeWrapper ];
  meta = {
    homepage = "https://github.com/ml-explore/mlx-lm";
    license = lib.licenses.mit;
    mainProgram = "mlx_lm";
    platforms = [ "aarch64-darwin" ];
  } // lib.optionalAttrs metal { sourceProvenance = [ lib.sourceTypes.binaryNativeCode ]; };
} ((if metal then ''
  ${lib.concatMapStringsSep "\n" (w: ''ln -s ${w} ${w.name}'') wheels}
  ${installer.interpreter} -m installer --prefix "$out" --executable ${runtime.interpreter} \
    --no-compile-bytecode --validate-record all ./*.whl
  site="$out/${python3.sitePackages}"
  test -f "$site/mlx/lib/mlx.metallib"
  test -f "$site/mlx/lib/libmlx.dylib"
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
