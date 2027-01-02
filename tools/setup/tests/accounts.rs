#![cfg(unix)]
use serde_json::{Value, json};
use std::{
    fs,
    os::unix::fs::PermissionsExt,
    process::{Command, Output},
};
use tempfile::TempDir;

const PROFILE: &str = r#"
schema=1
[provider.example]
name="Example cloud"
group="infra"
access="operate"
via="native"
scope="Choose a zone for DNS changes."
tools=["gh"]
skills=["example-skill"]
routes=["github","gitlab"]
labels=["domains"]

[provider.review]
name="Review"
group="files"
via="manual"
access="personal"
scope="Manual enrollment."
"#;
fn profile(text: &str) -> TempDir {
    let t = tempfile::tempdir().unwrap();
    let r = t.path();
    fs::write(r.join("providers.toml"), text).unwrap();
    fs::write(
        r.join("routes.json"),
        json!({"schema":1,"integrations":["github","gitlab","google"],"github_user":"test-user"})
            .to_string(),
    )
    .unwrap();
    for name in ["gh", "glab", "gwscli", "cf", "op"] {
        let path = r.join(name);
        fs::write(
            &path,
            format!(
                r#"#!/bin/sh
echo "{name}" >>"$HOME/called"
echo test-user
"#
            ),
        )
        .unwrap();
        fs::set_permissions(path, fs::Permissions::from_mode(0o700)).unwrap();
    }
    t
}
fn run(t: &TempDir, args: &[&str]) -> Output {
    Command::new(env!("CARGO_BIN_EXE_setup"))
        .env_clear()
        .env("PATH", t.path())
        .env("HOME", t.path())
        .env("SETUP_PROVIDERS", t.path().join("providers.toml"))
        .env("SETUP_INTEGRATIONS", t.path().join("routes.json"))
        .arg("accounts")
        .args(args)
        .output()
        .unwrap()
}
fn rows(o: Output) -> Value {
    serde_json::from_slice(&o.stdout).unwrap()
}
#[test]
fn connector_plan_does_not_require_live_authentication_evidence() {
    let t = profile(&PROFILE.replace("github", "mcp-cloudflare"));
    fs::write(
        t.path().join("routes.json"),
        r#"{"schema":1,"integrations":[],"mcp":["cloudflare"]}"#,
    )
    .unwrap();
    let result = run(
        &t,
        &["login", "example", "--route", "mcp-cloudflare", "--plan"],
    );
    assert!(result.status.success());
    assert!(String::from_utf8_lossy(&result.stdout).contains("mcp-cloudflare"));
    assert!(!t.path().join("called").exists());
}
#[test]
fn search_local_discovery_and_plans_are_offline() {
    let t = profile(PROFILE);
    assert_eq!(rows(run(&t, &["--json"])).as_array().unwrap().len(), 2);
    assert_eq!(
        rows(run(&t, &["find", "DOMAINS", "DNS", "--json"]))[0]["id"],
        "example"
    );
    assert_eq!(
        rows(run(
            &t,
            &["--group", "files", "--access", "personal", "--json"]
        ))[0]["id"],
        "review"
    );
    assert!(
        run(&t, &["login", "example", "--route", "github", "--plan"])
            .status
            .success()
    );
    let gaps = run(&t, &["gaps", "--json"]);
    assert_eq!(gaps.status.code(), Some(1));
    assert_eq!(rows(gaps)[0]["missing_skills"], json!(["example-skill"]));
    let path = t.path().join(".agents/skills/example-skill");
    fs::create_dir_all(&path).unwrap();
    fs::write(path.join("SKILL.md"), "").unwrap();
    assert!(run(&t, &["gaps"]).status.success());
    assert!(!t.path().join("called").exists());
}
#[test]
fn live_operations_require_exact_route_and_access() {
    let t = profile(PROFILE);
    for args in [
        &["verify", "example"][..],
        &["verify", "review"],
        &["login", "example", "--route", "google", "--plan"],
        &["verify", "example", "--group", "files", "--route", "github"],
        &["headless", "example"],
    ] {
        assert!(!run(&t, args).status.success());
    }
    assert!(!t.path().join("called").exists());
    let o = run(&t, &["verify", "example", "--route", "github", "--json"]);
    assert!(o.status.success());
    assert_eq!(rows(o)[0]["check"], "passed");
    assert_eq!(fs::read_to_string(t.path().join("called")).unwrap(), "gh\n");
}
#[test]
fn invalid_or_credential_like_fields_do_not_echo() {
    for input in [
        PROFILE.replace("schema=1", "schema=99"),
        PROFILE.replace("tools=[\"gh\"]", "tools=[\"bad;tool\"]"),
        PROFILE.replace("example-skill", "../outside"),
        PROFILE.replace("Manual enrollment.", "op://Example/Item/credential"),
        PROFILE.replace("access=\"operate\"", "access=\"personal\""),
        format!("{PROFILE}\npassword='sensitive-example'"),
    ] {
        let t = profile(&input);
        let o = run(&t, &["--json"]);
        assert!(!o.status.success());
        assert!(o.stdout.is_empty());
        assert!(!String::from_utf8_lossy(&o.stderr).contains("sensitive-example"));
    }
}
#[test]
fn missing_machine_access_does_not_fall_back_to_desktop() {
    let t = profile(
        &PROFILE
            .replace("provider.example", "provider.cloudflare")
            .replace(
                "routes=[\"github\",\"gitlab\"]",
                "routes=[\"cloudflare-api\"]",
            ),
    );
    fs::write(t.path().join("routes.json"),json!({"schema":1,"integrations":["cloudflare"],"machine_vault":"Automation","references":{"cloudflare-api":"op://Automation/Example/credential"}}).to_string()).unwrap();
    assert!(!run(&t, &["headless", "cloudflare"]).status.success());
    assert!(!t.path().join("called").exists());
}

#[test]
fn check_only_this_platform_and_support_alternate_skill_roots() {
    let t=profile(&PROFILE.replace("tools=[\"gh\"]","tools=[\"gh\"]\nplatform_tools.macos=[\"mac-only\"]\nplatform_tools.linux=[\"linux-only\"]"));
    let path = t.path().join(".config/opencode/skills/example-skill");
    fs::create_dir_all(&path).unwrap();
    fs::write(path.join("SKILL.md"), "").unwrap();
    let fields = rows(run(&t, &["show", "example", "--json"]));
    assert_eq!(fields[0]["missing_skills"], json!([]));
    let expected = if cfg!(target_os = "macos") {
        "mac-only"
    } else {
        "linux-only"
    };
    assert_eq!(fields[0]["missing_tools"], json!([expected]));
    assert!(!t.path().join("called").exists());
}

#[test]
fn offline_audit_distinguishes_installed_tools_from_verified_access() {
    let t = profile(&PROFILE.replace("skills=[\"example-skill\"]", ""));
    assert!(run(&t, &["gaps"]).status.success());
    let output = run(&t, &["audit", "--json"]);
    assert!(output.status.success());
    let report = rows(output);
    assert_eq!(report[0]["id"], "example");
    assert_eq!(report[0]["local_gaps"], false);
    assert_eq!(report[0]["verified_routes"], json!([]));
    assert_eq!(report[0]["unverified_routes"]["github"], "offline");
    assert_eq!(report[1]["unverified_path"], "owner only");
    assert!(!t.path().join("called").exists());
}

#[test]
fn live_audit_needs_positive_evidence_even_without_gaps() {
    let t = profile(
        &PROFILE
            .replace("via=\"manual\"", "via=\"statement\"")
            .replace("access=\"personal\"", "access=\"read\""),
    );
    for group in ["files", "no-such-group"] {
        let out = run(&t, &["audit", "--live", "--group", group, "--json"]);
        assert_eq!(out.status.code(), Some(1));
        let result = rows(out);
        if group == "files" {
            assert_eq!(result[0]["local_gaps"], false);
            assert_eq!(result[0]["verified_routes"], json!([]));
            assert_eq!(result[0]["unverified_path"], "no named route");
        } else {
            assert_eq!(result, json!([]));
        }
    }
    assert!(!t.path().join("called").exists());
}

#[test]
fn live_audit_checks_a_selected_native_route_once_and_filters_before_probing() {
    let t = profile(&format!(
        r#"{PROFILE}
[provider.extra]
name="Another account"
access="read"
group="infra"
scope="Inspect an existing account"
via="native"
routes=["github"]

[provider.other]
name="Different group"
access="read"
group="other"
scope="Separate access"
via="native"
routes=["google"]
"#
    ));
    let out = run(
        &t,
        &[
            "audit", "--live", "--group", "infra", "--access", "read", "--json",
        ],
    );
    assert!(out.status.success());
    let result = rows(out);
    assert_eq!(result.as_array().unwrap().len(), 1);
    assert_eq!(result[0]["id"], "extra");
    assert_eq!(result[0]["verified_routes"], json!(["github"]));
    assert_eq!(fs::read_to_string(t.path().join("called")).unwrap(), "gh\n");
    fs::remove_file(t.path().join("called")).unwrap();
    let out = run(&t, &["--group", "infra", "audit", "--live", "--json"]);
    assert_eq!(out.status.code(), Some(1));
    assert!(!String::from_utf8_lossy(&out.stdout).contains("test-user"));
    let result = rows(out);
    assert_eq!(result[0]["verified_routes"], json!(["github"]));
    assert!(result[0]["unverified_routes"]["gitlab"].is_string());
    assert_eq!(result[0]["local_gaps"], true);
    let calls = fs::read_to_string(t.path().join("called")).unwrap();
    assert_eq!(calls.lines().count(), 2);
    assert_eq!(calls.lines().filter(|v| *v == "gh").count(), 1);
}

#[test]
fn audit_skips_connectors_vault_items_bot_unselected_and_personal_access() {
    let t = profile(&PROFILE.replace(
        r#"routes=["github","gitlab"]"#,
        r#"routes=["github-app","mcp-cloudflare","claude-mcp","claude-mcp-cloudflare","exa","unselected","1password"]"#,
    ));
    fs::write(
        t.path().join("routes.json"),
        json!({
            "schema":1,"integrations":["github-app","1password","claude"],"mcp":["cloudflare"],
            "references":{"exa":"op://Example/PRIVATE-MARKER/value"}
        })
        .to_string(),
    )
    .unwrap();
    for name in ["codex", "claude"] {
        fs::copy(t.path().join("op"), t.path().join(name)).unwrap();
    }
    let out = run(&t, &["audit", "--live", "--json"]);
    assert_eq!(out.status.code(), Some(1));
    assert!(!String::from_utf8_lossy(&out.stdout).contains("PRIVATE-MARKER"));
    let result = rows(out);
    assert_eq!(result[0]["verified_routes"], json!([]));
    assert_eq!(result[0]["unverified_routes"].as_object().unwrap().len(), 7);
    assert_eq!(
        result[0]["unverified_routes"]["mcp-cloudflare"],
        "connector"
    );
    assert_eq!(result[0]["unverified_routes"]["unselected"], "unselected");
    assert_eq!(result[1]["unverified_path"], "owner only");
    for via in ["portal", "statement", "connector", "local", "browser"] {
        let sample = profile(&PROFILE.replace("via=\"native\"", &format!("via=\"{via}\"")));
        let out = run(&sample, &["audit", "--live", "--group", "infra"]);
        assert_eq!(out.status.code(), Some(1));
        assert!(String::from_utf8_lossy(&out.stdout).contains("unverified"));
        assert!(!sample.path().join("called").exists());
    }
    assert!(!t.path().join("called").exists());
}
