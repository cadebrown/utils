use serde::{Deserialize, Serialize};
use std::{
    collections::{BTreeMap, BTreeSet},
    env, fs,
    io::{self, Read, Write},
    path::PathBuf,
};

const LIMIT: u64 = 8 * 1024 * 1024;

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct Catalog {
    schema_version: u64,
    groups: BTreeMap<String, Group>,
    packages: BTreeMap<String, Package>,
}

#[derive(Deserialize, Serialize)]
struct Group {
    description: String,
    #[serde(default)]
    workflow: String,
    packages: Vec<String>,
    #[serde(default)]
    external: Vec<String>,
}

#[derive(Deserialize, Serialize)]
struct Package {
    version: String,
    description: String,
    #[serde(default)]
    commands: Vec<String>,
    #[serde(default)]
    docs: Vec<String>,
    #[serde(default)]
    homepage: Option<String>,
    #[serde(default)]
    skill: Option<String>,
    #[serde(default, rename = "hasInput")]
    has_input: bool,
    #[serde(default, rename = "inputKind")]
    input_kind: Option<String>,
    #[serde(default, rename = "hasBinary")]
    has_binary: bool,
    #[serde(default, rename = "manualPages")]
    manual_pages: Vec<String>,
    #[serde(default)]
    examples: Vec<String>,
}

fn invalid(message: &str) -> io::Error {
    io::Error::other(message)
}

pub(super) fn read_document(from: Option<PathBuf>, name: &str) -> io::Result<String> {
    let absolute = |key| {
        env::var_os(key)
            .map(PathBuf::from)
            .filter(|p| p.is_absolute())
    };
    let path = from
        .or_else(|| {
            absolute("XDG_CONFIG_HOME")
                .or_else(|| absolute("HOME").map(|p| p.join(".config")))
                .map(|p| p.join("setup").join(name))
        })
        .ok_or_else(|| invalid("Set HOME or XDG_CONFIG_HOME to locate the profile"))?;
    let metadata = fs::metadata(&path)
        .map_err(|e| invalid(&format!("Cannot inspect {name} ({})", e.kind())))?;
    if !metadata.is_file() {
        return Err(invalid(&format!("{name} must be a regular file")));
    }
    if metadata.len() > LIMIT {
        return Err(invalid(&format!("{name} exceeds 8 MiB")));
    }
    let mut bytes = Vec::new();
    fs::File::open(path)?
        .take(LIMIT + 1)
        .read_to_end(&mut bytes)?;
    if bytes.len() as u64 > LIMIT {
        return Err(invalid(&format!("{name} exceeds 8 MiB")));
    }
    String::from_utf8(bytes).map_err(|_| invalid("Invalid UTF-8 in profile"))
}

pub(super) fn parse_document(text: &str) -> io::Result<serde_json::Value> {
    // Reject terminal control characters even when escaped in otherwise valid JSON.
    let value: serde_json::Value =
        serde_json::from_str(text).map_err(|_| invalid("Malformed catalog JSON"))?;
    fn safe(v: &serde_json::Value) -> bool {
        match v {
            serde_json::Value::String(s) => !s.chars().any(char::is_control),
            serde_json::Value::Array(a) => a.iter().all(safe),
            serde_json::Value::Object(m) => m
                .iter()
                .all(|(k, v)| !k.chars().any(char::is_control) && safe(v)),
            _ => true,
        }
    }
    if !safe(&value) {
        return Err(invalid("Catalog contains control characters"));
    }
    Ok(value)
}

fn read_catalog(from: Option<PathBuf>) -> io::Result<Catalog> {
    let value = parse_document(&read_document(from, "environment/catalog.json")?)?;
    let catalog: Catalog =
        serde_json::from_value(value).map_err(|_| invalid("Invalid catalog structure"))?;
    if catalog.schema_version != 1 {
        return Err(invalid("Unsupported catalog schema version"));
    }
    if catalog
        .groups
        .values()
        .any(|g| g.packages.iter().any(|p| !catalog.packages.contains_key(p)))
    {
        return Err(invalid("Catalog group references an unknown package"));
    }
    Ok(catalog)
}

/// Consult the generation itself. A manifest copied into a project or supplied
/// via --from cannot tell us what the user's active profile installed.
pub fn check(filter: Option<String>, json: bool) -> io::Result<bool> {
    use std::os::unix::fs::MetadataExt;
    let query = filter.unwrap_or_default();
    validate_query(&query, None)?;
    let state = env::var_os("XDG_STATE_HOME")
        .map(PathBuf::from)
        .filter(|p| p.is_absolute())
        .or_else(|| {
            env::var_os("HOME")
                .map(PathBuf::from)
                .filter(|p| p.is_absolute())
                .map(|p| p.join(".local/state"))
        })
        .ok_or_else(|| invalid("Expected an absolute HOME or XDG_STATE_HOME"))?;
    let root = state
        .join("home-manager/gcroots/current-home")
        .canonicalize()
        .map_err(|_| invalid("No active Home Manager generation"))?;
    let catalog = read_catalog(Some(
        root.join("home-files/.config/setup/environment/catalog.json"),
    ))?;
    let bin = root.join("home-path/bin");
    if !bin.is_dir() {
        return Err(invalid("Missing active profile bin directory"));
    }
    let path = env::var_os("PATH").ok_or_else(|| invalid("Missing PATH"))?;
    let dirs: Vec<_> = env::split_paths(&path).collect();
    let mut owners: BTreeMap<&str, Vec<&str>> = BTreeMap::new();
    for (pkg, info) in &catalog.packages {
        for name in &info.commands {
            if matches!(name.as_str(), "" | "." | "..") || name.contains('/') {
                return Err(invalid("Expected one executable name"));
            }
            if matches(&query, &[name, pkg]) {
                owners.entry(name).or_default().push(pkg);
            }
        }
    }
    if owners.is_empty() {
        return Err(invalid("No matching commands in the active profile"));
    }
    let mut rows = Vec::new();
    let mut matched = 0;
    let mut out = io::stdout().lock();
    for (name, packages) in owners {
        let identity = |dir: &PathBuf| {
            fs::metadata(dir.join(name))
                .ok()
                .filter(|m| m.is_file() && m.mode() & 0o111 != 0)
                .map(|m| (m.dev(), m.ino()))
        };
        let expected = identity(&bin);
        let found = dirs.iter().find_map(identity);
        let status = match (expected, found) {
            (None, _) => "absent-from-profile",
            (_, None) => "missing-from-path",
            (Some(a), Some(b)) if a == b => {
                matched += 1;
                "match"
            }
            _ => "shadowed",
        };
        if !json && (status != "match" || !query.is_empty()) {
            writeln!(out, "{status}\t{name}\t{}", packages.join(", "))?;
        }
        rows.push(serde_json::json!({"name":name,"packages":packages,"status":status}));
    }
    let count = rows.len();
    if json {
        serde_json::to_writer_pretty(
            &mut out,
            &serde_json::json!({
                "schemaVersion":1,"matched":matched,"checked":count,"commands":rows
            }),
        )?;
        writeln!(out)?;
    } else {
        writeln!(
            out,
            "{matched}/{count} commands resolve to the active profile. Review overrides in this shell."
        )?;
    }
    Ok(matched == count)
}

pub(super) fn matches(query: &str, fields: &[&str]) -> bool {
    let haystack = fields.join(" ").to_lowercase();
    query
        .split_whitespace()
        .all(|word| haystack.contains(&word.to_lowercase()))
}

pub(super) fn validate_query(query: &str, group: Option<&str>) -> io::Result<()> {
    if query.chars().any(char::is_control) || group.is_some_and(|g| g.chars().any(char::is_control))
    {
        return Err(invalid("Query contains control characters"));
    }
    Ok(())
}

pub fn run(
    filter: Option<String>,
    json: bool,
    groups: bool,
    group: Option<String>,
    commands: bool,
    docs: bool,
    from: Option<PathBuf>,
) -> io::Result<bool> {
    let catalog = read_catalog(from)?;
    let query = filter.unwrap_or_default();
    validate_query(&query, group.as_deref())?;
    let selected = if let Some(name) = &group {
        Some(
            catalog
                .groups
                .iter()
                .find(|(key, _)| key.to_lowercase() == name.to_lowercase())
                .map(|(_, group)| group)
                .ok_or_else(|| invalid("Unknown catalog group"))?,
        )
    } else {
        None
    };
    let mut out = io::stdout().lock();
    if groups {
        let rows: Vec<_> = catalog
            .groups
            .iter()
            .filter(|(name, group)| {
                let details = group
                    .packages
                    .iter()
                    .filter_map(|name| {
                        catalog.packages.get(name).map(|package| {
                            format!(
                                "{name} {} {}",
                                package.description,
                                package.commands.join(" ")
                            )
                        })
                    })
                    .collect::<Vec<_>>()
                    .join(" ");
                matches(
                    &query,
                    &[
                        name,
                        &group.description,
                        &group.workflow,
                        &group.external.join(" "),
                        &details,
                    ],
                )
            })
            .collect();
        if json {
            let rows: Vec<_> = rows.iter().map(|(name, group)| {
                serde_json::json!({"name":name,"description":group.description,"count":group.packages.len(),"external":group.external,"workflow":group.workflow})
            }).collect();
            serde_json::to_writer_pretty(
                &mut out,
                &serde_json::json!({"schemaVersion":1,"groups":rows}),
            )?;
            writeln!(out)?;
        } else {
            for (name, group) in rows {
                write!(
                    out,
                    "{name}\t{} packages\t{}",
                    group.packages.len(),
                    group.description
                )?;
                if !group.external.is_empty() {
                    write!(out, "\texternal: {}", group.external.join(", "))?;
                }
                writeln!(out)?;
            }
        }
        return Ok(true);
    }
    let mut command_rows: BTreeMap<String, BTreeSet<String>> = BTreeMap::new();
    let mut rows = Vec::new();
    for (name, package) in &catalog.packages {
        if selected.is_some_and(|g| !g.packages.contains(name)) {
            continue;
        }
        let group_names = catalog
            .groups
            .iter()
            .filter(|(_, g)| g.packages.contains(name))
            .map(|(n, _)| n.as_str())
            .collect::<Vec<_>>();
        let group_text = group_names.join(" ");
        if commands {
            for command in &package.commands {
                if matches(&query, &[command, name, &package.description, &group_text]) {
                    command_rows
                        .entry(command.clone())
                        .or_default()
                        .insert(name.clone());
                }
            }
        } else if matches(
            &query,
            &[
                name,
                &package.description,
                &group_text,
                &package.commands.join(" "),
                &if docs {
                    package.manual_pages.join(" ")
                } else {
                    String::new()
                },
            ],
        ) {
            rows.push((name, package, group_names));
        }
    }
    if commands {
        let mut rows: Vec<_> = command_rows.into_iter().collect();
        rows.sort_by_key(|(name, packages)| {
            if name.eq_ignore_ascii_case(&query) {
                0
            } else if packages
                .iter()
                .any(|package| package.eq_ignore_ascii_case(&query))
            {
                1
            } else {
                2
            }
        });
        if json {
            let rows: Vec<_> = rows
                .iter()
                .map(|(name, packages)| serde_json::json!({"name":name,"packages":packages}))
                .collect();
            serde_json::to_writer_pretty(
                &mut out,
                &serde_json::json!({"schemaVersion":1,"commands":rows}),
            )?;
            writeln!(out)?;
        } else {
            for (name, packages) in rows {
                writeln!(
                    out,
                    "{}\t{}",
                    name,
                    packages.into_iter().collect::<Vec<_>>().join(", ")
                )?;
            }
        }
    } else {
        rows.sort_by_key(|(name, package, _)| {
            if name.eq_ignore_ascii_case(&query) {
                0
            } else if package
                .commands
                .iter()
                .any(|command| command.eq_ignore_ascii_case(&query))
            {
                1
            } else {
                2
            }
        });
        if json {
            let rows: Vec<_> = rows
                .iter()
                .map(|(name, package, groups)| {
                    serde_json::json!({
                        "name": name,
                        "version": package.version,
                        "description": package.description,
                        "commands": package.commands,
                        "groups": groups,
                        "docs": package.docs,
                        "homepage": package.homepage,
                        "skill": package.skill,
                        "hasInput": package.has_input,
                        "inputKind": package.input_kind,
                        "hasBinary": package.has_binary,
                        "manualPages": package.manual_pages,
                        "examples": package.examples,
                    })
                })
                .collect();
            let key = if docs { "docs" } else { "packages" };
            let mut result = serde_json::json!({"schemaVersion":1,"group":group});
            result[key] = serde_json::json!(rows);
            if let Some(g) = selected {
                result["external"] = serde_json::json!(g.external);
            }
            serde_json::to_writer_pretty(&mut out, &result)?;
            writeln!(out)?;
        } else {
            if let (Some(name), Some(g)) = (&group, selected) {
                writeln!(out, "{name}: {}", g.description)?;
                if docs && !g.workflow.is_empty() {
                    writeln!(out, "  workflow: {}", g.workflow)?;
                }
            }
            for (name, package, _) in rows {
                writeln!(
                    out,
                    "{}\t{}\t{}",
                    name, package.version, package.description
                )?;
                if docs {
                    if !package.manual_pages.is_empty() {
                        let filter = query.to_lowercase();
                        let pages: Vec<_> = package
                            .manual_pages
                            .iter()
                            .filter(|page| page.to_lowercase().contains(&filter))
                            .collect();
                        let mut sample = pages;
                        if sample.is_empty() {
                            sample.extend(package.manual_pages.iter().take(8));
                        }
                        let n = package.manual_pages.len();
                        let names = sample
                            .iter()
                            .take(8)
                            .map(|name| name.as_str())
                            .collect::<Vec<_>>();
                        writeln!(
                            out,
                            "  manual pages ({n}): {}{}",
                            names.join(", "),
                            if n > names.len() {
                                " · see --json for all"
                            } else {
                                ""
                            }
                        )?;
                    }
                    for doc in &package.docs {
                        let kind = if doc.ends_with(".nix") {
                            "recipe"
                        } else {
                            "docs"
                        };
                        writeln!(out, "  {kind}: {doc}")?;
                    }
                    if let Some(skill) = &package.skill {
                        writeln!(out, "  guide: {skill}")?;
                    }
                    if package.has_input {
                        let kind = match package.input_kind.as_deref() {
                            Some("repository") => "repository snapshot",
                            Some("archive") => "archive",
                            Some("file") => "fixed file",
                            _ => "source or release archive",
                        };
                        writeln!(out, "  pinned input: {name} ({kind})")?;
                    }
                    if package.has_binary {
                        writeln!(out, "  package metadata reports prebuilt components")?;
                    }
                    for example in &package.examples {
                        writeln!(out, "  example: {example}")?;
                    }
                    if let Some(homepage) = &package.homepage {
                        writeln!(out, "  upstream: {homepage}")?;
                    }
                }
            }
            if let Some(g) = selected
                && !g.external.is_empty()
            {
                writeln!(out, "external: {}", g.external.join(", "))?;
            }
        }
    }
    Ok(true)
}
