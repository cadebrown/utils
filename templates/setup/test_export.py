from pathlib import Path
from tempfile import TemporaryDirectory
from systems.export import export, git


def commit(root):
    git(root, "add", "-A")
    git(root, "-c", "user.name=Test", "-c", "user.email=test@example.org",
        "-c", "commit.gpgsign=false", "commit", "-qm", "test snapshot")


with TemporaryDirectory() as tmp:
    root = Path(tmp) / "parent"
    repo = root / "utils"
    cfg = root / "systems"
    cfg.mkdir(parents=True)
    repo.mkdir()
    for directory in [root, repo]:
        git(directory, "init", "-q")
    (repo / "public").write_text("pinned")
    commit(repo)
    (cfg / "inputs.txt").write_text("flake.nix\nflake.lock\n")
    (cfg / "flake.nix").write_text("allowed")
    (cfg / "flake.lock").write_text("locked")
    (cfg / "other.nix").write_text("do not include")
    (root / "wiki").mkdir()
    (root / "wiki" / "private.md").write_text("private sentinel")
    git(root, "update-index", "--add", "--cacheinfo", "160000",
        git(repo, "rev-parse", "HEAD").decode().strip(), "utils")
    commit(root)
    (repo / "public").write_text("newer")
    commit(repo)
    (cfg / "flake.nix").write_text("uncommitted")
    dest = Path(tmp) / "out"
    export(root, dest)
    assert (dest / "utils/public").read_text() == "pinned"
    assert (dest / "flake.nix").read_text() == "allowed"
    assert set(p.relative_to(dest).as_posix() for p in dest.rglob("*") if p.is_file()) == {
        "flake.nix", "flake.lock", "source.json", "utils/public"
    }
    (cfg / "flake.nix").unlink()
    (cfg / "flake.nix").symlink_to("../wiki/private.md")
    commit(root)
    try:
        export(root, Path(tmp) / "rejected")
    except ValueError as error:
        assert "non-regular" in str(error)
    else:
        raise AssertionError("symlink accepted")
print("PASS: committed inputs, exact gitlink, wiki isolation and symlink refusal")
