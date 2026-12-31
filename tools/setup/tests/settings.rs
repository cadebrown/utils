use std::{fs, path::Path, process::Command};
fn write(home: &Path, path: &str, data: &str) {
    let p = home.join(path);
    fs::create_dir_all(p.parent().unwrap()).unwrap();
    fs::write(p, data).unwrap();
}
fn read(home: &Path, path: &str) -> String {
    fs::read_to_string(home.join(path)).unwrap()
}
fn run(home: &Path, args: &[&str], code: i32) -> String {
    let output = Command::new(env!("CARGO_BIN_EXE_setup"))
        .env("HOME", home)
        .env_remove("XDG_CONFIG_HOME")
        .args(args)
        .output()
        .unwrap();
    assert_eq!(
        output.status.code(),
        Some(code),
        "{}",
        String::from_utf8_lossy(&output.stderr)
    );
    format!(
        "{}{}",
        String::from_utf8_lossy(&output.stdout),
        String::from_utf8_lossy(&output.stderr)
    )
}
const TEMPLATE: &str = ".config/setup/templates/vscode-settings.json";
#[cfg(target_os = "macos")]
const LIVE: &str = "Library/Application Support/Code/User/settings.json";
#[cfg(not(target_os = "macos"))]
const LIVE: &str = ".config/Code/User/settings.json";
#[test]
fn jsonc_preview_apply_drift_conflict_and_rollback() {
    let home = tempfile::tempdir().unwrap();
    let h = home.path();
    let original = "{\n // retained\n \"theme\": \"dark\", // theme comment\n \"unknown\": 8,\n}\n";
    write(h, LIVE, original);
    write(h, TEMPLATE, r#"{"theme":"dark","fontSize":12}"#);
    run(h, &["settings", "diff"], 0);
    assert_eq!(read(h, LIVE), original);
    assert!(!h.join(".local").exists());
    run(h, &["settings", "apply"], 0);
    let applied = read(h, LIVE);
    assert!(
        applied.contains("// retained")
            && applied.contains("// theme comment")
            && applied.contains("\"unknown\": 8")
    );
    run(h, &["settings", "apply"], 0);
    assert_eq!(read(h, LIVE), applied);
    run(h, &["settings", "rollback"], 0);
    assert_eq!(read(h, LIVE), original);
    run(h, &["settings", "apply"], 0);
    let drift = read(h, LIVE).replace("\"dark\"", "\"local\"");
    write(h, LIVE, &drift);
    write(h, TEMPLATE, r#"{"theme":"light","fontSize":14}"#);
    assert!(run(h, &["settings", "apply"], 1).contains("conflict"));
    assert_eq!(read(h, LIVE), drift);
    assert!(run(h, &["settings", "rollback"], 1).contains("rollback refused"));
    assert_eq!(read(h, LIVE), drift);
}
#[test]
fn mixed_conflict_refuses_all_writes_and_toml_keeps_local() {
    let home = tempfile::tempdir().unwrap();
    let h = home.path();
    write(h, TEMPLATE, r#"{"theme":"new"}"#);
    write(h, LIVE, r#"{"theme":"local"}"#);
    write(h, ".config/setup/templates/helix.toml", "theme = 'new'\n");
    write(h, ".config/helix/config.toml", "# comment\nother = 1\n");
    run(h, &["settings", "apply"], 1);
    assert!(!h.join(".local").exists());
    assert_eq!(
        read(h, ".config/helix/config.toml"),
        "# comment\nother = 1\n"
    );
    run(h, &["settings", "apply", "--app", "helix"], 0);
    let result = read(h, ".config/helix/config.toml");
    assert!(
        result.contains("# comment")
            && result.contains("other = 1")
            && result.contains("theme = 'new'")
    );
}
#[test]
fn reject_symlinks_and_custom_linearmouse_scheme() {
    use std::os::unix::fs::symlink;
    let home = tempfile::tempdir().unwrap();
    let h = home.path();
    write(
        h,
        ".config/setup/templates/linearmouse.json",
        r#"{"schemes":[{"name":"preset"}]}"#,
    );
    let target = ".config/linearmouse/linearmouse.json";
    let local = r#"{"schemes":[{"name":"trackpad custom"}]}"#;
    write(h, target, local);
    run(h, &["settings", "apply", "--app", "linearmouse"], 1);
    assert_eq!(read(h, target), local);
    fs::remove_file(h.join(target)).unwrap();
    symlink(
        h.join(".config/setup/templates/linearmouse.json"),
        h.join(target),
    )
    .unwrap();
    run(h, &["settings", "apply", "--app", "linearmouse"], 3);
    assert!(!h.join(".local").exists());
}
#[test]
fn jsonc_removal_and_trailing_commas_preserve_comments() {
    let home = tempfile::tempdir().unwrap();
    let h = home.path();
    write(h, LIVE, "{\n // keep\n \"a\": 1,\n}\n");
    write(h, TEMPLATE, "{\"a\":1}");
    run(h, &["settings", "apply"], 0);
    write(h, TEMPLATE, "{}");
    run(h, &["settings", "apply"], 0);
    let result = read(h, LIVE);
    assert!(result.contains("// keep"));
    assert!(!result.contains("\"a\""));
    run(h, &["settings", "apply"], 0);
}

#[test]
fn whole_file_adoption_drift_and_recovery() {
    let home = tempfile::tempdir().unwrap();
    let h = home.path();
    let template = ".config/setup/templates/omniwm-settings.luau";
    let target = ".config/omniwm/settings.luau";
    write(h, template, "return { size = 10 }\n");
    write(h, target, "return { size = 11 }\n");
    run(h, &["settings", "apply", "--app", "omniwm"], 1);
    assert_eq!(read(h, target), "return { size = 11 }\n");
    fs::remove_file(h.join(target)).unwrap();
    run(h, &["settings", "apply", "--app", "omniwm"], 0);
    write(h, target, "return { size = 12 }\n");
    run(h, &["settings", "apply", "--app", "omniwm"], 0);
    assert_eq!(read(h, target), "return { size = 12 }\n");
    run(h, &["settings", "rollback"], 1);
}

#[test]
fn template_links_outside_store_and_duplicate_keys_are_rejected() {
    use std::os::unix::fs::symlink;
    let home = tempfile::tempdir().unwrap();
    let h = home.path();
    write(h, ".config/setup/templates/source.json", "{}");
    symlink(
        h.join(".config/setup/templates/source.json"),
        h.join(TEMPLATE),
    )
    .unwrap();
    run(h, &["settings", "apply"], 3);
    fs::remove_file(h.join(TEMPLATE)).unwrap();
    write(h, TEMPLATE, r#"{"a":1,"\u0061":2}"#);
    run(h, &["settings", "apply"], 3);
    assert!(!h.join(".local").exists());
}

#[test]
fn interrupted_apply_cannot_replace_original_rollback() {
    let home = tempfile::tempdir().unwrap();
    let h = home.path();
    write(h, TEMPLATE, r#"{"editor.fontSize":14}"#);
    let plan = run(h, &["settings", "diff"], 0);
    assert!(plan.contains("editor.fontSize"));
    run(h, &["settings", "apply"], 0);
    let record = ".local/state/setup/settings/rollback.json";
    let mut interrupted: serde_json::Value = serde_json::from_str(&read(h, record)).unwrap();
    interrupted["complete"] = false.into();
    write(h, record, &interrupted.to_string());
    fs::remove_file(h.join(".local/state/setup/settings/baselines/vscode-settings.json")).unwrap();
    assert!(run(h, &["settings", "apply"], 3).contains("rollback"));
    assert_eq!(read(h, record), interrupted.to_string());
    run(h, &["settings", "rollback"], 0);
    assert!(!h.join(LIVE).exists());
}

#[test]
fn generic_mouse_defaults_preserve_trackpad_and_specific_device_rules() {
    let home = tempfile::tempdir().unwrap();
    let h = home.path();
    let target = "Library/Application Support/linearmouse/linearmouse.json";
    let fallback = ".config/linearmouse/linearmouse.json";
    let original = r#"{"$schema":"original","schemes":[{"if":{"device":{"category":"mouse","productID":12}},"speed":9},{"if":{"device":{"category":"trackpad"}},"speed":4}]}"#;
    write(h, target, original);
    write(h, fallback, "{}");
    write(
        h,
        ".config/setup/templates/linearmouse.json",
        r#"{"$schema":"new","schemes":[{"if":{"device":{"category":"mouse"}},"speed":2}]}"#,
    );
    run(h, &["settings", "apply", "--app", "linearmouse"], 0);
    let result: serde_json::Value = serde_json::from_str(&read(h, target)).unwrap();
    assert_eq!(result["schemes"][0]["speed"], 2);
    assert_eq!(result["schemes"][1]["speed"], 9);
    assert_eq!(result["schemes"][2]["speed"], 4);
    assert_eq!(result["$schema"], "original");
    assert_eq!(read(h, fallback), "{}");
    run(h, &["settings", "rollback"], 0);
    assert_eq!(read(h, target), original);
}

#[test]
fn xdg_settings_are_anchored_to_the_test_home() {
    let temp = tempfile::tempdir().unwrap();
    let h = temp.path();
    write(
        h,
        ".config/setup/templates/helix.toml",
        "theme = \"tokyonight\"\n",
    );
    let apply = |destination: &Path| {
        Command::new(env!("CARGO_BIN_EXE_setup"))
            .env("HOME", h)
            .env("XDG_CONFIG_HOME", destination)
            .args(["settings", "apply", "--app", "helix"])
            .output()
            .unwrap()
    };
    assert!(apply(&h.join("preferences")).status.success());
    assert!(read(h, "preferences/helix/config.toml").contains("tokyonight"));
    assert!(!apply(&h.join("../outside")).status.success());
    assert!(!h.join(".config/helix").exists());
}

#[test]
fn staged_templates_can_be_compared_but_never_applied() {
    let home = tempfile::tempdir().unwrap();
    let preview = tempfile::tempdir().unwrap();
    write(
        preview.path(),
        "templates/vscode-settings.json",
        r#"{"editor.fontSize":14}"#,
    );
    let path = preview.path().to_str().unwrap();
    assert!(run(home.path(), &["settings", "diff", "--from", path], 0).contains("editor.fontSize"));
    run(home.path(), &["settings", "apply", "--from", path], 2);
    assert!(!home.path().join(".local").exists());
    assert!(!home.path().join(LIVE).exists());
}

#[cfg(target_os = "macos")]
#[test]
fn follow_only_the_known_dotfiles_destination_and_keep_the_link() {
    use std::os::unix::fs::symlink;
    let home = tempfile::tempdir().unwrap();
    let h = home.path();
    const LINKED: &str = ".config/vscode/settings.json";
    write(h, TEMPLATE, r#"{"editor.fontSize":14}"#);
    write(h, LINKED, "{}");
    fs::create_dir_all(h.join(LIVE).parent().unwrap()).unwrap();
    symlink(h.join(LINKED), h.join(LIVE)).unwrap();
    run(h, &["settings", "apply"], 0);
    assert!(h.join(LIVE).is_symlink());
    assert!(read(h, LINKED).contains("fontSize"));
    run(h, &["settings", "rollback"], 0);
    assert_eq!(read(h, LINKED), "{}");
    fs::remove_file(h.join(LIVE)).unwrap();
    symlink(h.join(TEMPLATE), h.join(LIVE)).unwrap();
    run(h, &["settings", "apply"], 3);
    assert_eq!(read(h, LINKED), "{}");
}

#[test]
fn antigravity_is_opt_in_and_uses_ide_settings_without_touching_legacy() {
    let home = tempfile::tempdir().unwrap();
    let h = home.path();
    let template = ".config/setup/templates/antigravity-settings.json";
    let target = if cfg!(target_os = "macos") {
        "Library/Application Support/Antigravity IDE/User/settings.json"
    } else {
        ".config/Antigravity IDE/User/settings.json"
    };
    let legacy = if cfg!(target_os = "macos") {
        "Library/Application Support/Antigravity/User/settings.json"
    } else {
        ".config/Antigravity/User/settings.json"
    };
    write(h, template, r#"{"editor.fontSize":14}"#);
    write(h, legacy, r#"{"legacy":true}"#);
    assert!(run(h, &["settings", "apply"], 3).contains("no selected templates"));
    assert!(!h.join(target).exists());
    run(h, &["settings", "apply", "--app", "antigravity"], 0);
    assert!(read(h, target).contains("editor.fontSize"));
    assert_eq!(read(h, legacy), r#"{"legacy":true}"#);
    run(h, &["settings", "rollback"], 0);
    assert!(!h.join(target).exists());
    assert_eq!(read(h, legacy), r#"{"legacy":true}"#);
}

#[cfg(target_os = "macos")]
#[test]
fn claude_desktop_is_opt_in_preserves_unmanaged_fields_and_refuses_conflicts() {
    let home = tempfile::tempdir().unwrap();
    let h = home.path();
    let template = ".config/setup/templates/claude-desktop-settings.json";
    let target = "Library/Application Support/Claude/claude_desktop_config.json";
    let original = r#"{"preferences":{"unmanaged":true},"mcpServers":{"example":{"command":"demo"}},"identity":"sample"}"#;
    write(h, target, original);
    write(
        h,
        template,
        r#"{"preferences":{"quickEntryDictationShortcut":"capslock"}}"#,
    );
    assert!(run(h, &["settings", "apply"], 3).contains("no selected templates"));
    assert_eq!(read(h, target), original);
    run(h, &["settings", "diff", "--app", "claude-desktop"], 0);
    assert_eq!(read(h, target), original);
    run(h, &["settings", "apply", "--app", "claude-desktop"], 0);
    let applied: serde_json::Value = serde_json::from_str(&read(h, target)).unwrap();
    assert_eq!(
        applied["preferences"]["quickEntryDictationShortcut"],
        "capslock"
    );
    assert_eq!(applied["preferences"]["unmanaged"], true);
    assert_eq!(applied["mcpServers"]["example"]["command"], "demo");
    assert_eq!(applied["identity"], "sample");
    run(h, &["settings", "apply", "--app", "claude-desktop"], 0);
    run(h, &["settings", "rollback"], 0);
    assert_eq!(read(h, target), original);
    write(
        h,
        target,
        r#"{"preferences":{"quickEntryDictationShortcut":"other"}}"#,
    );
    assert!(run(h, &["settings", "apply", "--app", "claude-desktop"], 1).contains("conflict"));
    assert!(read(h, target).contains("other"));
}

#[cfg(target_os = "macos")]
mod obs_updates {
    use super::*;
    const SOURCE: &str = ".config/setup/templates/obs-updates.ini";
    const TARGET: &str = "Library/Application Support/obs-studio/global.ini";
    const WANTED: &str = "[General]\nEnableAutoUpdates=false\n";

    fn obs(home: &Path, action: &str, status: i32) -> String {
        let text = run(home, &["settings", action, "--app", "obs"], status);
        assert!(!text.contains("NEVER_SHOW"));
        text
    }

    #[test]
    fn explicit_only_preserves_other_sections_bom_and_crlf() {
        let dir = tempfile::tempdir().unwrap();
        let h = dir.path();
        let before = "\u{feff}[Other]\r\nEnableAutoUpdates=true\r\n[General]\r\n# comment\r\nOther=NEVER_SHOW";
        write(h, SOURCE, WANTED);
        write(h, TARGET, before);
        assert!(run(h, &["settings", "apply"], 3).contains("no selected templates"));
        assert!(obs(h, "diff", 0).contains("set General.EnableAutoUpdates"));
        assert_eq!(read(h, TARGET), before);
        obs(h, "apply", 0);
        assert_eq!(
            read(h, TARGET),
            before.replace("[General]\r\n", "[General]\r\nEnableAutoUpdates=false\r\n")
        );
        assert!(obs(h, "apply", 0).contains("unchanged"));
        obs(h, "audit", 0);
        run(h, &["settings", "rollback"], 0);
        assert_eq!(read(h, TARGET), before);
    }

    #[test]
    fn fresh_home_missing_header_and_drift() {
        let dir = tempfile::tempdir().unwrap();
        let h = dir.path();
        write(h, SOURCE, WANTED);
        obs(h, "apply", 0);
        assert_eq!(read(h, TARGET), WANTED);
        run(h, &["settings", "rollback"], 0);
        assert!(!h.join(TARGET).exists());
        write(h, TARGET, "[Other]\nData=NEVER_SHOW");
        obs(h, "apply", 0);
        assert_eq!(
            read(h, TARGET),
            format!("[Other]\nData=NEVER_SHOW\n{WANTED}")
        );
        let drift = "[General]\nEnableAutoUpdates=true\n";
        write(h, TARGET, drift);
        assert!(obs(h, "diff", 0).contains("keep local"));
        obs(h, "audit", 1);
        assert!(run(h, &["settings", "rollback"], 1).contains("rollback refused"));
        assert_eq!(read(h, TARGET), drift);
    }

    #[test]
    fn keep_existing_choice_and_refuse_ambiguous_inputs() {
        let dir = tempfile::tempdir().unwrap();
        let h = dir.path();
        write(h, SOURCE, WANTED);
        let current = "[General]\nEnableAutoUpdates=true\n";
        write(h, TARGET, current);
        assert!(obs(h, "apply", 1).contains("conflict"));
        assert_eq!(read(h, TARGET), current);
        for input in [
            "[General]\nEnableAutoUpdates=NEVER_SHOW\n",
            "[General]\nEnableAutoUpdates=false\nEnableAutoUpdates=true",
            "[General]\n[General]\n",
            "[General\n",
            "[general]\n",
            "[General]\n EnableAutoUpdates=true",
            "[General]\0\n",
        ] {
            write(h, TARGET, input);
            obs(h, "apply", 3);
            assert_eq!(read(h, TARGET), input);
        }
        write(h, TARGET, current);
        write(
            h,
            SOURCE,
            "[General]\nEnableAutoUpdates=false\nExtra=NEVER_SHOW\n",
        );
        obs(h, "apply", 3);
        assert_eq!(read(h, TARGET), current);
        assert!(!h.join(".local/state/setup/settings/rollback.json").exists());
    }
}
