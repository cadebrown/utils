//! Insert one missing declaration. No client invocations, authentication or
//! replacement of existing server settings, including disabled servers.
use super::{ROUTES, Route, declaration, generated, home, manifest, parse, read, records};
use crate::merge;
use clap::{Args, Subcommand};
use ring::digest::{SHA256, digest};
use serde::{Deserialize, Serialize, de::IgnoredAny};
use serde_json::{Value, json};
use std::{
    env, fs,
    io::{self, Write},
    os::unix::fs::MetadataExt,
    path::{Path, PathBuf},
};

#[derive(Subcommand)]
pub(super) enum Action {
    /// Preview one missing server without starting a client or changing files
    Preview(Pick),
    /// Add one missing server from the installed profile to a local client
    Apply(Pick),
    /// Undo one insertion if the client file is unchanged since that insertion
    Rollback(Pick),
}

impl Action {
    fn pick(&self) -> &Pick {
        match self {
            Self::Preview(pick) | Self::Apply(pick) | Self::Rollback(pick) => pick,
        }
    }
}

#[derive(Args)]
pub(super) struct Pick {
    /// Exact client identifier in the generated manifest
    #[arg(long)]
    client: String,
    /// Exact server identifier, never a pattern
    #[arg(long)]
    server: String,
}

fn invalid(message: &'static str) -> io::Error {
    io::Error::other(message)
}

fn identifier(s: &str) -> bool {
    (1..=100).contains(&s.len())
        && s.as_bytes()[0].is_ascii_alphanumeric()
        && s.bytes()
            .all(|b| b.is_ascii_alphanumeric() || b == b'-' || b == b'_')
}

fn route(pick: &Pick) -> io::Result<&'static Route> {
    if !identifier(&pick.server) {
        return Err(invalid("Select one exact server ID with --server"));
    }
    let route = ROUTES
        .iter()
        .find(|r| r.name == pick.client)
        .ok_or_else(|| invalid("Select one supported client ID with --client"))?;
    match route.name {
        "codex" => Err(invalid(
            "For Codex review setup agents diff and use setup agents apply",
        )),
        "claude-code" => Err(invalid(
            "For Claude Code use the native claude mcp add-json --scope user command",
        )),
        "vscode" => Err(invalid(
            "For VS Code review MCP: Open User Configuration in the active profile",
        )),
        _ if route.toml => Err(invalid("TOML connections need manual review in the client")),
        _ => Ok(route),
    }
}

// Accept only credential-free shapes emitted by the profile. Never copy a
// server with approvals, headers, environment values, or custom launch flags.
fn permitted(route: &Route, server: &str, record: &Value) -> bool {
    let Some(map) = record.as_object() else {
        return false;
    };
    let open = route.name == "opencode";
    let copilot = route.name == "copilot";
    if let Some(command) = map.get("command") {
        let (program, args) = if open {
            let Some((program, args)) = command.as_array().and_then(|items| items.split_first())
            else {
                return false;
            };
            (program, args)
        } else {
            let args = match map.get("args") {
                None => &[][..],
                Some(Value::Array(items)) => items,
                _ => return false,
            };
            (command, args)
        };
        let Some(program) = program.as_str() else {
            return false;
        };
        let safe_program = identifier(program)
            || matches!(
                program,
                "/Applications/1Password.app/Contents/MacOS/1password-mcp"
                    | "/run/current-system/sw/bin/1password-mcp"
            );
        return safe_program
            && (args.is_empty()
                || args == ["--transport", "stdio"]
                || args == ["--headless", "--isolated"]
                || (program == "setup"
                    && args.len() == 3
                    && args[0] == "agents"
                    && args[1] == "mcp-proxy"
                    && args[2].as_str().is_some_and(|canonical| {
                        crate::mcp_bridge::allows_proxy(server, canonical)
                    })))
            && map.keys().all(|key| match key.as_str() {
                "command" => true,
                "args" => !open,
                "type" => (open || copilot) && map[key] == "local",
                "environment" => open && map[key] == json!({}),
                _ => false,
            })
            && (!(open || copilot) || record["type"] == "local");
    }
    let field = match route.name {
        "gemini-cli" => "httpUrl",
        "antigravity" | "antigravity-cli" => "serverUrl",
        _ => "url",
    };
    let Some(url) = record[field].as_str() else {
        return false;
    };
    let Ok(parsed) = reqwest::Url::parse(url) else {
        return false;
    };
    let kind = if open { "remote" } else { "http" };
    url.starts_with("https://")
        && parsed.host().is_some()
        && !url.contains(['@', '?', '#', '%', '$', '\\', '{', '}'])
        && !url.chars().any(|c| c.is_whitespace() || c.is_control())
        && if open || copilot {
            map.len() == 2 && record["type"] == kind
        } else {
            map.len() == 1
        }
}

fn desired(root: &Path, r: &Route, server: &str) -> io::Result<Value> {
    let clients = manifest(root)?;
    let entry = clients
        .get(r.name)
        .ok_or_else(|| invalid("Client absent from generated manifest"))?;
    let (path, omitted) = declaration(r, entry)
        .map_err(|_| invalid("Client is missing or the generated route is invalid"))?;
    if omitted.contains_key(server) {
        return Err(invalid("The profile omitted this server for this client"));
    }
    let data = generated(root, &path, false)
        .ok()
        .flatten()
        .ok_or_else(|| invalid("Cannot read a valid generated preview"))?;
    let selected = checked_records(&data, r, server)?
        .get(server)
        .ok_or_else(|| invalid("Server is absent from this client preview"))?;
    if !permitted(r, server, selected) {
        return Err(invalid(
            "Unsupported server shape. Review authentication, transport and command in the client",
        ));
    }
    Ok(selected.clone())
}

fn checked_records<'a>(
    data: &'a Value,
    r: &Route,
    server: &str,
) -> io::Result<&'a serde_json::Map<String, Value>> {
    if r.name == "opencode"
        && (matches!(server, "type" | "command" | "url")
            || (data.get(r.key).is_some() && data[r.key].get("servers").is_none()))
    {
        return Err(invalid(
            "Only the nested OpenCode v2 servers layout is supported",
        ));
    }
    let map = records(data, r).map_err(|_| invalid("Ambiguous or invalid client configuration"))?;
    if r.name == "pi-coding-agent"
        && map
            .keys()
            .any(|s| s != server && s.replace('-', "_") == server.replace('-', "_"))
    {
        return Err(invalid(
            "Ambiguous Pi server alias. Review the existing spelling",
        ));
    }
    Ok(map)
}

// Input is already strict, duplicate-free JSON. Use the parser's offsets to
// insert one member without reformatting the rest of the user's document.
fn member(text: &str, key: &str) -> Option<usize> {
    let mut rest = text.trim_start().strip_prefix('{')?.trim_start();
    loop {
        let mut keys = serde_json::Deserializer::from_str(rest).into_iter::<String>();
        let name = keys.next()?.ok()?;
        rest = rest[keys.byte_offset()..]
            .trim_start()
            .strip_prefix(':')?
            .trim_start();
        if name == key {
            return Some(text.len() - rest.len());
        }
        let mut values = serde_json::Deserializer::from_str(rest).into_iter::<IgnoredAny>();
        values.next()?.ok()?;
        rest = rest[values.byte_offset()..]
            .trim_start()
            .strip_prefix(',')?
            .trim_start();
    }
}

fn fingerprint(text: &str) -> [u8; 32] {
    digest(&SHA256, text.as_bytes())
        .as_ref()
        .try_into()
        .unwrap()
}

// Only byte ranges and fingerprints enter the receipt, never local settings
// or credentials. The route and requested ID determine all file names.
#[derive(Serialize, Deserialize, PartialEq)]
#[serde(deny_unknown_fields)]
struct Receipt {
    before: Option<[u8; 32]>,
    after: [u8; 32],
    start: usize,
    end: usize,
}

fn strict(raw: &str) -> io::Result<Value> {
    parse(raw, false)
        .map_err(|_| invalid("Expected strict JSON with unique keys. Review JSONC manually"))
}

fn plan(
    r: &Route,
    server: &str,
    selected: &Value,
    prior: Option<&str>,
) -> io::Result<Option<(String, Receipt)>> {
    let raw = prior.unwrap_or("{}\n");
    let mut data = strict(raw)?;
    if let Some(existing) = checked_records(&data, r, server)?.get(server) {
        return if existing == selected {
            Ok(None)
        } else {
            Err(invalid(
                "Existing server differs. Keep its local settings and review the conflict",
            ))
        };
    }
    let mut nested = json!({(server):selected});
    let mut start = raw.len() - raw.trim_start().len();
    let mut parent = &mut data;
    if parent.get(r.key).is_none() {
        if r.name == "opencode" {
            nested = json!({"servers":nested});
        }
        nested = json!({(r.key):nested});
    } else {
        for field in [r.key]
            .into_iter()
            .chain((r.name == "opencode").then_some("servers"))
        {
            start += member(&raw[start..], field)
                .ok_or_else(|| invalid("Cannot locate the server map"))?;
            parent = &mut parent[field];
        }
    }
    let fields = parent
        .as_object_mut()
        .ok_or_else(|| invalid("Expected a server map"))?;
    let addition = nested.to_string();
    let comma = if fields.is_empty() { "" } else { "," };
    let insert = format!("{}{comma}", &addition[1..addition.len() - 1]);
    let Value::Object(added) = nested else {
        return Err(invalid("Invalid server map"));
    };
    fields.extend(added);
    start += 1;
    let mut updated = raw.to_owned();
    updated.insert_str(start, &insert);
    if updated.len() > 1024 * 1024 || strict(&updated)? != data {
        return Err(invalid(
            "Insertion would change unrelated settings or exceed 1 MiB",
        ));
    }
    let receipt = Receipt {
        before: prior.map(fingerprint),
        after: fingerprint(&updated),
        start,
        end: start + insert.len(),
    };
    Ok(Some((updated, receipt)))
}

fn rollback(
    root: &Path,
    r: &Route,
    server: &str,
    path: &str,
    live: Option<&str>,
) -> io::Result<&'static str> {
    let saved = read(root, path)
        .ok()
        .flatten()
        .ok_or_else(|| invalid("No readable rollback for this selection"))?;
    let receipt: Receipt =
        serde_json::from_str(&saved).map_err(|_| invalid("Invalid connection receipt"))?;
    let stale = || invalid("File changed since apply. Rollback refused");
    let text = live.ok_or_else(stale)?;
    if receipt.after != fingerprint(text) || text.get(receipt.start..receipt.end).is_none() {
        return Err(stale());
    }
    let mut before = text.to_owned();
    before.replace_range(receipt.start..receipt.end, "");
    let prior = receipt.before.map(|_| before.as_str());
    // A modified receipt must never be able to remove a different entry.
    let current = strict(text)?;
    let selected = checked_records(&current, r, server)?
        .get(server)
        .ok_or_else(stale)?;
    if !permitted(r, server, selected) {
        return Err(stale());
    }
    let (again, expected) = plan(r, server, selected, prior)?.ok_or_else(stale)?;
    if expected != receipt || again != text {
        return Err(stale());
    }
    if let Some(prior) = prior {
        merge::replace(root, r.target, Some(text), prior)?;
    } else {
        merge::remove(root, r.target, text)?;
    }
    merge::remove(root, path, &saved)?;
    Ok("rolled-back")
}

// Use descriptor-anchored reads and replacements for the actual I/O. Also
// refuse a write through a directory another user can change, a linked file
// or a rollback receipt whose private mode was lost.
fn check_path(root: &Path, relative: &str, receipt: bool) -> io::Result<()> {
    let file = root.join(relative);
    let unsafe_path =
        || invalid("Unsafe settings or rollback path. Review ownership and permissions");
    let mut p = root.to_owned();
    for component in std::iter::once("").chain(relative.split('/')) {
        p.push(component);
        let meta = match fs::symlink_metadata(&p) {
            Err(e) if e.kind() == io::ErrorKind::NotFound => break,
            Err(_) => return Err(unsafe_path()),
            Ok(m) => m,
        };
        if meta.uid() != rustix::process::getuid().as_raw() || meta.mode() & 0o022 != 0 {
            return Err(unsafe_path());
        }
        if p == file {
            if !meta.is_file() || meta.nlink() != 1 || (receipt && meta.mode() & 0o777 != 0o600) {
                return Err(unsafe_path());
            }
        } else if !meta.is_dir() {
            return Err(unsafe_path());
        }
    }
    Ok(())
}

fn change(action: Action, root: &Path, source: &Path) -> io::Result<&'static str> {
    let pick = action.pick();
    let r = route(pick)?;
    let id = &pick.server;
    if super::redirected(r, root) {
        return Err(invalid(
            "Non-default client location. Review the active profile manually",
        ));
    }
    let _writer = (!matches!(action, Action::Preview(_)))
        .then(|| merge::lock_writes(root))
        .transpose()?;
    let path = format!(".local/state/setup/connections/{}-{id}.json", r.preview);
    check_path(root, r.target, false)?;
    check_path(root, &path, true)?;
    if r.name == "opencode" && !matches!(read(root, ".config/opencode/opencode.jsonc"), Ok(None)) {
        return Err(invalid("OpenCode JSONC requires manual review"));
    }
    let unsafe_path = || invalid("Unsafe, oversized or unreadable settings path");
    let live = read(root, r.target).map_err(|_| unsafe_path())?;
    if matches!(action, Action::Rollback(_)) {
        return rollback(root, r, id, &path, live.as_deref());
    }
    let selected = desired(source, r, id)?;
    let Some((updated, receipt)) = plan(r, id, &selected, live.as_deref())? else {
        return Ok("already-present");
    };
    if read(root, &path).map_err(|_| unsafe_path())?.is_some() {
        return Err(invalid(
            "A pending receipt exists. Review it before applying again",
        ));
    }
    if matches!(action, Action::Preview(_)) {
        return Ok("would-add");
    }
    let saved = serde_json::to_string(&receipt)?;
    merge::replace(root, &path, None, &saved)?;
    if let Err(e) = merge::replace(root, r.target, live.as_deref(), &updated) {
        merge::remove(root, &path, &saved)?;
        return Err(e);
    }
    Ok("added")
}

pub(super) fn run(
    action: Action,
    alternate: Option<PathBuf>,
    from: Option<PathBuf>,
    json: bool,
) -> io::Result<bool> {
    if !matches!(action, Action::Preview(_)) {
        if alternate.is_some() || from.is_some() {
            return Err(invalid(
                "--from and --home are read-only. Apply and rollback use the active home",
            ));
        }
        let path = env::var_os("HOME")
            .map(PathBuf::from)
            .ok_or_else(|| invalid("Set HOME first"))?;
        if !path.is_absolute()
            || path.parent().is_none()
            || path.is_symlink()
            || path
                .components()
                .any(|c| c == std::path::Component::ParentDir)
        {
            return Err(invalid("Expected an absolute home directory, not a link"));
        }
    }
    let root = home(alternate)?;
    let source = match from {
        Some(p) => home(Some(p))?,
        None => root.clone(),
    };
    let status = change(action, &root, &source)?;
    if json {
        crate::output_json(&json!({"schemaVersion":1,"status":status}))?;
    } else {
        writeln!(
            io::stdout().lock(),
            "Connection: {status}. No client was started."
        )?;
    }
    Ok(true)
}
