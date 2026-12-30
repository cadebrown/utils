use std::{
    fs,
    os::unix::fs::PermissionsExt,
    path::Path,
    process::{Command, Output},
};
use tempfile::TempDir;

fn fixture() -> TempDir {
    let t = tempfile::tempdir().unwrap();
    fs::create_dir(t.path().join("bin")).unwrap();
    let script = r#"#!/bin/sh
printf '%s\n' "$*" >> "$HOME/calls"
if [ "$1" = "--list-extensions" ]; then cat "$HOME/installed"; exit 0; fi
if [ "$1" = "--install-extension" ]; then
  if [ "$2" = "test.fail" ]; then echo failed >&2; exit 1; fi
  echo "$2@2.0.0" >> "$HOME/installed"; exit 0
fi
exit 2
"#;
    let bin = t.path().join("bin/code");
    fs::write(&bin, script).unwrap();
    fs::set_permissions(bin, fs::Permissions::from_mode(0o755)).unwrap();
    fs::write(t.path().join("installed"), "Test.Present@1.2.3\n").unwrap();
    fs::write(t.path().join("manifest.json"), r#"[{"id":"test.present","group":"Editing","purpose":"Already installed"},{"id":"test.new","group":"Editing","purpose":"New feature"}]"#).unwrap();
    t
}
fn run(root: &Path, action: &str) -> Output {
    Command::new(env!("CARGO_BIN_EXE_setup"))
        .args(["extensions", action, "--json", "--manifest"])
        .arg(root.join("manifest.json"))
        .env("HOME", root)
        .env(
            "PATH",
            format!(
                "{}:{}",
                root.join("bin").display(),
                std::env::var("PATH").unwrap()
            ),
        )
        .output()
        .unwrap()
}
#[test]
fn diff_and_add_missing_only() {
    let t = fixture();
    let p = t.path();
    let diff = run(p, "diff");
    assert!(
        diff.status.success(),
        "{}",
        String::from_utf8_lossy(&diff.stderr)
    );
    let report: serde_json::Value = serde_json::from_slice(&diff.stdout).unwrap();
    assert_eq!(report["items"][0]["version"], "1.2.3");
    assert_eq!(report["items"][1]["status"], "missing");
    let applied = run(p, "apply");
    assert!(
        applied.status.success(),
        "{}",
        String::from_utf8_lossy(&applied.stderr)
    );
    let report: serde_json::Value = serde_json::from_slice(&applied.stdout).unwrap();
    assert_eq!(report["items"][1]["version"], "2.0.0");
    assert!(run(p, "apply").status.success());
    let calls = fs::read_to_string(p.join("calls")).unwrap();
    assert_eq!(calls.matches("--install-extension test.new").count(), 1);
    assert!(!calls.contains("--install-extension test.present"));
}
#[test]
fn invalid_inputs_never_install() {
    let t = fixture();
    let p = t.path();
    for manifest in [
        r#"[{"id":"test.x","group":"g","purpose":"p"},{"id":"TEST.X","group":"g","purpose":"p"}]"#,
        r#"[{"id":"../file.vsix","group":"g","purpose":"p"}]"#,
        r#"[{"id":"--force","group":"g","purpose":"p"}]"#,
    ] {
        fs::write(p.join("manifest.json"), manifest).unwrap();
        assert!(!run(p, "apply").status.success());
    }
    fs::write(
        p.join("manifest.json"),
        r#"[{"id":"test.new","group":"g","purpose":"p"}]"#,
    )
    .unwrap();
    fs::write(p.join("installed"), "Warning: banner\ntest.present@1.0.0\n").unwrap();
    assert!(!run(p, "apply").status.success());
    assert!(
        !fs::read_to_string(p.join("calls"))
            .unwrap()
            .contains("--install-extension")
    );
}
#[test]
fn partial_failure_is_reported_after_refresh() {
    let t = fixture();
    let p = t.path();
    fs::write(p.join("manifest.json"), r#"[{"id":"test.fail","group":"g","purpose":"p"},{"id":"test.new","group":"g","purpose":"p"}]"#).unwrap();
    let result = run(p, "apply");
    assert!(!result.status.success());
    let report: serde_json::Value = serde_json::from_slice(&result.stdout).unwrap();
    assert_eq!(report["items"][0]["status"], "missing");
    assert!(report["items"][0]["install_error"].is_string());
    assert_eq!(report["items"][1]["status"], "installed");
}

#[test]
fn pinned_disagreement_blocks_every_install() {
    let t = fixture();
    let p = t.path();
    fs::write(p.join("manifest.json"), r#"[{"id":"test.present","group":"g","purpose":"p","nixVersion":"2.0.0"},{"id":"test.absent","group":"g","purpose":"p","nixVersion":"1.0"},{"id":"test.new","group":"g","purpose":"p"}]"#).unwrap();
    let diff = run(p, "diff");
    assert!(diff.status.success());
    let report: serde_json::Value = serde_json::from_slice(&diff.stdout).unwrap();
    assert_eq!(report["items"][0]["status"], "version mismatch");
    assert_eq!(report["items"][0]["version"], "1.2.3");
    assert_eq!(report["items"][0]["desired_version"], "2.0.0");
    assert_eq!(report["items"][1]["status"], "missing");
    let text = Command::new(env!("CARGO_BIN_EXE_setup"))
        .args(["extensions", "diff", "--manifest"])
        .arg(p.join("manifest.json"))
        .env("HOME", p)
        .env(
            "PATH",
            format!(
                "{}:{}",
                p.join("bin").display(),
                std::env::var("PATH").unwrap()
            ),
        )
        .output()
        .unwrap();
    let text = String::from_utf8(text.stdout).unwrap();
    assert!(text.contains("version mismatch (1.2.3); desired Nix version 2.0.0"));
    assert!(text.contains("missing; desired Nix version 1.0"));
    let applied = run(p, "apply");
    assert!(!applied.status.success());
    let report: serde_json::Value = serde_json::from_slice(&applied.stdout).unwrap();
    assert!(
        report["action_required"]
            .as_str()
            .unwrap()
            .contains("Nix set")
    );
    assert!(
        !fs::read_to_string(p.join("calls"))
            .unwrap()
            .contains("--install-extension")
    );
}

#[test]
fn exact_pin_allows_unpinned_install() {
    let t = fixture();
    let p = t.path();
    fs::write(p.join("manifest.json"), r#"[{"id":"test.present","group":"g","purpose":"p","nixVersion":"1.2.3"},{"id":"test.new","group":"g","purpose":"p"}]"#).unwrap();
    let applied = run(p, "apply");
    assert!(
        applied.status.success(),
        "{}",
        String::from_utf8_lossy(&applied.stderr)
    );
    let report: serde_json::Value = serde_json::from_slice(&applied.stdout).unwrap();
    assert_eq!(report["items"][0]["status"], "exact");
    assert_eq!(report["items"][1]["status"], "installed");
    let calls = fs::read_to_string(p.join("calls")).unwrap();
    assert!(!calls.contains("--install-extension test.present"));
    assert!(calls.contains("--install-extension test.new"));
}

#[test]
fn invalid_pins_fail_before_listing() {
    let t = fixture();
    let p = t.path();
    for value in [
        "\"\"".to_string(),
        "\"-1\"".to_string(),
        "\"1/2\"".to_string(),
        "null".to_string(),
        "1".to_string(),
        format!("\"{}\"", "a".repeat(129)),
    ] {
        fs::write(
            p.join("manifest.json"),
            format!(r#"[{{"id":"test.x","group":"g","purpose":"p","nixVersion":{value}}}]"#),
        )
        .unwrap();
        assert!(!run(p, "apply").status.success(), "accepted {value}");
    }
    assert!(!p.join("calls").exists());
}
