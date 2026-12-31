use serde_json::{Value, json};
use std::{fs, os::unix::fs::symlink, path::Path, process::Command};

const TEMPLATE: &str = ".config/setup/templates/vscode-settings.json";
#[cfg(target_os = "macos")]
const LIVE: &str = "Library/Application Support/Code/User/settings.json";
#[cfg(not(target_os = "macos"))]
const LIVE: &str = ".config/Code/User/settings.json";

fn write(home: &Path, path: &str, data: &str) {
    let file = home.join(path);
    fs::create_dir_all(file.parent().unwrap()).unwrap();
    fs::write(file, data).unwrap();
}

fn audit(home: &Path, args: &[&str], expected: i32) -> String {
    let result = Command::new(env!("CARGO_BIN_EXE_setup"))
        .env_clear()
        .env("HOME", home)
        .args(["settings", "audit"])
        .args(args)
        .output()
        .unwrap();
    assert_eq!(result.status.code(), Some(expected));
    let text = String::from_utf8(result.stdout).unwrap();
    assert!(result.stderr.is_empty());
    for hidden in ["NEVER_SHOW", "private.example", home.to_str().unwrap()] {
        assert!(!text.contains(hidden), "private content in audit");
    }
    text
}

fn report(home: &Path, args: &[&str], expected: i32) -> Value {
    let mut args = args.to_vec();
    args.push("--json");
    let result: Value = serde_json::from_str(&audit(home, &args, expected)).unwrap();
    assert_eq!(result["schemaVersion"], 1);
    result["targets"].clone()
}

#[cfg(not(target_os = "macos"))]
#[test]
fn explicit_unsupported_target_is_visible_even_when_other_targets_match() {
    let home = tempfile::tempdir().unwrap();
    write(home.path(), TEMPLATE, r#"{"a":true}"#);
    write(home.path(), LIVE, r#"{"a":true}"#);
    let rows = report(
        home.path(),
        &["--app", "vscode", "--app", "claude-desktop"],
        1,
    );
    assert_eq!(rows["vscode-settings.json"]["status"], "match");
    assert_eq!(
        rows["claude-desktop-settings.json"]["status"],
        "unsupported-platform"
    );
}

#[test]
fn nested_jsonc_counts_paths_without_disclosing_or_writing_them() {
    let home = tempfile::tempdir().unwrap();
    let h = home.path();
    let desired = r#"{"editor.fontSize": 14, "editor": {"rulers": [80,120], "trim": true},
                      "empty": {}, "mode": null, "NEVER_SHOW": {"x": false,"y":1}}"#;
    let actual = r#"{
      // NEVER_SHOW
      "editor.fontSize": 14,
      "editor": {"rulers": [80,81,82], "private.example": {"a":1,"b":2}},
      "empty": {}, "mode": null, "NEVER_SHOW": "different shape",
      "/private/NEVER_SHOW": [{"key":"NEVER_SHOW"}],
    }"#;
    write(h, TEMPLATE, desired);
    write(h, LIVE, actual);
    let expected = json!({"vscode-settings.json":{
        "format":"jsonc","status":"review","managed":7,"matched":3,
        "missing":1,"different":3,"localOnly":3
    }});
    for _ in 0..2 {
        assert_eq!(report(h, &["--app", "vscode"], 1), expected);
        assert!(audit(h, &[], 1).contains("3 local-only"));
    }
    assert_eq!(fs::read_to_string(h.join(LIVE)).unwrap(), actual);
    assert_eq!(fs::read_to_string(h.join(TEMPLATE)).unwrap(), desired);
    assert!(!h.join(".local").exists());
}

#[test]
fn absent_templates_and_live_files_are_distinct_and_never_created() {
    let home = tempfile::tempdir().unwrap();
    let h = home.path();
    assert_eq!(report(h, &[], 1), json!({}));
    let missing = report(h, &["--app", "vscode"], 1);
    assert_eq!(
        missing["vscode-settings.json"]["status"],
        "missing-template"
    );
    assert_eq!(fs::read_dir(h).unwrap().count(), 0);
    write(h, TEMPLATE, r#"{"tabs":{"color":"blue","size":14}}"#);
    let rows = report(h, &[], 1);
    assert_eq!(rows["vscode-settings.json"]["status"], "missing-live");
    assert_eq!(rows["vscode-settings.json"]["missing"], 2);
    assert!(!h.join(LIVE).exists());
    write(h, LIVE, r#"{"tabs":{"color":"blue","size":14}}"#);
    assert_eq!(report(h, &[], 0)["vscode-settings.json"]["status"], "match");
    assert!(!h.join(".local").exists());
}

#[test]
fn staged_toml_and_optional_apps_use_the_same_selection_as_diff() {
    let home = tempfile::tempdir().unwrap();
    let preview = tempfile::tempdir().unwrap();
    let (h, p) = (home.path(), preview.path());
    write(h, TEMPLATE, "{invalid}");
    write(p, "templates/helix.toml", "[editor]\nrulers=[80]\n");
    write(
        p,
        "templates/helix-languages.toml",
        "[[language]]\nname='rust'",
    );
    write(
        h,
        ".config/helix/config.toml",
        "[editor]\nrulers=[80]\nNEVER_SHOW='private.example'",
    );
    write(
        h,
        ".config/helix/languages.toml",
        "[[language]]\nname='other'",
    );
    write(p, "templates/antigravity-settings.json", "{}");
    let from = p.to_str().unwrap();
    let rows = report(h, &["--from", from], 1);
    assert_eq!(rows.as_object().unwrap().len(), 2);
    assert_eq!(rows["helix.toml"]["matched"], 1);
    assert_eq!(rows["helix.toml"]["localOnly"], 1);
    assert_eq!(rows["helix-languages.toml"]["different"], 1);
    let rows = report(
        h,
        &["--from", from, "--app", "helix", "--app", "antigravity"],
        1,
    );
    assert_eq!(rows["antigravity-settings.json"]["status"], "missing-live");
    write(h, ".config/helix/config.toml", "a=1\na='NEVER_SHOW'");
    assert_eq!(
        report(h, &["--from", from], 1)["helix.toml"]["status"],
        "invalid-live"
    );
    assert!(!h.join(".local").exists());
}

#[test]
fn bad_inputs_report_only_fixed_labels_and_other_results_survive() {
    let home = tempfile::tempdir().unwrap();
    let h = home.path();
    write(h, TEMPLATE, r#"{"a":{"x":1,"x":"NEVER_SHOW"}}"#);
    write(h, ".config/setup/templates/zed-settings.json", "{}");
    write(h, ".config/zed/settings.json", "{}");
    let rows = report(h, &[], 1);
    assert_eq!(rows["vscode-settings.json"]["status"], "invalid-template");
    assert_eq!(rows["zed-settings.json"]["status"], "match");
    write(h, TEMPLATE, "{}");
    write(h, LIVE, r#"{"duplicate":"NEVER_SHOW","duplicate":true}"#);
    assert_eq!(
        report(h, &[], 1)["vscode-settings.json"]["status"],
        "invalid-live"
    );
    fs::remove_file(h.join(LIVE)).unwrap();
    symlink(h.join("NEVER_SHOW"), h.join(LIVE)).unwrap();
    assert_eq!(
        report(h, &[], 1)["vscode-settings.json"]["status"],
        "unreadable-live"
    );
    fs::remove_file(h.join(TEMPLATE)).unwrap();
    symlink(h.join("NEVER_SHOW"), h.join(TEMPLATE)).unwrap();
    assert!(audit(h, &[], 1).contains("unreadable-template"));
    assert!(!h.join(".local").exists());
}

#[test]
fn whole_file_overrides_and_mouse_rule_limits_are_visible() {
    let home = tempfile::tempdir().unwrap();
    let h = home.path();
    let mouse = ".config/setup/templates/linearmouse.json";
    let live = "Library/Application Support/linearmouse/linearmouse.json";
    write(
        h,
        ".config/setup/templates/omniwm-settings.luau",
        "-- preset",
    );
    write(h, ".config/omniwm/settings.luau", "-- NEVER_SHOW");
    write(
        h,
        mouse,
        r#"{"schemes":[{"if":{"device":{"category":"mouse"}},"speed":2}]}"#,
    );
    write(
        h,
        live,
        r#"{"schemes":[{"if":{"device":{"category":"mouse"}},"speed":2},
                  {"if":{"device":{"category":"trackpad"}},"custom":"NEVER_SHOW"}]}"#,
    );
    let rows = report(h, &[], 1);
    assert_eq!(rows["omniwm-settings.luau"]["format"], "whole-file");
    assert_eq!(rows["omniwm-settings.luau"]["different"], 1);
    assert_eq!(rows["linearmouse.json"]["matched"], 2);
    assert_eq!(rows["linearmouse.json"]["extraMouseRules"], 1);
    assert_eq!(rows["linearmouse.json"]["mouseScope"], "generic");
    assert_eq!(rows["linearmouse.json"]["status"], "review");
    assert!(audit(h, &[], 1).contains("whole file differs, no key counts"));
    write(
        h,
        mouse,
        r#"{"schemes":[{"if":{"device":{"category":"trackpad"}}}]}"#,
    );
    let rows = report(h, &["--app", "linearmouse"], 1);
    assert_eq!(rows["linearmouse.json"]["mouseScope"], "atomic");
    assert_eq!(rows["linearmouse.json"]["different"], 1);
    assert!(rows["linearmouse.json"].get("extraMouseRules").is_none());
    assert!(!h.join(".config/linearmouse").exists());
    assert!(!h.join(".local").exists());
}

#[test]
fn audit_reports_unmanaged_settings_even_if_the_last_diff_had_no_changes() {
    let home = tempfile::tempdir().unwrap();
    let h = home.path();
    let desired = r#"{"editor":{"size":14}}"#;
    write(h, TEMPLATE, desired);
    let base = ".local/state/setup/settings/baselines/vscode-settings.json";
    write(h, base, desired);
    write(
        h,
        LIVE,
        r#"{"editor":{"size":14,"NEVER_SHOW":"private.example"}}"#,
    );
    let diff = Command::new(env!("CARGO_BIN_EXE_setup"))
        .env_clear()
        .env("HOME", h)
        .args(["settings", "diff", "--app", "vscode"])
        .output()
        .unwrap();
    assert!(diff.status.success());
    assert_eq!(
        String::from_utf8(diff.stdout).unwrap(),
        "Settings unchanged.\n"
    );
    let row = &report(h, &[], 1)["vscode-settings.json"];
    assert_eq!(row["matched"], 1);
    assert_eq!(row["localOnly"], 1);
    assert_eq!(row["different"], 0);
    assert_eq!(fs::read_to_string(h.join(base)).unwrap(), desired);
    assert!(!h.join(".local/state/setup/settings/rollback.json").exists());
}

#[test]
fn redirected_targets_stay_inside_home_and_never_follow_parent_links() {
    let home = tempfile::tempdir().unwrap();
    let outside = tempfile::tempdir().unwrap();
    let h = home.path();
    write(h, ".config/setup/templates/zed-settings.json", "{}");
    write(h, "xdg/zed/settings.json", "{}");
    write(
        outside.path(),
        "zed/settings.json",
        r#"{"NEVER_SHOW":true}"#,
    );
    symlink(outside.path(), h.join("redirect")).unwrap();
    for (xdg, expected) in [
        (h.join("xdg"), "match"),
        (h.join("redirect"), "unreadable-live"),
        (outside.path().to_owned(), "unreadable-live"),
    ] {
        let result = Command::new(env!("CARGO_BIN_EXE_setup"))
            .env_clear()
            .env("HOME", h)
            .env("XDG_CONFIG_HOME", xdg)
            .args(["settings", "audit", "--app", "zed", "--json"])
            .output()
            .unwrap();
        assert_eq!(result.status.success(), expected == "match");
        let parsed: Value = serde_json::from_slice(&result.stdout).unwrap();
        assert_eq!(parsed["targets"]["zed-settings.json"]["status"], expected);
        assert!(result.stderr.is_empty());
    }
    assert!(!h.join(".local").exists());
}
