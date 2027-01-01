"""Validate one reviewed release. No upload or credential operations."""

import argparse
import hashlib
import json
import os
import re
import subprocess
import sys
from pathlib import Path


def require(ok, message):
    if not ok:
        raise SystemExit(message)


def output(*args):
    return subprocess.check_output(args, text=True).strip()


def source():
    name = os.environ.get("RELEASE_CRATE", "")
    tag = os.environ.get("RELEASE_TAG", "")
    sha = os.environ.get("RELEASE_COMMIT", "")
    branch = os.environ.get("RELEASE_BRANCH", "")
    require(
        re.fullmatch(r"[A-Za-z][A-Za-z0-9_-]{0,63}", name),
        "Set RELEASE_CRATE to one crate name.",
    )
    require(
        re.fullmatch(r"v[0-9]+\.[0-9]+\.[0-9]+", tag), "Expected a stable vX.Y.Z tag."
    )
    require(re.fullmatch(r"[0-9a-f]{40}", sha), "Expected a full commit SHA.")
    require(
        branch.startswith(("refs/remotes/origin/", "refs/heads/")),
        "Set RELEASE_BRANCH to the full default branch ref.",
    )
    subprocess.run(["git", "check-ref-format", branch], check=True)
    require(
        output("git", "rev-parse", "HEAD") == sha,
        "Checkout differs from the event commit.",
    )
    require(
        output("git", "rev-parse", "--verify", f"refs/tags/{tag}^{{commit}}") == sha,
        "Tag differs from the event commit.",
    )
    require(
        subprocess.run(
            ["git", "merge-base", "--is-ancestor", sha, branch], check=False
        ).returncode
        == 0,
        "Release must be reachable from the default branch.",
    )
    require(
        not output("git", "status", "--porcelain", "--untracked-files=normal"),
        "Expected a clean checkout.",
    )
    subprocess.run(
        ["git", "ls-files", "--error-unmatch", "Cargo.lock"],
        check=True,
        stdout=subprocess.DEVNULL,
    )
    meta = json.loads(
        output("cargo", "metadata", "--locked", "--format-version=1", "--no-deps")
    )
    require(
        Path(meta["workspace_root"]).resolve() == Path.cwd(), "Use the workspace root."
    )
    matches = [
        p
        for p in meta["packages"]
        if p["id"] in meta["workspace_members"] and p["name"] == name
    ]
    require(len(matches) == 1, "Expected one matching workspace member.")
    pkg = matches[0]
    require(tag == "v" + pkg["version"], "Tag differs from the selected crate version.")
    require(
        pkg["publish"] == ["crates-io"],
        'Set publish = ["crates-io"] on the selected crate.',
    )
    return name, Path(meta["target_directory"]) / "package" / f"{name}-{tag[1:]}.crate"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mode", choices=["check", "package", "dry-run", "compare"])
    args = parser.parse_args()
    name, package = source()
    if args.mode == "check":
        print(f"Verified {name} at {os.environ['RELEASE_COMMIT']}")
        return
    options = ["--locked", "--registry", "crates-io", "--package", name]
    if args.mode != "compare":
        subprocess.run(
            ["cargo", "test", "--locked", "--package", name],
            check=True,
            stdout=sys.stderr,
        )
        # Use cargo package for the archived bytes. The path of the
        # temporary archive created by publish --dry-run varies by Cargo version.
        if args.mode == "dry-run":
            subprocess.run(
                ["cargo", "publish", "--dry-run", "--no-verify", *options],
                check=True,
                stdout=sys.stderr,
            )
        subprocess.run(["cargo", "package", *options], check=True, stdout=sys.stderr)
    else:
        expected = os.environ.get("REVIEWED_DIGEST", "")
        require(
            re.fullmatch(r"[0-9a-f]{64}", expected), "Missing reviewed package digest."
        )
        subprocess.run(
            ["cargo", "package", "--no-verify", *options], check=True, stdout=sys.stderr
        )
    require(package.is_file() and not package.is_symlink(), "Missing package archive.")
    digest = hashlib.sha256(package.read_bytes()).hexdigest()
    if args.mode == "compare":
        require(digest == expected, "Archive differs from the tested package.")
    print(digest)


if __name__ == "__main__":
    try:
        main()
    except (OSError, subprocess.CalledProcessError, ValueError, KeyError):
        sys.exit(
            "Release check failed. Review the ref, toolchain, manifest and lockfile."
        )
