use serde_json::{Value, json};
use std::{
    env, fs,
    os::unix::fs::{PermissionsExt, symlink},
    path::Path,
    process::Command,
};

fn write(home: &Path, name: &str, contents: &str) {
    let file = home.join(name);
    fs::create_dir_all(file.parent().unwrap()).unwrap();
    fs::write(file, contents).unwrap();
}

fn run(home: &Path, action: &str, args: &[&str], status: i32) -> String {
    let output = Command::new(env!("CARGO_BIN_EXE_setup"))
        .env_clear()
        .env("HOME", home)
        .env(
            "PATH",
            env::join_paths([home.join("bin"), home.join("also bin")]).unwrap(),
        )
        .args(["agents", action])
        .args(args)
        .output()
        .unwrap();
    assert_eq!(output.status.code(), Some(status), "{output:?}");
    let stdout = String::from_utf8(output.stdout).unwrap();
    let stderr = String::from_utf8(output.stderr).unwrap();
    for private in ["DO_NOT_PRINT", home.to_str().unwrap(), "token.example.org"] {
        assert!(
            !stdout.contains(private) && !stderr.contains(private),
            "{stdout} {stderr}"
        );
    }
    if status == 3 {
        assert!(stdout.is_empty() && !stderr.is_empty());
        stderr
    } else {
        assert!(stderr.is_empty(), "{stderr}");
        stdout
    }
}

fn report(home: &Path, action: &str, status: i32) -> Value {
    let json: Value = serde_json::from_str(&run(home, action, &["--json"], status)).unwrap();
    assert_eq!(json["schemaVersion"], 1);
    json["harnesses"].clone()
}

#[test]
fn no_installation_or_account_required() {
    let empty = tempfile::tempdir().unwrap();
    let home = empty.path();
    let rows = report(home, "doctor", 0);
    assert_eq!(rows.as_object().unwrap().len(), 15);
    for (name, row) in rows.as_object().unwrap() {
        assert_eq!(row["commandPresent"], false);
        assert_eq!(row["config"], "absent");
        assert_eq!(
            row["plugins"]["status"],
            if name == "devin" {
                "unsupported"
            } else {
                "absent"
            }
        );
        assert!(row["plugins"].get("entries").is_none());
    }
    assert_eq!(fs::read_dir(home).unwrap().count(), 0);
}

#[test]
fn aliases_use_file_identity_and_never_execute_clients() {
    let tmp = tempfile::tempdir().unwrap();
    let home = tmp.path();
    let script = "#!/bin/sh\n: > \"$HOME/INVOKED\"\n";
    for command in ["cursor-agent", "grok", "claude"] {
        write(home, &format!("bin/{command}"), script);
    }
    for command in ["cursor-agent", "grok"] {
        fs::set_permissions(
            home.join("bin").join(command),
            fs::Permissions::from_mode(0o755),
        )
        .unwrap();
    }
    symlink("cursor-agent", home.join("bin/agent")).unwrap();
    fs::create_dir(home.join("also bin")).unwrap();
    fs::hard_link(home.join("bin/grok"), home.join("also bin/grok")).unwrap();
    symlink("../bin/grok", home.join("also bin/agent")).unwrap();
    let rows = report(home, "doctor", 1);
    assert_eq!(rows["claude-code"]["commandPresent"], false);
    assert_eq!(rows["cursor-cli"]["commandPresent"], true);
    assert_eq!(rows["cursor-cli"]["aliases"]["agent"], "same");
    assert_eq!(rows["grok-build"]["aliases"]["agent"], "different");
    assert_eq!(rows["grok-build"]["shadowed"], json!(["agent"]));
    let text = run(home, "doctor", &[], 1);
    assert!(text.contains("multiple executables on PATH"));
    assert!(!home.join("INVOKED").exists());
}

#[test]
fn preferences_are_distinct_from_files_and_doctor_omits_ids() {
    let tmp = tempfile::tempdir().unwrap();
    let home = tmp.path();
    let settings = r#"
        [plugins."sample@local"]
        enabled = false
        [plugins."sample@local".mcp_servers.private]
        token = "DO_NOT_PRINT"
        [plugins."second@local"]
        [hooks]
        command = "DO_NOT_PRINT"
    "#;
    write(home, ".codex/config.toml", settings);
    write(
        home,
        ".claude/settings.json",
        r#"{
        "env":{"API_KEY":"DO_NOT_PRINT"},
        "enabledPlugins":{"sample@local":true,"/DO_NOT_PRINT":false}
    }"#,
    );
    write(
        home,
        ".vscode/extensions/extensions.json",
        r#"[{"identifier":{"id":"tools.example"},"location":{"path":"DO_NOT_PRINT"}}]"#,
    );
    write(home, ".cursor/mcp.json", "DO_NOT_PRINT");
    write(
        home,
        "Library/Application Support/Cursor/User/settings.json",
        "// DO_NOT_PRINT",
    );
    let summary = run(home, "doctor", &["--json"], 0);
    assert!(!summary.contains("sample@local"));
    let rows = report(home, "plugins", 0);
    assert_eq!(
        rows["codex"]["plugins"]["entries"],
        json!([
            {"id":"sample@local","enabled":false,"source":"codex-settings"},
            {"id":"second@local","enabled":null,"source":"codex-settings"}
        ])
    );
    assert_eq!(rows["claude-code"]["plugins"]["withheld"], 1);
    assert_eq!(
        rows["claude-code"]["plugins"]["entries"][0]["enabled"],
        true
    );
    assert_eq!(
        rows["vscode"]["plugins"]["entries"][0]["enabled"],
        Value::Null
    );
    assert_eq!(rows["vscode"]["config"], "absent");
    assert_eq!(rows["cursor"]["config"], "present");
    assert_eq!(rows["cursor-cli"]["mcpConfig"], "present");
    let text = run(home, "plugins", &[], 0);
    assert!(text.contains("disabled in settings"));
    assert_eq!(
        fs::read_to_string(home.join(".codex/config.toml")).unwrap(),
        settings
    );
}

#[test]
fn packages_and_discovery_are_bounded_to_public_identifiers() {
    let tmp = tempfile::tempdir().unwrap();
    let home = tmp.path();
    write(
        home,
        ".config/opencode/opencode.jsonc",
        r#"{
        // Both configuration generations
        "plugin": [["one", {"secret":"DO_NOT_PRINT"}]],
        "plugins": ["@team/two@1.0.0", {"package":"three","options":{"text":"/* */ //"}},
                    "https://token.example.org/DO_NOT_PRINT", /* test */ ],
    }"#,
    );
    write(
        home,
        ".pi/agent/settings.json",
        r#"{
        "packages":["npm:@team/four", {"source":"npm:five"}, "git:DO_NOT_PRINT"],
        "extensions":["./DO_NOT_PRINT.js"]
    }"#,
    );
    for marker in [
        ".pi/agent/extensions/tool.ts",
        ".pi/agent/extensions/sub/index.js",
        ".gemini/extensions/example/gemini-extension.json",
        ".gemini/config/plugins/example/.antigravity-plugin/plugin.json",
        ".kimi/plugins/example/plugin.json",
        ".grok/plugins/example/.claude-plugin/plugin.json",
        ".cursor/plugins/local/example/.cursor-plugin/plugin.json",
        ".local/share/zed/extensions/installed/example/extension.toml",
        ".copilot/installed-plugins/example/formatter/plugin.json",
        ".copilot/installed-plugins/_direct/DO_NOT_PRINT/plugin.json",
    ] {
        write(home, marker, "DO_NOT_PRINT");
    }
    let rows = report(home, "plugins", 0);
    assert_eq!(rows["opencode"]["config"], "present");
    assert_eq!(rows["opencode"]["plugins"]["count"], 3);
    assert_eq!(rows["opencode"]["plugins"]["withheld"], 1);
    assert_eq!(rows["pi-coding-agent"]["plugins"]["count"], 4);
    assert_eq!(rows["pi-coding-agent"]["plugins"]["withheld"], 2);
    for name in [
        "gemini-cli",
        "antigravity-cli",
        "antigravity",
        "kimi",
        "grok-build",
        "cursor",
        "cursor-cli",
        "zed",
        "copilot",
    ] {
        assert_eq!(rows[name]["plugins"]["count"], 1, "{name}");
    }
    assert_eq!(
        rows["copilot"]["plugins"]["entries"][0]["id"],
        "formatter@example"
    );
    assert_eq!(rows["copilot"]["plugins"]["withheld"], 1);
}

#[test]
fn invalid_sources_fail_without_disclosing_input_or_outside_files() {
    let tmp = tempfile::tempdir().unwrap();
    let home = tmp.path();
    let outside = tempfile::tempdir().unwrap();
    write(
        outside.path(),
        "real",
        r#"{"enabledPlugins":{"DO_NOT_PRINT":true}}"#,
    );
    fs::create_dir(home.join(".claude")).unwrap();
    symlink(
        outside.path().join("real"),
        home.join(".claude/settings.json"),
    )
    .unwrap();
    write(home, ".codex/config.toml", "plugins = 'DO_NOT_PRINT'");
    write(
        home,
        ".vscode/extensions/extensions.json",
        &"x".repeat(1_048_577),
    );
    write(
        home,
        ".config/opencode/opencode.json",
        r#"{"plugin":[],"plugin":["DO_NOT_PRINT"]}"#,
    );
    write(home, ".pi/agent/settings.json", r#"{"packages":[null]}"#);
    write(
        home,
        ".antigravity-ide/extensions/extensions.json",
        &json!(vec![json!({"identifier":{"id":"item"}}); 501]).to_string(),
    );
    fs::create_dir_all(home.join(".cursor/extensions/extensions.json")).unwrap();
    let rows = report(home, "plugins", 1);
    for name in [
        "claude-code",
        "codex",
        "vscode",
        "opencode",
        "pi-coding-agent",
        "antigravity",
        "cursor",
    ] {
        assert_eq!(rows[name]["plugins"]["status"], "unreadable", "{name}");
        assert!(
            !rows[name]["plugins"]["errors"]
                .as_array()
                .unwrap()
                .is_empty()
        );
    }
    let text = run(home, "plugins", &[], 1);
    assert!(text.contains("exceeds 1 MiB"));
    assert!(text.contains("exceeds 500 entries"));
    assert!(text.contains("outside home"));
}

#[test]
fn custom_registry_and_home_are_explicit_and_validated() {
    let current = tempfile::tempdir().unwrap();
    let other = tempfile::tempdir().unwrap();
    let file = current.path().join("registry.json");
    write(
        other.path(),
        "client.json",
        r#"{"enabledPlugins":{"example":true}}"#,
    );
    let spec = |path: &str| {
        json!({"client":{"command":"sample","config":path,
        "pluginFile":"client.json","pluginFormat":"claude-enabled"}})
        .to_string()
    };
    fs::write(&file, spec("client.json")).unwrap();
    let args = [
        "--registry",
        file.to_str().unwrap(),
        "--home",
        other.path().to_str().unwrap(),
        "--json",
    ];
    let output = run(current.path(), "plugins", &args, 0);
    let json: Value = serde_json::from_str(&output).unwrap();
    assert_eq!(json["harnesses"]["client"]["plugins"]["count"], 1);
    assert_eq!(json["harnesses"].as_object().unwrap().len(), 1);
    for malformed in [
        spec("../DO_NOT_PRINT"),
        spec("/DO_NOT_PRINT"),
        r#"{"bad":{"command":"../DO_NOT_PRINT"}}"#.into(),
        r#"{"bad":{"command":"a","command":"DO_NOT_PRINT"}}"#.into(),
        r#"{"bad":{"command":"test","pluginFile":"DO_NOT_PRINT"}}"#.into(),
        r#"{"bad":{"command":"test","pluginFormat":"DO_NOT_PRINT"}}"#.into(),
    ] {
        fs::write(&file, malformed).unwrap();
        run(current.path(), "plugins", &args, 3);
    }
}

#[test]
fn invalid_input_cannot_contribute_partial_results_or_hide_other_sources() {
    let tmp = tempfile::tempdir().unwrap();
    let home = tmp.path();
    write(
        home,
        ".kimi-code/plugins/installed.json",
        r#"{
        "version":1,"plugins":[
            {"id":"example","enabled":false,"source":"DO_NOT_PRINT","root":"DO_NOT_PRINT"}
        ]
    }"#,
    );
    write(
        home,
        ".config/opencode/opencode.jsonc",
        r#"{"plugins":[,]}"#,
    );
    write(home, ".config/opencode/plugins/valid.ts", "DO_NOT_PRINT");
    write(
        home,
        ".pi/agent/settings.json",
        r#"{"packages":["npm:DO_NOT_PRINT",null]}"#,
    );
    let rows = report(home, "plugins", 1);
    assert_eq!(
        rows["kimi"]["plugins"]["entries"],
        json!([
            {"id":"example","source":"kimi-installed","enabled":false}
        ])
    );
    assert_eq!(rows["opencode"]["plugins"]["status"], "unreadable");
    assert_eq!(rows["opencode"]["plugins"]["entries"][0]["id"], "valid.ts");
    assert_eq!(rows["pi-coding-agent"]["plugins"]["count"], 0);
}

#[test]
fn editor_commands_from_either_distribution_are_detected() {
    let tmp = tempfile::tempdir().unwrap();
    let home = tmp.path();
    for cmd in ["zed", "antigravity-ide"] {
        let name = format!("bin/{cmd}");
        write(home, &name, "#!/bin/sh\nexit 1\n");
        fs::set_permissions(home.join(&name), fs::Permissions::from_mode(0o755)).unwrap();
    }
    let rows = report(home, "doctor", 0);
    for (id, cmd) in [("zed", "zed"), ("antigravity", "antigravity-ide")] {
        assert_eq!(rows[id]["commandPresent"], true);
        assert_eq!(rows[id]["command"], cmd);
    }
}

#[test]
fn antigravity_ide_and_legacy_paths_are_audited() {
    for settings in [
        ".config/Antigravity IDE/User/settings.json",
        "Library/Application Support/Antigravity IDE/User/settings.json",
        ".config/Antigravity/User/settings.json",
        "Library/Application Support/Antigravity/User/settings.json",
    ] {
        let home = tempfile::tempdir().unwrap();
        write(home.path(), settings, "{}");
        assert_eq!(
            report(home.path(), "doctor", 0)["antigravity"]["config"],
            "present"
        );
    }
    for extensions in [
        ".antigravity-ide/extensions/extensions.json",
        ".antigravity/extensions/extensions.json",
    ] {
        let home = tempfile::tempdir().unwrap();
        write(
            home.path(),
            extensions,
            r#"[{"identifier":{"id":"sample.extension"}}]"#,
        );
        let rows = report(home.path(), "plugins", 0);
        assert_eq!(
            rows["antigravity"]["plugins"]["entries"][0]["id"],
            "sample.extension"
        );
    }
}
