//! Claude Code owns its MCP list and sign-ins. Compare that list with the
//! generated selection and change it only through `claude mcp`.
use super::{error, home_path, probe, valid_id};
use crate::connections::generated;
use serde_json::{Map, Value};
use std::{
    env, fs, io,
    path::{Path, PathBuf},
    process::{Command, Stdio},
};

type Servers = Map<String, Value>;

/// GitHub and Google reject automatic OAuth registration. Without a header
/// command or a registered client an entry can never sign in. Adding one to
/// Claude Code would also hide a working claude.ai connector at the same URL.
pub(super) fn needs_client(entry: &Value) -> bool {
    let host = entry["url"]
        .as_str()
        .and_then(|url| url.strip_prefix("https://"))
        .and_then(|url| url.split(['/', ':']).next())
        .unwrap_or_default();
    (host == "api.githubcopilot.com" || host.ends_with(".googleapis.com"))
        && ["headersHelper", "headers", "oauth"]
            .iter()
            .all(|key| entry[*key].is_null())
}

#[derive(Default)]
pub(super) struct Plan {
    /// Name, declared entry and the plain URL entry it replaces.
    changes: Vec<(String, Value, Option<Value>)>,
    differs: Vec<String>,
    skipped: Vec<String>,
}

fn same(a: &Value, b: &Value) -> bool {
    // Claude Code drops empty argument lists and environments when it saves.
    fn filled(value: &Value) -> Value {
        let Some(map) = value.as_object() else {
            return value.clone();
        };
        let empty = |v: &Value| {
            v.as_array().is_some_and(Vec::is_empty) || v.as_object().is_some_and(Map::is_empty)
        };
        map.iter()
            .filter(|(_, v)| !empty(v))
            .map(|(k, v)| (k.clone(), v.clone()))
            .collect()
    }
    filled(a) == filled(b)
}

impl Plan {
    fn new(declared: &Servers, live: &Servers) -> Self {
        let mut plan = Self::default();
        for (name, want) in declared {
            match live.get(name) {
                None if needs_client(want) => plan.skipped.push(name.clone()),
                None => plan.changes.push((name.clone(), want.clone(), None)),
                Some(have) if same(want, have) => (),
                // Only the header command is new. Nothing chosen by hand is lost.
                Some(have)
                    if want["headersHelper"].is_string()
                        && have.as_object().is_some_and(|have| {
                            have.iter().all(|(key, value)| {
                                ["type", "url"].contains(&key.as_str()) && want[key] == *value
                            }) && have.contains_key("url")
                        }) =>
                {
                    plan.changes
                        .push((name.clone(), want.clone(), Some(have.clone())));
                }
                Some(_) => plan.differs.push(name.clone()),
            }
        }
        plan
    }
    pub(super) fn done(&self) -> bool {
        self.changes.is_empty() && self.differs.is_empty()
    }
    pub(super) fn pending(&self) -> bool {
        !self.changes.is_empty()
    }
    pub(super) fn summary(&self) -> String {
        let mut parts = Vec::new();
        let added = self.changes.iter().filter(|c| c.2.is_none()).count();
        for (count, label) in [
            (added, "to add"),
            (self.changes.len() - added, "to update"),
            (self.differs.len(), "to review"),
        ] {
            if count > 0 {
                parts.push(format!("{count} {label}"));
            }
        }
        if parts.is_empty() {
            "No action needed".into()
        } else {
            format!("setup login claude-mcp · {}", parts.join(", "))
        }
    }
    pub(super) fn explain(&self) {
        for (name, _, old) in &self.changes {
            println!("  {} {name}", if old.is_some() { "update" } else { "add" });
        }
        for name in &self.differs {
            println!("  review {name}: the current entry has different settings and was kept");
        }
        if !self.skipped.is_empty() {
            println!(
                "  not added: {}. Use the claude.ai connector or register an OAuth client",
                self.skipped.join(", ")
            );
        }
    }
    /// Apply each change through the client. Put the old entry back on failure.
    pub(super) fn apply(&self, claude: impl Fn() -> Command) -> bool {
        let run = |args: &[&str]| {
            claude()
                .arg("mcp")
                .args(args)
                .stdin(Stdio::null())
                .stdout(Stdio::null())
                .status()
                .is_ok_and(|s| s.success())
        };
        let add = |name: &str, entry: &Value| {
            run(&["add-json", "--scope", "user", name, &entry.to_string()])
        };
        let mut ok = true;
        for (name, want, old) in &self.changes {
            if old.is_some() && !run(&["remove", "--scope", "user", name]) {
                eprintln!("{name}: unchanged, Claude Code refused to replace it");
                ok = false;
                continue;
            }
            if !add(name, want) {
                ok = false;
                let kept = old.as_ref().is_some_and(|old| add(name, old));
                eprintln!(
                    "{name}: not added{}",
                    if kept {
                        ", previous entry restored"
                    } else {
                        ""
                    }
                );
            }
        }
        ok
    }
}

pub(super) fn declared() -> Option<Servers> {
    let root = home_path("")?;
    let value = generated(&root, ".config/setup/desired/claude-mcp.json", false).ok()??;
    let servers = value["mcpServers"].as_object()?.clone();
    servers.keys().all(|name| valid_id(name)).then_some(servers)
}

/// A missing file is a new client. An unreadable one must never look empty.
pub(super) fn live() -> io::Result<Servers> {
    let path = env::var_os("CLAUDE_CONFIG_DIR")
        .filter(|dir| !dir.is_empty())
        .map(|dir| PathBuf::from(dir).join(".claude.json"))
        .or_else(|| home_path(".claude.json"))
        .ok_or_else(|| error("Set HOME"))?;
    read(&path)
}
fn read(path: &Path) -> io::Result<Servers> {
    let meta = match path.metadata() {
        Err(e) if e.kind() == io::ErrorKind::NotFound => return Ok(Map::new()),
        other => other?,
    };
    if !meta.is_file() || meta.len() > 64 * 1024 * 1024 {
        return Err(error("Expected a regular Claude Code settings file"));
    }
    let value: Value = serde_json::from_slice(&fs::read(path)?)
        .map_err(|_| error("Cannot read the Claude Code settings file"))?;
    match &value["mcpServers"] {
        Value::Null if value.is_object() => Ok(Map::new()),
        Value::Object(servers) => Ok(servers.clone()),
        _ => Err(error(
            "Unexpected MCP list in the Claude Code settings file",
        )),
    }
}
pub(super) fn plan(declared: &Servers) -> io::Result<Plan> {
    Ok(Plan::new(declared, &live()?))
}

pub(super) fn command() -> Command {
    let mut cmd = Command::new("claude");
    // A project can define a server with the same name. Inspect the user's own.
    cmd.current_dir(env::temp_dir());
    cmd
}

/// The client's own connection result for one server.
pub(super) fn status(name: &str) -> (&'static str, &'static str) {
    let mut cmd = command();
    cmd.args(["mcp", "get", name]);
    let out = probe(cmd).unwrap_or_default();
    let text = String::from_utf8_lossy(&out);
    let line = text
        .lines()
        .find_map(|line| line.trim().strip_prefix("Status:"))
        .unwrap_or_default();
    if line.contains("Needs authentication") {
        ("signed out", "failed")
    } else if line.ends_with(" Connected") {
        ("connected", "passed")
    } else {
        ("check failed", "failed")
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;
    use std::os::unix::fs::PermissionsExt;

    const HUB: &str = "https://api.githubcopilot.com/mcp/";

    fn map(value: Value) -> Servers {
        value.as_object().unwrap().clone()
    }
    fn declared() -> Servers {
        map(json!({
            "hub": {"type": "http", "url": HUB, "headersHelper": "sample-header"},
            "local": {"type": "stdio", "command": "sample", "args": [], "env": {}},
            "mail": {"type": "http", "url": "https://mail.googleapis.com/mcp/v1"},
            "notes": {"type": "http", "url": "https://example.org/mcp"},
        }))
    }
    fn names(plan: &Plan) -> Vec<(&str, bool)> {
        plan.changes
            .iter()
            .map(|(name, _, old)| (name.as_str(), old.is_some()))
            .collect()
    }

    #[test]
    fn a_new_client_gets_every_server_that_can_sign_in() {
        let plan = Plan::new(&declared(), &Map::new());
        assert_eq!(
            names(&plan),
            [("hub", false), ("local", false), ("notes", false)]
        );
        // A dead entry would hide the claude.ai connector for the same service.
        assert_eq!(plan.skipped, ["mail"]);
        assert!(plan.pending() && !plan.done());
    }

    #[test]
    fn a_plain_url_gains_the_header_command_and_custom_entries_stay() {
        let live = map(json!({
            "hub": {"type": "http", "url": HUB},
            "local": {"type": "stdio", "command": "sample"},
            "mail": {"type": "http", "url": "https://mail.googleapis.com/mcp/v1"},
            "notes": {"type": "http", "url": "https://example.org/mcp", "headers": {"X-Team": "a"}},
            "mine": {"type": "http", "url": "https://example.org/mine"},
        }));
        let plan = Plan::new(&declared(), &live);
        assert_eq!(names(&plan), [("hub", true)]);
        assert_eq!(plan.differs, ["notes"]);
        for custom in [
            json!({"type": "http", "url": HUB, "headers": {"Authorization": "sample"}}),
            json!({"type": "http", "url": "https://example.org/other"}),
            json!({"type": "http"}),
        ] {
            let plan = Plan::new(&declared(), &map(json!({"hub": custom})));
            assert!(plan.differs.contains(&"hub".to_owned()));
        }
        assert!(Plan::new(&live, &live).done());
    }

    #[test]
    fn only_providers_without_registration_need_a_client() {
        let entry = |url: &str| json!({"type": "http", "url": url});
        assert!(needs_client(&entry(HUB)));
        assert!(needs_client(&entry("https://run.googleapis.com/mcp")));
        assert!(!needs_client(&entry(
            "https://googleapis.com.example.org/mcp"
        )));
        assert!(!needs_client(&entry(
            "https://example.org/run.googleapis.com"
        )));
        assert!(!needs_client(&json!({"command": "sample"})));
        assert!(!needs_client(
            &json!({"url": "https://run.googleapis.com/mcp", "oauth": {"clientId": "sample"}})
        ));
    }

    #[test]
    fn unreadable_settings_never_look_like_a_new_client() {
        let temp = tempfile::tempdir().unwrap();
        let file = temp.path().join("settings.json");
        assert!(read(&file).unwrap().is_empty());
        for bad in ["{", "[]", r#"{"mcpServers":[]}"#] {
            fs::write(&file, bad).unwrap();
            assert!(read(&file).is_err(), "{bad}");
        }
        fs::write(&file, r#"{"other":1}"#).unwrap();
        assert!(read(&file).unwrap().is_empty());
        assert!(read(temp.path()).is_err());
    }

    #[test]
    fn a_failed_update_restores_the_previous_entry() {
        let temp = tempfile::tempdir().unwrap();
        let client = temp.path().join("claude");
        let calls = temp.path().join("calls");
        // Refuse only the entry that carries a header command.
        let body = format!(
            "#!/bin/sh\necho \"$*\" >> '{}'\ncase \"$*\" in *headersHelper*) exit 1 ;; esac\n",
            calls.display()
        );
        fs::write(&client, body).unwrap();
        fs::set_permissions(&client, fs::Permissions::from_mode(0o755)).unwrap();
        let live = map(json!({"hub": {"type": "http", "url": HUB}}));
        let plan = Plan::new(&declared(), &live);
        assert!(!plan.apply(|| Command::new(&client)));
        let log = fs::read_to_string(calls).unwrap();
        let lines: Vec<_> = log.lines().collect();
        assert_eq!(lines[0], "mcp remove --scope user hub");
        assert!(lines[1].contains("headersHelper"));
        assert!(lines[2].starts_with("mcp add-json --scope user hub ") && lines[2].contains(HUB));
        assert!(!lines[2].contains("headersHelper"));
        // The remaining servers are still added.
        assert!(lines[3].contains(" local ") && lines[4].contains(" notes "));
    }
}
