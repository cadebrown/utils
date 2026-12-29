#![cfg(unix)]
use std::{
    fs,
    io::Write,
    os::unix::fs::PermissionsExt,
    process::{Command, Stdio},
};

#[test]
fn plan_and_dispatch_use_stdin_and_client_flags() {
    let tmp = tempfile::tempdir().unwrap();
    let root = tmp.path();
    let bin = root.join("bin");
    let cwd = root.join("checkout with spaces");
    fs::create_dir(&bin).unwrap();
    fs::create_dir(&cwd).unwrap();
    for name in ["codex", "claude", "pi"] {
        let script = bin.join(name);
        fs::write(
            &script,
            r#"#!/bin/sh
set -eu
pwd -P > "$CAPTURE/cwd"
printf '%s\n' "$@" > "$CAPTURE/args"
while IFS= read -r line; do
    printf '%s\n' "$line"
done > "$CAPTURE/task"
printf 'child output\n'
printf 'child error\n' >&2
exit "${CHILD_EXIT:-0}"
"#,
        )
        .unwrap();
        fs::set_permissions(&script, fs::Permissions::from_mode(0o755)).unwrap();
    }
    for (client, expected) in [
        (
            "codex",
            "exec\n--sandbox\nread-only\n--model\nexample-model\n-\n",
        ),
        ("claude", "--print\n--model\nexample-model\n"),
        ("pi", "--print\n--model\nexample-model\n"),
    ] {
        let mut base = Command::new(env!("CARGO_BIN_EXE_setup"));
        base.env("PATH", &bin)
            .env("CAPTURE", root)
            .args(["agents", "delegate", client, "--cwd"])
            .arg(&cwd)
            .args(["--model", "example-model"]);
        if client == "codex" {
            base.arg("--read-only");
        }
        base.stdin(Stdio::piped())
            .stdout(Stdio::piped())
            .stderr(Stdio::piped());
        let mut plan = base.spawn().unwrap();
        let _ = plan
            .stdin
            .take()
            .unwrap()
            .write_all(b"sensitive task marker\n");
        let output = plan.wait_with_output().unwrap();
        assert!(output.status.success(), "{output:?}");
        assert!(!String::from_utf8_lossy(&output.stdout).contains("sensitive task marker"));
        assert!(!String::from_utf8_lossy(&output.stderr).contains("sensitive task marker"));
        assert!(!root.join("args").exists());
        assert!(String::from_utf8_lossy(&output.stdout).contains("not read in plan mode"));
        base.arg("--run")
            .env("CHILD_EXIT", if client == "codex" { "0" } else { "7" })
            .stdin(Stdio::piped())
            .stdout(Stdio::piped())
            .stderr(Stdio::piped());
        let mut child = base.spawn().unwrap();
        child
            .stdin
            .take()
            .unwrap()
            .write_all(b"sensitive task marker\n")
            .unwrap();
        let output = child.wait_with_output().unwrap();
        assert_eq!(
            output.status.code(),
            Some(if client == "codex" { 0 } else { 1 })
        );
        assert_eq!(output.stdout, b"child output\n");
        assert_eq!(output.stderr, b"child error\n");
        assert_eq!(
            fs::read(root.join("task")).unwrap(),
            b"sensitive task marker\n"
        );
        assert_eq!(fs::read_to_string(root.join("args")).unwrap(), expected);
        assert_eq!(
            fs::read_to_string(root.join("cwd")).unwrap().trim(),
            fs::canonicalize(&cwd).unwrap().to_str().unwrap()
        );
        fs::remove_file(root.join("args")).unwrap();
    }
}

#[test]
fn rejects_invalid_inputs_without_launching() {
    let tmp = tempfile::tempdir().unwrap();
    for args in [
        vec!["claude", "--cwd", ".", "--read-only", "--run"],
        vec!["unknown", "--cwd", "."],
        vec!["codex", "--cwd", "missing-directory"],
        vec!["pi", "--cwd", ".", "--model", ""],
    ] {
        let output = Command::new(env!("CARGO_BIN_EXE_setup"))
            .current_dir(tmp.path())
            .env("PATH", tmp.path())
            .args(["agents", "delegate"])
            .args(args)
            .output()
            .unwrap();
        assert!(!output.status.success(), "{output:?}");
        assert!(output.stdout.is_empty());
    }
}

#[test]
fn missing_client_fails() {
    let tmp = tempfile::tempdir().unwrap();
    let output = Command::new(env!("CARGO_BIN_EXE_setup"))
        .env("PATH", tmp.path())
        .args(["agents", "delegate", "codex", "--cwd"])
        .arg(tmp.path())
        .arg("--run")
        .stdin(Stdio::null())
        .output()
        .unwrap();
    assert_eq!(output.status.code(), Some(3));
    assert!(output.stdout.is_empty());
}
