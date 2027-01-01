//! Local evidence only. Never start a client or emit a path, command line or config value.
use crate::merge::all_members_retained;
use rustix::fs::{Access, OFlags, access};
use serde::{Deserialize, Serialize};
use serde_json::Value;
use std::{
    collections::{BTreeMap, BTreeSet},
    env, fs,
    io::{self, Read, Write},
    os::unix::fs::{MetadataExt, OpenOptionsExt},
    path::{Component, Path, PathBuf},
};

const REGISTRY: &str = include_str!("../../../harnesses/registry.json");
const FILE_LIMIT: u64 = 1 << 20;
const ENTRY_LIMIT: usize = 500;
type Probe<T> = Result<T, &'static str>;

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct Client {
    command: String,
    #[serde(default)]
    aliases: Vec<String>,
    #[serde(default)]
    alternatives: Vec<String>,
    config: Option<PathBuf>,
    #[serde(default)]
    alternate_configs: Vec<PathBuf>,
    mcp_config: Option<PathBuf>,
    plugin_file: Option<PathBuf>,
    plugin_format: Option<Format>,
    #[serde(default)]
    plugin_sources: Vec<Source>,
}

#[derive(Deserialize)]
struct Source {
    path: PathBuf,
    format: Format,
}

#[derive(Clone, Copy, Deserialize, Serialize, Ord, PartialOrd, Eq, PartialEq)]
#[serde(rename_all = "kebab-case")]
enum Format {
    CodexSettings,
    ClaudeEnabled,
    EditorExtensions,
    OpencodeSettings,
    PiPackages,
    KimiInstalled,
    LocalExtensions,
    LocalManifests,
    GeminiExtensions,
    ZedExtensions,
    CopilotMarketplaces,
}

impl Format {
    fn label(self) -> &'static str {
        match self {
            Self::CodexSettings | Self::ClaudeEnabled => "user settings",
            Self::EditorExtensions => "extension index",
            Self::OpencodeSettings => "plugin declaration",
            Self::PiPackages => "package declaration",
            Self::KimiInstalled => "installation record",
            Self::LocalExtensions => "local extension",
            Self::LocalManifests => "local manifest",
            Self::GeminiExtensions => "extension manifest",
            Self::ZedExtensions => "extension directory",
            Self::CopilotMarketplaces => "marketplace directory",
        }
    }
}

#[derive(Serialize, Ord, PartialOrd, Eq, PartialEq)]
struct Entry {
    id: String,
    source: Format,
    enabled: Option<bool>,
}

#[derive(Serialize)]
struct ScanError {
    source: Format,
    reason: &'static str,
}

#[derive(Serialize)]
struct Plugins {
    status: &'static str,
    count: usize,
    withheld: usize,
    #[serde(skip_serializing_if = "Vec::is_empty")]
    errors: Vec<ScanError>,
    #[serde(skip_serializing_if = "Option::is_none")]
    entries: Option<Vec<Entry>>,
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
struct Observation {
    command: String,
    command_present: bool,
    aliases: BTreeMap<String, &'static str>,
    shadowed: Vec<String>,
    config: &'static str,
    mcp_config: &'static str,
    plugins: Plugins,
}

fn identifier(s: &str) -> bool {
    !s.is_empty()
        && s.len() <= 160
        && !s.starts_with('.')
        && s.bytes()
            .all(|b| b.is_ascii_alphanumeric() || b"_.-@".contains(&b))
}

fn registry(text: &str) -> Probe<BTreeMap<String, Client>> {
    let json: Value = serde_json::from_str(text).map_err(|_| "Invalid registry JSON")?;
    if !all_members_retained(text, &json) {
        return Err("Duplicate registry keys");
    }
    let mut clients: BTreeMap<String, Client> =
        serde_json::from_value(json).map_err(|_| "Invalid registry shape or plugin format")?;
    if clients.is_empty() || clients.len() > ENTRY_LIMIT {
        return Err("Expected 1 to 500 registry entries");
    }
    for (name, c) in &mut clients {
        if !identifier(name)
            || !identifier(&c.command)
            || !c
                .aliases
                .iter()
                .chain(&c.alternatives)
                .all(|a| identifier(a))
        {
            return Err("Invalid registry name or command");
        }
        match (c.plugin_file.take(), c.plugin_format) {
            (Some(path), Some(format)) => c.plugin_sources.insert(0, Source { path, format }),
            (None, None) => {}
            _ => return Err("Specify both pluginFile and pluginFormat"),
        }
        for path in c
            .config
            .iter()
            .chain(&c.alternate_configs)
            .chain(&c.mcp_config)
            .chain(c.plugin_sources.iter().map(|s| &s.path))
        {
            if path.as_os_str().is_empty()
                || !path.components().all(|p| matches!(p, Component::Normal(_)))
            {
                return Err("Registry paths must be relative to home");
            }
        }
    }
    Ok(clients)
}

// PATH can contain repeated directories, hard links and symlinks to one installation.
fn executables(command: &str, dirs: &[PathBuf]) -> Vec<(u64, u64)> {
    let mut found = Vec::new();
    for dir in dirs {
        let path = dir.join(command);
        if let Ok(meta) = path.metadata()
            && meta.is_file()
            && access(&path, Access::EXEC_OK).is_ok()
        {
            let id = (meta.dev(), meta.ino());
            if !found.contains(&id) {
                found.push(id);
            }
        }
    }
    found
}

fn resolve(home: &Path, relative: &Path) -> Probe<Option<PathBuf>> {
    let path = home.join(relative);
    match path.canonicalize() {
        Ok(target) if target.starts_with(home) => Ok(Some(target)),
        Ok(_) => Err("outside home"),
        Err(e) if e.kind() == io::ErrorKind::NotFound && !path.is_symlink() => Ok(None),
        Err(_) => Err("unreadable path"),
    }
}

fn presence<'a>(home: &Path, paths: impl Iterator<Item = &'a PathBuf>) -> &'static str {
    let mut state = "unlisted";
    for path in paths {
        match resolve(home, path) {
            Ok(Some(p)) if p.is_file() => state = "present",
            Ok(None) if state == "unlisted" => state = "absent",
            Ok(None) => (),
            _ => return "unreadable",
        }
    }
    state
}

/// The auth view needs command and config metadata, never plugin or account contents.
pub(crate) fn auth_clients() -> Vec<(String, bool, Option<bool>)> {
    let home = env::var_os("HOME").and_then(|h| PathBuf::from(h).canonicalize().ok());
    let path = env::var_os("PATH").unwrap_or_default();
    let dirs: Vec<_> = env::split_paths(&path)
        .filter(|p| p.is_absolute())
        .collect();
    registry(REGISTRY)
        .expect("invalid built-in harness registry")
        .into_iter()
        .map(|(name, c)| {
            let installed = std::iter::once(&c.command)
                .chain(&c.alternatives)
                .any(|command| !executables(command, &dirs).is_empty());
            let configured = home.as_deref().and_then(|home| {
                match presence(home, c.config.iter().chain(&c.alternate_configs)) {
                    "present" => Some(true),
                    "absent" => Some(false),
                    _ => None,
                }
            });
            (name, installed, configured)
        })
        .collect()
}

fn read_text(path: &Path) -> Probe<String> {
    // Preflight special files and use nonblocking I/O in case of replacement.
    if !path.is_file() {
        return Err("expected regular file");
    }
    let file = fs::OpenOptions::new()
        .read(true)
        .custom_flags((OFlags::NONBLOCK | OFlags::NOFOLLOW).bits() as i32)
        .open(path)
        .map_err(|_| "unreadable file")?;
    let mut text = String::new();
    file.take(FILE_LIMIT + 1)
        .read_to_string(&mut text)
        .map_err(|_| "unreadable text")?;
    if text.len() as u64 > FILE_LIMIT {
        return Err("file exceeds 1 MiB");
    }
    Ok(text)
}

// OpenCode permits line and block comments and trailing commas. Replace them
// with spaces outside strings, leaving escapes and quoted URLs intact.
fn strip_jsonc(text: &str) -> Probe<String> {
    let mut b = text.as_bytes().to_vec();
    let mut i = 0;
    let mut comma = None;
    let mut after_value = false;
    while i < b.len() {
        match b[i] {
            b'"' => {
                comma = None;
                after_value = true;
                i += 1;
                while i < b.len() && b[i] != b'"' {
                    if b[i] == b'\\' {
                        i += 1;
                    }
                    i += 1;
                }
            }
            b'/' if b.get(i + 1) == Some(&b'/') => {
                while i < b.len() && !matches!(b[i], b'\r' | b'\n') {
                    b[i] = b' ';
                    i += 1;
                }
                continue;
            }
            b'/' if b.get(i + 1) == Some(&b'*') => {
                let end = b[i + 2..]
                    .windows(2)
                    .position(|w| w == b"*/")
                    .ok_or("unterminated comment")?
                    + i
                    + 4;
                b[i..end].fill(b' ');
                i = end;
                continue;
            }
            b',' => {
                comma = after_value.then_some(i);
                after_value = false;
            }
            b']' | b'}' => {
                after_value = true;
                if let Some(index) = comma.take() {
                    b[index] = b' ';
                }
            }
            byte if byte.is_ascii_whitespace() => (),
            byte => {
                after_value = !matches!(byte, b'[' | b'{' | b':');
                comma = None;
            }
        }
        i += 1;
    }
    String::from_utf8(b).map_err(|_| "invalid text")
}

#[derive(Default)]
struct Inventory {
    entries: BTreeSet<Entry>,
    withheld: usize,
    visited: usize,
}

impl Inventory {
    fn add(&mut self, id: &str, source: Format, enabled: Option<bool>) -> Probe<()> {
        self.visit()?;
        let scoped = id
            .strip_prefix('@')
            .and_then(|s| s.split_once('/'))
            .is_some_and(|(scope, name)| identifier(scope) && identifier(name));
        if identifier(id)
            || (id.len() <= 160
                && scoped
                && matches!(source, Format::PiPackages | Format::OpencodeSettings))
        {
            self.entries.insert(Entry {
                id: id.to_owned(),
                source,
                enabled,
            });
        } else {
            self.withheld += 1;
        }
        Ok(())
    }

    fn visit(&mut self) -> Probe<()> {
        self.visited += 1;
        if self.visited > ENTRY_LIMIT {
            Err("inventory exceeds 500 entries")
        } else {
            Ok(())
        }
    }

    fn file(&mut self, path: &Path, format: Format) -> Probe<()> {
        let mut text = read_text(path)?;
        if format == Format::CodexSettings {
            let config = text.parse::<toml::Table>().map_err(|_| "invalid TOML")?;
            if let Some(plugins) = config.get("plugins") {
                for (id, value) in plugins.as_table().ok_or("invalid plugin table")? {
                    let settings = value.as_table().ok_or("invalid plugin settings")?;
                    let enabled = settings
                        .get("enabled")
                        .map(|v| v.as_bool().ok_or("invalid enabled flag"))
                        .transpose()?;
                    self.add(id, format, enabled)?;
                }
            }
            return Ok(());
        }
        if format == Format::OpencodeSettings {
            text = strip_jsonc(&text)?;
        }
        let data: Value = serde_json::from_str(&text).map_err(|_| "invalid JSON")?;
        if !all_members_retained(&text, &data) {
            return Err("duplicate keys");
        }
        if format == Format::EditorExtensions {
            for item in data.as_array().ok_or("invalid extension index")? {
                let id = item
                    .pointer("/identifier/id")
                    .and_then(Value::as_str)
                    .ok_or("invalid extension entry")?;
                self.add(id, format, None)?;
            }
            return Ok(());
        }
        let config = data.as_object().ok_or("expected settings object")?;
        if format == Format::KimiInstalled {
            if config.get("version").and_then(Value::as_u64) != Some(1) {
                return Err("unsupported installation record version");
            }
            for item in config
                .get("plugins")
                .and_then(Value::as_array)
                .ok_or("invalid plugin records")?
            {
                let id = item
                    .get("id")
                    .and_then(Value::as_str)
                    .ok_or("invalid plugin ID")?;
                let enabled = item
                    .get("enabled")
                    .and_then(Value::as_bool)
                    .ok_or("invalid enabled flag")?;
                self.add(id, format, Some(enabled))?;
            }
            return Ok(());
        }
        if format == Format::ClaudeEnabled {
            if let Some(plugins) = config.get("enabledPlugins") {
                for (id, flag) in plugins.as_object().ok_or("invalid plugin map")? {
                    self.add(
                        id,
                        format,
                        Some(flag.as_bool().ok_or("invalid enabled flag")?),
                    )?;
                }
            }
            return Ok(());
        }
        let pi = format == Format::PiPackages;
        let keys = if pi {
            ["packages", "extensions"]
        } else {
            ["plugin", "plugins"]
        };
        for key in keys {
            if let Some(value) = config.get(key) {
                for item in value.as_array().ok_or("invalid package list")? {
                    let spec = item
                        .as_str()
                        .or_else(|| {
                            item.get(if pi { "source" } else { "package" })
                                .and_then(Value::as_str)
                        })
                        .or_else(|| (!pi).then(|| item.get(0).and_then(Value::as_str)).flatten())
                        .ok_or("invalid package entry")?;
                    // Pi also accepts local paths and Git URLs. Never echo those, even bare filenames.
                    let package = if pi {
                        spec.strip_prefix("npm:").unwrap_or("")
                    } else {
                        spec
                    };
                    self.add(package, format, None)?;
                }
            }
        }
        Ok(())
    }

    fn directory(&mut self, path: &Path, format: Format, marketplace: Option<&str>) -> Probe<()> {
        let listing = fs::read_dir(path).map_err(|_| "unreadable plugin directory")?;
        for entry in listing {
            let entry = entry.map_err(|_| "unreadable directory entry")?;
            let kind = entry.file_type().map_err(|_| "unreadable entry type")?;
            let path = entry.path();
            let leaf = entry.file_name();
            let name = leaf.to_str().unwrap_or("");
            if kind.is_symlink() {
                self.visit()?;
                self.withheld += 1;
                continue;
            }
            if format == Format::CopilotMarketplaces && marketplace.is_none() && kind.is_dir() {
                self.visit()?;
                self.directory(&path, format, Some(name))?;
                continue;
            }
            let markers: &[&str] = match format {
                Format::GeminiExtensions => &["gemini-extension.json"],
                Format::LocalExtensions => &["index.ts", "index.js", "package.json"],
                Format::LocalManifests => &[
                    "plugin.json",
                    ".cursor-plugin/plugin.json",
                    ".antigravity-plugin/plugin.json",
                    ".claude-plugin/plugin.json",
                    ".grok-plugin/plugin.json",
                ],
                _ => &[],
            };
            if format == Format::LocalExtensions
                && kind.is_file()
                && matches!(path.extension().and_then(|s| s.to_str()), Some("ts" | "js"))
            {
                self.add(name, format, None)?;
            } else if kind.is_dir()
                && (markers.is_empty() || markers.iter().any(|m| path.join(m).is_file()))
            {
                match marketplace {
                    // A direct source ID may encode a local path or a repository URL.
                    Some("_direct") => self.add("", format, None)?,
                    Some(market) if identifier(market) => {
                        self.add(&format!("{name}@{market}"), format, None)?
                    }
                    Some(_) => self.add("", format, None)?,
                    None => self.add(name, format, None)?,
                }
            } else {
                self.visit()?;
            }
        }
        Ok(())
    }

    fn scan(&mut self, home: &Path, source: &Source) -> Probe<bool> {
        let Some(path) = resolve(home, &source.path)? else {
            return Ok(false);
        };
        match source.format {
            Format::CodexSettings
            | Format::ClaudeEnabled
            | Format::EditorExtensions
            | Format::OpencodeSettings
            | Format::KimiInstalled
            | Format::PiPackages => self.file(&path, source.format)?,
            other => self.directory(&path, other, None)?,
        }
        Ok(true)
    }
}

fn plugins(home: &Path, sources: &[Source], show: bool) -> Plugins {
    let mut inventory = Inventory::default();
    let mut errors = Vec::new();
    let mut status = if sources.is_empty() {
        "unsupported"
    } else {
        "absent"
    };
    for source in sources {
        // Discard partial records from a failed input while preserving independent sources.
        let mut batch = Inventory {
            visited: inventory.visited,
            ..Default::default()
        };
        match batch.scan(home, source) {
            Ok(true) => {
                status = "present";
                inventory.entries.append(&mut batch.entries);
                inventory.withheld += batch.withheld;
            }
            Ok(false) => (),
            Err(reason) => errors.push(ScanError {
                source: source.format,
                reason,
            }),
        }
        inventory.visited = batch.visited;
        if inventory.visited > ENTRY_LIMIT {
            break;
        }
    }
    if !errors.is_empty() {
        status = "unreadable";
    }
    Plugins {
        status,
        count: inventory.entries.len(),
        withheld: inventory.withheld,
        errors,
        entries: show.then(|| inventory.entries.into_iter().collect()),
    }
}

fn observe(home: &Path, dirs: &[PathBuf], client: Client, show: bool) -> Observation {
    // A distribution may intentionally rename the executable. Unlike a
    // shared alias these names identify just one client.
    let mut command = client.command;
    let mut primary = executables(&command, dirs);
    let mut other = client.aliases;
    for name in client.alternatives {
        let found = executables(&name, dirs);
        if primary.is_empty() && !found.is_empty() {
            primary = found;
            command = name;
        } else if !found.is_empty() {
            other.push(name);
        }
    }
    let mut aliases = BTreeMap::new();
    let mut shadowed = Vec::new();
    if primary.len() > 1 {
        shadowed.push(command.clone());
    }
    for name in other {
        let found = executables(&name, dirs);
        if found.len() > 1 {
            shadowed.push(name.clone());
        }
        let status = match (primary.first(), found.first()) {
            (_, None) => "absent",
            (None, Some(_)) => "unverified",
            (Some(a), Some(b)) if a == b => "same",
            _ => "different",
        };
        aliases.insert(name, status);
    }
    Observation {
        command,
        command_present: !primary.is_empty(),
        aliases,
        shadowed,
        config: presence(home, client.config.iter().chain(&client.alternate_configs)),
        mcp_config: presence(home, client.mcp_config.iter()),
        plugins: plugins(home, &client.plugin_sources, show),
    }
}

impl Observation {
    // A single agent link can legitimately belong to either terminal.
    // Keep the raw identity comparison in JSON for callers auditing PATH.
    fn shared_owner(&self, alias: &str, rows: &BTreeMap<String, Self>) -> Option<&'static str> {
        if alias != "agent" || !self.shadowed.is_empty() {
            return None;
        }
        let (peer, program) = match self.command.as_str() {
            "cursor-agent" => ("grok-build", "grok"),
            "grok" => ("cursor-cli", "cursor-agent"),
            _ => return None,
        };
        let other = rows.get(peer)?;
        (other.command == program
            && other.shadowed.is_empty()
            && other.aliases.get(alias) == Some(&"same"))
        .then_some(program)
    }

    fn ok(&self, rows: &BTreeMap<String, Self>) -> bool {
        self.config != "unreadable"
            && self.mcp_config != "unreadable"
            && self.plugins.errors.is_empty()
            && self.shadowed.is_empty()
            && self.aliases.iter().all(|(alias, status)| {
                *status != "different" || self.shared_owner(alias, rows).is_some()
            })
    }
}

// Keep stable identifiers for saved settings, plugin policies and JSON clients.
pub(crate) fn client_label(id: &str) -> &str {
    match id {
        "cursor" => "Grok Build editor",
        "cursor-cli" => "Grok Build legacy CLI",
        "grok-build" => "Grok Build terminal",
        other => other,
    }
}

fn print_report(rows: &BTreeMap<String, Observation>) -> io::Result<()> {
    let mut out = io::stdout().lock();
    writeln!(
        out,
        "{:<21} {:<15} {:<10} {:<11} {:<11} PLUGINS",
        "HARNESS", "COMMAND", "ON PATH", "CONFIG", "MCP FILE"
    )?;
    for (name, row) in rows {
        let p = &row.plugins;
        let status = if p.status == "present" {
            p.count.to_string()
        } else {
            p.status.to_owned()
        };
        writeln!(
            out,
            "{:<21} {:<15} {:<10} {:<11} {:<11} {status}",
            client_label(name),
            row.command,
            if row.command_present { "yes" } else { "no" },
            row.config,
            row.mcp_config
        )?;
        for (alias, target) in &row.aliases {
            if *target == "different"
                && let Some(owner) = row.shared_owner(alias, rows)
            {
                writeln!(out, "  shared {alias} · owned by {owner}")?;
            } else if *target != "absent" {
                writeln!(out, "  alias {alias} · {target} executable")?;
            }
        }
        for cmd in &row.shadowed {
            writeln!(out, "  check {cmd} · multiple executables on PATH")?;
        }
        for error in &p.errors {
            writeln!(out, "  check {} · {}", error.source.label(), error.reason)?;
        }
        if p.withheld > 0 {
            writeln!(out, "  {} entries withheld", p.withheld)?;
        }
        if let Some(entries) = &p.entries {
            for item in entries {
                let flag = match item.enabled {
                    Some(true) => "enabled in settings",
                    Some(false) => "disabled in settings",
                    None => "listed",
                };
                writeln!(out, "  {} · {} · {flag}", item.id, item.source.label())?;
            }
        }
    }
    writeln!(
        out,
        "Local evidence only. Client activity and account access were not checked."
    )
}

pub fn run(
    plugins: bool,
    json: bool,
    home: Option<PathBuf>,
    registry_path: Option<PathBuf>,
) -> io::Result<bool> {
    let home = home
        .or_else(|| env::var_os("HOME").map(PathBuf::from))
        .filter(|p| p.is_dir())
        .and_then(|p| p.canonicalize().ok())
        .ok_or_else(|| io::Error::other("Set HOME or use --home with a readable directory"))?;
    let text = match registry_path {
        Some(path) => {
            let path = path
                .canonicalize()
                .map_err(|_| io::Error::other("Cannot open harness registry"))?;
            read_text(&path).map_err(io::Error::other)?
        }
        None => REGISTRY.to_owned(),
    };
    let clients = registry(&text).map_err(io::Error::other)?;
    let dirs = env::var_os("PATH")
        .map(|p| env::split_paths(&p).collect::<Vec<_>>())
        .unwrap_or_default();
    let rows = clients
        .into_iter()
        .map(|(name, client)| (name, observe(&home, &dirs, client, plugins)))
        .collect::<BTreeMap<_, _>>();
    if json {
        crate::output_json(&serde_json::json!({ "schemaVersion": 1, "harnesses": rows }))?;
    } else {
        print_report(&rows)?;
    }
    Ok(rows.values().all(|row| row.ok(&rows)))
}

#[cfg(test)]
mod editor_tests {
    use super::*;
    use std::os::unix::fs::{PermissionsExt, symlink};

    #[test]
    fn grok_build_editor_keeps_its_profile_and_accepts_the_old_command() {
        let tmp = tempfile::tempdir().unwrap();
        let home = tmp.path().canonicalize().unwrap();
        let bin = home.join("bin");
        fs::create_dir(&bin).unwrap();
        fs::create_dir(home.join(".cursor")).unwrap();
        fs::write(home.join(".cursor/mcp.json"), "{}").unwrap();
        let inspect = |id: &str| {
            let client = registry(REGISTRY).unwrap().remove(id).unwrap();
            observe(&home, std::slice::from_ref(&bin), client, false)
        };
        let launcher = bin.join("cursor");
        fs::write(&launcher, "#!/bin/sh\nexit 1\n").unwrap();
        fs::set_permissions(&launcher, fs::Permissions::from_mode(0o755)).unwrap();
        assert_eq!(inspect("cursor").command, "cursor");
        symlink("cursor", bin.join("grok-build")).unwrap();
        let editor = inspect("cursor");
        assert_eq!(editor.command, "grok-build");
        assert_eq!(editor.aliases["cursor"], "same");
        assert_eq!(editor.mcp_config, "present");
        assert!(editor.ok(&BTreeMap::new()));
        assert!(!inspect("grok-build").command_present);
        assert!(!inspect("cursor-cli").command_present);
        assert_ne!(client_label("cursor"), client_label("grok-build"));
        assert!(client_label("cursor-cli").contains("legacy"));
    }

    #[test]
    fn shared_agent_must_resolve_to_one_real_terminal_owner() {
        let tmp = tempfile::tempdir().unwrap();
        let home = tmp.path().canonicalize().unwrap();
        for name in ["cursor-agent", "grok", "unknown"] {
            let path = home.join(name);
            fs::write(&path, "#!/bin/sh\nexit 1\n").unwrap();
            fs::set_permissions(path, fs::Permissions::from_mode(0o755)).unwrap();
        }
        for owner in ["cursor-agent", "grok", "unknown"] {
            let link = home.join("agent");
            symlink(owner, &link).unwrap();
            let rows: BTreeMap<_, _> = registry(REGISTRY)
                .unwrap()
                .into_iter()
                .filter(|(name, _)| matches!(name.as_str(), "cursor-cli" | "grok-build"))
                .map(|(name, client)| {
                    (
                        name,
                        observe(&home, std::slice::from_ref(&home), client, false),
                    )
                })
                .collect();
            assert_eq!(rows.len(), 2);
            assert_eq!(rows.values().all(|row| row.ok(&rows)), owner != "unknown");
            fs::remove_file(link).unwrap();
        }
    }
}
