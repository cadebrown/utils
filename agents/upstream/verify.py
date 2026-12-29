"""Explicitly fetch the pinned archives and inspect them without running upstream code."""

import json
import re
import subprocess
from functools import cache
from pathlib import Path

ROOT = Path(__file__).resolve().parent


def nix(*args):
    return json.loads(
        subprocess.check_output(
            ["nix", "--extra-experimental-features", "nix-command", *args],
            cwd=ROOT,
            text=True,
        )
    )


@cache
def fetch(origin, revision, digest):
    result = nix(
        "store",
        "prefetch-file",
        "--json",
        "--name",
        "source",
        "--unpack",
        "--expected-hash",
        digest,
        f"{origin}/archive/{revision}.tar.gz",
    )
    if result["hash"] != digest:
        raise ValueError(f"unexpected source hash for {origin}")
    return Path(result["storePath"])


def verify(name, pin):
    root = fetch(pin["origin"], pin["revision"], pin["hash"]).resolve(strict=True)
    folder = root / pin["directory"]
    if not folder.is_relative_to(root) or folder.resolve(strict=True) != folder:
        raise ValueError(f"indirect skill directory for {name}")
    for path in folder.rglob("*"):
        if path.is_symlink() and not path.resolve(strict=True).is_relative_to(folder):
            raise ValueError(f"link leaves {name}: {path}")
    licenses = [(root / path).resolve(strict=True) for path in pin["licenseFiles"]]
    if not all(path.is_relative_to(root) for path in licenses):
        raise ValueError(f"license file leaves the archive for {name}")
    declarations = "\n".join(path.read_text() for path in licenses)
    for license_id in pin["license"].split(" OR "):
        marker = {"MIT": "MIT", "Apache-2.0": "Apache License"}[license_id]
        if marker not in declarations:
            raise ValueError(f"missing {license_id} declaration for {name}")

    text = (folder / "SKILL.md").read_text()
    header = re.match(r"---\n(.*?)\n---\n", text, re.DOTALL)
    if not header or f"name: {name}" not in header[1].splitlines():
        raise ValueError(f"unexpected frontmatter name for {name}")
    if not re.search(r"^description:\s*\S", header[1], re.MULTILINE):
        raise ValueError(f"missing description for {name}")

    # Ignore sample output such as the Playwright CLI's generated snapshot filenames.
    prose = re.sub(
        r"^(`{3,})[^\n]*\n.*?^\1\s*$", "", text, flags=re.MULTILINE | re.DOTALL
    )
    for link in re.findall(r"\]\(([^)\s]+)\)", prose):
        if ":" in link or link.startswith("#"):
            continue
        target = (folder / link.split("#")[0]).resolve(strict=True)
        if not target.is_relative_to(folder):
            raise ValueError(f"reference leaves {name}: {link}")
    helpers = sorted(
        str(path.relative_to(folder))
        for path in folder.rglob("*")
        if path.is_file()
        and (path.suffix in {".py", ".sh", ".js", ".ts"} or path.stat().st_mode & 0o111)
    )
    print(f"{name}  {pin['license']}  {', '.join(helpers)}".rstrip())


if __name__ == "__main__":
    nix("eval", "--offline", "--json", "--file", "test.nix")
    catalog = nix("eval", "--offline", "--json", "--file", "catalog.nix")
    for skill, entry in catalog.items():
        verify(skill, entry)
    print(
        f"Verified {len(catalog)} skills across {fetch.cache_info().currsize} archives."
    )
