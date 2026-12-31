"""Check the selected interpreter against its declared imports with synthetic data."""

import json
import os
import shutil
import sys
import tempfile
from importlib import import_module, metadata
from io import BytesIO
from pathlib import Path

MODULE = {
    "beautifulsoup4": "bs4",
    "fonttools": "fontTools",
    "ipython": "IPython",
    "pillow": "PIL",
    "protobuf": "google.protobuf",
    "pyelftools": "elftools",
    "pyyaml": "yaml",
    "scikit-image": "skimage",
    "scikit-learn": "sklearn",
    "vl-convert-python": "vl_convert",
    "z3-solver": "z3",
}


def verify(names, versions):
    from packaging.utils import canonicalize_name
    from packaging.version import Version

    if not names or len(names) != len(set(names)):
        raise ValueError("expected a nonempty list of distinct Python packages")
    if set(names) != set(versions):
        raise ValueError("the selected distributions and version map differ")
    # Loading the compiled extensions together also catches native symbol
    # conflicts that checking each module's presence alone cannot detect.
    for name in names:
        installed = metadata.distribution(name)
        # Metadata can use underscores, different case or equivalent release
        # numbers such as 2026.09.0 and 2026.9.0.
        assert canonicalize_name(installed.metadata["Name"]) == canonicalize_name(name)
        if Version(installed.version) != Version(versions[name]):
            raise ValueError(
                f"{name}: expected {versions[name]}, found {installed.version}"
            )
        module = MODULE.get(name, name.replace("-", "_"))
        print(f"Importing {name} {installed.version} ({module})", flush=True)
        import_module(module)
    print(f"Verified metadata and imports for {len(names)} distributions")


def check_kernel():
    from jupyter_client.kernelspec import KernelSpecManager

    # Only search the selected environment. Check discovery first, because
    # direct lookup can return ipykernel's implicit kernel even if absent.
    root = Path(sys.prefix) / "share/jupyter/kernels"
    manager = KernelSpecManager(kernel_dirs=[str(root)], ensure_native_kernel=False)
    assert "python3" in manager.find_kernel_specs(), "missing packaged python3 kernel"
    spec = manager.get_kernel_spec("python3")
    assert Path(spec.resource_dir).samefile(root / "python3")
    assert spec.language == "python" and "ipykernel_launcher" in spec.argv
    assert "{connection_file}" in spec.argv
    executable = shutil.which(spec.argv[0])
    assert executable and Path(executable).samefile(sys.executable), spec.argv


def check_plot():
    from matplotlib.backends.backend_agg import FigureCanvasAgg
    from matplotlib.figure import Figure
    from PIL import Image

    figure = Figure(figsize=(2, 1), dpi=80)
    figure.subplots().plot([0, 1, 0])
    output = BytesIO()
    FigureCanvasAgg(figure).print_png(output)
    with Image.open(output) as image:
        assert image.format == "PNG" and image.size == (160, 80)
        low, high = image.convert("L").getextrema()
        assert low < high, "empty plot"


def exercise():
    import duckdb
    import ipywidgets
    import jax
    import numpy
    import onnx
    import onnxruntime
    import openpyxl
    import pandas
    import polars
    import pyarrow
    import scipy
    import scipy.optimize
    import sklearn
    import sympy
    import torch
    import transformers
    import yaml

    with duckdb.connect(":memory:") as db:
        assert db.execute("SELECT sum(i) FROM range(5) AS t(i)").fetchone() == (10,)
    sheet = openpyxl.Workbook()
    sheet.active["A1"] = sum(range(5))
    assert sheet.active["A1"].value == 10
    assert ipywidgets.IntSlider(value=3).value == 3
    check_kernel()
    check_plot()
    values = jax.jit(lambda x: x * 2 + 1)(numpy.arange(3, dtype=numpy.int32))
    numpy.testing.assert_array_equal(values.block_until_ready(), [1, 3, 5])
    assert torch.arange(5).sum().item() == 10
    result = scipy.optimize.linprog([1.0, 2.0], bounds=(1.0, None))
    assert result.success and result.fun == 3.0
    # Exercise protobuf serialization and the native ONNX runtime together.
    helper = onnx.helper
    graph = helper.make_graph(
        [helper.make_node("Identity", ["x"], ["y"])],
        "identity",
        [helper.make_tensor_value_info("x", onnx.TensorProto.FLOAT, [1])],
        [helper.make_tensor_value_info("y", onnx.TensorProto.FLOAT, [1])],
    )
    model = helper.make_model(
        graph, opset_imports=[helper.make_opsetid("", 13)], ir_version=8
    )
    options = onnxruntime.SessionOptions()
    options.intra_op_num_threads = 1
    session = onnxruntime.InferenceSession(
        model.SerializeToString(), options, providers=["CPUExecutionProvider"]
    )
    x = numpy.array([3.0], dtype=numpy.float32)
    numpy.testing.assert_array_equal(session.run(["y"], {"x": x})[0], x)
    assert yaml.safe_load("samples: 5")["samples"] == 5
    assert pandas.Series(range(5)).sum() == polars.Series(range(5)).sum() == 10
    assert pyarrow.array([1, 2]).to_pylist() == [1, 2]
    assert sympy.Integer(10) == numpy.sum(range(5))
    print(
        "Scientific imports:", scipy.__version__, sklearn.__version__, jax.__version__
    )
    print(
        "ML imports:",
        torch.__version__,
        transformers.__version__,
        onnxruntime.__version__,
    )


if __name__ == "__main__":
    with tempfile.TemporaryDirectory() as tmp:
        os.environ.update(
            HOME=tmp,
            XDG_CACHE_HOME=tmp,
            XDG_CONFIG_HOME=str(Path(tmp) / "config"),
            XDG_DATA_HOME=str(Path(tmp) / "data"),
            JUPYTER_NO_CONFIG="1",
            JUPYTER_DATA_DIR=str(Path(tmp) / "jupyter"),
            JUPYTER_RUNTIME_DIR=str(Path(tmp) / "runtime"),
            IPYTHONDIR=str(Path(tmp) / "ipython"),
            MPLCONFIGDIR=tmp,
            MPLBACKEND="Agg",
            JAX_PLATFORMS="cpu",
            NUMBA_CACHE_DIR=str(Path(tmp) / "numba"),
            OPENBLAS_NUM_THREADS="1",
            OMP_NUM_THREADS="1",
            HF_HUB_OFFLINE="1",
            HF_HUB_DISABLE_TELEMETRY="1",
            HF_HOME=tmp,
        )
        exercise()
        verify(
            json.loads(Path(sys.argv[1]).read_text()),
            json.loads(Path(sys.argv[2]).read_text()),
        )
