"""Refresh the mcp-nixos runtime and test wheelhouse; review wheels.json."""
import json
import subprocess
import tempfile
import tomllib
from pathlib import Path
from urllib.parse import urlparse

VERSION = "3.2.2"
TARGETS = {"aarch64-darwin": "aarch64-apple-darwin", "x86_64-linux": "x86_64-unknown-linux-gnu"}
REQUIREMENTS = f"mcp-nixos=={VERSION}\npytest>=9\npytest-asyncio>=1.1\npytest-cov>=6.2.1\n"


def resolve(platform):
    with tempfile.TemporaryDirectory() as directory:
        lock = Path(directory) / "pylock.toml"
        subprocess.run([
            "uv", "pip", "compile", "-", "--format", "pylock.toml",
            "--output-file", lock, "--no-config", "--no-python-downloads",
            "--default-index", "https://pypi.org/simple", "--python-version", "3.13",
            "--python-platform", platform, "--only-binary", ":all:", "--quiet",
        ], input=REQUIREMENTS, text=True, check=True)
        packages = tomllib.loads(lock.read_text())["packages"]
    wheels = {}
    for package in packages:
        for wheel in package["wheels"]:
            url = urlparse(wheel["url"])
            if url.scheme != "https" or url.netloc != "files.pythonhosted.org" or not url.path.endswith(".whl"):
                raise ValueError(f"Unexpected wheel source for {package['name']}")
            wheels[url.path] = wheel["hashes"]["sha256"]
    return wheels


def main():
    sets = {name: resolve(platform) for name, platform in TARGETS.items()}
    common = dict(set.intersection(*(set(entries.items()) for entries in sets.values())))
    wheels = {"common": common, **{name: {k: v for k, v in entries.items() if k not in common} for name, entries in sets.items()}}
    Path(__file__).with_name("wheels.json").write_text(json.dumps({"version": VERSION, "wheels": wheels}, indent=2, sort_keys=True) + "\n")


if __name__ == "__main__":
    main()
