//! Report only the profile's declarations. No referenced files or variables are read.
use crate::{merge, output_json, tools};
use serde::{Deserialize, Serialize};
use std::{
    collections::BTreeMap,
    io::{self, Write},
    path::PathBuf,
};

#[derive(Deserialize)]
#[serde(rename_all = "camelCase", deny_unknown_fields)]
struct Manifest {
    schema_version: u64,
    system: String,
    packages: BTreeMap<String, Package>,
}

#[derive(Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
struct Package {
    version: String,
    groups: Vec<String>,
    files: Vec<String>,
    templates: Vec<String>,
    environment: Vec<String>,
    native: Vec<String>,
    integrations: Vec<String>,
    manual: Vec<String>,
}

impl Package {
    fn evidence(&self) -> [(&'static str, &[String]); 7] {
        [
            ("groups", &self.groups),
            ("files", &self.files),
            ("templates", &self.templates),
            ("environment", &self.environment),
            ("native", &self.native),
            ("integrations", &self.integrations),
            ("manual", &self.manual),
        ]
    }

    fn valid(&self) -> bool {
        self.evidence()
            .iter()
            .all(|(_, values)| values.iter().all(|s| !s.trim().is_empty()))
            && self
                .files
                .iter()
                .chain(&self.templates)
                .all(|s| s.split('/').all(|part| !matches!(part, "" | "." | "..")))
            && self.environment.iter().all(|s| {
                s.bytes().enumerate().all(|(i, b)| {
                    b == b'_' || b.is_ascii_alphabetic() || (i > 0 && b.is_ascii_digit())
                })
            })
    }

    // Integrations and manual work alone do not establish settings ownership.
    fn without_bindings(&self) -> bool {
        self.files.is_empty()
            && self.templates.is_empty()
            && self.environment.is_empty()
            && self.native.is_empty()
    }

    fn matches(&self, name: &str, query: &str) -> bool {
        let mut fields = vec![name, self.version.as_str()];
        for (_, values) in self.evidence() {
            fields.extend(values.iter().map(String::as_str));
        }
        tools::matches(query, &fields)
    }
}

pub fn run(
    filter: Option<String>,
    json: bool,
    group: Option<String>,
    from: Option<PathBuf>,
) -> io::Result<bool> {
    let query = filter.unwrap_or_default();
    tools::validate_query(&query, group.as_deref())?;
    let raw = tools::read_document(from, "package-settings.json")?;
    let data = tools::parse_document(&raw)?;
    let invalid = || io::Error::other("Invalid package settings manifest");
    if !merge::all_members_retained(&raw, &data) {
        return Err(invalid());
    }
    let Manifest {
        schema_version,
        system,
        mut packages,
    } = serde_json::from_value(data).map_err(|_| invalid())?;
    if schema_version != 1 {
        return Err(io::Error::other(
            "Unsupported package settings schema version",
        ));
    }
    if system.trim().is_empty()
        || packages
            .iter()
            .any(|(name, row)| name.trim().is_empty() || !row.valid())
    {
        return Err(invalid());
    }
    if let Some(group) = &group {
        packages.retain(|_, row| row.groups.iter().any(|g| g.eq_ignore_ascii_case(group)));
        if packages.is_empty() {
            return Err(io::Error::other("Unknown package settings group"));
        }
    }
    packages.retain(|name, row| row.matches(name, &query));
    let total = packages.len();
    let without = packages.values().filter(|p| p.without_bindings()).count();
    if json {
        output_json(&serde_json::json!({
            "schemaVersion": schema_version,
            "system": system,
            "summary": {"total": total, "withoutBindings": without},
            "packages": packages,
        }))?;
    } else {
        let mut out = io::stdout().lock();
        writeln!(
            out,
            "Declared settings · {system} · {total} matched · {without} without a recorded settings binding"
        )?;
        for (name, row) in packages {
            write!(out, "{name}\t{}", row.version)?;
            if row.without_bindings() {
                write!(out, "\tno recorded settings binding")?;
            }
            writeln!(out)?;
            for (label, values) in row.evidence() {
                if !values.is_empty() {
                    writeln!(out, "  {label}: {}", values.join(", "))?;
                }
            }
        }
    }
    Ok(true)
}
