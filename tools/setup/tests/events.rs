use std::{
    fs,
    io::Write,
    process::{Command, Output, Stdio},
};

fn run(home: &std::path::Path, args: &[&str], input: &str) -> Output {
    let mut child = Command::new(env!("CARGO_BIN_EXE_setup"))
        .args(args)
        .env("HOME", home)
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .stderr(Stdio::piped())
        .spawn()
        .unwrap();
    child
        .stdin
        .take()
        .unwrap()
        .write_all(input.as_bytes())
        .unwrap();
    child.wait_with_output().unwrap()
}
const STOP: &str = r#"{"hook_event_name":"Stop","session_id":"SENSITIVE-ID","cwd":"/sensitive","last_assistant_message":"secret words"}"#;
#[test]
fn opt_in_records_only_daily_counts_and_usage_reads_them() {
    let home = tempfile::tempdir().unwrap();
    let h = home.path();
    assert!(run(h, &["agents", "event", "codex"], STOP).status.success());
    assert!(!h.join(".local").exists());
    for client in ["codex", "claude", "codex"] {
        let result = run(h, &["agents", "event", client, "--record"], STOP);
        assert!(
            result.status.success(),
            "{}",
            String::from_utf8_lossy(&result.stderr)
        );
        assert_eq!(result.stdout, b"{}\n");
    }
    let data = fs::read_to_string(h.join(".local/state/setup/agent-events.json")).unwrap();
    assert!(!data.contains("SENSITIVE") && !data.contains("secret") && !data.contains("sensitive"));
    let v: serde_json::Value = serde_json::from_str(&data).unwrap();
    let days = v["days"].as_object().unwrap();
    assert_eq!(days.len(), 1);
    let counts = days.values().next().unwrap();
    assert_eq!(counts["codex"], 2);
    assert_eq!(counts["claude"], 1);
    let output = run(h, &["agents", "usage", "--json"], "");
    assert!(output.status.success());
    assert_eq!(
        serde_json::from_slice::<serde_json::Value>(&output.stdout).unwrap(),
        v
    );
    let text = run(h, &["agents", "usage"], "");
    assert!(String::from_utf8(text.stdout).unwrap().contains("UTC date"));
}
#[test]
fn rejects_bad_input_and_bad_state() {
    let home = tempfile::tempdir().unwrap();
    let h = home.path();
    for input in ["invalid", "{}", r#"{"hook_event_name":"SubagentStop"}"#] {
        assert!(
            !run(h, &["agents", "event", "claude", "--record"], input)
                .status
                .success()
        );
    }
    assert!(!h.join(".local").exists());
    assert!(
        !run(
            h,
            &["agents", "event", "codex", "--record"],
            &"x".repeat(1024 * 1024 + 1)
        )
        .status
        .success()
    );
    assert!(
        run(h, &["agents", "event", "codex", "--record"], STOP)
            .status
            .success()
    );
    fs::write(
        h.join(".local/state/setup/agent-events.json"),
        r#"{"days":{},"extra":"secret"}"#,
    )
    .unwrap();
    assert!(!run(h, &["agents", "usage"], "").status.success());
    assert!(
        !run(h, &["agents", "event", "codex", "--record"], STOP)
            .status
            .success()
    );
}
#[cfg(unix)]
#[test]
fn refuses_symlink_targets() {
    use std::os::unix::fs::symlink;
    let home = tempfile::tempdir().unwrap();
    let outside = tempfile::tempdir().unwrap();
    fs::create_dir_all(home.path().join(".local/state")).unwrap();
    symlink(outside.path(), home.path().join(".local/state/setup")).unwrap();
    assert!(
        !run(home.path(), &["agents", "event", "codex", "--record"], STOP)
            .status
            .success()
    );
    assert!(!outside.path().join("agent-events.json").exists());
    fs::remove_file(home.path().join(".local/state/setup")).unwrap();
    fs::create_dir(home.path().join(".local/state/setup")).unwrap();
    let target = outside.path().join("target");
    fs::write(&target, "unchanged").unwrap();
    symlink(
        &target,
        home.path().join(".local/state/setup/agent-events.json"),
    )
    .unwrap();
    assert!(
        !run(home.path(), &["agents", "event", "codex", "--record"], STOP)
            .status
            .success()
    );
    assert_eq!(fs::read_to_string(target).unwrap(), "unchanged");
}

#[cfg(unix)]
#[test]
fn notifications_use_fixed_text_and_report_failure() {
    use std::os::unix::fs::PermissionsExt;
    let home = tempfile::tempdir().unwrap();
    let bin = tempfile::tempdir().unwrap();
    let executable = if cfg!(target_os = "macos") {
        "osascript"
    } else {
        "notify-send"
    };
    let script = bin.path().join(executable);
    fs::write(
        &script,
        "#!/bin/sh\nprintf '%s\\n' \"$@\" > \"$HOME/notification-args\"\nexit 0\n",
    )
    .unwrap();
    fs::set_permissions(&script, fs::Permissions::from_mode(0o700)).unwrap();
    let mut child = Command::new(env!("CARGO_BIN_EXE_setup"))
        .args(["agents", "event", "claude", "--notify"])
        .env("HOME", home.path())
        .env("PATH", bin.path())
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .spawn()
        .unwrap();
    child
        .stdin
        .take()
        .unwrap()
        .write_all(STOP.as_bytes())
        .unwrap();
    assert!(child.wait_with_output().unwrap().status.success());
    let args = fs::read_to_string(home.path().join("notification-args")).unwrap();
    assert!(args.contains("An agent turn finished."));
    assert!(!args.contains("SENSITIVE") && !args.contains("secret"));
    fs::write(&script, "#!/bin/sh\nexit 1\n").unwrap();
    let mut child = Command::new(env!("CARGO_BIN_EXE_setup"))
        .args(["agents", "event", "claude", "--notify"])
        .env("HOME", home.path())
        .env("PATH", bin.path())
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .stderr(Stdio::piped())
        .spawn()
        .unwrap();
    child
        .stdin
        .take()
        .unwrap()
        .write_all(STOP.as_bytes())
        .unwrap();
    assert!(!child.wait_with_output().unwrap().status.success());
}

#[test]
fn concurrent_events_are_not_lost() {
    let home = tempfile::tempdir().unwrap();
    let handles: Vec<_> = (0..12)
        .map(|_| {
            let h = home.path().to_owned();
            std::thread::spawn(move || run(&h, &["agents", "event", "codex", "--record"], STOP))
        })
        .collect();
    let results: Vec<_> = handles.into_iter().map(|h| h.join().unwrap()).collect();
    for result in results {
        assert!(
            result.status.success(),
            "{}",
            String::from_utf8_lossy(&result.stderr)
        );
    }
    let data = fs::read(home.path().join(".local/state/setup/agent-events.json")).unwrap();
    let v: serde_json::Value = serde_json::from_slice(&data).unwrap();
    assert_eq!(
        v["days"].as_object().unwrap().values().next().unwrap()["codex"],
        12
    );
}

#[test]
fn usage_formats_epoch_days_as_utc_dates() {
    let home = tempfile::tempdir().unwrap();
    let dir = home.path().join(".local/state/setup");
    fs::create_dir_all(&dir).unwrap();
    fs::write(
        dir.join("agent-events.json"),
        r#"{"days":{"0":{"codex":1,"claude":0},"11016":{"codex":0,"claude":2}}}"#,
    )
    .unwrap();
    let output = run(home.path(), &["agents", "usage"], "");
    assert!(output.status.success());
    let text = String::from_utf8(output.stdout).unwrap();
    assert!(text.contains("1970-01-01  1  0"));
    assert!(text.contains("2000-02-29  0  2"));
}
