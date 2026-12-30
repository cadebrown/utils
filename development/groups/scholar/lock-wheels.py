"""Refresh the two CLI wheel sets with uv. Review the resulting wheels.json diff."""

import json
import subprocess
import tempfile
import tomllib
from pathlib import Path
from urllib.parse import urlparse

TOOLS = {"lean-explore": "1.3.0", "paper-qa": "2026.8.12"}
TARGETS = {
    "aarch64-darwin": "aarch64-apple-darwin",
    "x86_64-linux": "x86_64-unknown-linux-gnu",
}


def resolve(requirement, platform):
    with tempfile.TemporaryDirectory() as directory:
        lock = Path(directory) / "pylock.toml"
        subprocess.run(
            [
                "uv",
                "pip",
                "compile",
                "-",
                "--format",
                "pylock.toml",
                "--output-file",
                lock,
                "--no-config",
                "--no-python-downloads",
                "--default-index",
                "https://pypi.org/simple",
                "--python-version",
                "3.13",
                "--python-platform",
                platform,
                "--only-binary",
                ":all:",
                "--quiet",
            ],
            input=requirement,
            text=True,
            check=True,
        )
        packages = tomllib.loads(lock.read_text())["packages"]
    wheels = {}
    for package in packages:
        # Keep compatible alternatives when PyPI offers several deployment targets.
        for wheel in package["wheels"]:
            url = urlparse(wheel["url"])
            if (
                url.scheme != "https"
                or url.netloc != "files.pythonhosted.org"
                or not url.path.endswith(".whl")
            ):
                raise ValueError(f"Unexpected wheel source for {package['name']}")
            wheels[url.path] = wheel["hashes"]["sha256"]
    return wheels


def split_common(sets):
    shared = dict(
        set.intersection(*(set(entries.items()) for entries in sets.values()))
    )
    return {
        "common": shared,
        **{
            name: {k: v for k, v in items.items() if k not in shared}
            for name, items in sets.items()
        },
    }


def main():
    by_tool = {}
    for name, version in TOOLS.items():
        by_tool[name] = split_common(
            {
                target: resolve(f"{name}=={version}", platform)
                for target, platform in TARGETS.items()
            }
        )
    wheels = {
        group: split_common({name: entries[group] for name, entries in by_tool.items()})
        for group in ["common", *TARGETS]
    }
    data = {"versions": TOOLS, "wheels": wheels}
    Path(__file__).with_name("wheels.json").write_text(
        json.dumps(data, indent=2, sort_keys=True) + "\n"
    )


if __name__ == "__main__":
    main()
