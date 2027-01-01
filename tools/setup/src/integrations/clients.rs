//! Harnesses can have their own sign-in, a selected model provider, or both.
//! Keep metadata checks separate from native sign-in and never parse a token file.
use super::Row;
use std::{env, process::Command};

fn guidance(id: &str) -> &'static str {
    match id {
        "harness-vscode" => "Check Accounts in VS Code and the active extension's own account",
        "harness-cursor" => "Open the Grok Build editor with grok-build and check its own account",
        "harness-antigravity" => "Check the signed-in profile in Antigravity IDE",
        "harness-zed" => "Review Zed's account and the selected model provider",
        "harness-gemini-cli" => "Check /auth in Gemini CLI where supported",
        "harness-pi-coding-agent" => "Choose a provider with /login in Pi",
        "harness-copilot" => "Check the active account in Copilot CLI",
        "harness-kimi" => "Verify the active provider in Kimi Code",
        "harness-devin" => "Check devin auth status locally in a private terminal",
        "harness-opencode" => "Check the selected model's provider in OpenCode",
        "harness-grok-build" => "Check grok models in a private terminal",
        "harness-antigravity-cli" => "Check agy login --status in a private terminal",
        _ => "Verify sign-in in the client",
    }
}

pub(super) fn offline() -> Vec<Row> {
    crate::harness::auth_clients()
        .into_iter()
        // Codex and Claude have first-class identity checks in the main queue.
        .filter(|(key, _, _)| !matches!(key.as_str(), "codex" | "claude-code"))
        .map(|(key, installed, configured)| {
            let id = format!("harness-{key}");
            let next = if installed {
                guidance(&id)
            } else {
                "Install the selected client and check PATH"
            };
            Row {
                id,
                name: format!("Harness · {}", crate::harness::client_label(&key)),
                installed: Some(installed),
                configured,
                auth: "unknown",
                check: "untested",
                next: next.into(),
                identity: "Harness",
            }
        })
        .collect()
}

// Fixed executables and arguments only. Never launch a shared alias such as
// "agent", an editor, a model prompt or an arbitrary provider from a manifest.
fn command(exe: &str, args: &[&str]) -> Command {
    let mut cmd = Command::new(exe);
    cmd.args(args)
        .env("NO_COLOR", "1")
        .env_remove("DEBUG")
        .env_remove("GH_DEBUG")
        .current_dir("/");
    // A provider's own account is the subject of this check. Inherited API
    // keys and vault references are a separate route, never a login fallback.
    for (_, _, key) in super::API_KEYS {
        cmd.env_remove(key);
    }
    for (key, value) in env::vars_os() {
        if value.as_encoded_bytes().starts_with(b"op://") {
            cmd.env_remove(key);
        }
    }
    for key in [
        "COPILOT_GITHUB_TOKEN",
        "GH_TOKEN",
        "GITHUB_TOKEN",
        "CURSOR_API_KEY",
        "CURSOR_AUTH_TOKEN",
        "XAI_API_KEY",
        "DEVIN_API_KEY",
        "KIMI_API_KEY",
        "OP_CONNECT_HOST",
        "OP_CONNECT_TOKEN",
        "OP_SERVICE_ACCOUNT_TOKEN",
    ] {
        cmd.env_remove(key);
    }
    cmd
}

fn native_login(id: &str, ssh: bool) -> Option<Command> {
    Some(match id {
        "harness-antigravity-cli" if ssh => command("agy", &["login", "--no-browser"]),
        "harness-antigravity-cli" => command("agy", &["login"]),
        "harness-copilot" if ssh => command("copilot", &["login", "--device-code"]),
        "harness-copilot" => command("copilot", &["login"]),
        "harness-grok-build" if ssh => command("grok", &["login", "--device-auth"]),
        "harness-grok-build" => command("grok", &["login"]),
        "harness-devin" => command("devin", &["auth", "login", "--process-model", "in-process"]),
        "harness-kimi" => command("kimi", &["login"]),
        "harness-opencode" => command("opencode", &["auth", "login", "--standalone"]),
        _ => return None,
    })
}

pub(super) fn login(id: &str) -> Option<Command> {
    let ssh = ["SSH_CONNECTION", "SSH_TTY", "SSH_CLIENT"]
        .iter()
        .any(|k| env::var_os(k).is_some_and(|s| !s.is_empty()));
    native_login(id, ssh)
}

pub(super) fn supports_login(id: &str) -> bool {
    login(id).is_some()
}

#[derive(Debug, PartialEq)]
enum Evidence {
    SignedIn,
    SignedOut,
    StoredConnections,
    Unknown,
}

// Called only after a successful status command. A nonzero exit can also
// mean a locked keyring or a network problem. Do not force sign-in for it.
fn evidence(id: &str, bytes: &[u8]) -> Evidence {
    use Evidence::*;
    let json = || serde_json::from_slice::<serde_json::Value>(bytes).ok();
    match id {
        "harness-antigravity-cli" => SignedIn, // agy login --status defines exit 0.
        "harness-grok-build" => {
            let Ok(text) = std::str::from_utf8(bytes) else {
                return Unknown;
            };
            match text.lines().next() {
                Some("You are logged in with grok.com." | "You are logged in with cursor.com.") => {
                    SignedIn
                }
                Some("You are not authenticated.") => SignedOut,
                _ => Unknown,
            }
        }
        "harness-opencode" => {
            let Some(serde_json::Value::Array(integrations)) = json() else {
                return Unknown;
            };
            if integrations.is_empty() {
                SignedOut
            } else if integrations.iter().any(|i| {
                i["connections"]
                    .as_array()
                    .is_some_and(|rows| rows.iter().any(|r| r["type"] == "credential"))
            }) {
                StoredConnections
            } else {
                Unknown
            }
        }
        _ => Unknown,
    }
}

fn status_command(id: &str) -> Option<Command> {
    Some(match id {
        "harness-antigravity-cli" => command("agy", &["login", "--status"]),
        "harness-grok-build" => command("grok", &["models"]),
        "harness-opencode" => command(
            "opencode",
            &["auth", "list", "--format", "json", "--standalone"],
        ),
        _ => return None,
    })
}

pub(super) fn check(row: &mut Row) {
    check_with(row, super::probe)
}

fn check_with(row: &mut Row, run: impl FnOnce(Command) -> std::io::Result<Vec<u8>>) {
    if row.installed != Some(true) {
        row.auth = "unavailable";
        row.check = "unavailable";
        return;
    }
    let state = status_command(&row.id)
        .and_then(|cmd| run(cmd).ok())
        .map(|out| evidence(&row.id, &out))
        .unwrap_or(Evidence::Unknown);
    (row.auth, row.check, row.next) = match state {
        Evidence::SignedIn => (
            "signed in",
            "passed",
            "Client reports sign-in. Verify model access separately.".into(),
        ),
        Evidence::SignedOut => (
            "signed out",
            "failed",
            format!("setup auth login {}", row.id),
        ),
        Evidence::StoredConnections => ("connections saved", "unknown", guidance(&row.id).into()),
        Evidence::Unknown => ("unverified", "unknown", guidance(&row.id).into()),
    };
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn metadata_is_not_authentication() {
        let rows = offline();
        assert_eq!(rows.len(), 12);
        for row in rows {
            assert!(row.id.starts_with("harness-"));
            assert!(!matches!(
                row.id.as_str(),
                "harness-claude-code" | "harness-codex" | "harness-cursor-cli"
            ));
            assert_eq!(row.check, "untested");
        }
    }

    #[test]
    fn failures_and_native_output_stay_private() {
        let mut row = offline()
            .into_iter()
            .find(|r| r.id == "harness-grok-build")
            .unwrap();
        row.installed = Some(false);
        check_with(&mut row, |_| panic!("missing binary must not start"));
        assert_eq!(row.check, "unavailable");
        row.installed = Some(true);
        check_with(&mut row, |cmd| {
            assert_eq!(cmd.get_program(), "grok");
            assert_eq!(cmd.get_args().collect::<Vec<_>>(), ["models"]);
            assert!(
                cmd.get_envs()
                    .any(|(k, v)| k == "OP_SERVICE_ACCOUNT_TOKEN" && v.is_none())
            );
            Ok(b"You are logged in with grok.com.\nwithheld".to_vec())
        });
        assert_eq!(row.check, "passed");
        assert!(!serde_json::to_string(&row).unwrap().contains("withheld"));
        check_with(&mut row, |_| {
            Err(std::io::Error::other("sensitive diagnostic"))
        });
        assert_eq!(row.check, "unknown");
        assert!(!serde_json::to_string(&row).unwrap().contains("sensitive"));
        row.id = "harness-vscode".into();
        check_with(&mut row, |_| {
            panic!("manual sign-in must not launch editor")
        });
        assert_eq!(row.check, "unknown");
    }

    #[test]
    fn native_login_is_allowlisted_and_headless_aware() {
        for id in [
            "harness-cursor",
            "harness-cursor-cli",
            "harness-vscode",
            "harness-unknown",
            "cursor-cli",
            "harness-agy/../login",
            "harness-copilot;rm",
        ] {
            assert!(!supports_login(id));
            assert!(status_command(id).is_none());
        }
        for (name, flag) in [
            ("harness-antigravity-cli", "--no-browser"),
            ("harness-copilot", "--device-code"),
            ("harness-grok-build", "--device-auth"),
        ] {
            for remote in [false, true] {
                assert_eq!(
                    native_login(name, remote)
                        .unwrap()
                        .get_args()
                        .any(|a| a == flag),
                    remote
                );
            }
        }
        let c = native_login("harness-grok-build", false).unwrap();
        assert_eq!(c.get_program(), "grok");
        assert_eq!(c.get_args().collect::<Vec<_>>(), ["login"]);
        assert!(
            c.get_envs()
                .any(|(key, val)| key == "XAI_API_KEY" && val.is_none())
        );
    }

    #[test]
    fn only_unambiguous_assertions_establish_sign_in() {
        use Evidence::*;
        // Grok 2.0.31 also exits successfully when it has no user session.
        assert_eq!(
            evidence("harness-grok-build", b"You are logged in with grok.com."),
            SignedIn
        );
        assert_eq!(
            evidence(
                "harness-grok-build",
                b"You are logged in with cursor.com.\r\n\r\nDefault model: default"
            ),
            SignedIn
        );
        for unexpected in [
            "",
            "You are logged in with cursor.com",
            "You are logged in with cursor.com.example.",
            "You are logged in with cursor.com. (expired)",
            "Error: You are logged in with cursor.com.",
            "Warning\nYou are logged in with cursor.com.",
            " You are logged in with cursor.com.",
            "You are using XAI_API_KEY.",
            "Default model: default",
            "You are logged in with an unknown service.",
        ] {
            assert_eq!(
                evidence("harness-grok-build", unexpected.as_bytes()),
                Unknown
            );
        }
        assert_eq!(
            evidence("harness-grok-build", b"You are not authenticated."),
            SignedOut
        );
        assert_eq!(
            evidence(
                "harness-grok-build",
                b"Error\nYou are logged in with grok.com."
            ),
            Unknown
        );
        assert_eq!(
            evidence(
                "harness-opencode",
                br#"[{"connections":[{"type":"credential"}]}]"#
            ),
            StoredConnections
        );
        assert_eq!(
            evidence(
                "harness-opencode",
                br#"[{"connections":[{"type":"environment"}]}]"#
            ),
            Unknown
        );
    }
}
