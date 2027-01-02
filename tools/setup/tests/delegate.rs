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
    for name in [
        "codex", "claude", "opencode", "pi", "gemini", "kimi", "copilot", "agy", "devin", "grok",
    ] {
        let script = bin.join(name);
        fs::write(
            &script,
            r#"#!/bin/sh
set -eu
PATH="$FIXTURE_TOOLS"
pwd -P > "$CAPTURE/cwd"
printf '%s\n' "$@" > "$CAPTURE/args"
last_arg=''
for arg in "$@"; do
    if [ "$last_arg" = '--prompt-file' ]; then
        printf '%s' "$arg" > "$CAPTURE/task-path"
        if ! stat -c "%a" "$arg" > "$CAPTURE/task-mode" 2>/dev/null; then
            stat -f '%Lp' "$arg" > "$CAPTURE/task-mode"
            stat -f '%Lp' "${arg%/*}" > "$CAPTURE/dir-mode"
        else
            stat -c '%a' "${arg%/*}" > "$CAPTURE/dir-mode"
        fi
        cat "$arg" > "$CAPTURE/task"
        break
    fi
    last_arg="$arg"
done
if [ "$last_arg" != '--prompt-file' ]; then
    cat > "$CAPTURE/task"
fi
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
        ("opencode", "run\n--format\njson\n--model\nexample-model\n"),
        ("pi", "--print\n--model\nexample-model\n"),
        ("gemini", "--model\nexample-model\n"),
        ("kimi", "--prompt\n--stdin\n--model\nexample-model\n"),
        ("copilot", "--model\nexample-model\n"),
        (
            "antigravity",
            "--input-format\nstream-json\n--output-format\nstream-json\n--print=\n--model\nexample-model\n",
        ),
        ("devin", "--print\n--model\nexample-model\n--prompt-file\n"),
        ("grok", "--model\nexample-model\n--prompt-file\n"),
        ("agent", "--model\nexample-model\n--prompt-file\n"),
    ] {
        let mut base = Command::new(env!("CARGO_BIN_EXE_setup"));
        base.env_remove("SETUP_DELEGATE_AUTONOMOUS")
            .env("PATH", &bin)
            .env("FIXTURE_TOOLS", std::env::var_os("PATH").unwrap())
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
            .write_all(b"sensitive task marker \"quoted\"\nsecond line\n");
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
            .write_all(b"sensitive task marker \"quoted\"\nsecond line\n")
            .unwrap();
        let output = child.wait_with_output().unwrap();
        assert_eq!(
            output.status.code(),
            Some(if client == "codex" { 0 } else { 1 }),
            "{client} fixture failed: {}",
            String::from_utf8_lossy(&output.stderr)
        );
        assert_eq!(output.stdout, b"child output\n");
        assert_eq!(output.stderr, b"child error\n");
        let task = fs::read(root.join("task")).unwrap();
        if client == "antigravity" {
            let input: serde_json::Value = serde_json::from_slice(&task).unwrap();
            assert_eq!(input["event"], "user");
            assert_eq!(
                input["message"]["content"],
                "sensitive task marker \"quoted\"\nsecond line\n"
            );
        } else {
            assert_eq!(task, b"sensitive task marker \"quoted\"\nsecond line\n");
        }
        let actual_args = fs::read_to_string(root.join("args")).unwrap();
        if matches!(client, "devin" | "grok" | "agent") {
            let task_path = fs::read_to_string(root.join("task-path")).unwrap();
            assert_eq!(actual_args, format!("{expected}{task_path}\n"));
            assert_eq!(
                fs::read_to_string(root.join("task-mode")).unwrap().trim(),
                "600"
            );
            assert_eq!(
                fs::read_to_string(root.join("dir-mode")).unwrap().trim(),
                "700"
            );
            assert!(!std::path::Path::new(&task_path).exists());
            fs::remove_file(root.join("task-path")).unwrap();
            fs::remove_file(root.join("task-mode")).unwrap();
            fs::remove_file(root.join("dir-mode")).unwrap();
        } else {
            assert_eq!(actual_args, expected);
        }
        assert_eq!(
            fs::read_to_string(root.join("cwd")).unwrap().trim(),
            fs::canonicalize(&cwd).unwrap().to_str().unwrap()
        );
        fs::remove_file(root.join("args")).unwrap();
    }
}

#[test]
fn explicit_session_policy_only_adds_supported_flags() {
    for (client, flag) in [
        ("codex", "--dangerously-bypass-approvals-and-sandbox"),
        ("claude", "bypassPermissions"),
        ("gemini", "--approval-mode=yolo"),
        ("opencode", "--auto"),
        ("copilot", "--allow-all"),
        ("antigravity", "--dangerously-skip-permissions"),
        ("devin", "dangerous"),
        ("grok", "--always-approve"),
    ] {
        for value in ["0", "true", "1"] {
            let plan = Command::new(env!("CARGO_BIN_EXE_setup"))
                .env("SETUP_DELEGATE_AUTONOMOUS", value)
                .args(["agents", "delegate", client, "--cwd", "."])
                .output()
                .unwrap();
            assert!(plan.status.success());
            let printed = String::from_utf8(plan.stdout).unwrap();
            assert_eq!(
                printed.contains(flag),
                value == "1",
                "{client} {value}: {printed}"
            );
            if value == "1" {
                match client {
                    "gemini" => assert!(printed.contains("--skip-trust")),
                    "antigravity" => assert!(printed.contains("\"max\"")),
                    "codex" => assert!(printed.contains("--subagents")),
                    _ => {}
                }
            }
        }
    }
    // Kimi prompt mode forbids --auto/--yolo flags and inherits config permission mode.
    for value in ["0", "1"] {
        let plan = Command::new(env!("CARGO_BIN_EXE_setup"))
            .env("SETUP_DELEGATE_AUTONOMOUS", value)
            .args(["agents", "delegate", "kimi", "--cwd", "."])
            .output()
            .unwrap();
        let printed = String::from_utf8(plan.stdout).unwrap();
        assert!(
            !printed.contains("--auto") && !printed.contains("--yolo"),
            "{printed}"
        );
    }
    // Read-only dispatch never adds the bypass flags.
    let plan = Command::new(env!("CARGO_BIN_EXE_setup"))
        .env("SETUP_DELEGATE_AUTONOMOUS", "1")
        .args(["agents", "delegate", "codex", "--cwd", ".", "--read-only"])
        .output()
        .unwrap();
    let printed = String::from_utf8(plan.stdout).unwrap();
    assert!(printed.contains("read-only") && !printed.contains("bypass-approvals"));
}

#[test]
fn rejects_invalid_inputs_without_launching() {
    let tmp = tempfile::tempdir().unwrap();
    for args in [
        vec!["claude", "--cwd", ".", "--read-only", "--run"],
        vec!["kimi", "--cwd", ".", "--read-only", "--run"],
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

#[test]
fn retired_delegate_never_launches_or_redirects_a_task() {
    let temp = tempfile::tempdir().unwrap();
    for exe in ["grok", "agent", "cursor-agent"] {
        let bin = temp.path().join(exe);
        fs::write(&bin, "#!/bin/sh\n: > INVOKED\n").unwrap();
        fs::set_permissions(&bin, fs::Permissions::from_mode(0o755)).unwrap();
    }
    for old in ["cursor", "cursor-cli", "cursor-agent"] {
        let r = Command::new(env!("CARGO_BIN_EXE_setup"))
            .env("PATH", temp.path())
            .args(["agents", "delegate", old, "--cwd"])
            .arg(temp.path())
            .arg("--run")
            .output()
            .unwrap();
        assert_eq!(r.status.code(), Some(2));
    }
    assert!(!temp.path().join("INVOKED").exists());
}
