//! Claude Code owns its MCP list and sign-ins. Compare that list with the
//! generated selection and change it only through `claude mcp`.
use super::{Row, error, executable, home_path, probe, result, valid_id};
use crate::connections::generated;
use serde_json::{Map, Value};
use std::{
    env, fs, io,
    path::{Path, PathBuf},
    process::{Command, Stdio},
};

type Servers = Map<String, Value>;

/// The row for the server list. Each sign-in has its own `claude-mcp-NAME` row.
pub(super) const SERVERS: &str = "claude-mcp";
pub(super) const MISSING: &str = "servers missing";
const UNREADABLE: &str = "Review the Claude Code settings file";
const REGISTRATION: &str = "Use the claude.ai connector or register an OAuth client";

/// GitHub and Google reject automatic OAuth registration. Without a header
/// command or a registered client an entry can never sign in. Adding one to
/// Claude Code would also hide a working claude.ai connector at the same URL.
fn needs_client(entry: &Value) -> bool {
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
struct Plan {
    /// Name, declared entry and the plain URL entry it replaces.
    changes: Vec<(String, Value, Option<Value>)>,
    differs: Vec<(String, &'static str)>,
    skipped: Vec<String>,
}

fn disabled(entry: &Value) -> bool {
    entry["enabled"] == false || entry["disabled"] == true
}

// Only the selected name and a fixed category may appear in the review.
// Never show a URL, helper command, header name or value from a live file.
fn difference(want: &Value, have: &Value) -> &'static str {
    for (field, label) in [
        ("url", "endpoint"),
        ("command", "command"),
        ("headers", "headers"),
        ("headersHelper", "helper"),
        ("oauth", "OAuth"),
    ] {
        if want.get(field) != have.get(field) {
            return label;
        }
    }
    "settings"
}

fn same(a: &Value, b: &Value) -> bool {
    // Claude Code drops empty argument lists and environments when it saves.
    fn filled(value: &Value) -> Value {
        let Some(map) = value.as_object() else {
            return value.clone();
        };
        map.iter()
            .filter(|(k, v)| match k.as_str() {
                "args" => !v.as_array().is_some_and(Vec::is_empty),
                "env" => !v.as_object().is_some_and(Map::is_empty),
                _ => true,
            })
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
                have if disabled(want) || have.is_some_and(disabled) => {
                    plan.differs.push((name.clone(), "disabled"));
                }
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
                Some(have) => plan.differs.push((name.clone(), difference(want, have))),
            }
        }
        plan
    }
    fn done(&self) -> bool {
        self.changes.is_empty() && self.differs.is_empty()
    }
    fn summary(&self) -> String {
        // When nothing can be registered, the login queue never calls
        // explain(). Show the actionable names here instead of a login loop.
        if self.changes.is_empty() && !self.differs.is_empty() {
            let reasons = self
                .differs
                .iter()
                .map(|(name, reason)| format!("{name} ({reason})"))
                .collect::<Vec<_>>()
                .join(", ");
            return format!("Review Claude MCP settings · {reasons}");
        }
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
    fn explain(&self) {
        for (name, _, old) in &self.changes {
            println!("  {} {name}", if old.is_some() { "update" } else { "add" });
        }
        for (name, reason) in &self.differs {
            println!("  review {name} ({reason}) · entry kept");
        }
        if !self.skipped.is_empty() {
            println!(
                "  not added: {}. Use the claude.ai connector or register an OAuth client",
                self.skipped.join(", ")
            );
        }
    }
    /// Apply each change through the client. Put the old entry back on failure.
    fn apply(&self, claude: impl Fn() -> Command) -> bool {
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

fn declared() -> Option<Servers> {
    let root = home_path("")?;
    let value = generated(&root, ".config/setup/desired/claude-mcp.json", false).ok()??;
    let servers = value["mcpServers"].as_object()?.clone();
    servers.keys().all(|name| valid_id(name)).then_some(servers)
}

/// A missing file is a new client. An unreadable one must never look empty.
fn live() -> io::Result<Servers> {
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
fn plan() -> Option<Plan> {
    Some(Plan::new(&declared()?, &live().ok()?))
}

pub(super) fn offline(names: &[String]) -> Vec<Row> {
    let Some(declared) = declared() else {
        return Vec::new();
    };
    let live = live().ok();
    let row = |id: String, name: String, configured, next| Row {
        id,
        name,
        installed: Some(executable("claude")),
        configured,
        auth: "client managed",
        check: "untested",
        next,
        identity: "Claude Code",
    };
    let plan = plan();
    let mut rows = vec![row(
        SERVERS.into(),
        "Claude MCP servers".into(),
        plan.as_ref().map(Plan::done),
        plan.map_or_else(|| UNREADABLE.into(), |plan| plan.summary()),
    )];
    for name in names {
        let Some(entry) = declared.get(name) else {
            continue;
        };
        let current = live.as_ref().and_then(|live| live.get(name));
        // A header command uses a CLI sign-in that already has its own row.
        // Leave out servers that were never added because they cannot sign in.
        let blocked = needs_client(current.unwrap_or(entry));
        if entry["headersHelper"].is_string() || (blocked && current.is_none()) {
            continue;
        }
        rows.push(row(
            format!("{SERVERS}-{name}"),
            format!("Claude MCP · {name}"),
            live.as_ref().map(|_| current.is_some()),
            if blocked {
                REGISTRATION.into()
            } else {
                format!("setup auth login {SERVERS}-{name}")
            },
        ));
    }
    rows
}

pub(super) fn can_login(row: &Row) -> bool {
    row.installed == Some(true)
        && if row.id == SERVERS {
            row.auth == MISSING
        } else {
            row.id.starts_with("claude-mcp-") && row.auth == "signed out"
        }
}

pub(super) fn check(row: &mut Row) {
    let Some(name) = row.id.strip_prefix("claude-mcp-").map(str::to_owned) else {
        let Some(plan) = plan() else {
            row.configured = None;
            (row.auth, row.check, row.next) = ("unreadable", "unknown", UNREADABLE.into());
            return;
        };
        let auth = match (plan.done(), plan.changes.is_empty()) {
            (true, _) => "registered",
            (_, true) => "entries differ",
            _ => MISSING,
        };
        result(row, plan.done(), auth);
        row.configured = Some(plan.done());
        row.next = plan.summary();
        return;
    };
    let live = live().unwrap_or_default();
    let (Some(entry), Some(want)) = (
        live.get(&name),
        declared().and_then(|d| d.get(&name).cloned()),
    ) else {
        row.configured = Some(false);
        (row.auth, row.check) = ("missing", "unavailable");
        row.next = format!("setup login {SERVERS}");
        return;
    };
    row.configured = Some(true);
    if disabled(entry) || disabled(&want) {
        (row.auth, row.check, row.next) = (
            "disabled",
            "blocked",
            "Keep this connection disabled".into(),
        );
    } else if needs_client(entry) {
        // Google answers anonymous clients, so a connection proves nothing.
        (row.auth, row.check, row.next) = ("registration", "unknown", REGISTRATION.into());
    } else if !same(entry, &want) {
        (row.auth, row.check) = ("review endpoint", "unknown");
        row.next = "Compare this entry with the generated one before signing in".into();
    } else {
        let (auth, state) = status(&name);
        (row.auth, row.check) = (auth, state);
        row.next = match state {
            "passed" => "No action needed".into(),
            "failed" => format!("setup auth login {}", row.id),
            _ => "Check the network and the server, then verify again".into(),
        };
    }
}

pub(super) fn explain() {
    if let Some(plan) = plan() {
        plan.explain();
    }
}
pub(super) fn register() -> io::Result<()> {
    let plan = plan().ok_or_else(|| error(UNREADABLE))?;
    plan.apply(command);
    Ok(())
}

fn command() -> Command {
    let mut cmd = Command::new("claude");
    // A project can define a server with the same name. Inspect the user's own.
    cmd.current_dir(env::temp_dir());
    cmd
}

pub(super) fn login(name: &str, over_ssh: bool) -> Command {
    let mut cmd = command();
    cmd.args(["mcp", "login", name]);
    let screen = |name| env::var_os(name).is_some_and(|value| !value.is_empty());
    // A persistent terminal on a Linux host can outlive its SSH variables.
    let headless = cfg!(target_os = "linux") && !screen("DISPLAY") && !screen("WAYLAND_DISPLAY");
    if over_ssh || headless {
        cmd.arg("--no-browser");
    }
    cmd
}

/// The client's own connection result for one server.
fn status(name: &str) -> (&'static str, &'static str) {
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
        ("unverified", "unknown")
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
        assert!(!plan.changes.is_empty() && !plan.done());
    }

    #[test]
    fn review_only_plan_identifies_the_fields_without_echoing_credentials() {
        let wanted = map(json!({
            "one": {"url": HUB, "headersHelper": "generated"},
            "two": {"url": HUB, "headersHelper": "generated"},
            "three": {"url": HUB},
            "four": {"url": HUB, "headersHelper": "generated"}
        }));
        let live = map(json!({
            "one": {"url": HUB, "headersHelper": "PRIVATE-helper"},
            "two": {"url": HUB, "headers": {"PRIVATE-key": "PRIVATE-value"}},
            "three": {"url": "https://private.example.org"},
            "four": {"url": HUB, "enabled": false},
            "PRIVATE-unselected": {"url": HUB}
        }));
        let plan = Plan::new(&wanted, &live);
        assert!(plan.changes.is_empty() && !plan.done());
        let message = plan.summary();
        for expected in [
            "one (helper)",
            "two (headers)",
            "three (endpoint)",
            "four (disabled)",
        ] {
            assert!(message.contains(expected), "{message}");
        }
        for private in ["setup login", "PRIVATE", "generated", "https://"] {
            assert!(!message.contains(private), "{message}");
        }
        assert!(plan.apply(|| panic!("a review cannot change Claude settings")));
    }

    #[test]
    fn disabled_and_empty_access_controls_stay_out_of_automatic_repair() {
        let wanted = map(json!({
            "paused": {"url": HUB, "disabled": true, "headersHelper": "generated"},
            "local": {"type": "stdio", "command": "sample", "args": [], "env": {}},
            "custom": {"url": HUB, "headersHelper": "generated"}
        }));
        let live = map(json!({
            "local": {"type":"stdio", "command":"sample"},
            "custom": {"url": HUB, "headersHelper": "generated", "oauth": {}}
        }));
        let plan = Plan::new(&wanted, &live);
        assert!(plan.changes.is_empty());
        assert!(plan.summary().contains("paused (disabled)"));
        assert!(plan.summary().contains("custom (OAuth)"));
        assert!(!plan.summary().contains("local"));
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
        assert_eq!(plan.differs, [("notes".to_owned(), "headers")]);
        for custom in [
            json!({"type": "http", "url": HUB, "headers": {"Authorization": "sample"}}),
            json!({"type": "http", "url": "https://example.org/other"}),
            json!({"type": "http"}),
        ] {
            let plan = Plan::new(&declared(), &map(json!({"hub": custom})));
            assert!(plan.differs.iter().any(|(name, _)| name == "hub"));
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
