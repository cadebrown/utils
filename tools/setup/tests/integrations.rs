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
        "if test \"$1\" = mcp; then printf '[{\"name\":\"example\",\"enabled\":true}]'; else exit 0; fi",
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
fn google_gmail_is_opt_in_and_the_plan_is_offline() {
    let f = Fixture::new(json!({"schema":1,"integrations":["google"]}));
    f.fake("gwscli", r#"printf '{"files":[]}'"#);
    let plan = f.run(&["login", "--plan", "google"]);
    assert!(plan.status.success());
    let text = String::from_utf8(plan.stdout).unwrap();
    assert!(text.contains("Personal Mode") && text.contains("gwscli auth setup"));
    assert!(!text.contains("Gmail"));
    assert!(f.calls().is_empty());
    assert!(f.run(&["auth", "verify", "google"]).status.success());
    assert_eq!(
        f.calls(),
        "gwscli drive list_recent_files --pageSize=1 --excludeContentSnippets\n"
    );

    for config in [
        json!({"schema":1,"integrations":["google-cloud"],"google_gmail":true}),
        json!({"schema":1,"integrations":["google"],"google_gmail":"true"}),
    ] {
        let bad = Fixture::new(config);
        bad.fake("gwscli", "exit 1");
        assert!(!bad.run(&["login", "--plan"]).status.success());
        assert!(bad.calls().is_empty());
    }
}

#[test]
fn google_verification_requires_both_selected_operations_and_redacts_output() {
    let f = Fixture::new(json!({"schema":1,"integrations":["google"],"google_gmail":true}));
    let plan = f.run(&["login", "--plan", "google"]);
    assert!(plan.status.success());
    f.fake(
        "gwscli",
        r#"
        case "$1" in
            drive) echo '{"files":[{"id":"synthetic-file","name":"synthetic-name"}]}' ;;
            gmail) echo '{"threads":[{"id":"synthetic-thread"}]}' ;;
            *) exit 1 ;;
        esac"#,
    );
    let info = f.run(&["auth", "status", "--json"]);
    assert_eq!(rows(&info)[0]["name"], "Google Drive + Gmail");
    assert!(f.calls().is_empty());
    let check = f.run(&["auth", "verify", "--json", "google"]);
    assert!(check.status.success());
    assert_eq!(rows(&check)[0]["check"], "passed");
    assert!(!String::from_utf8_lossy(&check.stdout).contains("synthetic-"));
    assert_eq!(
        f.calls().lines().nth(1),
        Some("gwscli gmail search_threads --view=THREAD_VIEW_IDS_ONLY --pageSize=1")
    );
    assert_eq!(f.calls().lines().count(), 2);
}

#[test]
fn google_edit_needs_explicit_grants_and_independent_read_checks() {
    let f = Fixture::new(json!({"schema":1,"integrations":["google"],"google_edit":true}));
    let scopes = "calendar calendar.events.readonly calendar.readonly contacts.readonly \
        directory.readonly documents documents.readonly drive.file drive.metadata.readonly \
        drive.readonly gmail.compose gmail.labels gmail.labels.readonly gmail.messages.modify \
        gmail.messages.readonly gmail.modify gmail.readonly gmail.send gmail.settings.basic \
        presentations presentations.readonly spreadsheets spreadsheets.readonly tasks \
        tasks.readonly userinfo.profile";
    let full = format!(
        "Granted the following scopes:\n{}\n\nLogged in as synthetic-user",
        scopes
            .split_whitespace()
            .map(|s| format!("  - https://www.googleapis.com/auth/{s}"))
            .collect::<Vec<_>>()
            .join("\n")
    );
    let check = |status: &str, mail: &str| {
        f.fake("gwscli", &format!(r#"
            case "$*" in
                "drive list_recent_files --pageSize=1 --excludeContentSnippets") echo '{{"files":[]}}' ;;
                "gmail search_threads --view=THREAD_VIEW_IDS_ONLY --pageSize=1") echo '{mail}' ;;
                "auth status") echo '{status}' ;;
                *) exit 9 ;;
            esac"#));
        let out = f.run(&["auth", "verify", "google", "--json"]);
        assert!(!String::from_utf8_lossy(&out.stdout).contains("synthetic-"));
        assert!(!String::from_utf8_lossy(&out.stderr).contains("synthetic-"));
        (out.status.success(), rows(&out)[0].clone())
    };
    let mail = r#"{"threads":[]}"#;
    let (ok, row) = check(&full, mail);
    assert!(ok && row["auth"] == "scopes verified");
    assert!(row["next"].as_str().unwrap().contains("No writes tested"));
    let plan = String::from_utf8(f.run(&["login", "--plan", "google"]).stdout).unwrap();
    for term in [
        "sending mail",
        "filters",
        "Calendar",
        "People is read-only",
        "Drive",
    ] {
        assert!(plan.contains(term));
    }
    for scope in [
        "drive.file",
        "gmail.send",
        "gmail.settings.basic",
        "spreadsheets",
        "tasks",
        "contacts.readonly",
        "calendar",
        "documents",
        "presentations",
    ] {
        let partial = full.replace(&format!("/auth/{scope}\n"), "/auth/synthetic-other\n");
        let (ok, row) = check(&partial, mail);
        assert!(!ok && row["auth"] == "missing scopes");
        assert!(row["next"].as_str().unwrap().contains(scope));
    }
    for unknown in [
        "",
        "Logged in as synthetic-user",
        "No logged in user found.",
        &full.replace("Logged in as", "Unknown"),
    ] {
        let (ok, row) = check(unknown, mail);
        assert!(!ok && row["auth"] == "scopes unknown" && row["check"] == "unknown");
    }
    let (ok, row) = check(&full, "{}");
    assert!(!ok && row["auth"] == "reads unverified");
    assert!(
        row["next"]
            .as_str()
            .unwrap()
            .contains("Gmail read unverified")
    );
    assert!(f.calls().lines().all(|c| c == "gwscli auth status"
        || c.starts_with("gwscli drive list_recent_files ")
        || c.starts_with("gwscli gmail search_threads ")));
}

#[test]
fn google_distinguishes_missing_access_from_uncertain_evidence() {
    for (drive, gmail, auth, missing) in [
        (
            r#"{"files":[]}"#,
            r#"{"threads":[],"error":"synthetic-secret"}"#,
            "Drive only",
            "Gmail",
        ),
        ("{}", r#"{"threads":[]}"#, "Gmail only", "Drive"),
        (
            r#"{"files":[]}"#,
            r#"{"files":[],"nextPageToken":"synthetic-secret"}"#,
            "Drive only",
            "Gmail",
        ),
        (r#"{"files":[{}]}"#, "{}", "unverified", ""),
        ("{}", "{}", "unverified", ""),
    ] {
        let f = Fixture::new(json!({"schema":1,"integrations":["google"],"google_gmail":true}));
        f.fake(
            "gwscli",
            &format!(
                r#"
            case "$1" in
                drive) echo '{drive}' ;;
                gmail) echo '{gmail}' ;;
                auth) echo 'synthetic-secret' >&2; exit 1 ;;
            esac"#
            ),
        );
        let check = f.run(&["integrations", "--json", "check", "google"]);
        assert!(!check.status.success());
        let answer = &rows(&check)[0];
        assert_eq!(answer["auth"], auth);
        assert_eq!(answer["check"], "unknown");
        assert!(answer["next"].as_str().unwrap().contains(missing));
        assert!(!String::from_utf8_lossy(&check.stdout).contains("synthetic-"));
        assert!(!String::from_utf8_lossy(&check.stderr).contains("synthetic-"));
        assert!(!f.calls().contains("auth login") && !f.calls().contains("auth setup"));
    }
}

#[test]
fn google_reports_first_use_only_after_an_explicit_signed_out_status() {
    let f = Fixture::new(json!({"schema":1,"integrations":["google"],"google_gmail":true}));
    f.fake(
        "gwscli",
        r#"case "$*" in
       "auth status") echo "No logged in user found." ;;
       *) echo "synthetic-error" >&2; exit 1 ;;
    esac"#,
    );
    let check = f.run(&["auth", "verify", "--json", "google"]);
    assert!(!check.status.success());
    let answer = &rows(&check)[0];
    assert_eq!(answer["auth"], "signed out");
    assert!(answer["next"].as_str().unwrap().contains("Personal Mode"));
    assert!(
        answer["next"]
            .as_str()
            .unwrap()
            .contains("gwscli auth setup")
    );
    assert!(!f.calls().contains("auth login") && !f.calls().contains("auth setup"));
    assert!(!String::from_utf8_lossy(&check.stderr).contains("synthetic-error"));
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
fn no_implicit_login_or_unearned_green_checks() {
    let f = Fixture::new(
        json!({"schema":1,"integrations":["github","1password","google","google-cloud","gitlab","huggingface"]}),
    );
    f.fake("gh", "exit 1");
    f.fake("op", r#"printf '%s' '{"user_type":null}'"#);
    f.fake(
        "gwscli",
        r#"printf '%s' '{"files":[],"error":"private failure"}'"#,
    );
    f.fake("gcloud", "echo user");
    f.fake("glab", "printf '%s' '{}'");
    f.fake("hf", "printf '%s' '{}'");
    let out = f.run(&["auth", "verify", "--json"]);
    assert!(!out.status.success());
    assert!(!String::from_utf8_lossy(&out.stdout).contains("private failure"));
    let payload = rows(&out);
    assert!(
        payload
            .as_array()
            .unwrap()
            .iter()
            .all(|r| r["check"] != "passed")
    );
    assert_eq!(payload[3]["auth"], "active profile");
    assert!(!f.calls().contains(" login"));
    let previous = f.calls();
    for args in [
        &["auth", "verify", "github", "invalid"][..],
        &["auth", "refresh", "github", "gitlab"],
        &["auth", "tui"],
        &["login", "--tui"],
        &["login", "--force"],
        &["login", "--auto", "--force", "github"],
    ] {
        assert!(!f.run(args).status.success(), "{args:?}");
    }
    assert_eq!(previous, f.calls());
}

#[test]
fn closed_vault_suppresses_prompts_and_regular_verification_skips_references() {
    let f = Fixture::new(json!({"schema":1,"integrations":["1password"],
        "references":{"exa":"op://Sample/Example/field","context7":"op://Sample/Reference/field"}}));
    f.fake("op", "if test \"$1\" = whoami; then exit 1; fi; exit 0");
    let out = f.run(&["auth", "verify", "--vault", "--json"]);
    assert!(!out.status.success());
    let states = rows(&out);
    assert_eq!(states.as_array().unwrap().len(), 2);
    assert!(
        states
            .as_array()
            .unwrap()
            .iter()
            .all(|r| r["check"] == "blocked")
    );
    assert_eq!(f.calls().lines().count(), 1);
    assert!(!f.calls().contains("op run"));
    f.fake(
        "op",
        r#"if test "$1" = whoami; then echo '{"account_uuid":"example"}'; else exit 1; fi"#,
    );
    let nonvault = f.run(&["auth", "verify", "--json"]);
    assert!(nonvault.status.success());
    assert_eq!(rows(&nonvault)[1]["check"], "untested");
    assert!(!f.calls().contains("op run"));
    assert!(f.run(&["login", "--all", "--plan"]).status.success());
    assert!(!f.calls().contains("op://"));
}

#[test]
fn verify_batch_uses_one_mcp_probe_and_never_treats_oauth_as_endpoint_health() {
    let f = Fixture::new(json!({"schema":1,"integrations":[],"mcp":["example","other"]}));
    f.fake("codex", r#"printf '%s' '[{"name":"example","enabled":false},{"name":"other","enabled":true,"auth_status":"o_auth","transport":{"type":"streamable_http","url":"https://example.invalid"}}]'"#);
    let out = f.run(&[
        "auth",
        "verify",
        "--json",
        "mcp-example",
        "mcp-other",
        "mcp-example",
    ]);
    let report = rows(&out);
    assert!(!out.status.success());
    assert_eq!(report.as_array().unwrap().len(), 2);
    assert_eq!(report[0]["auth"], "disabled");
    assert_ne!(report[1]["check"], "passed");
    assert_eq!(f.calls(), "codex mcp list --json\n");
}

#[test]
fn selected_machine_fields_cannot_fall_back_to_the_personal_desktop() {
    let f = Fixture::new(
        json!({"schema":1,"machine_vault":"Automations","integrations":[],"references":{"exa":"op://Automations/Example/credential"}}),
    );
    f.fake("op", "echo must-not-run");
    let out = f.run(&["auth", "verify", "--json", "exa"]);
    assert!(!out.status.success());
    assert_eq!(rows(&out)[0]["check"], "blocked");
    assert!(
        !f.run(&["auth", "run", "exa", "--", "/bin/true"])
            .status
            .success()
    );
    assert!(f.calls().is_empty());
}

#[test]
fn invalid_vault_routing_stops_before_provider_access() {
    for (name, other) in [
        ("Private", "Private"),
        ("Team", "Example"),
        ("Automations", "automations"),
        ("Automations", "Automations "),
    ] {
        let f = Fixture::new(json!({
            "schema":1, "integrations":[], "machine_vault":name,
            "references":{"exa": "op://Automations/A/credential",
                          "tavily":format!("op://{other}/B/credential")}
        }));
        f.fake("op", "exit 0");
        assert!(!f.run(&["auth", "verify", "--vault"]).status.success());
        assert!(f.calls().is_empty());
    }
}

#[test]
fn run_requires_a_program_before_accessing_any_provider() {
    let f = Fixture::new(json!({"schema":1,"integrations":[],
        "references":{"exa":"op://Example/Search/credential"}}));
    f.fake("op", "exit 0");
    for invalid in ["", "X=example", "-i", "--"] {
        assert!(
            !f.run(&["auth", "run", "exa", "--", invalid])
                .status
                .success()
        );
    }
    assert!(f.calls().is_empty());
    assert!(
        f.run(&["auth", "run", "exa", "--", "search", "--limit=2"])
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
    let value = rows(&f.run(&["integrations", "--json"]));
    let find = |id: &str| {
        value
            .as_array()
            .unwrap()
            .iter()
            .find(|r| r["id"] == id)
            .cloned()
    };
    let list = find("claude-mcp").unwrap();
    assert_eq!(list["configured"], false);
    assert_eq!(
        list["next"],
        "setup login claude-mcp · 1 to add, 1 to update"
    );
    assert_eq!(find("claude-mcp-notes").unwrap()["configured"], false);
    // The header command covers hub. Calendar was never added and cannot sign in.
    for id in ["claude-mcp-hub", "claude-mcp-calendar", "claude-mcp-absent"] {
        assert!(find(id).is_none(), "{id}");
    }
    assert!(f.calls().is_empty());

    save(json!({"hub":helper,"notes":notes,"tasks":google("tasksmcp")}));
    let verify = |id: &str| {
        let out = f.run(&["auth", "verify", "--json", id]);
        (out.status.success(), rows(&out)[0].clone())
    };
    let status = |text: &str| f.fake("claude", &format!("printf 'notes:\\n  Status: {text}\\n'"));
    assert!(verify("claude-mcp").0);
    status("! Needs authentication");
    let (ok, row) = verify("claude-mcp-notes");
    assert!(!ok && row["auth"] == "signed out");
    status("\\342\\234\\224 Connected");
    assert!(verify("claude-mcp-notes").0);
    // A failed connection is no evidence of a missing sign-in.
    status("\\342\\234\\230 Failed to connect");
    let (ok, row) = verify("claude-mcp-notes");
    assert!(!ok && row["auth"] == "unverified" && row["check"] == "unknown");
    // Google connects anonymous clients. That must not pass as a sign-in.
    status("\\342\\234\\224 Connected");
    let (ok, row) = verify("claude-mcp-tasks");
    assert!(!ok && row["auth"] == "registration");
    // Never offer a sign-in for an address the profile did not select.
    save(json!({"hub":helper,"notes":{"type":"http","url":"https://example.net/mcp"}}));
    let (ok, row) = verify("claude-mcp-notes");
    assert!(!ok && row["auth"] == "review endpoint");

    fs::write(f.path().join(".claude.json"), "{broken").unwrap();
    let (ok, row) = verify("claude-mcp");
    assert!(!ok && row["next"] == "Review the Claude Code settings file");
}

#[test]
fn an_expired_cloud_session_is_not_hidden_by_the_listed_account() {
    let f = Fixture::new(json!({"schema":1,"integrations":["google-cloud"]}));
    let gcloud = |token: &str| {
        format!(
            "case \"$*\" in 'auth list'*) echo user ;; 'auth print-access-token') {token} ;; esac"
        )
    };
    f.fake("gcloud", &gcloud("exit 1"));
    let out = f.run(&["auth", "verify", "--json", "google-cloud"]);
    assert!(!out.status.success());
    assert_eq!(rows(&out)[0]["auth"], "session unverified");
    f.fake("gcloud", &gcloud("echo synthetic-access-token"));
    let out = f.run(&["auth", "verify", "--json", "google-cloud"]);
    assert!(out.status.success());
    assert_eq!(rows(&out)[0]["auth"], "signed in");
    assert!(!String::from_utf8_lossy(&out.stdout).contains("synthetic-access-token"));
}

#[test]
fn interactive_checks_are_independent_of_machine_access() {
    let f = Fixture::new(json!({"schema":1,"integrations":["cloudflare","gitlab"]}));
    f.fake(
        "cf",
        r#"test "$SETUP_NATIVE_AUTH" = 1 || exit 17
printf '{"authenticated":true,"tokenValid":true}'"#,
    );
    f.fake(
        "glab",
        r#"test "$SETUP_NATIVE_AUTH" = 1 || exit 17
printf '{"id":123}'"#,
    );
    let out = f.run(&["auth", "verify", "cloudflare", "gitlab", "--json"]);
    assert!(out.status.success());
    let result = rows(&out);
    let entries = result.as_array().unwrap();
    assert_eq!(entries.len(), 2);
    assert!(entries.iter().all(|r| r["check"] == "passed"));
}

#[test]
fn machine_execution_cannot_fall_back_to_a_personal_reference() {
    let f = Fixture::new(
        json!({"schema":1,"integrations":["gitlab"],"references":{"gitlab-api":"op://Personal/Example/credential"}}),
    );
    f.fake("op", "exit 42");
    let out = f.run(&[
        "auth",
        "run",
        "--machine",
        "gitlab-api",
        "--",
        "glab",
        "api",
        "user",
    ]);
    assert!(!out.status.success());
    assert!(String::from_utf8_lossy(&out.stderr).contains("dedicated machine vault"));
    assert!(f.calls().is_empty());
}
