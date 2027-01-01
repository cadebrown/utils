//! Inspect Codex's registration metadata without connecting to any MCP server.
//! Only fixed status strings leave this module. Client output can include headers.
use super::{Row, probe};
use serde_json::Value;
use std::process::Command;

const ENDPOINTS: &str = include_str!("../../../../integrations/mcp-endpoints.json");
const LOGIN: &str = "sign in";

pub(super) fn can_login(row: &Row) -> bool {
    matches!(row.id.as_str(), "mcp-cloudflare" | "mcp-huggingface")
        && row.installed == Some(true)
        && row.configured == Some(true)
        && row.check == "unknown"
        && row.auth == LOGIN
}

pub(super) fn inspect(items: &mut [Row]) {
    inspect_with(items, probe);
}

fn inspect_with(items: &mut [Row], run: impl FnOnce(Command) -> std::io::Result<Vec<u8>>) {
    let records = items
        .iter()
        .any(|r| r.id.starts_with("mcp-") && r.installed == Some(true))
        .then(|| {
            let mut cmd = Command::new("codex");
            cmd.args(["mcp", "list", "--json"]);
            run(cmd)
                .ok()
                .and_then(|bytes| serde_json::from_slice(&bytes).ok())
        })
        .flatten();
    classify(items, records.as_ref());
}

fn classify(items: &mut [Row], response: Option<&Value>) {
    let endpoints: Value = serde_json::from_str(ENDPOINTS).expect("checked MCP catalog");
    for row in items.iter_mut().filter(|r| r.id.starts_with("mcp-")) {
        // A new probe replaces all previous evidence, including login eligibility.
        row.configured = None;
        row.check = "unavailable";
        if row.installed != Some(true) {
            row.auth = "no client";
            row.next = "Install Codex to inspect this connection".into();
            continue;
        }
        let Some(servers) = response.and_then(Value::as_array) else {
            row.auth = "unknown";
            row.check = "unknown";
            row.next = "Check the Codex profile and retry the inventory".into();
            continue;
        };
        let name = &row.id[4..];
        let mut matches = servers.iter().filter(|item| item["name"] == name);
        let Some(server) = matches.next() else {
            row.configured = Some(false);
            row.auth = "missing";
            row.next = "Review the missing route with setup agents connections".into();
            continue;
        };
        if matches.next().is_some() || !server["enabled"].is_boolean() {
            row.auth = "ambiguous";
            row.next = "Resolve conflicting or incomplete Codex entries".into();
            continue;
        }
        if server["enabled"] != true || !server["disabled_reason"].is_null() {
            row.configured = Some(false);
            row.auth = "disabled";
            row.next = "Leave this connection disabled pending review".into();
            continue;
        }
        row.configured = Some(true);
        row.check = "unknown";
        let (auth, next) = route(name, server, &endpoints);
        row.auth = auth;
        row.next = next.into();
    }
}

fn route(name: &str, server: &Value, endpoints: &Value) -> (&'static str, &'static str) {
    let transport = &server["transport"];
    match transport["type"].as_str() {
        Some("stdio") => return ("local process", "Check the local server's own sign-in"),
        Some("streamable_http") => {}
        _ => return ("unknown", "Check the Codex transport before signing in"),
    }
    // Fail closed on unfamiliar connection options. An explicit credential
    // source takes precedence over the client's generic OAuth status.
    let external = transport.as_object().is_none_or(|t| {
        t.iter().any(|(key, value)| match key.as_str() {
            "type" | "url" => false,
            "http_headers_helper_env_vars" => {
                !value.is_null() && !value.as_array().is_some_and(Vec::is_empty)
            }
            "bearer_token_env_var" => !value.is_null() && server["auth_status"] != "bearer_token",
            "http_headers_helper" | "env_http_headers" | "http_headers" => !value.is_null(),
            _ => true,
        })
    });
    if external {
        return (
            "external helper",
            "Verify the configured authentication source in Codex",
        );
    }
    let Some(url) = transport["url"].as_str() else {
        return ("unknown", "Review the missing MCP endpoint");
    };
    match server["auth_status"].as_str() {
        Some("o_auth" | "oauth") => (
            "OAuth recorded",
            "Confirm access with a permitted read in Codex",
        ),
        Some("bearer_token") => (
            "bearer route",
            "Confirm bearer access with a permitted read in Codex",
        ),
        Some("unsupported") => ("unsupported", "Use the provider's supported sign-in method"),
        Some("not_logged_in") => match name {
            "cloudflare" if url == endpoints["cloudflare"]["api"] => {
                (LOGIN, "Use Codex OAuth for the Cloudflare API")
            }
            "huggingface" if url == "https://huggingface.co/mcp?login" => {
                (LOGIN, "Use Codex OAuth for Hugging Face")
            }
            "huggingface" if url == "https://huggingface.co/mcp" => (
                "optional",
                "Use hf for private access or review the provider's login endpoint",
            ),
            // Codex's automatic client registration cannot enroll these providers.
            // https://docs.cloud.google.com/mcp/authenticate-mcp
            // https://github.com/github/github-mcp-server/issues/2344
            "github" if url == "https://api.githubcopilot.com/mcp/" => (
                "registration",
                "Check gh first. Direct MCP access requires a registered client",
            ),
            _ if name
                .strip_prefix("google-")
                .is_some_and(|key| endpoints["google"][key] == url) =>
            {
                (
                    "registration",
                    "Check gwscli first. Workspace MCP needs an AI-agent OAuth client",
                )
            }
            _ if endpoints["googleCloud"][name] == url => (
                "registration",
                "Check the Cloud project, scopes and registered OAuth client",
            ),
            _ => (
                "review endpoint",
                "Verify the provider and its OAuth support before signing in",
            ),
        },
        _ => (
            "unknown",
            "Check the server's authorization status in Codex",
        ),
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    fn row(name: &str) -> Row {
        Row {
            id: format!("mcp-{name}"),
            name: name.into(),
            installed: Some(true),
            configured: None,
            auth: "client managed",
            check: "untested",
            next: String::new(),
            identity: "Codex",
        }
    }

    fn server() -> Value {
        json!({
            "name":"cloudflare", "enabled":true, "disabled_reason":null,
            "transport":{
                "url":"https://mcp.cloudflare.com/mcp", "type":"streamable_http",
                "http_headers_helper_env_vars":[], "http_headers":null,
                "http_headers_helper":null,"env_http_headers":null,"bearer_token_env_var":null
            },
            "auth_status":"not_logged_in"
        })
    }

    #[test]
    fn one_bounded_probe_for_all_selected_routes() {
        let mut rows = [row("cloudflare"), row("missing"), row("ignore")];
        rows[2].id = "codex".into();
        inspect_with(&mut rows, |cmd| {
            assert_eq!(cmd.get_program(), "codex");
            assert!(cmd.get_args().eq(["mcp", "list", "--json"]));
            Ok(json!([server()]).to_string().into_bytes())
        });
        assert!(can_login(&rows[0]));
        assert_eq!(rows[1].auth, "missing");
        assert_eq!(rows[2].check, "untested");
        rows[0].installed = Some(false);
        inspect_with(&mut rows[..1], |_| panic!("no installed client"));
        assert_eq!(rows[0].check, "unavailable");
        assert!(!can_login(&rows[0]));
    }

    #[test]
    fn status_and_endpoint_proof_are_distinct() {
        let mut entry = server();
        let mut r = row("cloudflare");
        for (state, expected) in [
            ("o_auth", "OAuth recorded"),
            ("oauth", "OAuth recorded"),
            ("bearer_token", "bearer route"),
            ("unsupported", "unsupported"),
            ("unknown-value", "unknown"),
        ] {
            entry["auth_status"] = json!(state);
            classify(std::slice::from_mut(&mut r), Some(&json!([entry])));
            assert_eq!(r.configured, Some(true));
            assert_eq!(r.auth, expected);
            assert_eq!(r.check, "unknown");
            assert!(!can_login(&r));
        }
        entry["auth_status"] = json!("bearer_token");
        entry["transport"]["bearer_token_env_var"] = json!("SAMPLE_NAME");
        classify(std::slice::from_mut(&mut r), Some(&json!([entry])));
        assert_eq!(r.auth, "bearer route");
        assert!(!can_login(&r));
        assert!(!serde_json::to_string(&r).unwrap().contains("SAMPLE_NAME"));
    }

    #[test]
    fn only_unmodified_reviewed_oauth_routes_allow_interactive_login() {
        let mut r = row("cloudflare");
        for (key, value) in [
            ("http_headers", json!({"example": "private-fixture"})),
            ("env_http_headers", json!({})),
            ("http_headers_helper", json!("private-fixture")),
            ("http_headers_helper_env_vars", json!(["private-fixture"])),
            ("bearer_token_env_var", json!("private-fixture")),
            ("custom_scheme", json!("private-fixture")),
            ("url", json!("https://example.invalid/private-fixture")),
            ("type", json!("stdio")),
        ] {
            let mut entry = server();
            entry["transport"][key] = value;
            classify(std::slice::from_mut(&mut r), Some(&json!([entry])));
            assert!(!can_login(&r));
            assert!(
                !serde_json::to_string(&r)
                    .unwrap()
                    .contains("private-fixture")
            );
        }
        for (name, url, expected) in [
            (
                "google-drive",
                "https://drivemcp.googleapis.com/mcp/v1",
                "registration",
            ),
            (
                "bigquery",
                "https://bigquery.googleapis.com/mcp",
                "registration",
            ),
            (
                "github",
                "https://api.githubcopilot.com/mcp/",
                "registration",
            ),
            ("huggingface", "https://huggingface.co/mcp", "optional"),
            ("huggingface", "https://huggingface.co/mcp?login", LOGIN),
            (
                "another",
                "https://mcp.cloudflare.com/mcp",
                "review endpoint",
            ),
        ] {
            let mut entry = server();
            entry["transport"]["url"] = json!(url);
            entry["name"] = json!(name);
            let mut r = row(name);
            classify(std::slice::from_mut(&mut r), Some(&json!([entry])));
            assert_eq!(r.auth, expected);
            assert_eq!(can_login(&r), expected == LOGIN);
        }
    }

    #[test]
    fn disabled_ambiguous_and_failed_snapshots_revoke_login_eligibility() {
        let mut disabled = server();
        disabled["enabled"] = json!(false);
        let mut r = row("cloudflare");
        for response in [
            Some(json!([disabled])),
            Some(json!([server(), server()])),
            Some(json!({"enabled":true})),
            Some(json!([{"name":"cloudflare","enabled":"true"}])),
            None,
        ] {
            classify(std::slice::from_mut(&mut r), Some(&json!([server()])));
            assert!(can_login(&r));
            classify(std::slice::from_mut(&mut r), response.as_ref());
            assert!(!can_login(&r));
            assert_ne!(r.check, "passed");
        }
    }
}
