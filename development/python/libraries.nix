# Nix attributes for one shared interpreter. Keep each direct dependency in a
# single group so the profile and its offline inventory agree.
{
  scripting = [
    "beautifulsoup4" "click" "filelock" "httpx" "jinja2" "joblib"
    "lxml" "more-itertools" "msgpack" "openpyxl" "orjson" "pydantic"
    "pyyaml" "requests" "rich" "sortedcontainers" "tabulate" "tomlkit"
    "toolz" "tqdm"
  ];
  scientific = [
    "bitstring" "galois" "gmpy2" "igraph" "mpmath" "networkx" "numba"
    "numexpr" "numpy" "pint" "rustworkx" "scikit-image" "scikit-learn"
    "scipy" "statsmodels" "sympy" "uncertainties" "z3-solver"
  ];
  data = [ "duckdb" "h5py" "pandas" "polars" "pyarrow" "xarray" ];
  visualization = [
    "altair" "bokeh" "brotli" "fonttools" "graphviz" "matplotlib"
    "pillow" "plotly" "plotnine" "pydot" "seaborn" "vl-convert-python"
  ];
  notebooks = [
    "ipykernel" "ipympl" "ipython" "ipywidgets" "jupyterhub" "jupyterlab"
    "jupytext" "nbclient" "nbconvert" "notebook" "papermill"
  ];
  machineLearning = [
    "anthropic" "einops" "huggingface-hub" "jax" "jaxlib" "ml-dtypes"
    "onnx" "onnxruntime" "openai" "protobuf" "safetensors" "tiktoken"
    "tokenizers" "torch" "transformers"
  ];
  testing = [ "debugpy" "hypothesis" "line-profiler" "pyinstrument" "pytest" ];
  binaryFormats = [ "capstone" "lief" "pyelftools" "unicorn" ];
}
