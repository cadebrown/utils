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

#[test]
fn unmanaged_stdio_and_an_http_selection_are_a_conflict_not_a_mixed_server() {
    let home = tempfile::tempdir().unwrap();
    let h = home.path();
    let original = "[mcp_servers.search]\ncommand = 'custom-local-command'\n";
    write(h, ".codex/config.toml", original);
    write(
        h,
        ".config/setup/desired/codex.toml",
        "[mcp_servers.search]\nurl = 'https://example.org/mcp'\n",
    );
    for action in ["diff", "apply"] {
        let report = run(h, &["agents", action], 1);
        assert!(report.contains("conflict mcp_servers.search"));
        assert!(!report.contains("custom-local") && !report.contains("example.org"));
        assert_eq!(
            fs::read_to_string(h.join(".codex/config.toml")).unwrap(),
            original
        );
    }
}

#[test]
fn changed_or_retired_endpoint_does_not_inherit_or_orphan_local_fields() {
    for (transport, local, target) in [
        (
            "url = 'https://old.example.org'",
            "bearer_token_env_var = 'EXAMPLE_TOKEN'",
            "url = 'https://new.example.org'",
        ),
        (
            "command = 'local'",
            "env.MODE = 'custom'",
            "command = 'different'",
        ),
        (
            "command = 'runner'\nargs = ['one']",
            "env.MODE = 'custom'",
            "command = 'runner'\nargs = ['two']",
        ),
        (
            "url = 'https://old.example.org'",
            "http_headers.Test = 'local'",
            "",
        ),
    ] {
        let root = tempfile::tempdir().unwrap();
        let h = root.path();
        let baseline = format!("[mcp_servers.docs]\n{transport}\n");
        let original = format!("{baseline}{local}\n");
        let desired = if target.is_empty() {
            String::new()
        } else {
            format!("[mcp_servers.docs]\n{target}\n")
        };
        write(h, ".local/state/setup/agents/codex.toml", &baseline);
        write(h, ".codex/config.toml", &original);
        write(h, ".config/setup/desired/codex.toml", &desired);
        for action in ["diff", "apply"] {
            let report = run(h, &["agents", action], 1);
            assert!(report.contains("conflict mcp_servers.docs"), "{report}");
            assert_eq!(
                fs::read_to_string(h.join(".codex/config.toml")).unwrap(),
                original
            );
            assert_eq!(
                fs::read_to_string(h.join(".local/state/setup/agents/codex.toml")).unwrap(),
                baseline
            );
        }
    }
}

#[test]
fn hook_conflict_blocks_all_clients_and_removal_preserves_unrelated_hooks() {
    let home = tempfile::tempdir().unwrap();
    let h = home.path();
    let hooks = ".codex/hooks.json";
    let desired = ".config/setup/desired/codex-hooks.json";
    let devin = ".config/devin/config.json";
    let other = r#"{"hooks":{"SessionStart":[{"hooks":[]}]}}"#;
    let local = r#"{"hooks":{"Stop":[{"hooks":[{"type":"command","command":"example-local"}]}]}}"#;
    let candidate = r#"{"hooks":{"Stop":[{"hooks":[{"type":"command","command":"setup agents event codex --record"}]}]}}"#;
    write(h, hooks, local);
    write(h, desired, candidate);
    write(
        h,
        ".config/setup/desired/devin-settings.json",
        r#"{"auto_update":false}"#,
    );
    for action in ["diff", "apply"] {
        let report = run(h, &["agents", action], 1);
        assert!(report.contains("conflict hooks.Stop"));
        assert!(!report.contains("example-local"));
        assert!(!h.join(devin).exists());
        assert_eq!(fs::read_to_string(h.join(hooks)).unwrap(), local);
    }
    write(h, hooks, other);
    run(h, &["agents", "apply"], 0);
    let after = fs::read_to_string(h.join(hooks)).unwrap();
    assert!(after.contains("SessionStart") && after.contains("Stop"));
    assert!(run(h, &["agents", "apply"], 0).contains("unchanged"));
    write(h, desired, "{}");
    run(h, &["agents", "apply"], 0);
    let after = fs::read_to_string(h.join(hooks)).unwrap();
    assert!(after.contains("SessionStart") && !after.contains("Stop"));
    let updated: serde_json::Value =
        serde_json::from_str(&fs::read_to_string(h.join(devin)).unwrap()).unwrap();
    assert_eq!(updated["auto_update"], false);
}

#[test]
fn pi_shell_adoption_preserves_local_preferences_and_reports_conflicts() {
    let home = tempfile::tempdir().unwrap();
    let h = home.path();
    let live = ".pi/agent/settings.json";
    let desired = ".config/setup/desired/pi.json";
    let candidate = r#"{"shellPath":"/example/bin/bash"}"#;
    write(h, live, r#"{"theme":"local","packages":["example"]}"#);
    write(h, desired, candidate);
    let preview = run(h, &["agents", "diff"], 0);
    assert!(preview.contains("pi.json: set shellPath"));
    assert!(!preview.contains("/example"));
    run(h, &["agents", "apply"], 0);
    let after = fs::read_to_string(h.join(live)).unwrap();
    let json: serde_json::Value = serde_json::from_str(&after).unwrap();
    assert_eq!(json["theme"], "local");
    assert_eq!(json["packages"][0], "example");
    assert_eq!(json["shellPath"], "/example/bin/bash");
    run(h, &["agents", "apply"], 0);
    assert_eq!(fs::read_to_string(h.join(live)).unwrap(), after);
    let changed = r#"{"shellPath":"/manual/bin/bash","theme":"local"}"#;
    write(h, live, changed);
    write(h, desired, r#"{"shellPath":"/updated/bin/bash"}"#);
    let report = run(h, &["agents", "apply"], 1);
    assert!(report.contains("conflict shellPath"));
    assert!(!report.contains("/manual"));
    assert_eq!(fs::read_to_string(h.join(live)).unwrap(), changed);
    write(h, live, "{not-valid-json");
    run(h, &["agents", "apply"], 3);
    assert_eq!(fs::read_to_string(h.join(live)).unwrap(), "{not-valid-json");
}
