//! Query an evaluated profile without initializing an agent or making a network request.
use clap::{Args, ValueEnum};
use serde::{Deserialize, Serialize};
use std::{
    collections::BTreeMap,
    env,
    fs::File,
    io::{self, Read, Write},
    path::PathBuf,
};

#[derive(Args)]
pub struct Options {
    #[arg(value_enum)]
    section: Option<Section>,
    /// Keep names and descriptions containing this text
    #[arg(long)]
    find: Option<String>,
    /// Use a candidate catalog without installing it
    #[arg(long)]
    from: Option<PathBuf>,
    #[arg(long)]
    json: bool,
}

#[derive(ValueEnum, Clone, Copy)]
enum Section {
    Clients,
    Languages,
    Roles,
    Servers,
    Skills,
    Tools,
    Plugins,
}

#[derive(Deserialize, Serialize)]
#[serde(rename_all = "camelCase", deny_unknown_fields)]
pub(crate) struct Catalog {
    schema_version: u8,
    pub(crate) sections: BTreeMap<String, BTreeMap<String, String>>,
}

pub(crate) fn path() -> io::Result<PathBuf> {
    let config = env::var_os("XDG_CONFIG_HOME")
        .map(PathBuf::from)
        .filter(|p| p.is_absolute())
        .or_else(|| {
            env::var_os("HOME")
                .map(PathBuf::from)
                .filter(|p| p.is_absolute())
                .map(|p| p.join(".config"))
        })
        .ok_or_else(|| io::Error::other("Set HOME or use --from FILE"))?;
    Ok(config.join("agents/catalog.json"))
}

pub(crate) fn load(file: PathBuf) -> io::Result<Catalog> {
    let stream = File::open(file).map_err(|e| match e.kind() {
        io::ErrorKind::NotFound => io::Error::other(
            "No agent catalog. Render a candidate and pass --from FILE or choose an installed profile.",
        ),
        _ => e,
    })?;
    if !stream.metadata()?.is_file() {
        return Err(io::Error::other("Expected a regular catalog file"));
    }
    const LIMIT: u64 = 4 * 1024 * 1024;
    let mut text = String::new();
    stream.take(LIMIT + 1).read_to_string(&mut text)?;
    if text.len() as u64 > LIMIT {
        return Err(io::Error::other("Agent catalog exceeds 4 MiB"));
    }
    let data: Catalog = serde_json::from_str(&text).map_err(|e| {
        io::Error::other(format!(
            "Invalid catalog at line {}, column {}",
            e.line(),
            e.column()
        ))
    })?;
    let valid = |s: &str| !s.trim().is_empty() && !s.chars().any(char::is_control);
    if data.schema_version != 1
        || data.sections.is_empty()
        || data.sections.iter().any(|(section, rows)| {
            Section::from_str(section, false).is_err()
                || rows.iter().any(|(key, value)| !valid(key) || !valid(value))
        })
    {
        return Err(io::Error::other(
            "Expected a version 1 catalog with safe names and descriptions",
        ));
    }
    Ok(data)
}

pub fn run(opts: Options) -> io::Result<bool> {
    let mut data = load(match opts.from {
        Some(f) => f,
        None => path()?,
    })?;
    if let Some(section) = opts.section {
        let want = section.to_possible_value().unwrap();
        data.sections.retain(|name, _| name == want.get_name());
    }
    if let Some(filter) = opts.find {
        let words = filter.to_lowercase();
        for entries in data.sections.values_mut() {
            entries.retain(|key, value| {
                let row = format!("{key} {value}").to_lowercase();
                words.split_whitespace().all(|word| row.contains(word))
            });
        }
    }
    let matched = data.sections.values().any(|v| !v.is_empty());
    let mut stdout = io::stdout().lock();
    if opts.json {
        serde_json::to_writer_pretty(&mut stdout, &data)?;
        writeln!(stdout)?;
    } else {
        for (section, rows) in data.sections.iter().filter(|(_, rows)| !rows.is_empty()) {
            writeln!(stdout, "{section} ({})", rows.len())?;
            for (name, description) in rows {
                writeln!(stdout, "  {name}  {description}")?;
            }
        }
        if !matched {
            eprintln!("No matching declared capabilities.");
        }
    }
    Ok(matched)
}
