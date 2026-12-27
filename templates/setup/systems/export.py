"""Materialize only reviewed Git blobs from one parent revision and its gitlink."""
import json
from pathlib import Path, PurePosixPath
import subprocess
import tempfile


def git(repo, *args):
    return subprocess.check_output(["git", "--no-replace-objects", "-C", repo, *args])


def entries(repo, rev):
    for entry in git(repo, "ls-tree", "-rz", rev).split(b"\0"):
        if entry:
            header, name = entry.split(b"\t", 1)
            mode, kind, oid = header.decode().split()
            yield name.decode(), (mode, kind, oid)


def write_blob(repo, info, root, name):
    mode, kind, oid = info
    parts = name.split("/")
    if (kind != "blob" or mode not in {"100644", "100755"}
            or any(x.lower() in {"", ".", "..", ".git"} for x in parts)):
        raise ValueError(f"refusing non-regular or invalid path: {name}")
    dest = root / name
    dest.parent.mkdir(parents=True, exist_ok=True)
    with dest.open("xb") as output:
        output.write(git(repo, "cat-file", "blob", oid))
    dest.chmod(0o700 if mode == "100755" else 0o600)


def export(repo, dest):
    revision = git(repo, "rev-parse", "--verify", "HEAD^{commit}").decode().strip()
    files = dict(entries(repo, revision))
    mode, kind, pin = files["utils"]
    if (mode, kind) != ("160000", "commit"):
        raise ValueError("expected a utils gitlink")
    child = repo / "utils"
    if child.is_symlink() or not (child / ".git").exists():
        raise ValueError("initialize the utils submodule first")
    manifest = files["systems/inputs.txt"]
    if manifest[:2] != ("100644", "blob"):
        raise ValueError("expected a regular manifest")
    names = git(repo, "cat-file", "blob", manifest[2]).decode().splitlines()
    if not {"flake.nix", "flake.lock"}.issubset(names):
        raise ValueError("the flake and lock must both be approved")
    for name in names:
        if not (name.endswith(".nix") or name == "flake.lock") or PurePosixPath(name).parts[0] == "utils":
            raise ValueError(f"unapproved input type: {name}")
        write_blob(repo, files["systems/" + name], dest, name)
    for name, info in entries(child, pin):
        write_blob(child, info, dest / "utils", name)
    stamp = int(git(repo, "show", "-s", "--format=%ct", revision))
    (dest / "source.json").write_text(json.dumps(dict(
        revision=revision, sourceTimestamp=stamp, utils=pin
    )) + "\n")


if __name__ == "__main__":
    import shutil
    folder = Path(tempfile.mkdtemp(prefix="setup-source-"))
    try:
        export(Path(__file__).resolve().parents[1], folder)
    except BaseException:
        shutil.rmtree(folder)
        raise
    print(folder)
