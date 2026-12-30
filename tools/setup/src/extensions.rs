//! Compare and add extensions through the local VS Code CLI.
use clap::{Args, Subcommand};
use serde::{Deserialize, Serialize};
use std::{
    collections::{BTreeMap, BTreeSet},
    env,
    fs::File,
    io::{self, Read, Write},
    path::PathBuf,
    process::Command,
};

const MAX_MANIFEST: u64 = 1024 * 1024;
#[derive(Args)]
pub struct Options {
    #[command(subcommand)]
    action: Action,
}
#[derive(Subcommand)]
enum Action {
    /// Compare the manifest to installed extensions
    Diff(Flags),
    /// Install missing extensions and refresh the comparison
    Apply(Flags),
}
#[derive(Args)]
struct Flags {
    /// Manifest containing extension IDs and reasons
    #[arg(long)]
    manifest: Option<PathBuf>,
    /// Print a machine-readable report
    #[arg(long)]
    json: bool,
}
#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct Entry {
    id: String,
    group: String,
    purpose: String,
    #[serde(
        rename = "nixVersion",
        default,
        deserialize_with = "deserialize_version"
    )]
    nix_version: Option<String>,
}
#[derive(Serialize)]
struct Item {
    id: String,
    group: String,
    purpose: String,
    status: &'static str,
    version: Option<String>,
    desired_version: Option<String>,
    install_error: Option<String>,
}
#[derive(Serialize)]
struct Report {
    schema_version: u8,
    items: Vec<Item>,
    refresh_error: Option<String>,
    action_required: Option<&'static str>,
}

fn valid_id(id: &str) -> bool {
    let mut parts = id.split('.');
    let valid = |p: &str| {
        !p.is_empty()
            && p.bytes().all(|c| c.is_ascii_alphanumeric() || c == b'-')
            && p.as_bytes()[0].is_ascii_alphanumeric()
    };
    matches!((parts.next(), parts.next(), parts.next()), (Some(a), Some(b), None) if valid(a) && valid(b))
}
fn deserialize_version<'de, D: serde::Deserializer<'de>>(
    deserializer: D,
) -> Result<Option<String>, D::Error> {
    String::deserialize(deserializer).map(Some)
}
fn valid_version(version: &str) -> bool {
    !version.is_empty()
        && version.len() <= 128
        && version.as_bytes()[0] != b'-'
        && version
            .bytes()
            .all(|c| c.is_ascii_alphanumeric() || b".+_-".contains(&c))
}
fn manifest(flags: &Flags) -> io::Result<Vec<Entry>> {
    let path = match &flags.manifest {
        Some(p) => p.clone(),
        None => {
            PathBuf::from(env::var_os("HOME").ok_or_else(|| io::Error::other("HOME is not set"))?)
                .join(".config/setup/templates/vscode-extensions.json")
        }
    };
    let mut bytes = Vec::new();
    File::open(path)?
        .take(MAX_MANIFEST + 1)
        .read_to_end(&mut bytes)?;
    if bytes.len() as u64 > MAX_MANIFEST {
        return Err(io::Error::other("extension manifest exceeds 1 MiB"));
    }
    let entries: Vec<Entry> = serde_json::from_slice(&bytes).map_err(io::Error::other)?;
    let mut seen = BTreeSet::new();
    for e in &entries {
        if !valid_id(&e.id) || !seen.insert(e.id.to_ascii_lowercase()) {
            return Err(io::Error::other(format!(
                "invalid or duplicate extension ID: {:?}",
                e.id
            )));
        }
        if e.nix_version.as_ref().is_some_and(|v| !valid_version(v)) {
            return Err(io::Error::other(format!(
                "invalid nixVersion for extension {:?}",
                e.id
            )));
        }
        if e.group.trim().is_empty()
            || e.purpose.trim().is_empty()
            || e.group.chars().any(char::is_control)
            || e.purpose.chars().any(char::is_control)
        {
            return Err(io::Error::other(
                "extension group and purpose must be nonempty text without controls",
            ));
        }
    }
    Ok(entries)
}
fn installed() -> io::Result<BTreeMap<String, String>> {
    let out = Command::new("code")
        .args(["--list-extensions", "--show-versions"])
        .output()?;
    if !out.status.success() {
        return Err(io::Error::other(format!(
            "code extension listing failed: {}",
            String::from_utf8_lossy(&out.stderr).trim()
        )));
    }
    if !out.stderr.is_empty() {
        return Err(io::Error::other(
            "code extension listing emitted diagnostics; refusing to interpret it",
        ));
    }
    let s = String::from_utf8(out.stdout).map_err(io::Error::other)?;
    let mut found = BTreeMap::new();
    for line in s.lines() {
        let (id, version) = line
            .split_once('@')
            .ok_or_else(|| io::Error::other("malformed code extension listing"))?;
        if !valid_id(id)
            || !valid_version(version)
            || found
                .insert(id.to_ascii_lowercase(), version.to_string())
                .is_some()
        {
            return Err(io::Error::other(
                "malformed or duplicate code extension listing",
            ));
        }
    }
    Ok(found)
}
fn print_report(report: &Report, json: bool) -> io::Result<()> {
    let mut out = io::stdout().lock();
    if json {
        serde_json::to_writer_pretty(&mut out, report)?;
        writeln!(out)?;
    } else {
        for item in &report.items {
            writeln!(
                out,
                "{}: {}{}{} [{}] {}{}",
                item.id,
                item.status,
                item.version
                    .as_ref()
                    .map(|v| format!(" ({v})"))
                    .unwrap_or_default(),
                item.desired_version
                    .as_ref()
                    .map(|v| format!("; desired Nix version {v}"))
                    .unwrap_or_default(),
                item.group,
                item.purpose,
                item.install_error
                    .as_ref()
                    .map(|e| format!("; install failed: {e}"))
                    .unwrap_or_default()
            )?;
        }
        if let Some(e) = &report.refresh_error {
            writeln!(out, "Refresh failed: {e}")?;
        }
    }
    Ok(())
}
pub fn run(opts: Options) -> io::Result<bool> {
    let (flags, apply) = match opts.action {
        Action::Diff(f) => (f, false),
        Action::Apply(f) => (f, true),
    };
    let entries = manifest(&flags)?;
    let before = installed()?;
    let mut errors = BTreeMap::new();
    let pinned_disagree = entries.iter().any(|e| {
        e.nix_version
            .as_ref()
            .is_some_and(|desired| before.get(&e.id.to_ascii_lowercase()) != Some(desired))
    });
    if apply && !pinned_disagree {
        for e in &entries {
            if e.nix_version.is_none() && !before.contains_key(&e.id.to_ascii_lowercase()) {
                let result = Command::new("code")
                    .args(["--install-extension", &e.id])
                    .output();
                match result {
                    Ok(out) if out.status.success() => {}
                    Ok(out) => {
                        errors.insert(
                            e.id.to_ascii_lowercase(),
                            format!(
                                "exit {}: {}",
                                out.status,
                                String::from_utf8_lossy(&out.stderr).trim()
                            ),
                        );
                    }
                    Err(err) => {
                        errors.insert(e.id.to_ascii_lowercase(), err.to_string());
                    }
                }
            }
        }
    }
    let (after, refresh_error) = if apply && !pinned_disagree {
        match installed() {
            Ok(v) => (Some(v), None),
            Err(e) => (None, Some(e.to_string())),
        }
    } else {
        (Some(before), None)
    };
    let items = entries
        .into_iter()
        .map(|e| {
            let key = e.id.to_ascii_lowercase();
            let version = after.as_ref().and_then(|m| m.get(&key)).cloned();
            let status = if after.is_none() {
                "unknown"
            } else if let Some(desired) = &e.nix_version {
                match &version {
                    None => "missing",
                    Some(actual) if actual == desired => "exact",
                    Some(_) => "version mismatch",
                }
            } else if version.is_some() {
                "installed"
            } else {
                "missing"
            };
            Item {
                id: e.id,
                group: e.group,
                purpose: e.purpose,
                status,
                version,
                desired_version: e.nix_version,
                install_error: errors.remove(&key),
            }
        })
        .collect::<Vec<_>>();
    let success = !(apply && pinned_disagree)
        && refresh_error.is_none()
        && errors.is_empty()
        && items.iter().all(|i| {
            i.install_error.is_none() && (!apply || i.status == "installed" || i.status == "exact")
        });
    if apply && pinned_disagree && !flags.json {
        eprintln!(
            "Nix-pinned extensions disagree with the installed inventory; use the Nix set. No extensions were installed."
        );
    }
    print_report(
        &Report {
            schema_version: 1,
            items,
            refresh_error,
            action_required: (apply && pinned_disagree)
                .then_some("Use the Nix set; no extensions were installed"),
        },
        flags.json,
    )?;
    Ok(success)
}
