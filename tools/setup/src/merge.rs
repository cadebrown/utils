//! Explicit, local three-way updates to client-owned settings.
use rustix::fs::{AtFlags, Mode, OFlags, mkdirat, openat, renameat, unlinkat};
use serde_json::Value as Json;
use std::{
    collections::{BTreeMap, BTreeSet},
    env,
    fs::File,
    io::{self, Read, Write},
    path::Path,
};
use toml_edit::{DocumentMut, Item};

pub fn run(apply: bool) -> io::Result<bool> {
    let home = env::var_os("HOME").ok_or_else(|| io::Error::other("Set HOME first"))?;
    execute(Path::new(&home), None, apply, &mut io::stdout().lock())
}

/// Preview rendered desired settings against the current HOME without writing.
pub fn preview_from(directory: &Path) -> io::Result<bool> {
    let home = env::var_os("HOME").ok_or_else(|| io::Error::other("Set HOME first"))?;
    execute(
        Path::new(&home),
        Some(directory),
        false,
        &mut io::stdout().lock(),
    )
}

#[derive(PartialEq)]
pub(crate) enum Node {
    Fields(BTreeMap<String, Node>),
    Json(Json),
    Toml(toml::Value),
}

impl From<Json> for Node {
    fn from(value: Json) -> Self {
        match value {
            Json::Object(map) => {
                Self::Fields(map.into_iter().map(|(k, v)| (k, v.into())).collect())
            }
            value => Self::Json(value),
        }
    }
}

impl From<toml::Value> for Node {
    fn from(value: toml::Value) -> Self {
        match value {
            toml::Value::Table(map) => {
                Self::Fields(map.into_iter().map(|(k, v)| (k, v.into())).collect())
            }
            value => Self::Toml(value),
        }
    }
}

#[derive(Clone, Copy, PartialEq)]
pub(crate) enum Action {
    Set,
    Remove,
    Local,
    Conflict,
}

pub(crate) struct Change {
    pub(crate) path: Vec<String>,
    pub(crate) action: Action,
}

// Only the union of baseline and desired keys is managed. Omitting a section
// can remove its managed children without erasing new application-owned keys.
pub(crate) fn compare(
    path: &mut Vec<String>,
    base: Option<&Node>,
    live: Option<&Node>,
    desired: Option<&Node>,
    changes: &mut Vec<Change>,
) {
    if live == desired {
        return;
    }
    let empty = Node::Fields(BTreeMap::new());
    if let (Node::Fields(b), Some(Node::Fields(l)), Node::Fields(d)) =
        (base.unwrap_or(&empty), live, desired.unwrap_or(&empty))
        && (desired.is_some() || live != base)
    {
        // Keep local headers, credentials and environment attached to the
        // endpoint/executable they were configured for. A partially managed
        // server also needs review before removing its transport.
        if path.len() == 2
            && path[0] == "mcp_servers"
            && l != b
            && (desired.is_none()
                || (b != d
                    && ["url", "command", "args", "cwd"]
                        .iter()
                        .any(|k| l.get(*k) != d.get(*k))))
        {
            changes.push(Change {
                path: path.clone(),
                action: Action::Conflict,
            });
            return;
        }
        for key in b.keys().chain(d.keys()).collect::<BTreeSet<_>>() {
            path.push(key.clone());
            compare(path, b.get(key), l.get(key), d.get(key), changes);
            path.pop();
        }
        return;
    }
    let action = if base == desired {
        Action::Local
    } else if live != base {
        Action::Conflict
    } else if desired.is_some() {
        Action::Set
    } else {
        Action::Remove
    };
    changes.push(Change {
        path: path.clone(),
        action,
    });
}

#[derive(Clone, Copy)]
pub(crate) enum Agent {
    Codex,
    CodexHooks,
    Claude,
    Devin,
    Pi,
    Gemini,
    Kimi,
    KimiTui,
    Copilot,
    Antigravity,
    Grok,
    OpenCode,
}

// serde_json accepts duplicate object keys and silently keeps the last.
// In valid JSON each unquoted colon denotes exactly one object member.
pub(crate) fn all_members_retained(text: &str, value: &Json) -> bool {
    fn members(value: &Json) -> usize {
        match value {
            Json::Array(items) => items.iter().map(members).sum(),
            Json::Object(map) => map.len() + map.values().map(members).sum::<usize>(),
            _ => 0,
        }
    }
    let mut quoted = false;
    let mut bytes = text.bytes();
    let mut count = 0;
    while let Some(byte) = bytes.next() {
        match byte {
            b'\\' if quoted => {
                bytes.next();
            }
            b'"' => quoted = !quoted,
            b':' if !quoted => count += 1,
            _ => {}
        }
    }
    count == members(value)
}

impl Agent {
    fn file(self) -> &'static str {
        match self {
            Self::Codex => "codex.toml",
            Self::CodexHooks => "codex-hooks.json",
            Self::Claude => "claude.json",
            Self::Devin => "devin-settings.json",
            Self::Pi => "pi.json",
            Self::Gemini => "gemini-settings.json",
            Self::Kimi => "kimi-settings.toml",
            Self::KimiTui => "kimi-tui-settings.toml",
            Self::Copilot => "copilot-settings.json",
            Self::Antigravity => "antigravity-cli-settings.json",
            Self::Grok => "grok-settings.toml",
            Self::OpenCode => "opencode-settings.json",
        }
    }

    fn target(self) -> &'static str {
        match self {
            Self::Codex => ".codex/config.toml",
            Self::CodexHooks => ".codex/hooks.json",
            Self::Claude => ".claude/settings.json",
            Self::Devin => ".config/devin/config.json",
            Self::Pi => ".pi/agent/settings.json",
            Self::Gemini => ".gemini/settings.json",
            Self::Kimi => ".kimi-code/config.toml",
            Self::KimiTui => ".kimi-code/tui.toml",
            Self::Copilot => ".copilot/settings.json",
            Self::Antigravity => ".gemini/antigravity-cli/settings.json",
            Self::Grok => ".grok/config.toml",
            Self::OpenCode => ".config/opencode/opencode.json",
        }
    }

    fn parse(self, text: &str) -> io::Result<Node> {
        match self {
            Self::Codex | Self::Kimi | Self::KimiTui | Self::Grok => text
                .parse::<toml::Table>()
                .map(|t| toml::Value::Table(t).into())
                .map_err(|_| io::Error::other("invalid TOML")),
            Self::Claude
            | Self::CodexHooks
            | Self::Devin
            | Self::Pi
            | Self::Gemini
            | Self::Copilot
            | Self::Antigravity
            | Self::OpenCode => serde_json::from_str::<Json>(text)
                .ok()
                .filter(|v| v.is_object() && all_members_retained(text, v))
                .map(Node::from)
                .ok_or_else(|| io::Error::other("expected a JSON object with unique keys")),
        }
    }

    pub(crate) fn render(
        self,
        live: &str,
        desired: &str,
        changes: &[Change],
    ) -> io::Result<String> {
        let edits = changes
            .iter()
            .filter(|c| matches!(c.action, Action::Set | Action::Remove));
        let invalid = || io::Error::other("cannot safely represent settings change");
        match self {
            Self::Claude
            | Self::CodexHooks
            | Self::Devin
            | Self::Pi
            | Self::Gemini
            | Self::Copilot
            | Self::Antigravity
            | Self::OpenCode => {
                let mut doc: Json = serde_json::from_str(live).map_err(|_| invalid())?;
                let source: Json = serde_json::from_str(desired).map_err(|_| invalid())?;
                for change in edits {
                    let (key, parents) = change.path.split_last().ok_or_else(invalid)?;
                    let mut dst = &mut doc;
                    let mut src = &source;
                    for part in parents {
                        dst = dst.get_mut(part).ok_or_else(invalid)?;
                        src = &src[part];
                    }
                    let map = dst.as_object_mut().ok_or_else(invalid)?;
                    if change.action == Action::Remove {
                        map.shift_remove(key);
                    } else {
                        map.insert(key.clone(), src.get(key).ok_or_else(invalid)?.clone());
                    }
                }
                Ok(serde_json::to_string_pretty(&doc)? + "\n")
            }
            Self::Codex | Self::Kimi | Self::KimiTui | Self::Grok => {
                let mut doc = live.parse::<DocumentMut>().map_err(|_| invalid())?;
                let source = desired.parse::<DocumentMut>().map_err(|_| invalid())?;
                for change in edits {
                    let (key, parents) = change.path.split_last().ok_or_else(invalid)?;
                    let mut dst = doc.as_item_mut();
                    let mut src = Some(source.as_item());
                    for part in parents {
                        dst = dst.get_mut(part).ok_or_else(invalid)?;
                        src = src.and_then(|s| s.get(part));
                    }
                    let inline = dst.is_inline_table();
                    let table = dst.as_table_like_mut().ok_or_else(invalid)?;
                    if change.action == Action::Remove {
                        table.remove(key);
                        continue;
                    }
                    let mut item = src.and_then(|s| s.get(key)).ok_or_else(invalid)?.clone();
                    if inline {
                        item = Item::Value(item.into_value().map_err(|_| invalid())?);
                    }
                    if let Some(old) = table.get_mut(key) {
                        if let (Some(a), Some(b)) = (old.as_value(), item.as_value_mut()) {
                            *b.decor_mut() = a.decor().clone();
                        }
                        *old = item;
                    } else {
                        if let Some(v) = item.as_value_mut() {
                            v.decor_mut().clear();
                        }
                        table.insert(key, item);
                    }
                }
                Ok(doc.to_string())
            }
        }
    }
}

const LIMIT: u64 = 4 * 1024 * 1024;

fn read(file: File) -> io::Result<String> {
    if !file.metadata()?.is_file() {
        return Err(io::Error::other("expected a regular settings file"));
    }
    let mut text = String::new();
    file.take(LIMIT + 1).read_to_string(&mut text)?;
    if text.len() as u64 > LIMIT {
        return Err(io::Error::other("settings exceed 4 MiB"));
    }
    Ok(text)
}

fn desired(directory: &Path, agent: Agent) -> io::Result<Option<String>> {
    profile_file(directory, agent.file())
}

fn profile_file(directory: &Path, name: &str) -> io::Result<Option<String>> {
    // Read-only input may be a link to a managed generation.
    let path = directory.join(name);
    let flags = OFlags::RDONLY | OFlags::NONBLOCK | OFlags::CLOEXEC;
    match rustix::fs::open(&path, flags, Mode::empty()) {
        Ok(fd) => read(fd.into()).map(Some),
        Err(rustix::io::Errno::NOENT) if !path.is_symlink() => Ok(None),
        Err(e) => Err(e.into()),
    }
}

// The profile supplies the selected package major. Never launch a client
// during a diff or silently write a second config next to a JSONC file.
fn opencode_v2(home: &Path, input: &Path) -> io::Result<bool> {
    Ok(
        profile_file(input, "opencode-major.json")?.is_some_and(|version| version.trim() == "2")
            && snapshot(home, ".config/opencode/opencode.jsonc")?.is_none(),
    )
}

// Each component below HOME is a fixed literal. Anchor both reads and rename
// to a directory descriptor so a replaced ancestor cannot redirect a write.
fn directory(home: &Path, relative: &str, create: bool) -> io::Result<File> {
    let mut dir = File::open(home)?;
    let flags = OFlags::DIRECTORY | OFlags::RDONLY | OFlags::NOFOLLOW | OFlags::CLOEXEC;
    for part in relative.split('/') {
        let fd = match openat(&dir, part, flags, Mode::empty()) {
            Err(rustix::io::Errno::NOENT) if create => {
                mkdirat(&dir, part, Mode::RWXU)?;
                openat(&dir, part, flags, Mode::empty())?
            }
            other => other?,
        };
        dir = fd.into();
    }
    Ok(dir)
}

fn contents(dir: &File, name: &str) -> io::Result<Option<String>> {
    let flags = OFlags::RDONLY | OFlags::NOFOLLOW | OFlags::CLOEXEC | OFlags::NONBLOCK;
    match openat(dir, name, flags, Mode::empty()) {
        Ok(fd) => read(fd.into()).map(Some),
        Err(rustix::io::Errno::NOENT) => Ok(None),
        Err(e) => Err(e.into()),
    }
}

pub(crate) fn snapshot(home: &Path, relative: &str) -> io::Result<Option<String>> {
    let (parent, name) = relative.rsplit_once('/').unwrap();
    match directory(home, parent, false) {
        Ok(dir) => contents(&dir, name),
        Err(e) if e.kind() == io::ErrorKind::NotFound => Ok(None),
        Err(e) => Err(e),
    }
}

// Lock a stable directory, not a client file that will be replaced by rename.
// Every setup writer for the same home must hold this descriptor from the
// first snapshot through the final receipt change. Rejected writes and reads
// leave no lock files. Other programs can still edit files, so recheck bytes.
pub(crate) fn lock_writes(home: &Path) -> io::Result<File> {
    let flags = OFlags::DIRECTORY | OFlags::RDONLY | OFlags::CLOEXEC;
    let dir = File::from(rustix::fs::open(home, flags, Mode::empty())?);
    dir.lock()?;
    Ok(dir)
}

fn changed() -> io::Error {
    io::Error::other("settings changed during planning, review the diff again")
}

pub(crate) fn replace(
    home: &Path,
    relative: &str,
    before: Option<&str>,
    after: &str,
) -> io::Result<()> {
    let (parent, name) = relative.rsplit_once('/').unwrap();
    let dir = directory(home, parent, true)?;
    let tmp = format!(".setup-{name}-{}.tmp", std::process::id());
    let flags = OFlags::CREATE | OFlags::EXCL | OFlags::WRONLY | OFlags::NOFOLLOW | OFlags::CLOEXEC;
    let mut file = File::from(openat(&dir, &tmp, flags, Mode::RUSR | Mode::WUSR)?);
    let result = (|| -> io::Result<()> {
        file.write_all(after.as_bytes())?;
        file.sync_all()?;
        if contents(&dir, name)?.as_deref() != before {
            return Err(changed());
        }
        renameat(&dir, &tmp, &dir, name)?;
        Ok(())
    })();
    if result.is_err() {
        unlinkat(&dir, &tmp, AtFlags::empty())?;
    }
    result
}

// OpenCode settings fragments may manage models, agents, permissions and
// compaction, but never carry server entries or provider credentials: those
// belong to connection records, not to this three-way settings merge.
fn opencode_rules(node: &Node) -> bool {
    matches!(node, Node::Json(Json::Array(rules)) if rules.iter().all(|rule| {
        rule.as_object().is_some_and(|map| {
            map.keys().all(|k| matches!(k.as_str(), "action" | "resource" | "effect"))
                && ["action", "resource", "effect"].iter().all(|k| {
                    map.get(*k).and_then(|v| v.as_str()).is_some_and(|s| !s.is_empty())
                })
                && map
                    .get("effect")
                    .and_then(|v| v.as_str())
                    .is_some_and(|e| matches!(e, "allow" | "deny" | "ask"))
        })
    }))
}

fn opencode_percent(value: &str) -> bool {
    let Some(number) = value.strip_suffix('%') else {
        return false;
    };
    let mut parts = number.split('.');
    let (Some(int), frac) = (parts.next(), parts.next()) else {
        return false;
    };
    if parts.next().is_some()
        || int.is_empty()
        || !int.bytes().all(|b| b.is_ascii_digit())
        || (int.len() > 1 && int.starts_with('0'))
        || frac.is_some_and(|f| f.is_empty() || !f.bytes().all(|b| b.is_ascii_digit()))
    {
        return false;
    }
    int.parse::<u32>().is_ok_and(|n| (1..=99).contains(&n))
}

fn opencode_settings(node: &Node) -> bool {
    fn text(node: Option<&Node>) -> bool {
        matches!(node, Some(Node::Json(Json::String(s))) if !s.is_empty())
    }
    fn non_negative(node: Option<&Node>) -> bool {
        matches!(node, Some(Node::Json(Json::Number(n))) if n.as_u64().is_some_and(|v| v <= 9_007_199_254_740_991))
    }
    fn model_short(s: &str) -> bool {
        let Some((provider, rest)) = s.split_once('/') else {
            return false;
        };
        if provider.is_empty() || provider.contains('#') {
            return false;
        }
        match rest.split_once('#') {
            Some((m, v)) => !m.is_empty() && !v.is_empty() && !v.contains('#'),
            None => !rest.is_empty() && !rest.contains('#'),
        }
    }
    fn model_value(node: Option<&Node>) -> bool {
        match node {
            Some(Node::Json(Json::String(s))) => model_short(s),
            Some(Node::Fields(map)) => {
                map.keys()
                    .all(|k| matches!(k.as_str(), "providerID" | "model" | "variant"))
                    && map
                        .get("providerID")
                        .and_then(|n| match n {
                            Node::Json(Json::String(s)) if !s.is_empty() => Some(()),
                            _ => None,
                        })
                        .is_some()
                    && matches!(map.get("model"), Some(Node::Json(Json::String(s))) if !s.is_empty())
                    && (!map.contains_key("variant") || text(map.get("variant")))
            }
            _ => false,
        }
    }
    let Node::Fields(fields) = node else {
        return false;
    };
    if !matches!(fields.get("update"), Some(Node::Json(Json::String(s))) if s == "disable") {
        return false;
    }
    if ["mcp", "provider", "providers"]
        .iter()
        .any(|k| fields.contains_key(*k))
    {
        return false;
    }
    if let Some(share) = fields.get("share")
        && !matches!(share, Node::Json(Json::String(s)) if matches!(s.as_str(), "manual" | "auto" | "disabled"))
    {
        return false;
    }
    if fields.contains_key("permissions") && !opencode_rules(&fields["permissions"]) {
        return false;
    }
    if fields.contains_key("plugins")
        && !matches!(
            fields.get("plugins"),
            Some(Node::Json(Json::Array(items)))
                if items.iter().all(|item| {
                    item.as_str().is_some_and(|s| !s.is_empty())
                        || item.as_object().is_some_and(|o| {
                            o.keys().all(|k| k == "package" || k == "options")
                                && o.get("package").and_then(|v| v.as_str()).is_some_and(|s| !s.is_empty())
                                && o.get("options").is_none_or(|v| v.is_object())
                        })
                })
        )
    {
        return false;
    }
    if let Some(Node::Fields(compaction)) = fields.get("compaction") {
        if !compaction
            .keys()
            .all(|k| matches!(k.as_str(), "auto" | "background" | "keep" | "buffer"))
            || (compaction.contains_key("auto")
                && !matches!(compaction.get("auto"), Some(Node::Json(Json::Bool(_)))))
        {
            return false;
        }
        if compaction.contains_key("background")
            && !matches!(
                compaction.get("background"),
                Some(Node::Json(Json::Bool(_)))
            )
        {
            return false;
        }
        if let Some(Node::Fields(keep)) = compaction.get("keep") {
            if keep.keys().any(|k| k != "tokens") || !non_negative(keep.get("tokens")) {
                return false;
            }
        } else if compaction.contains_key("keep") {
            return false;
        }
        if let Some(buffer) = compaction.get("buffer") {
            let valid = match buffer {
                Node::Json(Json::String(s)) => opencode_percent(s),
                _ => non_negative(Some(buffer)),
            };
            if !valid {
                return false;
            }
        }
    } else if fields.contains_key("compaction") {
        return false;
    }
    if let Some(Node::Fields(agents)) = fields.get("agents") {
        for agent in agents.values() {
            let Node::Fields(agent) = agent else {
                return false;
            };
            if !agent.keys().all(|k| k == "model" || k == "permissions") {
                return false;
            }
            if agent.contains_key("model") && !model_value(agent.get("model")) {
                return false;
            }
            if agent.contains_key("permissions") && !opencode_rules(&agent["permissions"]) {
                return false;
            }
        }
    } else if fields.contains_key("agents") {
        return false;
    }
    if let Some(Node::Fields(experimental)) = fields.get("experimental") {
        if experimental.keys().any(|k| k != "subagent_depth")
            || (experimental.contains_key("subagent_depth")
                && !non_negative(experimental.get("subagent_depth")))
        {
            return false;
        }
    } else if fields.contains_key("experimental") {
        return false;
    }
    if fields.contains_key("model") && !model_value(fields.get("model")) {
        return false;
    }
    if fields.contains_key("default_agent") && !text(fields.get("default_agent")) {
        return false;
    }
    true
}

// Plugin directives are additive operations in OpenCode (`"-id"` removes one
// plugin). Merge only the entries we manage so local plugins never conflict or
// silently drop managed disable directives. Baseline records the desired list.
fn opencode_plugins_merge(
    base: &Json,
    live: &Json,
    wanted: &mut Json,
    changes: &mut Vec<Change>,
) -> io::Result<bool> {
    let base_plugins = base.get("plugins").and_then(|v| v.as_array());
    let wanted_plugins = wanted.get("plugins").and_then(|v| v.as_array());
    if base_plugins.is_none() && wanted_plugins.is_none() {
        return Ok(false);
    }
    let live_plugins = live.get("plugins").and_then(|v| v.as_array());
    let empty = Vec::new();
    let live_items = live_plugins.unwrap_or(&empty);
    let mut merged: Vec<Json> = Vec::new();
    for item in live_items {
        let managed_before = base_plugins.is_some_and(|b| b.contains(item));
        let still_wanted = wanted_plugins.is_some_and(|w| w.contains(item));
        if (!managed_before || still_wanted) && !merged.contains(item) {
            merged.push(item.clone());
        }
    }
    if let Some(w) = wanted_plugins {
        for item in w {
            if !merged.contains(item) {
                merged.push(item.clone());
            }
        }
    }
    let changed = Some(&merged) != live_plugins;
    changes.retain(|c| c.path.len() != 1 || c.path[0] != "plugins");
    changes.push(Change {
        path: vec!["plugins".to_string()],
        action: if changed { Action::Set } else { Action::Local },
    });
    if let Some(obj) = wanted.as_object_mut() {
        obj.insert("plugins".to_string(), Json::Array(merged));
    }
    Ok(true)
}

struct Plan {
    agent: Agent,
    baseline: String,
    base: Option<String>,
    live: Option<String>,
    wanted: String,
    output: Option<String>,
    changes: Vec<Change>,
}

impl Plan {
    fn build(home: &Path, agent: Agent, wanted: String) -> io::Result<Self> {
        let baseline = format!(".local/state/setup/agents/{}", agent.file());
        let base = snapshot(home, &baseline)?;
        if matches!(agent, Agent::OpenCode) {
            // Legacy maps stay unmanaged except for the fields this fragment
            // names; server entries and provider credentials are never settings.
            for s in base.iter().chain(std::iter::once(&wanted)) {
                if !opencode_settings(&agent.parse(s)?) {
                    return Err(io::Error::other("unexpected OpenCode settings policy"));
                }
            }
        }
        let live = snapshot(home, agent.target())?;
        let empty = match agent {
            Agent::Codex | Agent::Kimi | Agent::KimiTui | Agent::Grok => "",
            _ => "{}",
        };
        let old = base.as_deref().unwrap_or(empty);
        let current = live.as_deref().unwrap_or(empty);
        let parse = |s, role| {
            agent
                .parse(s)
                .map_err(|e| io::Error::other(format!("{role}: {e}")))
        };
        let mut changes = Vec::new();
        compare(
            &mut Vec::new(),
            Some(&parse(old, "baseline")?),
            Some(&parse(current, "live")?),
            Some(&parse(&wanted, "desired")?),
            &mut changes,
        );
        let mut render_wanted = wanted.clone();
        if matches!(agent, Agent::OpenCode) {
            let base_json: Json =
                serde_json::from_str(old).map_err(|e| io::Error::other(e.to_string()))?;
            let live_json: Json =
                serde_json::from_str(current).map_err(|e| io::Error::other(e.to_string()))?;
            let mut wanted_json: Json =
                serde_json::from_str(&wanted).map_err(|e| io::Error::other(e.to_string()))?;
            if opencode_plugins_merge(&base_json, &live_json, &mut wanted_json, &mut changes)? {
                render_wanted = serde_json::to_string(&wanted_json)
                    .map_err(|e| io::Error::other(e.to_string()))?;
            }
        }
        let mut output = None;
        if changes
            .iter()
            .any(|c| matches!(c.action, Action::Set | Action::Remove))
        {
            let text = agent.render(current, &render_wanted, &changes)?;
            if text.len() as u64 > LIMIT {
                return Err(io::Error::other("merged settings exceed 4 MiB"));
            }
            parse(&text, "merged output")?;
            output = Some(text);
        }
        Ok(Self {
            agent,
            baseline,
            base,
            live,
            wanted,
            output,
            changes,
        })
    }

    fn check(&self, home: &Path) -> io::Result<()> {
        let input = home.join(".config/setup/desired");
        if (matches!(self.agent, Agent::OpenCode) && !opencode_v2(home, &input)?)
            || desired(&input, self.agent)?.as_ref() != Some(&self.wanted)
            || snapshot(home, &self.baseline)? != self.base
            || snapshot(home, self.agent.target())? != self.live
        {
            return Err(changed());
        }
        Ok(())
    }

    fn apply(&self, home: &Path) -> io::Result<()> {
        self.check(home)?;
        if let Some(text) = &self.output {
            replace(home, self.agent.target(), self.live.as_deref(), text)?;
        }
        if snapshot(home, self.agent.target())?.as_ref()
            != self.output.as_ref().or(self.live.as_ref())
        {
            return Err(changed());
        }
        if self.base.as_ref() != Some(&self.wanted) {
            replace(home, &self.baseline, self.base.as_deref(), &self.wanted)?;
        }
        Ok(())
    }
}

fn execute(
    home: &Path,
    candidate: Option<&Path>,
    apply: bool,
    out: &mut impl Write,
) -> io::Result<bool> {
    if !home.is_absolute() {
        return Err(io::Error::other("HOME must be absolute"));
    }
    if candidate.is_some() && apply {
        return Err(io::Error::other("candidate input is preview-only"));
    }
    let _writer = apply.then(|| lock_writes(home)).transpose()?;
    let default_directory = home.join(".config/setup/desired");
    let input = candidate.unwrap_or(&default_directory);
    if candidate.is_some() && !input.is_dir() {
        return Err(io::Error::other("candidate must be a directory"));
    }
    let mut plans = Vec::new();
    let mut conflict = false;
    let mut preview_only = false;
    for agent in [
        Agent::Codex,
        Agent::CodexHooks,
        Agent::Claude,
        Agent::Devin,
        Agent::Pi,
        Agent::Gemini,
        Agent::Kimi,
        Agent::KimiTui,
        Agent::Copilot,
        Agent::Antigravity,
        Agent::Grok,
        Agent::OpenCode,
    ] {
        let Some(wanted) = desired(input, agent)? else {
            continue;
        };
        if matches!(agent, Agent::OpenCode) && !opencode_v2(home, input)? {
            let parsed = agent
                .parse(&wanted)
                .map_err(|e| io::Error::other(format!("{}: desired: {e}", agent.file())))?;
            if !opencode_settings(&parsed) {
                return Err(io::Error::other("unexpected OpenCode settings policy"));
            }
            writeln!(
                out,
                "{}: preview only; not compared or applied (verify client version and JSONC configuration)",
                agent.file()
            )?;
            preview_only = true;
            continue;
        }
        let plan = Plan::build(home, agent, wanted)
            .map_err(|e| io::Error::other(format!("{}: {e}", agent.file())))?;
        for change in &plan.changes {
            let action = match change.action {
                Action::Set => "set",
                Action::Remove => "remove",
                Action::Local => "keep local",
                Action::Conflict => {
                    conflict = true;
                    "conflict"
                }
            };
            let path = change
                .path
                .iter()
                .map(|s| {
                    if !s.is_empty()
                        && s.len() <= 64
                        && s.chars()
                            .all(|c| c.is_ascii_alphanumeric() || c == '_' || c == '-')
                    {
                        s.as_str()
                    } else {
                        "<key>"
                    }
                })
                .collect::<Vec<_>>()
                .join(".");
            writeln!(out, "{}: {action} {path}", agent.file())?;
        }
        if plan.base.as_ref() != Some(&plan.wanted) {
            writeln!(out, "{}: update baseline", agent.file())?;
        } else if plan.changes.is_empty() {
            writeln!(out, "{}: unchanged", agent.file())?;
        }
        plans.push(plan);
    }
    if plans.is_empty() && preview_only && !apply {
        return Ok(true);
    }
    if plans.is_empty() {
        return Err(io::Error::other(if candidate.is_some() {
            "no desired settings in candidate directory"
        } else {
            "no desired settings in ~/.config/setup/desired"
        }));
    }
    if conflict {
        writeln!(out, "Resolve conflicts before applying. No files changed.")?;
        return Ok(false);
    }
    if apply {
        for plan in &plans {
            plan.check(home)?;
        }
        for plan in plans {
            plan.apply(home)?;
        }
        writeln!(out, "Settings verified.")?;
    }
    Ok(true)
}

pub(crate) fn remove(home: &Path, relative: &str, before: &str) -> io::Result<()> {
    let (parent, name) = relative
        .rsplit_once('/')
        .ok_or_else(|| io::Error::other("invalid path"))?;
    let dir = directory(home, parent, false)?;
    if contents(&dir, name)?.as_deref() != Some(before) {
        return Err(changed());
    }
    unlinkat(&dir, name, AtFlags::empty())?;
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::{
        fs,
        os::unix::fs::{MetadataExt, symlink},
    };
    use tempfile::TempDir;

    const CODEX: &str = ".config/setup/desired/codex.toml";
    const CLAUDE: &str = ".config/setup/desired/claude.json";
    const BASE: &str = ".local/state/setup/agents/codex.toml";

    fn write(home: &Path, name: &str, text: &str) {
        let path = home.join(name);
        fs::create_dir_all(path.parent().unwrap()).unwrap();
        fs::write(path, text).unwrap();
    }

    fn attempt(home: &Path, apply: bool, expected: bool) -> String {
        let mut out = Vec::new();
        assert_eq!(execute(home, None, apply, &mut out).unwrap(), expected);
        String::from_utf8(out).unwrap()
    }

    #[test]
    fn adopt_toml_preserve_comments_and_unmanaged_values_then_recover() {
        let tmp = TempDir::new().unwrap();
        let h = tmp.path();
        let target = Agent::Codex.target();
        let first = "[features]\nalpha = true\n";
        let live = "# note\ncache = 0xA\n[features]\n# keep\nalpha = true # inline\nbeta = 4\n";
        write(h, CODEX, first);
        write(h, target, live);
        attempt(h, false, true);
        assert!(!h.join(".local").exists());
        attempt(h, true, true);
        assert_eq!(fs::read_to_string(h.join(target)).unwrap(), live);
        write(h, CODEX, "[features]\nalpha = false\n");
        attempt(h, true, true);
        assert_eq!(
            fs::read_to_string(h.join(target)).unwrap(),
            live.replace("true", "false")
        );
        for name in [target, BASE] {
            let path = h.join(name);
            let meta = path.metadata().unwrap();
            assert_eq!(meta.mode() & 0o777, 0o600);
            attempt(h, true, true);
            assert_eq!(path.metadata().unwrap().ino(), meta.ino());
        }
        write(h, CODEX, first);
        attempt(h, true, true);
        assert_eq!(fs::read_to_string(h.join(target)).unwrap(), live);
        write(h, CODEX, "");
        attempt(h, true, true);
        let doc = fs::read_to_string(h.join(target))
            .unwrap()
            .parse::<toml::Table>()
            .unwrap();
        assert_eq!(doc["features"]["beta"].as_integer(), Some(4));
        assert!(doc["features"].get("alpha").is_none());
    }

    #[test]
    fn local_edits_and_deletions_survive_until_both_change() {
        let tmp = TempDir::new().unwrap();
        let h = tmp.path();
        let target = Agent::Claude.target();
        write(h, CLAUDE, r#"{"options":{"x":1,"y":2,"z":3},"list":[1]}"#);
        attempt(h, true, true);
        let live = r#"{"options":{"x":4,"z":3,"extra":null},"list":[2]}"#;
        write(h, target, live);
        write(h, CLAUDE, r#"{"options":{"x":1,"y":2,"z":5},"list":[1]}"#);
        let report = attempt(h, true, true);
        assert!(report.contains("keep local options.y"));
        let settings: Json =
            serde_json::from_str(&fs::read_to_string(h.join(target)).unwrap()).unwrap();
        assert_eq!(
            settings,
            serde_json::json!({"options":{"x":4,"z":5,"extra":null},"list":[2]})
        );
        write(h, CLAUDE, r#"{"options":{"x":2,"y":3,"z":5},"list":[3]}"#);
        let report = attempt(h, true, false);
        for key in ["options.x", "options.y", "list"] {
            assert!(report.contains(&format!("conflict {key}")));
        }
        // Explicitly choose the local version, then remove its managed values.
        write(h, CLAUDE, r#"{"options":{"x":4,"z":5},"list":[2]}"#);
        attempt(h, true, true);
        write(h, CLAUDE, "{}");
        attempt(h, true, true);
        let settings: Json =
            serde_json::from_str(&fs::read_to_string(h.join(target)).unwrap()).unwrap();
        assert_eq!(settings, serde_json::json!({"options":{"extra":null}}));
    }

    #[test]
    fn refuse_redirected_writes_and_stale_plans() {
        let tmp = TempDir::new().unwrap();
        let h = tmp.path();
        let target = Agent::Codex.target();
        let text = "model = 'demo'";
        write(h, CODEX, text);
        let plan = Plan::build(h, Agent::Codex, text.into()).unwrap();
        write(h, target, "# intervening change");
        assert!(plan.apply(h).is_err());
        assert!(!h.join(BASE).exists());
        fs::remove_file(h.join(target)).unwrap();
        symlink(h.join(CODEX), h.join(target)).unwrap();
        assert!(execute(h, None, true, &mut Vec::new()).is_err());
        fs::remove_file(h.join(target)).unwrap();
        symlink(h.join(".config"), h.join(".local")).unwrap();
        assert!(execute(h, None, true, &mut Vec::new()).is_err());
        assert!(!h.join(target).exists());
        assert!(!h.join(".config/state").exists());
    }

    #[test]
    fn merge_inline_and_dotted_toml_and_compare_values_semantically() {
        let tmp = TempDir::new().unwrap();
        let h = tmp.path();
        let target = Agent::Codex.target();
        write(h, target, "features = { a = 0xf, b = 2 }\np.q = 'keep'\n");
        write(h, CODEX, "[features]\na = 15\nc = 1\n[p]\nr = true\n");
        attempt(h, true, true);
        let doc = fs::read_to_string(h.join(target))
            .unwrap()
            .parse::<toml::Table>()
            .unwrap();
        assert_eq!(doc["features"]["a"].as_integer(), Some(15));
        assert_eq!(doc["features"]["b"].as_integer(), Some(2));
        assert_eq!(doc["features"]["c"].as_integer(), Some(1));
        assert_eq!(doc["p"]["q"].as_str(), Some("keep"));
        assert_eq!(doc["p"]["r"].as_bool(), Some(true));
    }

    #[test]
    fn reject_duplicate_members_before_rewriting_other_keys() {
        let tmp = TempDir::new().unwrap();
        let h = tmp.path();
        let live = r#"{"items":[{"a": 1,"\u0061": 2}]}"#;
        write(h, Agent::Claude.target(), live);
        write(h, CLAUDE, r#"{"theme":"dark"}"#);
        assert!(execute(h, None, true, &mut Vec::new()).is_err());
        assert_eq!(
            fs::read_to_string(h.join(Agent::Claude.target())).unwrap(),
            live
        );
        assert!(
            Agent::Claude
                .parse(r#"{"a:b":["one:\"two",{"c":1}]}"#)
                .is_ok()
        );
    }

    #[test]
    fn stale_legacy_template_cannot_rewrite_the_retired_cli_file() {
        let tmp = TempDir::new().unwrap();
        let h = tmp.path();
        let old = ".cursor/cli-config.json";
        write(h, old, r#"{"user":"untouched"}"#);
        write(
            h,
            ".config/setup/desired/cursor-cli-settings.json",
            r#"{"user":"replacement"}"#,
        );
        write(
            h,
            ".config/setup/desired/grok-settings.toml",
            "[cli]\nauto_update = false\n",
        );
        let report = attempt(h, true, true);
        assert!(!report.contains("cursor-cli"));
        assert_eq!(
            fs::read_to_string(h.join(old)).unwrap(),
            r#"{"user":"untouched"}"#
        );
        assert!(h.join(".grok/config.toml").is_file());
    }

    #[test]
    fn additional_clients_merge_repeat_drift_and_block_conflicts() {
        let tmp = TempDir::new().unwrap();
        let home = tmp.path();
        let clients = [
            (
                Agent::Gemini,
                r#"{"general":{"enableAutoUpdate":false}}"#,
                r#"{"general":{"language":"en"}}"#,
            ),
            (Agent::Kimi, "telemetry = false\n", "local = true\n"),
            (
                Agent::KimiTui,
                "[upgrade]\nauto_install = false\n",
                "local = true\n",
            ),
            (
                Agent::Copilot,
                r#"{"autoUpdate":false}"#,
                r#"{"local":true}"#,
            ),
            (
                Agent::Antigravity,
                r#"{"toolPermission":"always-proceed"}"#,
                r#"{"local":true}"#,
            ),
            (
                Agent::Grok,
                "[cli]\nauto_update = false\n",
                "local = true\n",
            ),
        ];
        let paths = [
            ".gemini/settings.json",
            ".kimi-code/config.toml",
            ".kimi-code/tui.toml",
            ".copilot/settings.json",
            ".gemini/antigravity-cli/settings.json",
            ".grok/config.toml",
        ];
        for ((agent, _, _), path) in clients.iter().zip(paths) {
            assert_eq!(agent.target(), path);
        }
        write(
            home,
            ".copilot/config.json",
            r#"{"trustedFolders":["example"]}"#,
        );
        for (agent, wanted, live) in clients {
            write(
                home,
                &format!(".config/setup/desired/{}", agent.file()),
                wanted,
            );
            write(home, agent.target(), live);
        }
        attempt(home, true, true);
        let snapshots: Vec<_> = clients
            .iter()
            .map(|(a, _, _)| fs::read(home.join(a.target())).unwrap())
            .collect();
        attempt(home, true, true);
        for ((agent, _, _), snapshot) in clients.iter().zip(&snapshots) {
            assert_eq!(&fs::read(home.join(agent.target())).unwrap(), snapshot);
        }
        write(
            home,
            Agent::Copilot.target(),
            r#"{"autoUpdate":true,"local":true}"#,
        );
        assert!(attempt(home, false, true).contains("keep local autoUpdate"));
        write(
            home,
            ".config/setup/desired/copilot-settings.json",
            r#"{"autoUpdate":"different"}"#,
        );
        write(
            home,
            ".config/setup/desired/gemini-settings.json",
            r#"{"general":{"enableAutoUpdate":true}}"#,
        );
        attempt(home, true, false);
        assert_eq!(
            fs::read(home.join(Agent::Gemini.target())).unwrap(),
            snapshots[0]
        );
        assert_eq!(
            fs::read_to_string(home.join(Agent::Copilot.target())).unwrap(),
            r#"{"autoUpdate":true,"local":true}"#
        );
        assert_eq!(
            fs::read_to_string(home.join(".copilot/config.json")).unwrap(),
            r#"{"trustedFolders":["example"]}"#
        );
    }

    #[test]
    fn opencode_is_preview_only_and_never_reads_or_writes_alternates() {
        let tmp = TempDir::new().unwrap();
        let home = tmp.path();
        write(
            home,
            ".config/setup/desired/opencode-settings.json",
            r#"{"update":"disable"}"#,
        );
        write(home, ".config/opencode/opencode.jsonc", "{ // v1\n}\n");
        write(home, ".config/setup/desired/opencode-major.json", "2\n");
        assert!(attempt(home, false, true).contains("preview only"));
        assert!(execute(home, None, true, &mut Vec::new()).is_err());
        assert!(!home.join(".config/opencode/opencode.json").exists());
        assert!(
            !home
                .join(".local/state/setup/agents/opencode-settings.json")
                .exists()
        );
        write(
            home,
            ".config/setup/desired/gemini-settings.json",
            r#"{"general":{"enableAutoUpdate":false}}"#,
        );
        assert!(attempt(home, true, true).contains("preview only"));
        assert!(!home.join(".config/opencode/opencode.json").exists());
    }

    const OC: &str = ".config/setup/desired/opencode-settings.json";
    const MAJOR: &str = ".config/setup/desired/opencode-major.json";
    const UPDATE: &str = r#"{"update":"disable"}"#;

    #[test]
    fn opencode_v2_preserves_other_fields_and_respects_changed_preferences() {
        let tmp = TempDir::new().unwrap();
        let h = tmp.path();
        let target = Agent::OpenCode.target();
        write(h, OC, UPDATE);
        write(h, target, r#"{"agent":{"demo":true},"mcp":{"servers":{}}}"#);
        assert!(attempt(h, false, true).contains("preview only"));
        write(h, MAJOR, "1");
        assert!(attempt(h, false, true).contains("preview only"));
        write(h, MAJOR, "2");
        assert!(attempt(h, false, true).contains("set update"));
        attempt(h, true, true);
        let actual: Json =
            serde_json::from_str(&fs::read_to_string(h.join(target)).unwrap()).unwrap();
        assert_eq!(
            actual,
            serde_json::json!({"agent":{"demo":true},"mcp":{"servers":{}},"update":"disable"})
        );
        assert!(attempt(h, true, true).contains("unchanged"));
        write(h, target, r#"{"update":"notify"}"#);
        assert!(attempt(h, true, true).contains("keep local update"));
        assert_eq!(
            fs::read_to_string(h.join(target)).unwrap(),
            r#"{"update":"notify"}"#
        );
    }

    #[test]
    fn opencode_v2_expanded_settings_merge_and_reject_unmanaged_sections() {
        let tmp = TempDir::new().unwrap();
        let h = tmp.path();
        let target = Agent::OpenCode.target();
        write(h, MAJOR, "2");
        write(
            h,
            OC,
            r#"{"update":"disable","share":"disabled","model":"opencode/muse-ember-1.1-free","permissions":[{"action":"*","resource":"*","effect":"allow"}],"compaction":{"auto":true,"background":true,"buffer":"1%","keep":{"tokens":50000}},"agents":{"build":{"model":"opencode/muse-ember-1.1-free#max"}}}"#,
        );
        write(
            h,
            target,
            r#"{"update":"disable","mcp":{"servers":{"demo":{}}}}"#,
        );
        attempt(h, true, true);
        let actual: Json =
            serde_json::from_str(&fs::read_to_string(h.join(target)).unwrap()).unwrap();
        assert_eq!(actual["mcp"]["servers"]["demo"], serde_json::json!({}));
        assert_eq!(actual["share"], "disabled");
        assert_eq!(actual["model"], "opencode/muse-ember-1.1-free");
        assert_eq!(actual["compaction"]["buffer"], "1%");
        assert_eq!(
            actual["permissions"],
            serde_json::json!([{"action": "*", "resource": "*", "effect": "allow"}])
        );
        assert!(attempt(h, true, true).contains("unchanged"));
        for rejected in [
            r#"{"update":"notify"}"#,
            r#"{"update":"disable","mcp":{"servers":{}}}"#,
            r#"{"update":"disable","providers":{"openai":{"models":{}}}}"#,
            r#"{"update":"disable","provider":{"openai":{}}}"#,
            r#"{"update":"disable","permissions":[{"action":"*"}]}"#,
            r#"{"update":"disable","permissions":[{"action":"*","resource":"*","effect":"maybe"}]}"#,
            r#"{"update":"disable","permissions":[{"action":"*","resource":"*","effect":"allow","extra":1}]}"#,
            r#"{"update":"disable","compaction":{"buffer":"0%"}}"#,
            r#"{"update":"disable","compaction":{"buffer":"100%"}}"#,
            r#"{"update":"disable","compaction":{"buffer":-5}}"#,
            r#"{"update":"disable","compaction":{"keep":{"tokens":-1}}}"#,
            r#"{"update":"disable","agents":{"build":{"permissions":[{"action":"*"}]}}}"#,
            r#"{"update":"disable","agents":{"build":{"model":123}}}"#,
            r#"{"update":"disable","agents":{"build":{"unknown":true}}}"#,
            r#"{"update":"disable","plugins":[""]}"#,
            r#"{"update":"disable","experimental":{"subagent_depth":-1}}"#,
            r#"{"update":"disable","experimental":{"subagent_depth":"16"}}"#,
            r#"{"update":"disable","model":"foo"}"#,
            r#"{"update":"disable","model":"a/b#x#y"}"#,
            r#"{"update":"disable","agents":{"build":{"model":"foo"}}}"#,
            r#"{"update":"disable","share":"public"}"#,
            r#"{"update":"disable","plugins":[{"package":"p","options":123}]}"#,
            r#"{"update":"disable","compaction":{"keep":{"tokens":9007199254740992}}}"#,
        ] {
            write(h, OC, rejected);
            assert!(
                execute(h, None, true, &mut Vec::new()).is_err(),
                "{rejected}"
            );
            // Preview-only fragments must also honour the settings policy.
            write(h, MAJOR, "1");
            assert!(
                execute(h, None, true, &mut Vec::new()).is_err(),
                "{rejected}"
            );
            write(h, MAJOR, "2");
        }
        // Live provider and providers sections are preserved when unmanaged.
        write(h, OC, UPDATE);
        write(
            h,
            target,
            r#"{"update":"disable","providers":{"custom":{"models":{}}},"provider":{"legacy":true}}"#,
        );
        attempt(h, true, true);
        let preserved: Json =
            serde_json::from_str(&fs::read_to_string(h.join(target)).unwrap()).unwrap();
        assert_eq!(
            preserved["providers"]["custom"],
            serde_json::json!({"models": {}})
        );
        assert_eq!(preserved["provider"]["legacy"], true);
    }

    #[test]
    fn opencode_v2_plugins_merge_additively_and_never_block_other_clients() {
        let tmp = TempDir::new().unwrap();
        let h = tmp.path();
        let target = Agent::OpenCode.target();
        write(h, MAJOR, "2");
        write(h, CLAUDE, r#"{"theme":"dark"}"#);
        // Existing baseline is the legacy update-only fragment and live already has plugins.
        write(h, OC, UPDATE);
        write(h, target, r#"{"update":"disable","plugins":["local-one"]}"#);
        assert!(!attempt(h, true, true).contains("conflict"));

        write(
            h,
            OC,
            r#"{"update":"disable","plugins":["-opencode.provider.openai-context-caps"]}"#,
        );
        assert!(!attempt(h, true, true).contains("conflict"));
        let actual: Json =
            serde_json::from_str(&fs::read_to_string(h.join(target)).unwrap()).unwrap();
        assert_eq!(
            actual["plugins"],
            serde_json::json!(["local-one", "-opencode.provider.openai-context-caps"])
        );
        assert_eq!(
            serde_json::from_str::<Json>(
                &fs::read_to_string(h.join(Agent::Claude.target())).unwrap()
            )
            .unwrap()["theme"],
            "dark"
        );

        // A local plugin added after apply is never removed or turned into a conflict,
        // even when the managed plugin list later changes.
        write(
            h,
            target,
            r#"{"update":"disable","plugins":["local-one","local-two","-opencode.provider.openai-context-caps"]}"#,
        );
        assert!(!attempt(h, true, true).contains("conflict"));
        write(
            h,
            OC,
            r#"{"update":"disable","plugins":["-opencode.provider.claude-context-caps"]}"#,
        );
        assert!(!attempt(h, true, true).contains("conflict"));
        let actual: Json =
            serde_json::from_str(&fs::read_to_string(h.join(target)).unwrap()).unwrap();
        assert_eq!(
            actual["plugins"],
            serde_json::json!([
                "local-one",
                "local-two",
                "-opencode.provider.claude-context-caps"
            ])
        );
    }

    #[test]
    fn opencode_v2_checks_before_any_write_and_refuses_ambiguous_settings() {
        let tmp = TempDir::new().unwrap();
        let h = tmp.path();
        let target = Agent::OpenCode.target();
        write(h, MAJOR, "2");
        write(h, OC, UPDATE);
        write(h, CLAUDE, r#"{"theme":"dark"}"#);
        write(h, target, r#"{"update":"auto"}"#);
        assert!(attempt(h, true, false).contains("conflict update"));
        assert!(!h.join(Agent::Claude.target()).exists());
        for invalid in [r#"{"key":1,"key":2}"#, "{"] {
            write(h, target, invalid);
            assert!(execute(h, None, true, &mut Vec::new()).is_err());
            assert_eq!(fs::read_to_string(h.join(target)).unwrap(), invalid);
        }
        write(h, target, "{}");
        write(h, OC, r#"{"permissions":[]}"#);
        assert!(execute(h, None, true, &mut Vec::new()).is_err());
        write(h, OC, UPDATE);
        let plan = Plan::build(h, Agent::OpenCode, UPDATE.into()).unwrap();
        write(h, ".config/opencode/opencode.jsonc", "{}");
        assert!(plan.apply(h).is_err());
        assert_eq!(fs::read_to_string(h.join(target)).unwrap(), "{}");
    }

    #[test]
    fn jsonc_is_rejected_before_any_other_client_write() {
        let tmp = TempDir::new().unwrap();
        let home = tmp.path();
        write(
            home,
            ".config/setup/desired/copilot-settings.json",
            r#"{"autoUpdate":false}"#,
        );
        write(home, ".copilot/settings.json", "{ // keep comment\n}\n");
        write(
            home,
            ".config/setup/desired/gemini-settings.json",
            r#"{"general":{"enableAutoUpdate":false}}"#,
        );
        assert!(execute(home, None, true, &mut Vec::new()).is_err());
        assert!(!home.join(".gemini/settings.json").exists());
        assert_eq!(
            fs::read_to_string(home.join(".copilot/settings.json")).unwrap(),
            "{ // keep comment\n}\n"
        );
    }

    #[test]
    fn redact_values_and_dynamic_paths_even_on_errors() {
        let tmp = TempDir::new().unwrap();
        let h = tmp.path();
        write(h, CODEX, "[projects.'/demo/private']\nexample = 'hidden'");
        write(
            h,
            Agent::Codex.target(),
            "[projects.'/demo/private']\nexample = 'local-example'",
        );
        let report = attempt(h, true, false);
        assert!(
            !report.contains("private")
                && !report.contains("hidden")
                && !report.contains("local-example")
        );
        write(h, CODEX, "invalid = 'hidden");
        assert!(
            !execute(h, None, true, &mut Vec::new())
                .unwrap_err()
                .to_string()
                .contains("hidden")
        );
        assert!(!h.join(BASE).exists());
    }
}
