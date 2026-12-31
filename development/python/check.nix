# Instantiate the same environment as the workstation. Accelerator access is
# tested separately by check-torch-device outside the Nix build sandbox.
{ pkgs, acceleration ? "cpu" }:
let
  profile = standaloneHubCli: import ../python.nix { inherit pkgs acceleration standaloneHubCli; };
  combined = profile true;
  standalone = profile false;
  cli = pkgs.python3Packages.toPythonApplication pkgs.python3Packages.huggingface-hub;
  manifest = pkgs.writeText "python-libraries.json" (builtins.toJSON combined.names);
  # Both the CUDA override and the Darwin wheel must keep the locked release.
  versions = pkgs.writeText "python-library-versions.json" (builtins.toJSON
    (pkgs.lib.genAttrs combined.names (name: pkgs.python3Packages.${name}.version)));
  # The smoke loop follows the manifest. Check its shape independently so
  # dropping a direct dependency cannot silently shrink the test as well.
  expectedCounts = {
    scripting = 20;
    scientific = 18;
    data = 6;
    visualization = 12;
    notebooks = 11;
    machineLearning = 15;
    testing = 5;
    binaryFormats = 4;
  };
  counts = builtins.mapAttrs (_: builtins.length) combined.groups;
  linked = pkgs.buildEnv {
    name = "python-and-hub";
    paths = [ combined.package cli ];
    ignoreCollisions = false;
  };
in
assert combined.names == standalone.names;
assert pkgs.lib.assertMsg (counts == expectedCounts)
  "Review the changed Python selection and its coverage: ${builtins.toJSON counts}";
assert builtins.all (name: builtins.elem name combined.names) [
  "anthropic" "duckdb" "galois" "huggingface-hub" "ipykernel" "ipympl" "jax" "jaxlib"
  "jupyterhub" "jupyterlab" "matplotlib" "notebook"
  "onnxruntime" "openai" "papermill" "plotnine" "pyarrow" "torch" "transformers"
];
{
  inherit manifest versions counts;
  environment = combined.package;
  smoke = pkgs.runCommand "check-python-workstation" { } ''
    export HOME="$TMPDIR/home"
    mkdir "$HOME"
    cd "$HOME"
    export PATH="${linked}/bin:$PATH"
    for command in hf tiny-agents; do
      test -x "${standalone.package}/bin/$command"
      test ! -e "${combined.package}/bin/$command"
      test ! -L "${combined.package}/bin/$command"
      test -x "${linked}/bin/$command"
      test "${linked}/bin/$command" -ef "${cli}/bin/$command"
    done
    for command in python ipython jupyter-lab jupyter-notebook jupyterhub jupyter-kernelspec; do
      test -x "${linked}/bin/$command"
      test "${linked}/bin/$command" -ef "${combined.package}/bin/$command"
    done
    ${linked}/bin/python -I -B ${./smoke.py} ${manifest} ${versions}
    touch "$out"
  '';
}
