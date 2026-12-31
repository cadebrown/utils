# Choose the Metal wheel for an Apple silicon host

The local ML group keeps the Apple runtime in a separate Python environment. Use `mlx-python` for scripts and `mlx_lm.generate` with a local model for generation. Weights and account access remain separate.

Set `options.development.mlxMacOSMajor` to the target Mac’s major version when selecting the `localML` group with Metal acceleration. A cross-build uses that declaration regardless of the builder’s OS. The default is 15. On macOS 14, explicitly set the value to 14 before upgrading. [MLX 0.33.0](https://github.com/ml-explore/mlx/releases/tag/v0.33.0) dropped prebuilt support for that OS.

| Target | MLX and MLX Metal | Minimum macOS in both wheel tags |
| --- | --- | --- |
| 14 | 0.32.4 | 14 |
| 15 through 25 | 0.33.0 | 15 |
| 26 | 0.33.0 | 26 |
| 27 or newer | 0.33.0 | 27 |

A newer OS selects the highest pinned compatible wheel tag. Check the runtime on a new OS before adoption. Targets below 14 fail evaluation. Linux and CPU profiles do not use this matrix.

Review the [MLX release](https://github.com/ml-explore/mlx/releases/tag/v0.33.0) and matching PyPI files for [MLX](https://pypi.org/project/mlx/0.33.0/#files), [MLX Metal](https://pypi.org/project/mlx-metal/0.33.0/#files) and [MLX LM](https://pypi.org/project/mlx-lm/0.32.2/#files). Keep the Python extension and Metal library on the same release. The native extension uses the standard CPython 3.14 ABI. Refresh both the tag and hash when changing Python. The installer checks the wheel records and requires the bundled Metal library.

Run the selection tests from this repository root.

```sh
nix eval --offline --json --file development/groups/studio/test-mlx.nix
```

After a reviewed build, test on the intended Mac without fetching a model.

```sh
mlx-python -c 'import mlx.core as mx; assert mx.metal.is_available(); assert mx.sum(mx.arange(5)).item() == 10'
```

Restore the previous generation if that check fails. Reverting a package does not remove model caches.
