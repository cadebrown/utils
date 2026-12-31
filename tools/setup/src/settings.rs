//! Explicit three-way reconciliation of editor and desktop settings.
use crate::merge::{self, Action, Agent, Change, Node};
use clap::{Args, Subcommand, ValueEnum};
use serde_json::Value;
use std::{
    env,
    io::{self, Write},
    path::Path,
};

mod audit;
mod obs;
mod receipt;
use receipt::{Edit, Entry, Receipt, Stored};

#[derive(Args)]
pub struct Options {
    #[command(subcommand)]
    command: Command,
}
#[derive(Subcommand)]
enum Command {
    /// Review native macOS user preferences separately from editable files.
    #[cfg(target_os = "macos")]
    Macos {
        #[command(subcommand)]
        action: NativeAction,
    },
    /// Count declared and local-only preferences without printing keys or values.
    /// Returns 1 for differences, missing inputs or unreadable targets.
    Audit {
        #[command(flatten)]
        selection: Selection,
        /// Compare a staged profile directory containing templates/ without activating it
        #[arg(long)]
        from: Option<std::path::PathBuf>,
        /// Emit a versioned report keyed by template name
        #[arg(long)]
        json: bool,
    },
    /// Preview changes and conflicts.
    Diff {
        #[command(flatten)]
        selection: Selection,
        /// Compare a staged profile directory containing templates/ without activating it
        #[arg(long)]
        from: Option<std::path::PathBuf>,
        /// Print exact acceptance tokens for conflicts in one selected editor.
        #[arg(long)]
        review: bool,
    },
    /// Apply selected templates after checking for conflicts.
    Apply {
        #[command(flatten)]
        selection: Selection,
        /// One exact token from diff --review per accepted conflict. Repeat as needed.
        #[arg(long, value_name = "TEMPLATE:/FIELD:SHA256")]
        accept_reviewed: Vec<String>,
    },
    /// Restore files from the last application if they have not changed.
    Rollback,
}
#[cfg(target_os = "macos")]
#[derive(Subcommand)]
enum NativeAction {
    /// Read the selected keys and report conflicts, without writing.
    Diff {
        /// A rendered macos-defaults.json file in an unactivated profile.
        #[arg(long)]
        from: Option<std::path::PathBuf>,
    },
    /// Recheck the plan before changing the selected user preferences.
    Apply {
        /// Accept first-use differences for this exact reviewed plan.
        #[arg(long)]
        accept_reviewed: Option<String>,
    },
    /// Restore the last application if its managed values have not changed.
    Rollback,
}

#[cfg(target_os = "macos")]
fn native(action: NativeAction) -> io::Result<bool> {
    let mut helper = std::process::Command::new("workstation-defaults");
    match action {
        NativeAction::Diff { from } => {
            helper.arg("diff");
            if let Some(file) = from {
                helper.arg("--from").arg(file);
            }
        }
        NativeAction::Apply { accept_reviewed } => {
            helper.arg("apply");
            if let Some(digest) = accept_reviewed {
                helper.arg("--accept-reviewed").arg(digest);
            }
        }
        NativeAction::Rollback => {
            helper.arg("rollback");
        }
    }
    let result = helper.status()?;
    match result.code() {
        Some(0) => Ok(true),
        Some(1) => Ok(false),
        _ => Err(err("native preferences helper failed")),
    }
}

#[derive(Args)]
struct Selection {
    /// Limit the operation to an application; repeat to select several.
    #[arg(long, value_enum)]
    app: Vec<App>,
}
#[derive(Clone, Copy, PartialEq, Eq, ValueEnum)]
enum App {
    Vscode,
    Cursor,
    Zed,
    Helix,
    Antigravity,
    ClaudeDesktop,
    Linearmouse,
    Omniwm,
    Hammerspoon,
    Obs,
}
#[derive(Clone, Copy)]
enum Format {
    Jsonc,
    Toml,
    Whole,
    ObsUpdates,
}
struct Spec {
    app: App,
    template: &'static str,
    target: &'static str,
    format: Format,
}
impl Spec {
    fn desired(&self, home: &Path, preview: Option<&Path>) -> io::Result<Option<String>> {
        let text = match preview {
            Some(root) => merge::snapshot(root, &format!("templates/{}", self.template)),
            None => template_snapshot(home, self.template),
        }?;
        if self.app == App::Obs && text.as_deref().is_some_and(|s| s != obs::TEMPLATE) {
            return Err(err("unexpected OBS update template"));
        }
        Ok(text)
    }
}

impl Selection {
    fn specs(&self) -> impl Iterator<Item = Spec> {
        specs().into_iter().filter(|spec| {
            // Optional apps require explicit selection.
            if matches!(spec.app, App::ClaudeDesktop | App::Obs) && !cfg!(target_os = "macos") {
                return false;
            }
            if self.app.is_empty() {
                !matches!(spec.app, App::Antigravity | App::ClaudeDesktop | App::Obs)
            } else {
                self.app.contains(&spec.app)
            }
        })
    }
}

fn specs() -> Vec<Spec> {
    let mac = cfg!(target_os = "macos");
    vec![
        Spec {
            app: App::Vscode,
            template: "vscode-settings.json",
            target: if mac {
                "Library/Application Support/Code/User/settings.json"
            } else {
                ".config/Code/User/settings.json"
            },
            format: Format::Jsonc,
        },
        Spec {
            app: App::Cursor,
            template: "cursor-settings.json",
            target: if mac {
                "Library/Application Support/Cursor/User/settings.json"
            } else {
                ".config/Cursor/User/settings.json"
            },
            format: Format::Jsonc,
        },
        Spec {
            app: App::Antigravity,
            template: "antigravity-settings.json",
            target: if mac {
                "Library/Application Support/Antigravity IDE/User/settings.json"
            } else {
                ".config/Antigravity IDE/User/settings.json"
            },
            format: Format::Jsonc,
        },
        Spec {
            app: App::ClaudeDesktop,
            template: "claude-desktop-settings.json",
            target: "Library/Application Support/Claude/claude_desktop_config.json",
            format: Format::Jsonc,
        },
        Spec {
            app: App::Obs,
            template: "obs-updates.ini",
            target: "Library/Application Support/obs-studio/global.ini",
            format: Format::ObsUpdates,
        },
        Spec {
            app: App::Zed,
            template: "zed-settings.json",
            target: ".config/zed/settings.json",
            format: Format::Jsonc,
        },
        Spec {
            app: App::Helix,
            template: "helix.toml",
            target: ".config/helix/config.toml",
            format: Format::Toml,
        },
        Spec {
            app: App::Helix,
            template: "helix-languages.toml",
            target: ".config/helix/languages.toml",
            format: Format::Toml,
        },
        Spec {
            app: App::Linearmouse,
            template: "linearmouse.json",
            target: ".config/linearmouse/linearmouse.json",
            format: Format::Jsonc,
        },
        Spec {
            app: App::Omniwm,
            template: "omniwm-settings.luau",
            target: ".config/omniwm/settings.luau",
            format: Format::Whole,
        },
        Spec {
            app: App::Omniwm,
            template: "omniwm-init.luau",
            target: ".config/omniwm/init.luau",
            format: Format::Whole,
        },
        Spec {
            app: App::Hammerspoon,
            template: "hammerspoon-init.lua",
            target: ".config/hammerspoon/init.lua",
            format: Format::Whole,
        },
        Spec {
            app: App::Omniwm,
            template: "omniwm-shell.luau",
            target: ".config/omniwm/shell/shell.luau",
            format: Format::Whole,
        },
    ]
}
fn err(s: &str) -> io::Error {
    io::Error::other(s)
}
fn parse(format: Format, text: &str) -> io::Result<Node> {
    match format {
        Format::Jsonc => {
            let clean = clean_jsonc(text)?;
            let value: Value = serde_json::from_str(&clean).map_err(|_| err("invalid JSONC"))?;
            if !value.is_object() || !merge::all_members_retained(&clean, &value) {
                return Err(err("expected a JSONC object with unique keys"));
            }
            Ok(value.into())
        }
        Format::Toml => text
            .parse::<toml::Table>()
            .map(|v| toml::Value::Table(v).into())
            .map_err(|_| err("invalid TOML")),
        Format::ObsUpdates => obs::parse(text),
        Format::Whole => unreachable!(),
    }
}
// Replace comments and trailing commas by spaces, retaining byte offsets.
fn clean_jsonc(text: &str) -> io::Result<String> {
    clean_jsonc_impl(text, true)
}
fn clean_jsonc_impl(text: &str, trailing: bool) -> io::Result<String> {
    let mut b = text.as_bytes().to_vec();
    let mut i = 0;
    let mut quoted = false;
    while i < b.len() {
        if quoted {
            if b[i] == b'\\' {
                i += 2;
                continue;
            }
            if b[i] == b'"' {
                quoted = false;
            }
            i += 1;
            continue;
        }
        if b[i] == b'"' {
            quoted = true;
            i += 1;
            continue;
        }
        if b[i] == b'/' && i + 1 < b.len() && (b[i + 1] == b'/' || b[i + 1] == b'*') {
            let block = b[i + 1] == b'*';
            b[i] = b' ';
            b[i + 1] = b' ';
            i += 2;
            let mut ended = !block;
            while i < b.len() {
                if block && b[i] == b'*' && i + 1 < b.len() && b[i + 1] == b'/' {
                    b[i] = b' ';
                    b[i + 1] = b' ';
                    i += 2;
                    ended = true;
                    break;
                }
                if !block && (b[i] == b'\n' || b[i] == b'\r') {
                    break;
                }
                if b[i] != b'\n' && b[i] != b'\r' {
                    b[i] = b' ';
                }
                i += 1;
            }
            if !ended {
                return Err(err("unterminated JSONC comment"));
            }
            continue;
        }
        i += 1;
    }
    if quoted {
        return Err(err("unterminated JSONC string"));
    }
    i = 0;
    quoted = false;
    while i < b.len() {
        if quoted {
            if b[i] == b'\\' {
                i += 2;
                continue;
            }
            if b[i] == b'"' {
                quoted = false;
            }
        } else if b[i] == b'"' {
            quoted = true;
        } else if trailing && b[i] == b',' {
            let mut j = i + 1;
            while j < b.len() && b[j].is_ascii_whitespace() {
                j += 1;
            }
            if j < b.len()
                && (b[j] == b'}' || b[j] == b']')
                && !matches!(
                    b[..i].iter().rev().find(|v| !v.is_ascii_whitespace()),
                    Some(b'{' | b'[')
                )
            {
                b[i] = b' ';
            }
        }
        i += 1;
    }
    String::from_utf8(b).map_err(|_| err("invalid UTF-8"))
}
#[derive(Clone)]
struct Member {
    key: String,
    key_start: usize,
    value_start: usize,
    value_end: usize,
    comma_before: Option<usize>,
    comma_after: Option<usize>,
}
fn skip(b: &[u8], i: &mut usize) {
    while *i < b.len() && b[*i].is_ascii_whitespace() {
        *i += 1;
    }
}
fn string_end(b: &[u8], i: &mut usize) {
    *i += 1;
    while *i < b.len() {
        if b[*i] == b'\\' {
            *i += 2;
        } else if b[*i] == b'"' {
            *i += 1;
            break;
        } else {
            *i += 1;
        }
    }
}
fn value_end(b: &[u8], i: &mut usize) {
    if b[*i] == b'"' {
        string_end(b, i);
        return;
    }
    if b[*i] == b'{' || b[*i] == b'[' {
        let mut stack = vec![b[*i]];
        *i += 1;
        while !stack.is_empty() {
            match b[*i] {
                b'"' => string_end(b, i),
                b'{' | b'[' => {
                    stack.push(b[*i]);
                    *i += 1;
                }
                b'}' | b']' => {
                    stack.pop();
                    *i += 1;
                }
                _ => *i += 1,
            }
        }
    } else {
        while *i < b.len() && !matches!(b[*i], b',' | b'}' | b']' | b' ' | b'\t' | b'\r' | b'\n') {
            *i += 1;
        }
    }
}
fn object_members(clean: &str, start: usize) -> io::Result<(Vec<Member>, usize)> {
    let b = clean.as_bytes();
    let mut i = start;
    skip(b, &mut i);
    if b.get(i) != Some(&b'{') {
        return Err(err("expected object"));
    }
    i += 1;
    let mut result: Vec<Member> = Vec::new();
    let mut prev = None;
    loop {
        skip(b, &mut i);
        if b[i] == b'}' {
            return Ok((result, i));
        }
        let ks = i;
        string_end(b, &mut i);
        let key: String = serde_json::from_str(&clean[ks..i]).map_err(|_| err("invalid key"))?;
        skip(b, &mut i);
        i += 1;
        skip(b, &mut i);
        let vs = i;
        value_end(b, &mut i);
        let ve = i;
        skip(b, &mut i);
        let comma = if b[i] == b',' {
            let c = i;
            i += 1;
            Some(c)
        } else {
            None
        };
        result.push(Member {
            key,
            key_start: ks,
            value_start: vs,
            value_end: ve,
            comma_before: prev,
            comma_after: comma,
        });
        prev = comma;
    }
}
fn jsonc_render(live: &str, wanted: &str, changes: &[Change]) -> io::Result<(String, Vec<Edit>)> {
    let source: Value =
        serde_json::from_str(&clean_jsonc(wanted)?).map_err(|_| err("invalid desired JSONC"))?;
    let mut output = live.to_owned();
    let mut edits = Vec::new();
    for change in changes
        .iter()
        .filter(|c| matches!(c.action, Action::Set | Action::Remove))
    {
        let clean = clean_jsonc_impl(&output, false)?;
        let mut start = 0;
        for part in &change.path[..change.path.len() - 1] {
            let (m, _) = object_members(&clean, start)?;
            start = m
                .iter()
                .find(|m| &m.key == part)
                .ok_or_else(|| err("missing parent"))?
                .value_start;
        }
        let (members, close) = object_members(&clean, start)?;
        let key = change.path.last().ok_or_else(|| err("invalid path"))?;
        let member = members.iter().find(|m| &m.key == key);
        if change.action == Action::Remove {
            let m = member.ok_or_else(|| err("missing key"))?;
            if output[m.key_start..m.value_end] != clean[m.key_start..m.value_end] {
                return Err(err("cannot remove a value containing comments safely"));
            }
            // Remove only syntax; comments and surrounding whitespace remain intact.
            let mut ranges = vec![(m.key_start, m.value_end)];
            if let Some(c) = m.comma_after.or(m.comma_before) {
                ranges.push((c, c + 1));
            }
            ranges.sort_by_key(|r| std::cmp::Reverse(r.0));
            for (a, b) in ranges {
                edits.push(Edit::replace(&mut output, a..b, ""));
            }
        } else {
            let mut v = &source;
            for part in &change.path {
                v = v.get(part).ok_or_else(|| err("missing desired key"))?;
            }
            let encoded = serde_json::to_string(v)?;
            if let Some(m) = member {
                // Replacing a compound value with embedded comments would discard them.
                if output[m.value_start..m.value_end] != clean[m.value_start..m.value_end] {
                    return Err(err("cannot replace a value containing comments safely"));
                }
                edits.push(Edit::replace(
                    &mut output,
                    m.value_start..m.value_end,
                    &encoded,
                ));
            } else {
                let addition = format!("\n  {}: {}\n", serde_json::to_string(key)?, encoded);
                let mut at = close;
                if let Some(last) = members.last().filter(|m| m.comma_after.is_none()) {
                    let i = last.value_end;
                    edits.push(Edit::replace(&mut output, i..i, ","));
                    at += 1;
                }
                edits.push(Edit::replace(&mut output, at..at, &addition));
            }
        }
    }
    parse(Format::Jsonc, &output)?;
    Ok((output, edits))
}

const RECEIPT: &str = ".local/state/setup/settings/rollback.json";
fn empty(format: Format) -> &'static str {
    match format {
        Format::Jsonc => "{}",
        Format::Toml | Format::Whole | Format::ObsUpdates => "",
    }
}
fn update(home: &Path, entry: &Entry) -> io::Result<()> {
    match (&entry.before, &entry.after) {
        (_, Some(after)) => merge::replace(home, &entry.path, entry.before.as_deref(), after),
        (Some(before), None) => merge::remove(home, &entry.path, before),
        (None, None) => Ok(()),
    }
}
fn template_snapshot(home: &Path, name: &str) -> io::Result<Option<String>> {
    let relative = format!(".config/setup/templates/{name}");
    // Validate every ancestor with the descriptor-anchored no-follow reader.
    merge::snapshot(home, ".config/setup/templates/.setup-path-check")?;
    let path = home.join(&relative);
    match std::fs::symlink_metadata(&path) {
        Ok(meta) if meta.file_type().is_symlink() => {
            let canonical = std::fs::canonicalize(&path)?;
            if !canonical.starts_with("/nix/store") || canonical == Path::new("/nix/store") {
                return Err(err("template symlink must point into /nix/store"));
            }
            let file = std::fs::File::open(canonical)?;
            if !file.metadata()?.is_file() {
                return Err(err("expected a regular template"));
            }
            use std::io::Read;
            let mut text = String::new();
            file.take(4 * 1024 * 1024 + 1).read_to_string(&mut text)?;
            if text.len() > 4 * 1024 * 1024 {
                return Err(err("template exceeds 4 MiB"));
            }
            Ok(Some(text))
        }
        Ok(_) => merge::snapshot(home, &relative),
        Err(e) if e.kind() == io::ErrorKind::NotFound => Ok(None),
        Err(e) => Err(e),
    }
}
fn destination(home: &Path, spec: &Spec) -> io::Result<String> {
    // A common dotfiles layout links the application-owned file to this
    // exact home-relative file. Never write through the link. Use the fixed
    // target and the same descriptor-anchored reader as for unlinked files.
    let linked = match spec.app {
        App::Vscode => Some(".config/vscode/settings.json"),
        App::Cursor => Some(".config/cursor/settings.json"),
        _ => None,
    };
    if let Some(relative) = linked
        && spec.target.starts_with("Library/")
        && home.join(spec.target).is_symlink()
    {
        let link = std::fs::read_link(home.join(spec.target))?;
        if link != home.join(relative) || merge::snapshot(home, relative)?.is_none() {
            return Err(err(
                "unexpected editor settings link; review the existing file owner",
            ));
        }
        return Ok(relative.to_owned());
    }
    if spec.app == App::Linearmouse {
        // LinearMouse 0.13 prefers an existing Application Support file. New
        // profiles use .config. Never create a second, shadowed preference.
        let legacy = "Library/Application Support/linearmouse/linearmouse.json";
        return Ok(if home.join(legacy).try_exists()? {
            legacy
        } else {
            spec.target
        }
        .to_string());
    }
    let Some(rest) = spec.target.strip_prefix(".config/") else {
        return Ok(spec.target.to_owned());
    };
    let Some(root) = env::var_os("XDG_CONFIG_HOME").filter(|v| !v.is_empty()) else {
        return Ok(spec.target.to_owned());
    };
    let root = Path::new(&root);
    if !root.is_absolute()
        || root
            .components()
            .any(|c| matches!(c, std::path::Component::ParentDir))
    {
        return Err(err(
            "XDG_CONFIG_HOME must be absolute without parent components",
        ));
    }
    let dir = root
        .strip_prefix(home)
        .map_err(|_| err("settings can only manage XDG_CONFIG_HOME within HOME"))?;
    if dir.as_os_str().is_empty() {
        return Err(err("XDG_CONFIG_HOME cannot be HOME itself"));
    }
    dir.join(rest)
        .to_str()
        .map(str::to_owned)
        .ok_or_else(|| err("non-UTF-8 settings path"))
}

// LinearMouse merges all matching schemes in order. Project just the generic
// mouse rule for three-way comparison, then put it back in its old slot. New
// defaults precede more specific device rules so the latter keep precedence.
struct MouseSchemes {
    projected: String,
    others: Vec<Value>,
    slot: Option<usize>,
    schema: Option<Value>,
}
impl MouseSchemes {
    // A custom template with other schemes must keep its array atomic.
    fn generic_template(raw: &str) -> io::Result<Option<Self>> {
        let template = Self::read(raw)?;
        Ok((template.others.is_empty() && template.slot.is_some()).then_some(template))
    }

    fn read(raw: &str) -> io::Result<Self> {
        let mut root: Value =
            serde_json::from_str(raw).map_err(|_| err("invalid LinearMouse JSON"))?;
        if !merge::all_members_retained(raw, &root) {
            return Err(err("duplicate LinearMouse property"));
        }
        let obj = root
            .as_object_mut()
            .ok_or_else(|| err("invalid LinearMouse root"))?;
        let schema = obj.remove("$schema");
        let mut rows = match obj.remove("schemes") {
            Some(Value::Array(items)) => items,
            None => vec![],
            _ => return Err(err("invalid LinearMouse schemes")),
        };
        let selector = serde_json::json!({"device":{"category":"mouse"}});
        let hits = rows
            .iter()
            .enumerate()
            .filter_map(|(i, row)| (row.get("if") == Some(&selector)).then_some(i))
            .collect::<Vec<_>>();
        if hits.len() > 1 {
            return Err(err("multiple default mouse schemes need a manual choice"));
        }
        let slot = hits.first().copied();
        if let Some(index) = slot {
            obj.insert("schemes".into(), rows.remove(index));
        }
        Ok(Self {
            projected: serde_json::to_string(&root)?,
            others: rows,
            slot,
            schema,
        })
    }
    fn render(mut self, text: &str, template: &Self) -> io::Result<String> {
        let mut value: Value = serde_json::from_str(text)?;
        let obj = value
            .as_object_mut()
            .ok_or_else(|| err("invalid mouse settings"))?;
        if let Some(row) = obj.remove("schemes") {
            self.others.insert(self.slot.unwrap_or(0), row);
        }
        if let Some(schema) = self.schema.or_else(|| template.schema.clone()) {
            obj.insert("$schema".into(), schema);
        }
        obj.insert("schemes".into(), Value::Array(self.others));
        Ok(serde_json::to_string_pretty(&value)? + "\n")
    }
}

// Language overrides use nested maps. Arrays remain opaque JSON in Node,
// so inspect their contents too before accepting any managed template.
fn contains_configure_environment(node: &Node) -> bool {
    const KEY: &str = "cmake.configureEnvironment";
    fn nested(value: &Value) -> bool {
        match value {
            Value::Object(map) => map.contains_key(KEY) || map.values().any(nested),
            Value::Array(items) => items.iter().any(nested),
            _ => false,
        }
    }
    match node {
        Node::Fields(map) => {
            map.contains_key(KEY) || map.values().any(contains_configure_environment)
        }
        Node::Json(value) => nested(value),
        Node::Toml(_) => false,
    }
}

// Only leaf values already present in both documents may be adopted.
// A dotted editor key is a single path segment. No path wildcards or merges
// of whole objects, which could silently replace app-owned child fields.
fn reviewable(path: &[String], current: &Node, desired: &Node) -> bool {
    fn leaf<'a>(mut value: &'a Node, path: &[String]) -> Option<&'a Value> {
        for key in path {
            let Node::Fields(fields) = value else {
                return None;
            };
            value = fields.get(key)?;
        }
        if let Node::Json(v) = value {
            Some(v)
        } else {
            None
        }
    }
    if path.is_empty()
        || !path.iter().all(|k| {
            !k.is_empty()
                && k.len() <= 64
                && k.bytes()
                    .all(|b| b.is_ascii_alphanumeric() || b"_-.[]".contains(&b))
        })
    {
        return false;
    }
    match (leaf(current, path), leaf(desired, path)) {
        (Some(Value::Array(old)), Some(Value::Array(new))) => {
            path == ["cmake.configureArgs"] && old.iter().chain(new).all(Value::is_string)
        }
        (Some(a), Some(b)) => !a.is_array() && !b.is_array(),
        _ => false,
    }
}

// Bind the token to exact bytes, including an absent baseline, the resolved
// editor path and the current home. A staged template must be identical to
// the installed one. Render no values, comments or private paths.
fn review_token(
    home: &Path,
    template: &str,
    target: &str,
    baseline: Option<&str>,
    live: &str,
    desired: &str,
    path: &[String],
) -> String {
    use ring::digest::{Context, SHA256};
    let label = format!("{template}:/{}", path.join("/"));
    let mut hash = Context::new(&SHA256);
    hash.update(b"setup-editor-v1");
    hash.update(&[u8::from(baseline.is_some())]);
    for field in [
        home.as_os_str().as_encoded_bytes(),
        label.as_bytes(),
        target.as_bytes(),
        baseline.unwrap_or_default().as_bytes(),
        live.as_bytes(),
        desired.as_bytes(),
    ] {
        hash.update(&(field.len() as u64).to_be_bytes());
        hash.update(field);
    }
    let digest = hash
        .finish()
        .as_ref()
        .iter()
        .map(|b| format!("{b:02x}"))
        .collect::<String>();
    format!("{label}:{digest}")
}

fn operation(
    home: &Path,
    selection: &Selection,
    apply: bool,
    preview: Option<&Path>,
    reviewed: Option<&[String]>,
    out: &mut impl Write,
) -> io::Result<bool> {
    if reviewed.is_some()
        && !matches!(
            selection.app.as_slice(),
            [App::Vscode | App::Cursor | App::Antigravity | App::Zed]
        )
    {
        return Err(err("review requires one explicit editor --app"));
    }
    let mut pending = reviewed
        .unwrap_or_default()
        .iter()
        .cloned()
        .collect::<std::collections::BTreeSet<_>>();
    if reviewed.is_some_and(|tokens| tokens.len() != pending.len()) {
        return Err(err("duplicate editor review token"));
    }
    let _writer = apply.then(|| merge::lock_writes(home)).transpose()?;
    let previous_receipt = merge::snapshot(home, RECEIPT)?;
    if apply && let Some(bytes) = &previous_receipt {
        let previous: Receipt =
            serde_json::from_str(bytes).map_err(|_| err("invalid rollback receipt"))?;
        if !previous.complete {
            return Err(err(
                "interrupted settings change; run setup settings rollback before retrying",
            ));
        }
    }
    let mut entries = Vec::new();
    let mut checked = Vec::new();
    let mut destinations = Vec::new();
    let mut found = false;
    let mut conflict = false;
    for spec in selection.specs() {
        let template = format!(".config/setup/templates/{}", spec.template);
        let Some(wanted) = spec.desired(home, preview)? else {
            continue;
        };
        found = true;
        let baseline = format!(".local/state/setup/settings/baselines/{}", spec.template);
        let base = merge::snapshot(home, &baseline)?;
        let target = destination(home, &spec)?;
        if target != spec.target {
            writeln!(
                out,
                "{}: using existing configuration location",
                spec.template
            )?;
        }
        destinations.push((spec.template, target.clone()));
        let live = merge::snapshot(home, &target)?;
        let old = base.as_deref().unwrap_or(empty(spec.format));
        let current = live.as_deref().unwrap_or(empty(spec.format));
        let mut inverse = None;
        let output = if matches!(spec.format, Format::Whole) {
            if current == wanted {
                None
            } else if old == wanted {
                writeln!(out, "{}: keep local", spec.template)?;
                None
            } else if current != old {
                writeln!(out, "{}: conflict", spec.template)?;
                conflict = true;
                None
            } else {
                writeln!(out, "{}: replace", spec.template)?;
                Some(wanted.clone())
            }
        } else {
            let mouse = if spec.app == App::Linearmouse
                && let Some(template) = MouseSchemes::generic_template(&wanted)?
            {
                Some((
                    MouseSchemes::read(old)?,
                    MouseSchemes::read(current)?,
                    template,
                ))
            } else {
                None
            };
            let (old, current, desired) = match mouse.as_ref() {
                Some((a, b, c)) => (
                    a.projected.as_str(),
                    b.projected.as_str(),
                    c.projected.as_str(),
                ),
                None => (old, current, wanted.as_str()),
            };
            let mut changes = Vec::new();
            let parse_role = |s, role| {
                parse(spec.format, s).map_err(|e| err(&format!("{} {role}: {e}", spec.template)))
            };
            let old_node = parse_role(old, "baseline")?;
            let current_node = parse_role(current, "live")?;
            let desired_node = parse_role(desired, "template")?;
            if matches!(spec.app, App::Vscode | App::Cursor | App::Antigravity)
                && [&old_node, &desired_node]
                    .into_iter()
                    .any(contains_configure_environment)
            {
                return Err(err(
                    "keep CMake configure environment outside managed editor settings",
                ));
            }
            merge::compare(
                &mut Vec::new(),
                Some(&old_node),
                Some(&current_node),
                Some(&desired_node),
                &mut changes,
            );
            for change in &mut changes {
                if reviewed.is_some()
                    && change.action == Action::Conflict
                    && reviewable(&change.path, &current_node, &desired_node)
                {
                    let token = review_token(
                        home,
                        spec.template,
                        &target,
                        base.as_deref(),
                        current,
                        desired,
                        &change.path,
                    );
                    if !apply {
                        writeln!(out, "review: {token}")?;
                    } else if pending.remove(&token) {
                        change.action = Action::Set;
                    }
                }
                let label = match change.action {
                    Action::Set => "set",
                    Action::Remove => "remove",
                    Action::Local => "keep local",
                    Action::Conflict => {
                        conflict = true;
                        "conflict"
                    }
                };
                // Keys can contain sensitive dynamic identifiers; report only safe identifiers.
                let path = change
                    .path
                    .iter()
                    .map(|s| {
                        if !s.is_empty()
                            && s.len() <= 64
                            && s.chars()
                                .all(|c| c.is_ascii_alphanumeric() || "_-.[]".contains(c))
                        {
                            s.as_str()
                        } else {
                            "<key>"
                        }
                    })
                    .collect::<Vec<_>>()
                    .join(".");
                writeln!(out, "{}: {label} {path}", spec.template)?;
            }
            if changes
                .iter()
                .any(|c| matches!(c.action, Action::Set | Action::Remove))
            {
                Some(match spec.format {
                    Format::Jsonc => {
                        let (rendered, edits) = jsonc_render(current, desired, &changes)?;
                        if let Some((_, live, template)) = mouse {
                            live.render(&rendered, &template)?
                        } else {
                            inverse = Some(edits);
                            rendered
                        }
                    }
                    Format::Toml => Agent::Codex.render(current, &wanted, &changes)?,
                    Format::ObsUpdates => obs::insert(current)?,
                    Format::Whole => unreachable!(),
                })
            } else {
                None
            }
        };
        checked.push((template, Some(wanted.clone())));
        if let Some(after) = output {
            entries.push((
                Entry {
                    path: target,
                    before: live,
                    after: Some(after),
                },
                inverse,
            ));
        } else {
            checked.push((target, live));
        }
        if base.as_ref() != Some(&wanted) {
            writeln!(out, "{}: update baseline", spec.template)?;
            entries.push((
                Entry {
                    path: baseline,
                    before: base,
                    after: Some(wanted),
                },
                None,
            ));
        } else {
            checked.push((baseline, base));
        }
    }
    if !found {
        return Err(err("no selected templates in ~/.config/setup/templates"));
    }
    if !pending.is_empty() {
        return Err(err(
            "unknown or stale editor review token; repeat diff --review",
        ));
    }
    if conflict {
        writeln!(out, "Resolve conflicts before applying. No files changed.")?;
        return Ok(false);
    }
    if apply && !entries.is_empty() {
        for spec in specs() {
            if let Some((_, target)) = destinations.iter().find(|(name, _)| *name == spec.template)
                && &destination(home, &spec)? != target
            {
                return Err(err("settings destination changed during planning"));
            }
        }
        for (path, expected) in &checked {
            if (if let Some(name) = path.strip_prefix(".config/setup/templates/") {
                template_snapshot(home, name)?
            } else {
                merge::snapshot(home, path)?
            }) != *expected
            {
                return Err(err("settings changed during planning"));
            }
        }
        for (entry, _) in &entries {
            if merge::snapshot(home, &entry.path)? != entry.before {
                return Err(err("settings changed during planning"));
            }
        }
        let mut transaction = Receipt {
            entries: entries
                .iter_mut()
                .map(|(entry, edits)| Stored::new(entry, edits.take()))
                .collect::<io::Result<_>>()?,
            complete: false,
        };
        let receipt = serde_json::to_string(&transaction)?;
        if receipt.len() > 4 * 1024 * 1024 {
            return Err(err("rollback receipt exceeds 4 MiB"));
        }
        // Record recovery information before the first mutation.
        merge::replace(home, RECEIPT, previous_receipt.as_deref(), &receipt)?;
        for (entry, _) in &entries {
            update(home, entry)?;
        }
        for (entry, _) in &entries {
            if merge::snapshot(home, &entry.path)? != entry.after {
                return Err(err("settings changed during apply; receipt retained"));
            }
        }
        transaction.complete = true;
        merge::replace(
            home,
            RECEIPT,
            Some(&receipt),
            &serde_json::to_string(&transaction)?,
        )?;
        writeln!(out, "Settings applied. Rollback is available.")?;
    } else if entries.is_empty() {
        writeln!(out, "Settings unchanged.")?;
    }
    Ok(true)
}
fn rollback(home: &Path, out: &mut impl Write) -> io::Result<bool> {
    let _writer = merge::lock_writes(home)?;
    let text =
        merge::snapshot(home, RECEIPT)?.ok_or_else(|| err("no settings rollback available"))?;
    let receipt: Receipt =
        serde_json::from_str(&text).map_err(|_| err("invalid rollback receipt"))?;
    // Treat the receipt as untrusted: only fixed, known destinations and baselines.
    let mut allowed = std::collections::BTreeMap::new();
    for spec in specs() {
        // An unrelated editor may have a custom link. Only resolved paths
        // are allowed, and a receipt for an unresolved target fails below.
        if let Ok(target) = destination(home, &spec) {
            allowed.insert(target, (spec.format, false));
        }
        allowed.insert(
            format!(".local/state/setup/settings/baselines/{}", spec.template),
            (spec.format, true),
        );
    }
    let mut seen = std::collections::BTreeSet::new();
    let mut restores = Vec::new();
    for entry in &receipt.entries {
        let path = entry.path();
        let Some(&(format, baseline)) = allowed.get(path) else {
            return Err(err("unsafe rollback receipt"));
        };
        if !seen.insert(path) {
            return Err(err("unsafe rollback receipt"));
        }
        entry.validate(format, baseline)?;
        let current = merge::snapshot(home, path)?;
        if entry.matches_before(current.as_deref()) {
            continue;
        }
        if !entry.matches_after(current.as_deref()) {
            writeln!(out, "{path}: changed since apply; rollback refused")?;
            return Ok(false);
        }
        restores.push(entry.restore(current)?);
    }
    for restore in restores.iter().rev() {
        update(home, restore)?;
    }
    for entry in &receipt.entries {
        if !entry.matches_before(merge::snapshot(home, entry.path())?.as_deref()) {
            return Err(err("settings changed during rollback; receipt retained"));
        }
    }
    merge::remove(home, RECEIPT, &text)?;
    writeln!(out, "Settings restored.")?;
    Ok(true)
}
pub fn run(options: Options) -> io::Result<bool> {
    let home = env::var_os("HOME").ok_or_else(|| err("Set HOME first"))?;
    let home = Path::new(&home);
    if !home.is_absolute()
        || home
            .components()
            .any(|c| matches!(c, std::path::Component::ParentDir))
    {
        return Err(err("HOME must be absolute without parent components"));
    }
    let out = &mut io::stdout().lock();
    match options.command {
        #[cfg(target_os = "macos")]
        Command::Macos { action } => native(action),
        Command::Audit {
            selection,
            from,
            json,
        } => audit::run(home, &selection, from.as_deref(), json, out),
        Command::Diff {
            selection,
            from,
            review,
        } => operation(
            home,
            &selection,
            false,
            from.as_deref(),
            review.then_some(&[]),
            out,
        ),
        Command::Apply {
            selection,
            accept_reviewed,
        } => operation(
            home,
            &selection,
            true,
            None,
            (!accept_reviewed.is_empty()).then_some(&accept_reviewed),
            out,
        ),
        Command::Rollback => rollback(home, out),
    }
}
