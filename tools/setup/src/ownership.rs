//! Read-only skill ownership evidence. Never print local paths or file contents.
use clap::Args;
use serde::Serialize;
use std::{
    collections::{BTreeMap, BTreeSet},
    env, fs,
    io::{self, Write},
    path::{Path, PathBuf},
};

const ROOTS: &[&str] = &[
    ".agents",
    ".claude",
    ".cursor",
    ".gemini",
    ".pi/agent",
    ".config/opencode",
    ".copilot",
];

#[derive(Args)]
pub struct Options {
    /// Read a candidate catalog without installing it
    #[arg(long)]
    from: Option<PathBuf>,
    /// Limit inspection to a supported client root; may be repeated
    #[arg(long, value_parser = parse_root)]
    root: Vec<String>,
    /// Produce a versioned report
    #[arg(long)]
    json: bool,
}

fn parse_root(value: &str) -> Result<String, &'static str> {
    if ROOTS.contains(&value) {
        Ok(value.to_owned())
    } else {
        Err("unsupported skill root")
    }
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
struct RootReport {
    root: String,
    status: &'static str,
    aliases: Vec<String>,
    unmanaged_entries: usize,
    skills: BTreeMap<String, &'static str>,
}

fn catalog(path: PathBuf) -> io::Result<Vec<String>> {
    let data = crate::catalog::load(path)?;
    let skills = data
        .sections
        .get("skills")
        .ok_or_else(|| io::Error::other("Catalog has no skills section"))?;
    if skills.keys().any(|n| {
        n.is_empty()
            || !n
                .bytes()
                .all(|b| b.is_ascii_lowercase() || b.is_ascii_digit() || b == b'-')
    }) {
        return Err(io::Error::other("Catalog contains an invalid skill name"));
    }
    Ok(skills.keys().cloned().collect())
}

fn skill_status(dir: &Path) -> &'static str {
    match fs::symlink_metadata(dir) {
        Err(e) if e.kind() == io::ErrorKind::NotFound => return "absent",
        Err(_) => return "unreadable",
        Ok(_) => (),
    }
    let metadata = match fs::metadata(dir) {
        Ok(m) => m,
        Err(e) if e.kind() == io::ErrorKind::NotFound => return "dangling",
        Err(_) => return "unreadable",
    };
    if !metadata.is_dir() {
        return "collision";
    }
    let marker = dir.join("SKILL.md");
    match fs::metadata(&marker) {
        Ok(m) if m.is_file() => match marker.canonicalize() {
            Ok(p) if p.starts_with("/nix/store") => "store",
            Ok(_) => "unmanaged",
            Err(_) => "unreadable",
        },
        Ok(_) => "collision",
        Err(e) if e.kind() == io::ErrorKind::NotFound => "missing-file",
        Err(_) => "unreadable",
    }
}

pub fn run(opts: Options) -> io::Result<bool> {
    let home = env::var_os("HOME")
        .map(PathBuf::from)
        .filter(|p| p.is_absolute())
        .and_then(|p| p.canonicalize().ok())
        .filter(|p| p.is_dir())
        .ok_or_else(|| io::Error::other("Set HOME to a readable directory"))?;
    let skills = catalog(match opts.from {
        Some(p) => p,
        None => crate::catalog::path()?,
    })?;
    let selected: BTreeSet<_> = skills.iter().map(String::as_str).collect();
    let roots: BTreeSet<String> = if opts.root.is_empty() {
        ROOTS.iter().map(|s| (*s).to_owned()).collect()
    } else {
        opts.root.into_iter().collect()
    };
    let mut reports = Vec::new();
    let mut resolved = BTreeMap::new();
    for root in roots {
        let dir = home.join(&root).join("skills");
        let mut report = RootReport {
            root: root.clone(),
            status: "present",
            aliases: Vec::new(),
            unmanaged_entries: 0,
            skills: BTreeMap::new(),
        };
        // Root aliases matter even when neither skills directory exists yet.
        if let Ok(real_root) = home.join(&root).canonicalize() {
            resolved.insert(root.clone(), real_root.join("skills"));
        }
        match fs::read_dir(&dir) {
            Ok(entries) => {
                if let Ok(real) = dir.canonicalize() {
                    resolved.insert(root.clone(), real);
                } else {
                    report.status = "unreadable";
                }
                for entry in entries {
                    match entry {
                        Ok(entry) => {
                            if !entry
                                .file_name()
                                .to_str()
                                .is_some_and(|s| selected.contains(s))
                            {
                                report.unmanaged_entries += 1;
                            }
                        }
                        Err(_) => report.status = "unreadable",
                    }
                }
            }
            Err(e)
                if e.kind() == io::ErrorKind::NotFound
                    && fs::symlink_metadata(&dir)
                        .is_err_and(|e| e.kind() == io::ErrorKind::NotFound) =>
            {
                report.status = "absent"
            }
            Err(_) => report.status = "unreadable",
        }
        for name in &skills {
            report
                .skills
                .insert(name.clone(), skill_status(&dir.join(name)));
        }
        reports.push(report);
    }
    for report in &mut reports {
        if let Some(real) = resolved.get(&report.root) {
            report.aliases = resolved
                .iter()
                .filter(|(root, p)| *root != &report.root && *p == real)
                .map(|(root, _)| root.clone())
                .collect();
        }
    }
    let ok = reports.iter().all(|r| {
        r.status != "unreadable" && r.aliases.is_empty() && r.skills.values().all(|s| *s == "store")
    });
    if opts.json {
        crate::output_json(&serde_json::json!({"schemaVersion": 1, "roots": reports}))?;
    } else {
        let mut out = io::stdout().lock();
        for r in &reports {
            writeln!(
                out,
                "{}: {} · {} other entries",
                r.root, r.status, r.unmanaged_entries
            )?;
            if !r.aliases.is_empty() {
                writeln!(out, "  aliases: {}", r.aliases.join(", "))?;
            }
            for (name, status) in &r.skills {
                writeln!(out, "  {name}: {status}")?;
            }
        }
        writeln!(out, "Read-only evidence; existing copies are preserved.")?;
    }
    Ok(ok)
}
