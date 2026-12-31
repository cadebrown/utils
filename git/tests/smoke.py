#!/usr/bin/env python3
"""Exercise Git defaults in a disposable home and repositories."""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]

with tempfile.TemporaryDirectory(prefix="git-profile-") as tmp:
    home = Path(tmp)
    cfg = home / ".config/git"
    cfg.mkdir(parents=True)
    shutil.copy(ROOT / "config", cfg / "config")
    shutil.copy(ROOT / "ignore", cfg / "ignore")
    (home / ".gitconfig").write_text(
        "[user]\n  name = Example\n  email = example@example.invalid\n  useConfigOnly = true\n"
    )
    env = {k: os.environ[k] for k in ("PATH", "LANG", "LC_ALL") if k in os.environ}
    (home / "empty-template").mkdir()
    env.update(GIT_TEMPLATE_DIR=str(home / "empty-template"), HOME=str(home), XDG_CONFIG_HOME=str(home / ".config"),
               GIT_CONFIG_NOSYSTEM="1", GIT_TERMINAL_PROMPT="0",
               DELTA_PAGER="cat", PAGER="cat")
    repo = home / "repo"
    repo.mkdir()
    def git(*args, input=None, check=True):
        p = subprocess.run(["git", *args], cwd=repo, env=env, input=input,
                           capture_output=True, text=True)
        if check and p.returncode:
            raise AssertionError((args, p.returncode, p.stdout, p.stderr))
        return p
    git("init", "-q")
    for key in ("GIT_AUTHOR_IDENT", "GIT_COMMITTER_IDENT"):
        assert git("var", key).stdout.startswith("Example <example@example.invalid> ")
    assert git("config", "--get-all", "user.email").stdout.splitlines() == ["example@example.invalid"]
    assert not (repo / ".git/hooks/pre-push").exists(), "hook exists after init"
    (repo / "tracked.txt").write_text("before\n")
    git("add", "tracked.txt")
    git("commit", "-qm", "initial")
    git("checkout", "-qb", "work")
    git("branch", "--set-upstream-to=main", "work")
    (repo / "tracked.txt").write_text("stash content\n")
    git("stash", "push", "-qm", "example")
    (repo / "tracked.txt").write_text("after\n")
    for name in (".env", ".env.local", ".env.test.local", ".DS_Store", "note.swp"):
        (repo / name).touch()
        assert git("check-ignore", "-q", name, check=False).returncode == 0, name
    for name in (".env.example", ".vscode/settings.json", "example.log", "example.pem", "dist/output.js"):
        file = repo / name
        file.parent.mkdir(parents=True, exist_ok=True)
        file.touch()
        assert git("check-ignore", "-q", name, check=False).returncode == 1, name
    status = git("status", "--branch", "--show-stash").stdout
    assert all(s in status for s in ("On branch work", "Your branch is up to date", "stash", "Changes not staged", "Untracked files")), status
    assert ".env.example" in status and "example.pem" in status and ".env.local" not in status
    assert git("config", "--get", "pull.rebase").stdout.strip() == "true"
    assert git("config", "--get", "pull.ff", check=False).returncode == 1
    assert git("config", "--get", "rebase.updateRefs").stdout.strip() == "false"
    assert git("config", "--get", "rerere.autoupdate").stdout.strip() == "false"
    assert git("config", "--get", "filter.lfs.process").stdout.strip() == "git-lfs filter-process"
    assert "before" in git("-c", "delta.side-by-side=false", "-c", "core.pager=delta --paging=never", "--paginate", "diff").stdout
    assert "after" in git("dft").stdout
    patch = git("add", "-p", input="n\n")
    assert "Stage this hunk" in patch.stdout, patch.stdout
    assert not git("diff", "--cached", "--name-only").stdout
    assert git("praise", "tracked.txt").returncode == 0

    # LFS filters store a pointer and retain an unrelated existing hook.
    hook = repo / ".git/hooks/post-commit"
    hook.parent.mkdir(exist_ok=True)
    hook.write_text("#!/bin/sh\n# synthetic existing hook\n")
    (repo / ".gitattributes").write_text("*.asset filter=lfs diff=lfs merge=lfs -text\n")
    (repo / "sample.asset").write_text("synthetic asset\n")
    git("add", ".gitattributes", "sample.asset")
    assert git("show", ":sample.asset").stdout.startswith("version https://git-lfs.github.com/spec/v1\n")
    assert (repo / ".git/hooks/pre-push").exists()
    assert hook.read_text() == "#!/bin/sh\n# synthetic existing hook\n"
    git("reset", "-q", "HEAD", "--", ".gitattributes", "sample.asset")

    # A repeated conflict is resolved in the worktree but remains unstaged.
    git("reset", "--hard", "-q", "HEAD")
    git("checkout", "-qb", "other")
    (repo / "tracked.txt").write_text("other\n")
    git("commit", "-qam", "other")
    git("checkout", "-q", "work")
    (repo / "tracked.txt").write_text("work\n")
    git("commit", "-qam", "work")
    assert git("merge", "other", check=False).returncode != 0
    (repo / "tracked.txt").write_text("resolved\n")
    git("add", "tracked.txt")
    git("commit", "-qm", "resolve")
    git("reset", "--hard", "-q", "HEAD^")
    assert git("merge", "other", check=False).returncode != 0
    assert (repo / "tracked.txt").read_text() == "resolved\n"
    assert git("diff", "--name-only", "--diff-filter=U").stdout.strip() == "tracked.txt"
    git("merge", "--abort")

    child = home / "child"
    child.mkdir()
    def child_git(*args):
        subprocess.run(["git", *args], cwd=child, env=env, check=True,
                       capture_output=True, text=True)
    child_git("init", "-q")
    (child / "item").write_text("first\n")
    child_git("add", "item")
    child_git("commit", "-qm", "first")
    git("-c", "protocol.file.allow=always", "submodule", "add", "-q", str(child), "sub")
    git("commit", "-qm", "add submodule")
    sub = repo / "sub"
    (sub / "item").write_text("second\n")
    subprocess.run(["git", "commit", "-qam", "second"], cwd=sub, env=env,
                   check=True, capture_output=True, text=True)
    status = git("status", "--branch", "--show-stash").stdout
    assert "Submodules changed but not updated" in status and "second" in status, status
    # Diverged pull replays local commits and restores unstaged work.
    origin = home / "origin.git"
    subprocess.run(["git", "init", "--bare", "-q", str(origin)], env=env, check=True)
    first = home / "first"
    second = home / "second"
    def at(directory, *args):
        result = subprocess.run(["git", *args], cwd=directory, env=env,
                                capture_output=True, text=True)
        assert result.returncode == 0, (args, result.stdout, result.stderr)
        return result.stdout.strip()
    at(home, "clone", "-q", str(origin), str(first))
    (first / "base").write_text("base\n")
    (first / "dirty").write_text("clean\n")
    at(first, "add", "base", "dirty")
    at(first, "commit", "-qm", "base")
    at(first, "push", "-q", "-u", "origin", "main")
    at(home, "clone", "-q", str(origin), str(second))
    (first / "remote").write_text("remote\n")
    at(first, "add", "remote")
    at(first, "commit", "-qm", "remote")
    at(first, "push", "-q")
    remote_commit = at(first, "rev-parse", "HEAD")
    (second / "local").write_text("local\n")
    at(second, "add", "local")
    at(second, "commit", "-qm", "local")
    old_local = at(second, "rev-parse", "HEAD")
    at(second, "branch", "keep-local", old_local)
    at(second, "fetch", "-q")
    assert "remote" in at(second, "behind")
    assert "local" in at(second, "ahead")
    assert "origin/main" in at(second, "branches")
    (second / "dirty").write_text("unstaged\n")
    at(second, "pull", "-q")
    assert at(second, "rev-parse", "HEAD^") == remote_commit
    assert at(second, "rev-parse", "keep-local") == old_local
    assert at(second, "log", "-1", "--format=%s") == "local"
    assert (second / "dirty").read_text() == "unstaged\n"
    assert at(second, "diff", "--name-only") == "dirty"
    assert not at(second, "diff", "--cached", "--name-only")
    assert not at(second, "stash", "list")

    conflict_repo = home / "existing-hook"
    conflict_repo.mkdir()
    subprocess.run(["git", "init", "-q"], cwd=conflict_repo, env=env, check=True)
    existing = conflict_repo / ".git/hooks/pre-push"
    existing.parent.mkdir(exist_ok=True)
    existing.write_text("#!/bin/sh\n# existing pre-push\n")
    existing.chmod(0o755)
    (conflict_repo / ".gitattributes").write_text("*.asset filter=lfs diff=lfs merge=lfs -text\n")
    (conflict_repo / "sample.asset").write_text("synthetic\n")
    hook_result = subprocess.run(["git", "add", ".gitattributes", "sample.asset"], cwd=conflict_repo,
                                 env=env, capture_output=True, text=True)
    assert hook_result.returncode == 0, hook_result.stderr
    assert existing.read_text() == "#!/bin/sh\n# existing pre-push\n"
    print("Git status, ignore boundaries, narrow Delta, Difftastic, patch selection, aliases, LFS, hook preservation, conflict reuse, submodule summary and diverged pull with auto-stash passed")
