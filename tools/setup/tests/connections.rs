use serde_json::{Value, json};
use std::{fs, path::Path, process::Command};

fn write(root: &Path, path: &str, text: &str) {
    let p = root.join(path);
    fs::create_dir_all(p.parent().unwrap()).unwrap();
    fs::write(p, text).unwrap();
}
fn route(preview: &str, target: &str, omitted: Value) -> Value {
    json!({"mcp":format!(".config/setup/desired/{preview}"),"target":target,"omitted":omitted})
}
fn run(candidate: &Path, home: &Path) -> (i32, Value) {
    let result = Command::new(env!("CARGO_BIN_EXE_setup"))
        .args(["agents", "connections", "--json", "--from"])
        .arg(candidate)
        .arg("--home")
        .arg(home)
        .output()
        .unwrap();
    let output = String::from_utf8(result.stdout).unwrap();
    let error = String::from_utf8(result.stderr).unwrap();
    for secret in [
        "DO_NOT_PRINT",
        "private.example",
        candidate.to_str().unwrap(),
        home.to_str().unwrap(),
    ] {
        assert!(
            !output.contains(secret) && !error.contains(secret),
            "disclosed sensitive data"
        );
    }
    (
        result.status.code().unwrap(),
        serde_json::from_str(&output).unwrap(),
    )
}
#[test]
fn compare_aliases_omissions_and_mixed_transports_without_disclosure() {
    let candidate = tempfile::tempdir().unwrap();
    let home = tempfile::tempdir().unwrap();
    let c = candidate.path();
    let h = home.path();
    let manifest = json!({
        "cursor":route("cursor-mcp.json", ".cursor/mcp.json", json!({})),
        "cursor-cli":route("cursor-mcp.json", ".cursor/mcp.json", json!({})),
        "zed":route("zed-mcp.json", ".config/zed/settings.json", json!({"omitted-secret":"DO_NOT_PRINT"})),
        "grok-build":route("grok-mcp.toml", ".grok/config.toml", json!({}))
    });
    write(c, ".config/agents/clients.json", &manifest.to_string());
    write(
        c,
        ".config/setup/desired/cursor-mcp.json",
        r#"{"mcpServers":{"local":{"command":"runner","args":[]},"remote":{"url":"https://private.example","headers":{"Authorization":"DO_NOT_PRINT"}}}}"#,
    );
    write(
        h,
        ".cursor/mcp.json",
        r#"{"mcpServers":{"local":{"command":"runner","args":["stale"]},"remote":{"command":"other","args":[],"env":{"SECRET":"DO_NOT_PRINT"}},"private.example":{"url":"https://private.example"}}}"#,
    );
    write(
        c,
        ".config/setup/desired/zed-mcp.json",
        r#"{"context_servers":{"one":{"command":"runner","args":[]}}}"#,
    );
    write(
        h,
        ".config/zed/settings.json",
        r#"{"context_servers":{"one":{"command":"runner","args":[]}}}"#,
    );
    write(
        c,
        ".config/setup/desired/grok-mcp.toml",
        "[mcp_servers.one]\ncommand = 'runner'\nargs = []\n",
    );
    write(
        h,
        ".grok/config.toml",
        "[mcp_servers.one]\ncommand = 'runner'\nargs = []\n",
    );
    let (code, r) = run(c, h);
    assert_eq!(code, 1);
    assert_eq!(r["clients"]["cursor"], r["clients"]["cursor-cli"]);
    assert_eq!(r["clients"]["cursor"]["changed"], 2);
    assert_eq!(r["clients"]["cursor"]["transportChanged"], 1);
    assert_eq!(r["clients"]["cursor"]["currentOnly"], 1);
    assert_eq!(r["clients"]["zed"]["omitted"], 1);
    assert_eq!(r["clients"]["grok-build"]["status"], "match");
}
#[test]
fn reject_duplicates_jsonc_and_untrusted_destinations() {
    let c = tempfile::tempdir().unwrap();
    let h = tempfile::tempdir().unwrap();
    let manifest = json!({"cursor":route("cursor-mcp.json", ".cursor/mcp.json", json!({}))});
    write(
        c.path(),
        ".config/agents/clients.json",
        &manifest.to_string(),
    );
    write(
        c.path(),
        ".config/setup/desired/cursor-mcp.json",
        r#"{"mcpServers":{"a":{"command":"safe","command":"DO_NOT_PRINT"}}}"#,
    );
    assert_eq!(
        run(c.path(), h.path()).1["clients"]["cursor"]["status"],
        "unsupported-or-unreadable"
    );
    write(
        c.path(),
        ".config/setup/desired/cursor-mcp.json",
        r#"{"mcpServers":{}}"#,
    );
    write(h.path(), ".cursor/mcp.json", "{// DO_NOT_PRINT\n}\n");
    assert_eq!(
        run(c.path(), h.path()).1["clients"]["cursor"]["status"],
        "unsupported-or-unreadable"
    );
    let bad = json!({"cursor":route("../../DO_NOT_PRINT", ".cursor/mcp.json", json!({}))});
    write(c.path(), ".config/agents/clients.json", &bad.to_string());
    assert_eq!(
        run(c.path(), h.path()).1["clients"]["cursor"]["status"],
        "unsupported-or-unreadable"
    );
}
#[test]
fn ambiguous_profiles_and_pi_aliases_require_review() {
    let c = tempfile::tempdir().unwrap();
    let h = tempfile::tempdir().unwrap();
    let manifest = json!({"opencode":route("opencode-mcp.json", ".config/opencode/opencode.json", json!({})),"pi-coding-agent":route("pi-mcp.json", ".pi/agent/mcp.json", json!({}))});
    write(
        c.path(),
        ".config/agents/clients.json",
        &manifest.to_string(),
    );
    write(
        c.path(),
        ".config/setup/desired/opencode-mcp.json",
        r#"{"mcp":{"servers":{"a":{"type":"local","command":["runner"]}}}}"#,
    );
    write(
        h.path(),
        ".config/opencode/opencode.json",
        r#"{"mcp":{"a":{"type":"local","command":["runner"]}}}"#,
    );
    write(
        c.path(),
        ".config/setup/desired/pi-mcp.json",
        r#"{"mcpServers":{"a-b":{"command":"runner"}}}"#,
    );
    write(
        h.path(),
        ".pi/agent/mcp.json",
        r#"{"mcpServers":{"a_b":{"command":"runner"}}}"#,
    );
    let (_, r) = run(c.path(), h.path());
    assert_eq!(
        r["clients"]["opencode"]["status"],
        "unsupported-or-unreadable"
    );
    assert_eq!(
        r["clients"]["pi-coding-agent"]["status"],
        "unsupported-or-unreadable"
    );
}

#[test]
fn exact_match_succeeds_and_stale_auth_requires_review() {
    let c = tempfile::tempdir().unwrap();
    let h = tempfile::tempdir().unwrap();
    let manifest = json!({"cursor":route("cursor-mcp.json", ".cursor/mcp.json", json!({}))});
    write(
        c.path(),
        ".config/agents/clients.json",
        &manifest.to_string(),
    );
    let desired = r#"{"mcpServers":{"service":{"url":"https://private.example"}}}"#;
    write(c.path(), ".config/setup/desired/cursor-mcp.json", desired);
    write(h.path(), ".cursor/mcp.json", desired);
    let (code, row) = run(c.path(), h.path());
    assert_eq!(code, 0);
    assert_eq!(row["clients"]["cursor"]["status"], "match");
    write(
        h.path(),
        ".cursor/mcp.json",
        r#"{"mcpServers":{"service":{"url":"https://private.example","headers":{"Authorization":"DO_NOT_PRINT"}}}}"#,
    );
    let (code, row) = run(c.path(), h.path());
    assert_eq!(code, 1);
    assert_eq!(row["clients"]["cursor"]["extraFields"], 1);
}

#[test]
fn symlinked_paths_are_not_followed() {
    use std::os::unix::fs::symlink;
    let c = tempfile::tempdir().unwrap();
    let h = tempfile::tempdir().unwrap();
    let outside = tempfile::tempdir().unwrap();
    let manifest = json!({"cursor":route("cursor-mcp.json", ".cursor/mcp.json", json!({}))});
    write(
        c.path(),
        ".config/agents/clients.json",
        &manifest.to_string(),
    );
    write(
        c.path(),
        ".config/setup/desired/cursor-mcp.json",
        r#"{"mcpServers":{}}"#,
    );
    write(
        outside.path(),
        "mcp.json",
        r#"{"mcpServers":{"DO_NOT_PRINT":{"command":"runner"}}}"#,
    );
    symlink(outside.path(), h.path().join(".cursor")).unwrap();
    let (code, row) = run(c.path(), h.path());
    assert_eq!(code, 1);
    assert_eq!(
        row["clients"]["cursor"]["status"],
        "unsupported-or-unreadable"
    );
}

#[test]
fn opencode_jsonc_requires_review_even_alongside_matching_json() {
    let candidate = tempfile::tempdir().unwrap();
    let home = tempfile::tempdir().unwrap();
    let manifest =
        json!({"opencode":route("opencode-mcp.json",".config/opencode/opencode.json",json!({}))});
    write(
        candidate.path(),
        ".config/agents/clients.json",
        &manifest.to_string(),
    );
    let clean = r#"{"mcp":{}}"#;
    write(
        candidate.path(),
        ".config/setup/desired/opencode-mcp.json",
        clean,
    );
    write(
        home.path(),
        ".config/opencode/opencode.jsonc",
        r#"{"mcp":{"extra":{"type":"local","command":["DO_NOT_PRINT"]}}}"#,
    );
    for alongside in [false, true] {
        if alongside {
            write(home.path(), ".config/opencode/opencode.json", clean);
        }
        let (code, report) = run(candidate.path(), home.path());
        assert_eq!(code, 1);
        assert_eq!(report["clients"]["opencode"]["status"], "manual-jsonc");
    }
}
