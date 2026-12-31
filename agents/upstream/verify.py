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


@cache
def raw_license(origin, revision, digest):
    project = origin.removeprefix("https://github.com/")
    result = nix(
        "store", "prefetch-file", "--json", "--name", "LICENSE",
        "--expected-hash", digest,
        f"https://raw.githubusercontent.com/{project}/{revision}/LICENSE",
    )
    if result["hash"] != digest:
        raise ValueError(f"unexpected license hash for {origin}")
    return Path(result["storePath"]).read_text()


def verify(name, pin):
    root = fetch(pin["origin"], pin["revision"], pin["hash"]).resolve(strict=True)
    folder = root / pin["directory"]
    if not folder.is_relative_to(root) or folder.resolve(strict=True) != folder:
        raise ValueError(f"indirect skill directory for {name}")
    for path in folder.rglob("*"):
        if path.is_symlink() and not path.resolve(strict=True).is_relative_to(folder):
            raise ValueError(f"link leaves {name}: {path}")
    if "rawLicenseHash" in pin:
        declarations = raw_license(pin["origin"], pin["revision"], pin["rawLicenseHash"])
    else:
        licenses = [(root / path).resolve(strict=True) for path in pin["licenseFiles"]]
        if not all(path.is_relative_to(root) for path in licenses):
            raise ValueError(f"license file leaves the archive for {name}")
        declarations = "\n".join(path.read_text() for path in licenses)
    markers = {
        "MIT": "MIT",
        "Apache-2.0": "Apache License",
        "LLVM-exception": "LLVM Exceptions",
        "CC-BY-4.0": "Attribution 4.0 International",
    }
    for license_id in re.split(" (?:OR|AND|WITH) ", pin["license"]):
        marker = markers[license_id]
        if marker not in declarations:
            raise ValueError(f"missing {license_id} declaration for {name}")

    text = (folder / "SKILL.md").read_text()
    header = re.match(r"---\n(.*?)\n---\n", text, re.DOTALL)
    if not header or not {f"name: {name}", f'name: "{name}"'}.intersection(header[1].splitlines()):
        raise ValueError(f"unexpected frontmatter name for {name}")
    if not re.search(r"^description:\s*\S", header[1], re.MULTILINE):
        raise ValueError(f"missing description for {name}")

    # Ignore sample output such as the Playwright CLI's generated snapshot filenames.
    prose = re.sub(
        r"^(`{3,})[^\n]*\n.*?^\1\s*$", "", text, flags=re.MULTILINE | re.DOTALL
    )
    # Mojo expressions such as `alloc[T](n)` are inline code, not links.
    prose = re.sub(r"`[^`\n]*`", "", prose)
    siblings = [folder.parent / other for other in pin.get("requires", [])]
    for link in re.findall(r"\]\(([^)\s]+)\)", prose):
        if ":" in link or link.startswith("#"):
            continue
        target = (folder / link.split("#")[0]).resolve(strict=True)
        if not target.is_relative_to(folder) and not any(
            target.is_relative_to(sibling) for sibling in siblings
        ):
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
