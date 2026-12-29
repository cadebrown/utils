use std::{fs, path::Path, process::Command};

fn write(root: &Path, name: &str, contents: &str) {
    let file = root.join(name);
    fs::create_dir_all(file.parent().unwrap()).unwrap();
    fs::write(file, contents).unwrap();
}

fn run(home: &Path, args: &[&str], code: i32) -> String {
    let output = Command::new(env!("CARGO_BIN_EXE_setup"))
        .env("HOME", home)
        .args(args)
        .output()
        .unwrap();
    assert_eq!(output.status.code(), Some(code), "{output:?}");
    format!(
        "{}{}",
        String::from_utf8(output.stdout).unwrap(),
        String::from_utf8(output.stderr).unwrap()
    )
}

#[test]
fn candidate_preview_uses_home_baseline_and_never_changes_files() {
    let home = tempfile::tempdir().unwrap();
    let candidate = tempfile::tempdir().unwrap();
    let h = home.path();
    let c = candidate.path();
    let base = ".local/state/setup/agents/codex.toml";
    let live = ".codex/config.toml";
    write(h, base, "model = 'old'\n");
    write(h, live, "model = 'local'\n");
    write(
        h,
        ".config/setup/desired/codex.toml",
        "model = 'configured'\n",
    );
    write(c, "codex.toml", "model = 'new'\n");
    write(c, "claude.json", r#"{"theme":"dark"}"#);
    let dir = c.to_str().unwrap();
    let report = run(h, &["agents", "diff", "--from", dir], 1);
    assert!(report.contains("conflict model"));
    assert!(report.contains("claude.json: set theme"));
    for secret in ["old", "local", "configured", "new", "dark"] {
        assert!(!report.contains(secret), "{report}");
    }
    assert_eq!(fs::read_to_string(h.join(base)).unwrap(), "model = 'old'\n");
    assert_eq!(
        fs::read_to_string(h.join(live)).unwrap(),
        "model = 'local'\n"
    );
    assert!(!h.join(".claude").exists());
    write(h, live, "model = 'new'\n");
    let report = run(h, &["agents", "diff", "--from", dir], 0);
    assert!(report.contains("update baseline"));
    assert_eq!(fs::read_to_string(h.join(base)).unwrap(), "model = 'old'\n");
    assert_eq!(fs::read_to_string(h.join(live)).unwrap(), "model = 'new'\n");
    assert_eq!(
        fs::read_to_string(c.join("codex.toml")).unwrap(),
        "model = 'new'\n"
    );
    run(h, &["agents", "apply", "--from", dir], 2);
    assert_eq!(fs::read_to_string(h.join(base)).unwrap(), "model = 'old'\n");
}

#[test]
fn candidate_invalid_inputs_are_rejected_without_disclosure_or_writes() {
    let home = tempfile::tempdir().unwrap();
    let candidate = tempfile::tempdir().unwrap();
    let h = home.path();
    let c = candidate.path();
    let dir = c.to_str().unwrap();
    run(h, &["agents", "diff", "--from", dir], 3);
    write(c, "claude.json", r#"{"secret":"private-value","secret":2}"#);
    let report = run(h, &["agents", "diff", "--from", dir], 3);
    assert!(!report.contains("private-value"));
    assert_eq!(fs::read_dir(h).unwrap().count(), 0);
    run(
        h,
        &[
            "agents",
            "diff",
            "--from",
            c.join("missing").to_str().unwrap(),
        ],
        3,
    );
}
