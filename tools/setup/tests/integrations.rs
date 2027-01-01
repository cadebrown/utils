#![cfg(unix)]

use serde_json::{Value, json};
use std::{
    fs,
    os::unix::fs::PermissionsExt,
    path::Path,
    process::{Command, Output},
};

struct Fixture {
    temp: tempfile::TempDir,
}
impl Fixture {
    fn new(manifest: Value) -> Self {
        let temp = tempfile::tempdir().unwrap();
        fs::create_dir(temp.path().join("bin")).unwrap();
        fs::write(temp.path().join("integrations.json"), manifest.to_string()).unwrap();
        fs::write(
            temp.path().join("services.json"),
            r#"{"schemaVersion":1,"services":[]}"#,
        )
        .unwrap();
        Self { temp }
    }
    fn path(&self) -> &Path {
        self.temp.path()
    }
    fn fake(&self, name: &str, body: &str) {
        let path = self.path().join("bin").join(name);
        fs::write(
            &path,
            format!("#!/bin/sh\nprintf '%s %s\\n' '{name}' \"$*\" >> \"$TEST_CALLS\"\n{body}\n"),
        )
        .unwrap();
        fs::set_permissions(path, fs::Permissions::from_mode(0o755)).unwrap();
    }
    fn run(&self, args: &[&str]) -> Output {
        Command::new(env!("CARGO_BIN_EXE_setup"))
            .env_clear()
            .env("HOME", self.path())
            .env("PATH", self.path().join("bin"))
            .env("SETUP_INTEGRATIONS", self.path().join("integrations.json"))
            .env("SETUP_SERVICES", self.path().join("services.json"))
            .env("TEST_CALLS", self.path().join("calls"))
            .env("GITHUB_TOKEN", "synthetic-inherited-token")
            .env("EXA_API_KEY", "synthetic-other-secret")
            .args(args)
            .output()
            .unwrap()
    }
    fn calls(&self) -> String {
        fs::read_to_string(self.path().join("calls")).unwrap_or_default()
    }
}
fn rows(output: &Output) -> Value {
    serde_json::from_slice(&output.stdout).unwrap_or_else(|e| panic!("{e}: {:?}", output))
}

#[test]
fn offline_inventory_and_plan_never_call_providers() {
    let f =
        Fixture::new(json!({"schema":1,"integrations":["github","cloudflare"],"mcp":["example"]}));
    for name in ["gh", "cf", "codex"] {
        f.fake(name, "exit 99");
    }
    for args in [
        &["integrations", "--json"][..],
        &["auth", "status", "--json"][..],
    ] {
        let out = f.run(args);
        assert!(out.status.success(), "{out:?}");
        let value = rows(&out);
        assert!(
            value
                .as_array()
                .unwrap()
                .iter()
                .all(|r| r["check"] == "untested")
        );
    }
    let out = f.run(&["doctor", "--json"]);
    let value = rows(&out);
    assert!(
        value["integrations"]
            .as_array()
            .unwrap()
            .iter()
            .all(|r| r["check"] == "untested")
    );
    assert!(f.run(&["auth", "login", "--plan"]).status.success());
    assert!(f.calls().is_empty());
}

#[test]
fn github_checks_identity_host_environment_and_redacts_failure() {
    let f =
        Fixture::new(json!({"schema":1,"integrations":["github"],"github_user":"example-user"}));
    f.fake(
        "gh",
        "test -z \"${GITHUB_TOKEN+x}\" || exit 9\nprintf 'wrong-user\\n'",
    );
    let out = f.run(&["integrations", "--json", "check", "github"]);
    assert!(!out.status.success());
    assert_eq!(rows(&out)[0]["auth"], "wrong account");
    assert!(
        f.calls()
            .contains("gh api --hostname github.com user --jq .login")
    );
    f.fake(
        "gh",
        "test -z \"${GITHUB_TOKEN+x}\" || exit 9\nprintf 'example-user\\n'",
    );
    let out = f.run(&["integrations", "--json", "check", "github"]);
    assert!(out.status.success(), "{out:?}");
    assert_eq!(rows(&out)[0]["check"], "passed");
    f.fake(
        "gh",
        "printf 'synthetic-sensitive-output\\n'; printf 'synthetic-sensitive-error\\n' >&2; exit 1",
    );
    let out = f.run(&["integrations", "--json", "check", "github"]);
    assert!(!out.status.success());
    assert_eq!(rows(&out)[0]["check"], "failed");
    assert!(!String::from_utf8_lossy(&out.stdout).contains("synthetic-sensitive"));
    assert!(!String::from_utf8_lossy(&out.stderr).contains("synthetic-sensitive"));
}

#[test]
fn provider_responses_and_mcp_configuration_are_distinct() {
    let f = Fixture::new(
        json!({"schema":1,"integrations":["google","cloudflare","codex","claude","tailscale"],"mcp":["example"]}),
    );
    f.fake("gwscli", "printf '{\"files\":[]}'");
    f.fake(
        "cf",
        "printf '{\"authenticated\":true,\"tokenValid\":true}'",
    );
    f.fake(
        "codex",
        "if test \"$1\" = mcp; then printf '{\"enabled\":true}'; else exit 0; fi",
    );
    f.fake("claude", "printf '{\"loggedIn\":true}'");
    f.fake("tailscale", "printf '{\"BackendState\":\"Running\"}'");
    for id in ["google", "cloudflare", "codex", "claude", "tailscale"] {
        let out = f.run(&["integrations", "--json", "check", id]);
        assert!(out.status.success(), "{id}: {out:?}");
        assert_eq!(rows(&out)[0]["check"], "passed");
    }
    let out = f.run(&["integrations", "--json", "check", "mcp-example"]);
    assert!(!out.status.success());
    let row = &rows(&out)[0];
    assert_eq!(row["configured"], true);
    assert_eq!(row["check"], "unknown");
    assert_ne!(row["auth"], "verified");
    let aggregate = f.run(&["integrations", "--json", "check"]);
    assert!(
        !aggregate.status.success(),
        "an unverified MCP route must not pass an aggregate check"
    );
    f.fake(
        "cf",
        "printf '{\"authenticated\":true,\"tokenValid\":false}'",
    );
    assert!(
        !f.run(&["integrations", "check", "cloudflare"])
            .status
            .success()
    );
}

#[test]
fn malformed_unknown_and_noninteractive_login_rejected_without_calls() {
    let f = Fixture::new(json!({"schema":1,"integrations":["github"]}));
    f.fake("gh", "exit 0");
    assert!(
        !f.run(&["auth", "login", "github", "missing"])
            .status
            .success()
    );
    assert!(!f.run(&["auth", "login", "github"]).status.success());
    assert!(f.calls().is_empty());
    fs::write(f.path().join("integrations.json"), "{invalid").unwrap();
    assert!(!f.run(&["auth", "status"]).status.success());
    assert!(f.calls().is_empty());
}

#[test]
fn auth_run_scopes_reference_and_masks_other_selected_environment() {
    let f = Fixture::new(
        json!({"schema":1,"integrations":[],"references":{"context7":"op://example/item/field"}}),
    );
    f.fake("op", "test \"$1\" = run && test \"$2\" = -- || exit 1\ntest \"$CONTEXT7_API_KEY\" = 'op://example/item/field' || exit 2\ntest -z \"${EXA_API_KEY+x}\" || exit 3\nshift 2\nexec \"$@\"");
    let out = f.run(&[
        "auth",
        "run",
        "context7",
        "--",
        "/bin/sh",
        "-c",
        "test -n \"$CONTEXT7_API_KEY\" && test -z \"${EXA_API_KEY+x}\"",
    ]);
    assert!(out.status.success(), "{out:?}");
    assert!(!String::from_utf8_lossy(&out.stdout).contains("op://"));
    assert!(!String::from_utf8_lossy(&out.stderr).contains("op://"));
    assert!(
        !f.run(&["auth", "run", "missing", "--", "/bin/true"])
            .status
            .success()
    );
}

#[test]
fn claude_rows_read_local_files_then_report_each_real_state() {
    let f = Fixture::new(json!({
        "schema": 1, "integrations": ["claude"],
        "mcp": ["hub", "calendar", "notes", "absent", "tasks"]
    }));
    let hub = "https://api.githubcopilot.com/mcp/";
    let google =
        |name: &str| json!({"type":"http","url":format!("https://{name}.googleapis.com/mcp/v1")});
    let notes = json!({"type":"http","url":"https://example.org/mcp"});
    let helper = json!({"type":"http","url":hub,"headersHelper":"sample-header"});
    let desired = f.path().join(".config/setup/desired");
    fs::create_dir_all(&desired).unwrap();
    fs::write(
        desired.join("claude-mcp.json"),
        json!({"mcpServers":{"hub":helper,"calendar":google("calendarmcp"),
            "notes":notes,"tasks":google("tasksmcp")}})
        .to_string(),
    )
    .unwrap();
    let save = |servers: Value| {
        fs::write(
            f.path().join(".claude.json"),
            json!({ "mcpServers": servers }).to_string(),
        )
        .unwrap();
    };
    f.fake("claude", "exit 99");
    save(json!({"hub":{"type":"http","url":hub},"tasks":google("tasksmcp")}));
    let out = f.run(&["integrations", "--json"]);
    let value = rows(&out);
    let find = |value: &Value, id: &str| {
        value
            .as_array()
            .unwrap()
            .iter()
            .find(|r| r["id"] == id)
            .cloned()
    };
    let list = find(&value, "claude-mcp").unwrap();
    assert_eq!(list["configured"], false);
    assert_eq!(
        list["next"],
        "setup login claude-mcp · 1 to add, 1 to update"
    );
    assert_eq!(
        find(&value, "claude-mcp-notes").unwrap()["configured"],
        false
    );
    // The header command covers hub. Calendar was never added and cannot sign in.
    for id in ["claude-mcp-hub", "claude-mcp-calendar", "claude-mcp-absent"] {
        assert!(find(&value, id).is_none(), "{id}");
    }
    assert!(f.calls().is_empty());

    save(json!({"hub":helper,"notes":notes,"tasks":google("tasksmcp")}));
    let check = |id: &str| {
        let out = f.run(&["integrations", "--json", "check", id]);
        (out.status.success(), rows(&out)[0].clone())
    };
    assert!(check("claude-mcp").0);
    f.fake(
        "claude",
        "printf 'notes:\\n  Status: ! Needs authentication\\n'",
    );
    let (ok, row) = check("claude-mcp-notes");
    assert!(!ok && row["auth"] == "signed out");
    f.fake(
        "claude",
        "printf 'notes:\\n  Status: \\342\\234\\224 Connected\\n'",
    );
    assert!(check("claude-mcp-notes").0);
    // Google connects anonymous clients. That must not pass as a sign-in.
    let (ok, row) = check("claude-mcp-tasks");
    assert!(!ok && row["auth"] == "needs OAuth client");
    f.fake(
        "claude",
        "printf 'notes:\\n  Status: \\342\\234\\230 Failed to connect\\n'",
    );
    assert!(!check("claude-mcp-notes").0);

    fs::write(f.path().join(".claude.json"), "{broken").unwrap();
    let (ok, row) = check("claude-mcp");
    assert!(!ok && row["next"] == "Review the Claude Code settings file");
}

#[test]
fn expired_sessions_are_reported_for_another_sign_in() {
    let f =
        Fixture::new(json!({"schema":1,"integrations":["google-cloud"],"mcp":["notes","tasks"]}));
    // The account stays listed after its session expires.
    let gcloud = |token: &str| {
        format!(
            "case \"$*\" in 'auth list'*) echo user ;; 'auth print-access-token') {token} ;; esac"
        )
    };
    f.fake("gcloud", &gcloud("exit 1"));
    let out = f.run(&["integrations", "--json", "check", "google-cloud"]);
    assert!(!out.status.success());
    f.fake("gcloud", &gcloud("echo synthetic-access-token"));
    let out = f.run(&["integrations", "--json", "check", "google-cloud"]);
    assert!(out.status.success());
    assert!(!String::from_utf8_lossy(&out.stdout).contains("synthetic-access-token"));

    let codex = |status: &str| {
        format!(
            "case \"$*\" in 'mcp list'*) echo '[{{\"name\":\"notes\",\"auth_status\":\"{status}\"}}]' ;; \
             *tasks*) echo '{{\"enabled\":true,\"transport\":{{\"type\":\"streamable_http\",\"url\":\"https://tasksmcp.googleapis.com/mcp/v1\"}}}}' ;; \
             *) echo '{{\"enabled\":true,\"transport\":{{\"type\":\"streamable_http\",\"url\":\"https://example.org/mcp\"}}}}' ;; esac"
        )
    };
    for (status, passed) in [("o_auth", true), ("oauth", true), ("not_logged_in", false)] {
        f.fake("codex", &codex(status));
        let out = f.run(&["integrations", "--json", "check", "mcp-notes"]);
        assert_eq!(out.status.success(), passed, "{status}");
    }
    let task =
        || rows(&f.run(&["integrations", "--json", "check", "mcp-tasks"]))[0]["auth"].clone();
    assert_eq!(task(), "needs OAuth client");
    fs::create_dir(f.path().join(".codex")).unwrap();
    fs::write(
        f.path().join(".codex/config.toml"),
        "[mcp_servers.tasks.oauth]\nclient_id = \"sample\"\n",
    )
    .unwrap();
    assert_eq!(task(), "client managed");
}
