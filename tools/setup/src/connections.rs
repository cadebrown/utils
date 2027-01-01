//! Redacted MCP comparison with separate single-entry adoption commands.
use clap::Args;
use rustix::fs::{Mode, OFlags, openat};
use serde::Serialize;
use serde_json::{Map, Value};
use std::{
    collections::BTreeMap,
    env, fs,
    io::{self, Read, Write},
    path::{Path, PathBuf},
};

mod edit;

#[derive(Args)]
pub struct Options {
    #[command(subcommand)]
    action: Option<edit::Action>,
    /// Candidate home tree containing .config/agents and .config/setup/desired (read-only)
    #[arg(long, global = true)]
    from: Option<PathBuf>,
    /// Inspect a different home (read-only)
    #[arg(long, global = true)]
    home: Option<PathBuf>,
    /// Emit a versioned JSON report
    #[arg(long, global = true)]
    json: bool,
}

struct Route {
    name: &'static str,
    preview: &'static str,
    target: &'static str,
    key: &'static str,
    toml: bool,
}
const ROUTES: &[Route] = &[
    Route {
        name: "codex",
        preview: "codex.toml",
        target: ".codex/config.toml",
        key: "mcp_servers",
        toml: true,
    },
    Route {
        name: "claude-code",
        preview: "claude-mcp.json",
        target: "claude --mcp-config",
        key: "mcpServers",
        toml: false,
    },
    Route {
        name: "cursor",
        preview: "cursor-mcp.json",
        target: ".cursor/mcp.json",
        key: "mcpServers",
        toml: false,
    },
    Route {
        name: "cursor-cli",
        preview: "cursor-mcp.json",
        target: ".cursor/mcp.json",
        key: "mcpServers",
        toml: false,
    },
    Route {
        name: "opencode",
        preview: "opencode-mcp.json",
        target: ".config/opencode/opencode.json",
        key: "mcp",
        toml: false,
    },
    Route {
        name: "pi-coding-agent",
        preview: "pi-mcp.json",
        target: ".pi/agent/mcp.json",
        key: "mcpServers",
        toml: false,
    },
    Route {
        name: "vscode",
        preview: "vscode-mcp.json",
        target: "MCP: Open User Configuration",
        key: "servers",
        toml: false,
    },
    Route {
        name: "copilot",
        preview: "copilot-mcp.json",
        target: ".copilot/mcp-config.json",
        key: "mcpServers",
        toml: false,
    },
    Route {
        name: "gemini-cli",
        preview: "gemini-mcp.json",
        target: ".gemini/settings.json",
        key: "mcpServers",
        toml: false,
    },
    Route {
        name: "antigravity",
        preview: "antigravity-mcp.json",
        target: ".gemini/config/mcp_config.json",
        key: "mcpServers",
        toml: false,
    },
    Route {
        name: "antigravity-cli",
        preview: "antigravity-mcp.json",
        target: ".gemini/config/mcp_config.json",
        key: "mcpServers",
        toml: false,
    },
    Route {
        name: "zed",
        preview: "zed-mcp.json",
        target: ".config/zed/settings.json",
        key: "context_servers",
        toml: false,
    },
    Route {
        name: "kimi",
        preview: "kimi-mcp.json",
        target: ".kimi-code/mcp.json",
        key: "mcpServers",
        toml: false,
    },
    Route {
        name: "devin",
        preview: "devin-mcp.json",
        target: ".config/devin/mcp_config.json",
        key: "mcpServers",
        toml: false,
    },
    Route {
        name: "grok-build",
        preview: "grok-mcp.toml",
        target: ".grok/config.toml",
        key: "mcp_servers",
        toml: true,
    },
];

// Refuse symlinks at every component, special files and oversized input. The
// paths supplied here are fixed constants, never paths read from the manifest.
fn read(root: &Path, relative: &str) -> Result<Option<String>, ()> {
    let mut directory = fs::File::open(root).map_err(|_| ())?;
    let mut parts = Path::new(relative).components().peekable();
    let f = loop {
        let Some(std::path::Component::Normal(part)) = parts.next() else {
            return Err(());
        };
        let last = parts.peek().is_none();
        let flags = OFlags::RDONLY
            | OFlags::NOFOLLOW
            | OFlags::CLOEXEC
            | OFlags::NONBLOCK
            | if last {
                OFlags::empty()
            } else {
                OFlags::DIRECTORY
            };
        let fd = match openat(&directory, part, flags, Mode::empty()) {
            Ok(fd) => fd,
            Err(rustix::io::Errno::NOENT) => return Ok(None),
            Err(_) => return Err(()),
        };
        let file = fs::File::from(fd);
        if last {
            break file;
        }
        directory = file;
    };
    if !f.metadata().map_err(|_| ())?.is_file() {
        return Err(());
    }
    let mut s = String::new();
    f.take(1024 * 1024 + 1)
        .read_to_string(&mut s)
        .map_err(|_| ())?;
    if s.len() > 1024 * 1024 {
        return Err(());
    }
    Ok(Some(s))
}
fn parse(text: &str, is_toml: bool) -> Result<Value, ()> {
    if is_toml {
        let v: toml::Table = text.parse().map_err(|_| ())?;
        serde_json::to_value(v).map_err(|_| ())
    } else {
        let v: Value = serde_json::from_str(text).map_err(|_| ())?;
        if !crate::merge::all_members_retained(text, &v) {
            return Err(());
        }
        Ok(v)
    }
}
fn load(root: &Path, path: &str, is_toml: bool) -> Result<Option<Value>, ()> {
    read(root, path)?.map(|s| parse(&s, is_toml)).transpose()
}
// Home Manager places read-only previews behind store symlinks. Live application
// settings still use the no-follow reader above. Re-open a resolved store target
// relative to its root so no later substitution can redirect the read.
pub(crate) fn generated(root: &Path, relative: &str, toml: bool) -> Result<Option<Value>, ()> {
    let file = root.join(relative);
    if file.is_symlink() {
        let target = file.canonicalize().map_err(|_| ())?;
        let store = Path::new("/nix/store");
        let name = target
            .strip_prefix(store)
            .map_err(|_| ())?
            .to_str()
            .ok_or(())?;
        load(store, name, toml)
    } else {
        load(root, relative, toml)
    }
}
fn records<'a>(value: &'a Value, route: &Route) -> Result<&'a Map<String, Value>, ()> {
    let object = value.as_object().ok_or(())?;
    let Some(value) = object.get(route.key) else {
        return Ok(empty());
    };
    let map = value.as_object().ok_or(())?;
    if route.name == "opencode" && map.contains_key("servers") {
        if map.len() != 1 {
            return Err(());
        }
        // A v1 server named "servers" is ambiguous with the v2 container.
        let inner = map["servers"].as_object().ok_or(())?;
        if inner.contains_key("type") || inner.contains_key("command") || inner.contains_key("url")
        {
            return Err(());
        }
        return Ok(inner);
    }
    Ok(map)
}
fn empty() -> &'static Map<String, Value> {
    static EMPTY: std::sync::OnceLock<Map<String, Value>> = std::sync::OnceLock::new();
    EMPTY.get_or_init(Map::new)
}
fn contains(declared: &Value, current: &Value) -> bool {
    match (declared, current) {
        (Value::Object(a), Value::Object(b)) => a
            .iter()
            .all(|(k, v)| b.get(k).is_some_and(|c| contains(v, c))),
        _ => declared == current,
    }
}
fn extra(declared: &Value, current: &Value) -> bool {
    match (declared, current) {
        (Value::Object(a), Value::Object(b)) => {
            b.iter().any(|(k, v)| a.get(k).is_none_or(|d| extra(d, v)))
        }
        _ => false,
    }
}
fn transport(v: &Value) -> Option<&'static str> {
    let o = v.as_object()?;
    let local = o.contains_key("command");
    let remote = ["url", "httpUrl", "serverUrl"]
        .iter()
        .any(|k| o.contains_key(*k));
    match (local, remote) {
        (true, false) => Some("local"),
        (false, true) => Some("remote"),
        _ => None,
    }
}
#[derive(Serialize, Default)]
#[serde(rename_all = "camelCase")]
struct Row {
    status: &'static str,
    declared: usize,
    matched: usize,
    missing: usize,
    changed: usize,
    transport_changed: usize,
    extra_fields: usize,
    current_only: usize,
    omitted: usize,
}
fn compare(
    desired: &Map<String, Value>,
    live: &Map<String, Value>,
    row: &mut Row,
) -> Result<(), ()> {
    for (name, d) in desired {
        if !d.is_object() || transport(d).is_none() {
            return Err(());
        }
        match live.get(name) {
            None => row.missing += 1,
            Some(c) => {
                if !c.is_object() {
                    return Err(());
                }
                if transport(d) != transport(c) {
                    row.transport_changed += 1;
                }
                if contains(d, c) {
                    row.matched += 1;
                } else {
                    row.changed += 1;
                }
                if extra(d, c) {
                    row.extra_fields += 1;
                }
            }
        }
    }
    row.current_only = live.keys().filter(|k| !desired.contains_key(*k)).count();
    Ok(())
}
fn home(p: Option<PathBuf>) -> io::Result<PathBuf> {
    p.or_else(|| env::var_os("HOME").map(PathBuf::from))
        .filter(|p| p.is_dir())
        .and_then(|p| p.canonicalize().ok())
        .ok_or_else(|| io::Error::other("A readable home directory is required"))
}

// A caller's environment describes the active home only. Inspect a separate
// --home as a self-contained fixture, including when --from supplies the plan.
fn redirected(route: &Route, live: &Path) -> bool {
    let (variable, default) = match route.name {
        "kimi" => ("KIMI_CODE_HOME", ".kimi-code"),
        "pi-coding-agent" => ("PI_CODING_AGENT_DIR", ".pi/agent"),
        _ if route.target.starts_with(".config/") => ("XDG_CONFIG_HOME", ".config"),
        _ => return false,
    };
    let Some(location) = env::var_os(variable).filter(|v| !v.is_empty()) else {
        return false;
    };
    let Some(active) = env::var_os("HOME").map(PathBuf::from) else {
        return false;
    };
    active.canonicalize().as_deref().ok() == Some(live)
        && Path::new(&location) != active.join(default)
        && Path::new(&location) != live.join(default)
}

fn manifest(root: &Path) -> io::Result<Map<String, Value>> {
    generated(root, ".config/agents/clients.json", false)
        .ok()
        .flatten()
        .and_then(|v| v.as_object().cloned())
        .ok_or_else(|| io::Error::other("Cannot read a valid client manifest"))
}

fn declaration<'a>(
    route: &Route,
    entry: &'a Value,
) -> Result<(String, &'a Map<String, Value>), ()> {
    let expected = format!(".config/setup/desired/{}", route.preview);
    if entry.get("mcp").and_then(Value::as_str) != Some(&expected)
        || entry.get("target").and_then(Value::as_str) != Some(route.target)
    {
        return Err(());
    }
    let omitted = entry.get("omitted").and_then(Value::as_object).ok_or(())?;
    Ok((expected, omitted))
}

pub fn run(options: Options) -> io::Result<bool> {
    if let Some(action) = options.action {
        return edit::run(action, options.home, options.from, options.json);
    }
    let live = home(options.home)?;
    let candidate = match options.from {
        Some(p) => home(Some(p))?,
        None => live.clone(),
    };
    let manifest = manifest(&candidate)?;
    let mut rows = BTreeMap::new();
    let mut ok = true;
    if manifest.keys().any(|k| !ROUTES.iter().any(|r| r.name == k)) {
        ok = false;
    }
    for route in ROUTES {
        let Some(entry) = manifest.get(route.name) else {
            continue;
        };
        let mut row = Row::default();
        let result = (|| -> Result<(), ()> {
            let (expected, omitted) = declaration(route, entry)?;
            row.omitted = omitted.len();
            let candidate = generated(&candidate, &expected, route.toml)?.ok_or(())?;
            if route.name != "codex" && candidate.get(route.key).is_none() {
                return Err(());
            }
            let desired = records(&candidate, route)?;
            row.declared = desired.len();
            // Validate even routes whose current destination cannot be inferred.
            for d in desired.values() {
                if !d.is_object() || transport(d).is_none() {
                    return Err(());
                }
            }
            if route.name == "codex" {
                row.status = "three-way-diff";
                return Ok(());
            }
            if route.name == "claude-code" {
                row.status = "explicit-file";
                return Ok(());
            }
            if route.name == "vscode" {
                row.status = "manual-profile";
                return Ok(());
            }
            if redirected(route, &live) {
                row.status = "non-default-location";
                return Ok(());
            }
            let current = load(&live, route.target, route.toml)?;
            let current_records = match &current {
                Some(v) => records(v, route)?,
                None => empty(),
            };
            if route.name == "opencode" {
                if read(&live, ".config/opencode/opencode.jsonc")?.is_some() {
                    row.status = "manual-jsonc";
                    return Ok(());
                }
                let nested = |v: &Value| {
                    v.get("mcp")
                        .and_then(Value::as_object)
                        .is_some_and(|m| m.contains_key("servers"))
                };
                if current
                    .as_ref()
                    .is_some_and(|v| v.get(route.key).is_some() && nested(v) != nested(&candidate))
                {
                    return Err(());
                }
            }
            if route.name == "pi-coding-agent" {
                for map in [desired, current_records] {
                    let mut names = std::collections::BTreeSet::new();
                    if map.keys().any(|n| !names.insert(n.replace('-', "_"))) {
                        return Err(());
                    }
                }
                // An alias with a different spelling is not an exact match.
                if desired.keys().any(|a| {
                    current_records
                        .keys()
                        .any(|b| a != b && a.replace('-', "_") == b.replace('-', "_"))
                }) {
                    return Err(());
                }
            }
            compare(desired, current_records, &mut row)?;
            row.status = if row.missing
                + row.changed
                + row.transport_changed
                + row.extra_fields
                + row.current_only
                + row.omitted
                == 0
            {
                "match"
            } else {
                "review"
            };
            Ok(())
        })();
        if result.is_err() {
            row.status = "unsupported-or-unreadable";
        }
        if row.status != "match" || row.omitted > 0 {
            ok = false;
        }
        rows.insert(route.name, row);
    }
    if rows.is_empty() {
        ok = false;
    }
    if options.json {
        crate::output_json(
            &serde_json::json!({"schemaVersion":1,"unknownClients":manifest.keys().filter(|k| !ROUTES.iter().any(|r| r.name == *k)).count(),"clients":rows}),
        )?;
    } else {
        let mut out = io::stdout().lock();
        for (name, row) in &rows {
            writeln!(
                out,
                "{name}: {} · {} declared, {} matched, {} missing, {} changed, {} transport changes, {} entries with extra fields, {} current-only, {} omitted",
                row.status,
                row.declared,
                row.matched,
                row.missing,
                row.changed,
                row.transport_changed,
                row.extra_fields,
                row.current_only,
                row.omitted
            )?;
        }
        if manifest.keys().any(|k| !ROUTES.iter().any(|r| r.name == k)) {
            writeln!(out, "Unknown clients require review.")?;
        }
        writeln!(
            out,
            "Read-only comparison. Client activity and effective profiles were not checked."
        )?;
    }
    Ok(ok)
}
