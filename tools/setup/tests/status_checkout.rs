use serde_json::{Value, json};
use std::{
    env, fs,
    os::unix::fs::PermissionsExt,
    path::Path,
    process::{Command, Output},
};

fn git(repo: &Path, args: &[&str]) -> String {
    let result = Command::new("git")
        .current_dir(repo)
        .env("GIT_CONFIG_NOSYSTEM", "1")
        .env("GIT_CONFIG_GLOBAL", "/dev/null")
        .args([
            "-c",
            "user.name=Example",
            "-c",
            "user.email=test@example.invalid",
            "-c",
            "core.hooksPath=/dev/null",
            "-c",
            "core.fsmonitor=false",
        ])
        .args(args)
        .output()
        .unwrap();
    assert!(result.status.success(), "fixture setup failed: {args:?}");
    String::from_utf8(result.stdout).unwrap().trim().into()
}

fn setup(home: &Path) -> Command {
    let mut cmd = Command::new(env!("CARGO_BIN_EXE_setup"));
    cmd.current_dir(home)
        .env("HOME", home)
        .env_remove("XDG_CONFIG_HOME");
    cmd
}

fn report(out: Output) -> Value {
    assert!(
        out.status.success(),
        "{}",
        String::from_utf8_lossy(&out.stderr)
    );
    assert!(out.stderr.is_empty());
    serde_json::from_slice(&out.stdout).unwrap()
}

fn status(home: &Path, root: &Path) -> Value {
    report(
        setup(home)
            .args(["status", "--json", "--repo"])
            .arg(root)
            .output()
            .unwrap(),
    )
}

fn inventory(home: &Path, revision: &str) {
    let dir = home.join(".config/setup");
    fs::create_dir_all(&dir).unwrap();
    fs::write(
        dir.join("inventory.json"),
        json!({
            "host":"sample","revision":revision,"tools":[],"capabilities":[]
        })
        .to_string(),
    )
    .unwrap();
}

#[test]
fn tracks_the_committed_gitlink_and_keeps_missing_worktree_evidence_unknown() {
    let tmp = tempfile::tempdir().unwrap();
    let home = tmp.path();
    let root = home.join("sample with spaces");
    let child = root.join("utils");
    fs::create_dir_all(&child).unwrap();
    git(&child, &["init", "-q"]);
    git(&child, &["commit", "-qm", "first", "--allow-empty"]);
    let pin = git(&child, &["rev-parse", "HEAD"]);
    git(&root, &["init", "-q"]);
    git(
        &root,
        &[
            "update-index",
            "--add",
            "--cacheinfo",
            &format!("160000,{pin},utils"),
        ],
    );
    git(&root, &["commit", "-qm", "base"]);
    let head = git(&root, &["rev-parse", "HEAD"]);
    assert!(status(home, &root)["checkout"]["matchesInventory"].is_null());
    inventory(home, "local");
    assert!(status(home, &root)["checkout"]["matchesInventory"].is_null());
    inventory(home, &head);
    let result = status(home, &root);
    assert_eq!(
        result["checkout"],
        json!({
            "head":head,"matchesInventory":true,"stagedChanges":false,
            "utilsPin":pin,"utilsHead":pin,"utilsMatchesPin":true,"utilsStagedChanges":false
        })
    );
    let linked = home.join("linked");
    git(
        &root,
        &["worktree", "add", "--detach", linked.to_str().unwrap()],
    );
    let missing = status(home, &linked);
    assert_eq!(missing["checkout"]["utilsPin"], pin);
    assert!(missing["checkout"]["utilsHead"].is_null());
    assert!(missing["checkout"]["utilsMatchesPin"].is_null());
    assert!(missing["checkout"]["utilsStagedChanges"].is_null());
    git(
        &child,
        &[
            "worktree",
            "add",
            "--detach",
            linked.join("utils").to_str().unwrap(),
        ],
    );
    assert_eq!(status(home, &linked)["checkout"], result["checkout"]);

    git(&child, &["commit", "-qm", "new child", "--allow-empty"]);
    let next = git(&child, &["rev-parse", "HEAD"]);
    let unstaged = status(home, &root);
    assert_eq!(unstaged["checkout"]["stagedChanges"], false);
    assert_eq!(unstaged["checkout"]["utilsMatchesPin"], false);
    git(
        &root,
        &[
            "update-index",
            "--cacheinfo",
            &format!("160000,{next},utils"),
        ],
    );
    fs::write(child.join("staged"), "example").unwrap();
    git(&child, &["add", "staged"]);
    let index = status(home, &root);
    assert_eq!(
        index["checkout"],
        json!({
            "head":head,"matchesInventory":true,"stagedChanges":true,
            "utilsPin":pin,"utilsHead":next,"utilsMatchesPin":false,"utilsStagedChanges":true
        })
    );
    git(&root, &["commit", "-qm", "advance"]);
    let moved = status(home, &root);
    assert_eq!(moved["checkout"]["matchesInventory"], false);
    assert_eq!(moved["checkout"]["utilsMatchesPin"], true);
    assert_eq!(
        moved["runningMatchesProfile"],
        result["runningMatchesProfile"]
    );
    let text = setup(home)
        .args(["status", "--repo"])
        .arg(&root)
        .output()
        .unwrap();
    let text = String::from_utf8(text.stdout).unwrap();
    assert!(
        text.contains("inventory differs")
            && text.contains("unstaged and untracked files unchecked")
    );
}

#[test]
fn status_does_not_discover_repositories_or_run_worktree_programs() {
    let tmp = tempfile::tempdir().unwrap();
    let root = tmp.path();
    let bin = root.join("fixture-bin");
    let marker = root.join("unexpected-invocation");
    fs::create_dir(&bin).unwrap();
    git(root, &["init", "-q"]);
    fs::write(root.join("sample.txt"), "old").unwrap();
    git(root, &["add", "sample.txt"]);
    git(root, &["commit", "-qm", "first"]);
    fs::write(root.join("sample.txt"), "a local edit").unwrap();
    fs::write(
        root.join(".gitattributes"),
        "*.txt filter=fixture diff=fixture\n",
    )
    .unwrap();
    for file in ["git", "guard", "post-index-change", "fsmonitor-watchman"] {
        let path = bin.join(file);
        fs::write(
            &path,
            format!("#!/bin/sh\n: > '{}'\nexit 1\n", marker.display()),
        )
        .unwrap();
        fs::set_permissions(path, fs::Permissions::from_mode(0o755)).unwrap();
    }
    for key in [
        "core.fsmonitor",
        "filter.fixture.clean",
        "filter.fixture.smudge",
        "diff.fixture.textconv",
        "diff.external",
    ] {
        git(root, &["config", key, bin.join("guard").to_str().unwrap()]);
    }
    git(root, &["config", "core.hooksPath", bin.to_str().unwrap()]);
    for command in ["status", "motd"] {
        let out = setup(root).arg(command).env("PATH", &bin).output().unwrap();
        assert!(out.status.success());
        assert!(!String::from_utf8_lossy(&out.stdout).contains("CHECKOUT"));
    }
    let plain = report(
        setup(root)
            .args(["status", "--json"])
            .env("PATH", &bin)
            .output()
            .unwrap(),
    );
    assert!(plain.get("checkout").is_none());
    let index = root.join(".git/index");
    let before = (
        fs::read(&index).unwrap(),
        fs::metadata(&index).unwrap().modified().unwrap(),
    );
    let mut paths = vec![bin.clone()];
    paths.extend(env::split_paths(&env::var_os("PATH").unwrap()));
    let out = setup(root)
        .args(["status", "--json", "--repo", "."])
        .env("GIT_DIR", &bin)
        .env("GIT_INDEX_FILE", &bin)
        .env("PATH", env::join_paths(paths).unwrap())
        .output()
        .unwrap();
    let evidence = report(out);
    assert_eq!(evidence["checkout"]["stagedChanges"], false);
    assert!(!evidence.to_string().contains(root.to_str().unwrap()));
    assert_eq!(
        before,
        (
            fs::read(&index).unwrap(),
            fs::metadata(&index).unwrap().modified().unwrap()
        )
    );
    let bad = setup(root)
        .args(["status", "--json", "--repo"])
        .arg(bin)
        .output()
        .unwrap();
    assert!(!bad.status.success());
    assert!(!String::from_utf8_lossy(&bad.stderr).contains("fixture-bin"));
    assert!(!marker.exists());
}
