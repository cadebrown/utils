# Python workstation

The [Python environment](../python.nix) uses the interpreter and package versions from the locked Nixpkgs input. Its [91 direct dependencies](libraries.nix) form eight groups. The interpreter also includes their dependencies. Project environments and standalone commands have separate inventories.

| Group | Direct packages | Examples |
| --- | ---: | --- |
| Scripting | 20 | HTTPX, PyYAML, Rich, openpyxl |
| Scientific | 18 | NumPy, SciPy, SymPy, scikit-learn |
| Data | 6 | DuckDB, pandas, Polars, PyArrow |
| Visualization | 12 | Altair, Matplotlib, Pillow, Plotly |
| Notebooks | 11 | IPython, ipykernel, JupyterLab, JupyterHub |
| Machine learning | 15 | JAX, PyTorch, ONNX Runtime, Transformers |
| Testing and profiling | 5 | Hypothesis, pytest, pyinstrument |
| Binary formats | 4 | LIEF, pyelftools |

## Choose an interpreter

Use `python -I -c 'import sys; print(sys.executable)'` outside a project to identify the profile interpreter. Use `uv` and the project's lock for a project-specific environment. To check a notebook, compare `sys.executable` in a cell with the interpreter you intended to use. Select that kernel in your editor. For a local session, run `jupyter lab` explicitly. The profile also installs JupyterHub and starts no notebook server.

With the `localML` group selected, the standalone Hugging Face package owns `hf` and `tiny-agents`. The shared interpreter still imports `huggingface_hub`. Without `localML`, the Python environment supplies both commands. On Apple silicon, `localML` also provides a separate `mlx-python` interpreter.

## Native dependencies

On Apple Silicon with CPython and Polars 1.44.2, Nix verifies and installs the matching [Python wheel](https://pypi.org/project/polars/1.44.2/) and [Mac runtime](https://pypi.org/project/polars-runtime-32/1.44.2/). The source-built runtime loads a shared jemalloc that exports C++ allocation functions. Loading the full set of native libraries and SciPy together crashed inside that allocator. A standalone Polars import missed the failure. Retest the combined smoke check when updating either package. The Darwin overlay also fixes GDAL 3.13.4 coordinate completion by comparing areas directly. A fused multiplication and subtraction could otherwise make the sort put one entry before itself.

Run `check-torch-device` on the target machine to check PyTorch on its selected CPU, CUDA or Metal device. JAX and ONNX Runtime use their own providers. Their smoke tests explicitly use the CPU. Verify acceleration separately for each runtime you plan to use.

## Verify a planned revision

Run from the project root. Choose the actual target pair, such as `aarch64-darwin` and `metal`, or `x86_64-linux` and `cuda`. The CUDA selection requires a package policy that allows the CUDA dependencies. Retain the project's normal license policy.

```sh
expr='
  let
    pkgs = import (import ./nix/test-nixpkgs.nix) {
      system = "aarch64-darwin";
      overlays = [ (import ./development/darwin-overlay.nix) ];
    };
  in (import ./development/python/check.nix { inherit pkgs; acceleration = "metal"; }).smoke
'
nix eval --impure --raw --expr "($expr).drvPath"
nix build --impure --dry-run --no-link --expr "$expr"
nix build --impure --no-link --expr "$expr"
```

Review the dry run for substitutes and local builds before scheduling a large update. The [Nix check](check.nix) compares package counts with an independent expectation for each group. When deliberately changing the selection, review the names, update those counts and this table together, then test both platforms.

The [smoke test](smoke.py) imports every declared module in one interpreter and compares distribution names and versions using Python packaging rules. It compiles and evaluates a small JAX calculation, renders a nonblank PNG with the Agg backend, and exercises data, scientific and ML operations. It checks both Hub command layouts and requires the packaged Python kernel to resolve to this interpreter with an isolated Jupyter search path. These checks run in a temporary home without starting a kernel, downloading a model or signing in. A live editor and the hardware still need separate verification.

To roll back, restore the previous lock and package selection or return to a previously tested generation.
