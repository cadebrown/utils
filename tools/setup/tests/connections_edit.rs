use serde_json::{Value, json};
use std::{
    fs,
    os::unix::fs::{PermissionsExt, symlink},
    path::Path,
    process::Command,
};
use tempfile::tempdir;

const MANIFEST: &str = ".config/agents/clients.json";
const TARGET: &str = ".cursor/mcp.json";
const RECORDS: &str = ".local/state/setup/connections";
const SERVER: &str = "guide";

fn write(home: &Path, path: &str, text: &str) {
    let p = home.join(path);
    fs::create_dir_all(p.parent().unwrap()).unwrap();
    fs::write(p, text).unwrap();
}
fn profile(home: &Path, client: &str, preview: &str, target: &str, content: Value) {
    let mcp = format!(".config/setup/desired/{preview}");
    let entry = json!({"target":target,"mcp":mcp,"omitted":{}});
    let mut manifest = json!({(client):entry});
    if client == "cursor" {
        manifest["cursor-cli"] = entry
    }
    write(home, MANIFEST, &manifest.to_string());
    write(home, &mcp, &content.to_string());
}
fn cursor(home: &Path, record: Value) {
    profile(
        home,
        "cursor",
        "cursor-mcp.json",
        TARGET,
        json!({"mcpServers":{"guide":record,"other":{"command":"other"}}}),
    );
}
fn exec(home: &Path, args: &[&str], code: i32) -> String {
    let r = Command::new(env!("CARGO_BIN_EXE_setup"))
        .env_clear()
        .env("HOME", home)
        .args(["agents", "connections"])
        .args(args)
        .output()
        .unwrap();
    assert_eq!(
        r.status.code(),
        Some(code),
        "args: {args:?} stderr: {}",
        String::from_utf8_lossy(&r.stderr)
    );
    let text = String::from_utf8(r.stdout).unwrap() + &String::from_utf8(r.stderr).unwrap();
    for private in ["NEVER_PRINT", "example.org", home.to_str().unwrap()] {
        assert!(!text.contains(private), "private data appeared in output");
    }
    text
}
fn edit(h: &Path, op: &str, client: &str, id: &str, code: i32) -> String {
    exec(h, &[op, "--client", client, "--server", id, "--json"], code)
}
fn receipt(h: &Path) -> std::path::PathBuf {
    let mut entries = fs::read_dir(h.join(RECORDS)).unwrap();
    let result = entries.next().unwrap().unwrap().path();
    assert!(entries.next().is_none());
    result
}
#[test]
fn read_only_by_default_and_explicit_preview_never_creates_a_client_file() {
    let sample = tempdir().unwrap();
    let h = sample.path();
    cursor(h, json!({"url":"https://example.org/mcp"}));
    exec(h, &["--json"], 1);
    assert!(edit(h, "preview", "cursor", SERVER, 0).contains("would-add"));
    for args in [
        vec!["apply"],
        vec!["apply", "--client", "cursor"],
        vec!["rollback", "--server", SERVER],
    ] {
        exec(h, &args, 2);
    }
    for id in ["*", "../outside", "", "foo/bar", "a b"] {
        edit(h, "apply", "cursor", id, 3);
    }
    for client in ["codex", "claude-code", "vscode", "grok-build", "*", "zed"] {
        edit(h, "apply", client, SERVER, 3);
    }
    for opt in ["--home", "--from"] {
        exec(
            h,
            &[
                opt,
                h.to_str().unwrap(),
                "preview",
                "--client",
                "cursor",
                "--server",
                SERVER,
            ],
            0,
        );
        for op in ["apply", "rollback"] {
            exec(
                h,
                &[
                    op,
                    "--client",
                    "cursor",
                    "--server",
                    SERVER,
                    opt,
                    h.to_str().unwrap(),
                ],
                3,
            );
        }
    }
    assert!(!h.join(".local").exists());
    assert!(!h.join(".cursor").exists());
}

#[test]
fn clean_home_one_server_only_and_reverse_order_rollback() {
    let sample = tempdir().unwrap();
    let h = sample.path();
    cursor(h, json!({"url":"https://example.org/mcp"}));
    assert!(edit(h, "apply", "cursor", SERVER, 0).contains("added"));
    let target = h.join(TARGET);
    let first = fs::read_to_string(&target).unwrap();
    assert_eq!(
        serde_json::from_str::<Value>(&first).unwrap(),
        json!({"mcpServers":{"guide":{"url":"https://example.org/mcp"}}})
    );
    for p in [&target, &receipt(h)] {
        assert_eq!(fs::metadata(p).unwrap().permissions().mode() & 0o777, 0o600);
    }
    assert!(edit(h, "apply", "cursor-cli", SERVER, 0).contains("already-present"));
    assert_eq!(fs::read_to_string(&target).unwrap(), first);
    edit(h, "apply", "cursor", "other", 0);
    assert!(edit(h, "rollback", "cursor", SERVER, 3).contains("Rollback refused"));
    edit(h, "rollback", "cursor-cli", "other", 0);
    assert_eq!(fs::read_to_string(&target).unwrap(), first);
    fs::remove_file(h.join(MANIFEST)).unwrap();
    edit(h, "rollback", "cursor", SERVER, 0);
    assert!(!target.exists());
    assert_eq!(fs::read_dir(h.join(RECORDS)).unwrap().count(), 0);
}

#[test]
fn shared_sign_in_proxy_preserves_the_selected_route_and_rolls_back() {
    let sample = tempdir().unwrap();
    let h = sample.path();
    let original = "{ \"mcpServers\": { \"other\": { \"disabled\": true } } }\n";
    write(h, TARGET, original);
    let proxy = json!({"command":"setup","args":["agents","mcp-proxy","google-drive"]});
    for name in ["google-drive", "files"] {
        profile(
            h,
            "cursor",
            "cursor-mcp.json",
            TARGET,
            json!({"mcpServers":{(name):proxy}}),
        );
        edit(h, "preview", "cursor", name, 0);
        assert_eq!(fs::read_to_string(h.join(TARGET)).unwrap(), original);
        edit(h, "apply", "cursor", name, 0);
        let live: Value = serde_json::from_slice(&fs::read(h.join(TARGET)).unwrap()).unwrap();
        assert_eq!(live["mcpServers"][name], proxy);
        edit(h, "rollback", "cursor", name, 0);
        assert_eq!(fs::read_to_string(h.join(TARGET)).unwrap(), original);
    }
}

#[test]
fn a_shared_sign_in_does_not_replace_a_disabled_connection() {
    let sample = tempdir().unwrap();
    let h = sample.path();
    let original =
        r#"{"mcpServers":{"github":{"disabled":true,"headers":{"X-Local":"NEVER_PRINT"}}}}"#;
    write(h, TARGET, original);
    profile(
        h,
        "cursor",
        "cursor-mcp.json",
        TARGET,
        json!({"mcpServers":{"github":{"command":"setup","args":["agents","mcp-proxy","github"]}}}),
    );
    for action in ["preview", "apply"] {
        assert!(edit(h, action, "cursor", "github", 3).contains("Existing server differs"));
    }
    assert_eq!(fs::read_to_string(h.join(TARGET)).unwrap(), original);
    assert!(!h.join(RECORDS).exists());
}

#[test]
fn refuse_unknown_and_mislabelled_proxy_destinations_before_writing() {
    let sample = tempdir().unwrap();
    let h = sample.path();
    let target = ".config/opencode/opencode.json";
    for (name, dest) in [
        ("files", "not-a-provider"),
        ("google-drive", "google-docs"),
        ("github", "huggingface"),
    ] {
        let proxy = json!({
            "type":"local","environment":{},
            "command":["setup","agents","mcp-proxy",dest]
        });
        profile(
            h,
            "opencode",
            "opencode-mcp.json",
            target,
            json!({"mcp":{"servers":{(name):proxy}}}),
        );
        for action in ["preview", "apply"] {
            assert!(edit(h, action, "opencode", name, 3).contains("Unsupported server shape"));
        }
        assert!(!h.join(target).exists());
        assert!(!h.join(RECORDS).exists());
    }
}

#[test]
fn preserve_unrelated_bytes_and_reject_stale_or_forged_receipts() {
    let sample = tempdir().unwrap();
    let h = sample.path();
    cursor(h, json!({"command":"local-guide","args":[]}));
    let original = " \n{ \"nested\": [{\"mcpServers\":{},\"info\":\"☀ }\"}], \"accept\": false,\n \"mcp\\u0053ervers\" : { \"user\": {\"disabled\":true,\"t\":\"NEVER_PRINT\"}} }\n";
    write(h, TARGET, original);
    edit(h, "apply", "cursor", SERVER, 0);
    let after = fs::read_to_string(h.join(TARGET)).unwrap();
    assert!(after.contains(r#""user": {"disabled":true,"t":"NEVER_PRINT"}"#));
    let file = receipt(h);
    let saved = fs::read_to_string(&file).unwrap();
    assert!(!saved.contains("NEVER_PRINT") && !saved.contains("local-guide"));
    write(h, TARGET, &format!("{after} "));
    edit(h, "rollback", "cursor", SERVER, 3);
    assert_eq!(
        fs::read_to_string(h.join(TARGET)).unwrap(),
        format!("{after} ")
    );
    write(h, TARGET, &after);
    let mut forged: Value = serde_json::from_str(&saved).unwrap();
    forged["start"] = json!(0);
    fs::write(&file, forged.to_string()).unwrap();
    edit(h, "rollback", "cursor", SERVER, 3);
    assert_eq!(fs::read_to_string(h.join(TARGET)).unwrap(), after);
    fs::write(file, saved).unwrap();
    edit(h, "rollback", "cursor", SERVER, 0);
    assert_eq!(fs::read_to_string(h.join(TARGET)).unwrap(), original);
}

#[test]
fn refuse_auth_or_consent_fields_changed_endpoints_bad_input_and_omissions() {
    let sample = tempdir().unwrap();
    let h = sample.path();
    for record in [
        json!({"url":"https://example.org/mcp","headers":{"Authorization":"NEVER_PRINT"}}),
        json!({"command":"runner","args":["--token","NEVER_PRINT"]}),
        json!({"command":"runner","env":{"TOKEN":"NEVER_PRINT"}}),
        json!({"url":"https://example.org/?value=NEVER_PRINT"}),
        json!({"url":"https://NEVER_PRINT@example.org/mcp"}),
        json!({"url":"https://example.org/{env:NEVER_PRINT}"}),
        json!({"url":"https://example.org", "command":"runner"}),
        json!({"command":"runner","trust":true}),
        json!({"command":"runner","disabled":false}),
        json!({"command":"../runner"}),
        json!({"url":"http://example.org"}),
    ] {
        cursor(h, record);
        edit(h, "apply", "cursor", SERVER, 3);
    }
    assert!(!h.join(TARGET).exists());
    cursor(h, json!({"command":"runner"}));
    for text in [
        r#"{"mcpServers":{"guide":{"command":"runner","disabled":true}}}"#,
        r#"{"mcpServers":{"guide":{"command":"runner","trust":false}}}"#,
        r#"{"mcpServers":{"guide":{"url":"https://example.org"}}}"#,
        r#"{"mcpServers":{"guide":{"command":"NEVER_PRINT","command":"runner"}}}"#,
        r#"{"mcpServers":"NEVER_PRINT"}"#,
        "{ // NEVER_PRINT\n}",
    ] {
        write(h, TARGET, text);
        edit(h, "apply", "cursor", SERVER, 3);
        assert_eq!(fs::read_to_string(h.join(TARGET)).unwrap(), text);
    }
    write(h, TARGET, "{}");
    let path = h.join(MANIFEST);
    let mut manifest: Value = serde_json::from_str(&fs::read_to_string(&path).unwrap()).unwrap();
    manifest["cursor"]["omitted"][SERVER] = json!("NEVER_PRINT");
    fs::write(&path, manifest.to_string()).unwrap();
    edit(h, "apply", "cursor", SERVER, 3);
    manifest["cursor"]["target"] = json!("../NEVER_PRINT");
    manifest["cursor"]["omitted"] = json!({});
    fs::write(&path, manifest.to_string()).unwrap();
    edit(h, "apply", "cursor", SERVER, 3);
    assert!(!h.join(RECORDS).exists());
}

#[test]
fn shared_json_shapes_are_read_back_exactly_and_match_the_base_report() {
    for (name, preview, target, key, entry) in [
        (
            "cursor",
            "cursor-mcp.json",
            TARGET,
            "mcpServers",
            json!({"command":"playwright-mcp","args":["--headless","--isolated"]}),
        ),
        (
            "antigravity",
            "antigravity-mcp.json",
            ".gemini/config/mcp_config.json",
            "mcpServers",
            json!({"serverUrl":"https://example.org/mcp"}),
        ),
        (
            "copilot",
            "copilot-mcp.json",
            ".copilot/mcp-config.json",
            "mcpServers",
            json!({"url":"https://example.org/mcp","type":"http"}),
        ),
        (
            "gemini-cli",
            "gemini-mcp.json",
            ".gemini/settings.json",
            "mcpServers",
            json!({"httpUrl":"https://example.org/mcp"}),
        ),
        (
            "devin",
            "devin-mcp.json",
            ".config/devin/mcp_config.json",
            "mcpServers",
            json!({"url":"https://example.org/mcp"}),
        ),
        (
            "kimi",
            "kimi-mcp.json",
            ".kimi-code/mcp.json",
            "mcpServers",
            json!({"command":"runner","args":[]}),
        ),
        (
            "pi-coding-agent",
            "pi-mcp.json",
            ".pi/agent/mcp.json",
            "mcpServers",
            json!({"command":"runner","args":[]}),
        ),
        (
            "zed",
            "zed-mcp.json",
            ".config/zed/settings.json",
            "context_servers",
            json!({"command":"runner","args":[]}),
        ),
    ] {
        let sample = tempdir().unwrap();
        let h = sample.path();
        let candidate = json!({(key):{(SERVER):entry}});
        profile(h, name, preview, target, candidate.clone());
        edit(h, "apply", name, SERVER, 0);
        assert_eq!(
            serde_json::from_str::<Value>(&fs::read_to_string(h.join(target)).unwrap()).unwrap(),
            candidate
        );
        exec(h, &["--json"], 0);
        edit(h, "rollback", name, SERVER, 0);
        assert!(!h.join(target).exists());
    }
}

#[test]
fn reject_redirected_client_roots_and_public_receipts() {
    let sample = tempdir().unwrap();
    let h = sample.path();
    profile(
        h,
        "zed",
        "zed-mcp.json",
        ".config/zed/settings.json",
        json!({"context_servers":{"guide":{"command":"runner"}}}),
    );
    let redirected = |args: &[&str]| {
        Command::new(env!("CARGO_BIN_EXE_setup"))
            .env_clear()
            .env("HOME", h)
            .env("XDG_CONFIG_HOME", h.join("other"))
            .args(["agents", "connections", "--json"])
            .args(args)
            .output()
            .unwrap()
    };
    let report = redirected(&[]);
    assert_eq!(report.status.code(), Some(1));
    assert_eq!(
        serde_json::from_slice::<Value>(&report.stdout).unwrap()["clients"]["zed"]["status"],
        "non-default-location"
    );
    for op in ["preview", "apply", "rollback"] {
        let result = redirected(&[op, "--client", "zed", "--server", SERVER]);
        assert_eq!(result.status.code(), Some(3));
        assert!(
            String::from_utf8(result.stderr)
                .unwrap()
                .contains("Non-default client location")
        );
    }
    let alternate = tempdir().unwrap();
    let preview = redirected(&[
        "preview",
        "--client",
        "zed",
        "--server",
        SERVER,
        "--home",
        alternate.path().to_str().unwrap(),
        "--from",
        h.to_str().unwrap(),
    ]);
    assert!(preview.status.success());
    assert_eq!(fs::read_dir(alternate.path()).unwrap().count(), 0);
    assert!(!h.join(RECORDS).exists());
    edit(h, "apply", "zed", SERVER, 0);
    fs::set_permissions(receipt(h), fs::Permissions::from_mode(0o644)).unwrap();
    edit(h, "rollback", "zed", SERVER, 3);
    assert!(h.join(".config/zed/settings.json").exists());
}

#[test]
fn refuse_links_in_targets_ancestors_and_receipts() {
    let sample = tempdir().unwrap();
    let h = sample.path();
    let elsewhere = tempdir().unwrap();
    write(elsewhere.path(), "mcp.json", "{}");
    cursor(h, json!({"command":"runner"}));
    symlink(elsewhere.path(), h.join(".cursor")).unwrap();
    edit(h, "apply", "cursor", SERVER, 3);
    fs::remove_file(h.join(".cursor")).unwrap();
    fs::create_dir(h.join(".cursor")).unwrap();
    symlink(elsewhere.path().join("mcp.json"), h.join(TARGET)).unwrap();
    edit(h, "apply", "cursor", SERVER, 3);
    fs::remove_file(h.join(TARGET)).unwrap();
    symlink(elsewhere.path(), h.join(".local")).unwrap();
    edit(h, "apply", "cursor", SERVER, 3);
    assert!(!h.join(TARGET).exists());
    assert_eq!(
        fs::read_to_string(elsewhere.path().join("mcp.json")).unwrap(),
        "{}"
    );
    assert_eq!(fs::read_dir(elsewhere.path()).unwrap().count(), 1);
}

#[test]
fn opencode_nested_layout_and_pi_alias_checks() {
    let sample = tempdir().unwrap();
    let h = sample.path();
    let target = ".config/opencode/opencode.json";
    let profile_data = json!({"mcp":{"servers":{"guide":{"type":"local","command":["runner","--transport","stdio"],"environment":{}}}}});
    profile(h, "opencode", "opencode-mcp.json", target, profile_data);
    let shadow = h.join(".config/opencode/opencode.jsonc");
    write(h, ".config/opencode/opencode.jsonc", "{}");
    edit(h, "apply", "opencode", SERVER, 3);
    fs::remove_file(shadow).unwrap();
    for unsupported in [
        r#"{"mcp":{"foo":{"type":"local","command":["runner"]}}}"#,
        r#"{"mcp":[]}"#,
        r#"{ /* keep */ "mcp":{"servers":{}} }"#,
        r#"{"mcp":{"servers":{}, "servers":{}}}"#,
    ] {
        write(h, target, unsupported);
        edit(h, "preview", "opencode", SERVER, 3);
        edit(h, "apply", "opencode", SERVER, 3);
        assert_eq!(fs::read_to_string(h.join(target)).unwrap(), unsupported);
    }
    for old in [
        r#"{"mcp":{"servers":{}},"permissions":{"x":"ask"}}"#,
        r#"{"flags":["NEVER_PRINT"]}"#,
    ] {
        write(h, target, old);
        let report: Value = serde_json::from_str(&exec(h, &["--json"], 1)).unwrap();
        assert_eq!(report["clients"]["opencode"]["status"], "review");
        assert_eq!(report["clients"]["opencode"]["missing"], 1);
        assert!(edit(h, "preview", "opencode", SERVER, 0).contains("would-add"));
        edit(h, "apply", "opencode", SERVER, 0);
        let data: Value =
            serde_json::from_str(&fs::read_to_string(h.join(target)).unwrap()).unwrap();
        assert_eq!(data["mcp"]["servers"][SERVER]["command"][0], "runner");
        edit(h, "rollback", "opencode", SERVER, 0);
        assert_eq!(fs::read_to_string(h.join(target)).unwrap(), old);
    }
    profile(
        h,
        "pi-coding-agent",
        "pi-mcp.json",
        ".pi/agent/mcp.json",
        json!({"mcpServers":{"my-guide":{"command":"runner"}}}),
    );
    write(
        h,
        ".pi/agent/mcp.json",
        r#"{"mcpServers":{"my_guide":{"command":"other"}}}"#,
    );
    edit(h, "apply", "pi-coding-agent", "my-guide", 3);
}

// Queue independent setup processes at the same home before letting them
// plan. This catches a missing lock even when the scheduler runs jobs serially.
fn together(home: &Path, commands: &[&[&str]]) -> Vec<i32> {
    use std::{process::Stdio, thread, time::Duration};
    let gate = fs::File::open(home).unwrap();
    gate.lock().unwrap();
    let mut jobs: Vec<_> = commands
        .iter()
        .map(|args| {
            Command::new(env!("CARGO_BIN_EXE_setup"))
                .env_clear()
                .env("HOME", home)
                .args(*args)
                .stdout(Stdio::null())
                .stderr(Stdio::null())
                .spawn()
                .unwrap()
        })
        .collect();
    thread::sleep(Duration::from_millis(50));
    let blocked = jobs.iter_mut().all(|job| job.try_wait().unwrap().is_none());
    drop(gate);
    let mut codes: Vec<_> = jobs
        .iter_mut()
        .map(|job| job.wait().unwrap().code().unwrap())
        .collect();
    assert!(blocked, "a setup writer ignored the common lock");
    codes.sort_unstable();
    codes
}

fn connection<'a>(operation: &'a str, client: &'a str, server: &'a str) -> [&'a str; 7] {
    [
        "agents",
        "connections",
        operation,
        "--client",
        client,
        "--server",
        server,
    ]
}

#[test]
fn parallel_additions_and_rollbacks_share_the_lock_across_client_aliases() {
    let sample = tempdir().unwrap();
    let h = sample.path();
    cursor(h, json!({"command":"example"}));
    let original = format!(
        r#"{{ "other": "{}", "mcpServers": {{}} }}"#,
        "x".repeat(200_000)
    );
    write(h, TARGET, &original);
    assert_eq!(
        together(
            h,
            &[
                &connection("apply", "cursor", SERVER),
                &connection("apply", "cursor-cli", "other"),
            ]
        ),
        [0, 0]
    );
    let current: Value = serde_json::from_slice(&fs::read(h.join(TARGET)).unwrap()).unwrap();
    let servers = current["mcpServers"].as_object().unwrap();
    assert_eq!(servers.len(), 2);
    assert_eq!(servers[SERVER]["command"], "example");
    assert_eq!(servers["other"]["command"], "other");
    // The last insertion is first in the preserved JSON order. Only one
    // process may consume its receipt. Undo the older insertion afterwards.
    let mut order = servers.keys();
    let latest = order.next().unwrap();
    assert_eq!(
        together(
            h,
            &[
                &connection("rollback", "cursor", latest),
                &connection("rollback", "cursor-cli", latest),
            ]
        ),
        [0, 3]
    );
    edit(h, "rollback", "cursor", order.next().unwrap(), 0);
    assert_eq!(fs::read_to_string(h.join(TARGET)).unwrap(), original);
    assert_eq!(fs::read_dir(h.join(RECORDS)).unwrap().count(), 0);
}

#[test]
fn simultaneous_settings_and_connection_writers_keep_both_edits() {
    for (name, preview, target, key, template, args) in [
        (
            "zed",
            "zed-mcp.json",
            ".config/zed/settings.json",
            "context_servers",
            ".config/setup/templates/zed-settings.json",
            &["settings", "apply", "--app", "zed"][..],
        ),
        (
            "gemini-cli",
            "gemini-mcp.json",
            ".gemini/settings.json",
            "mcpServers",
            ".config/setup/desired/gemini-settings.json",
            &["agents", "apply"][..],
        ),
    ] {
        let sample = tempdir().unwrap();
        let h = sample.path();
        profile(
            h,
            name,
            preview,
            target,
            json!({(key):{(SERVER):{"command":"example"}}}),
        );
        write(h, target, r#"{"existing":true}"#);
        write(h, template, r#"{"theme":"night"}"#);
        assert_eq!(
            together(h, &[args, &connection("apply", name, SERVER)]),
            [0, 0]
        );
        let live: Value = serde_json::from_slice(&fs::read(h.join(target)).unwrap()).unwrap();
        assert_eq!(
            live,
            json!({"existing":true,"theme":"night",(key):{(SERVER):{"command":"example"}}})
        );
    }
}

#[test]
fn a_settings_rollback_can_restore_its_receipt_only_once() {
    let sample = tempdir().unwrap();
    let h = sample.path();
    let target = ".config/zed/settings.json";
    let original = r#"{ "existing": true }"#;
    write(h, target, original);
    write(
        h,
        ".config/setup/templates/zed-settings.json",
        r#"{"theme":"night"}"#,
    );
    assert_eq!(together(h, &[&["settings", "apply", "--app", "zed"]]), [0]);
    assert_eq!(
        together(h, &[&["settings", "rollback"], &["settings", "rollback"]]),
        [0, 3]
    );
    assert_eq!(fs::read_to_string(h.join(target)).unwrap(), original);
}
