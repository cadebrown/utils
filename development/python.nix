{ pkgs, acceleration }:
let
  libraries = ps: with ps; [
    # Interactive work and reproducible experiments share one interpreter.
    ipython jupyterlab ipykernel pytest hypothesis
    numpy scipy sympy mpmath pandas polars pyarrow xarray
    matplotlib seaborn plotly pillow scikit-learn statsmodels
    networkx numba h5py jax
    pyyaml rich httpx requests beautifulsoup4 lxml pydantic tqdm
    (torch.override {
      cudaSupport = acceleration == "cuda";
      rocmSupport = false;
    })
  ];
in {
  package = pkgs.python3.withPackages libraries;
  names = map pkgs.lib.getName (libraries pkgs.python3Packages);
}
