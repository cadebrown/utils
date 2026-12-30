//! The input catalog also drives the two native configurations through Nix.
use clap::{Args, ValueEnum};
use serde::{Deserialize, Serialize};
use std::{
    fs,
    io::{self, Write},
    path::PathBuf,
};

const DEFAULTS: &str = include_str!("../../../desktop/bindings.json");
const REX: &str = include_str!("../../../desktop/rex-bindings.json");
const WORKSTATION: &str = include_str!("../../../desktop/workstation-bindings.json");
const GUIDE: &str = include_str!("../../../desktop/guide.html");

#[derive(Args)]
pub struct Options {
    /// Search by task, group or key (case insensitive)
    query: Option<String>,
    /// Filter to bindings available on one platform
    #[arg(long, value_enum, default_value = "both")]
    platform: Platform,
    /// Print versioned JSON
    #[arg(long)]
    json: bool,
    /// Export a standalone, searchable HTML document to stdout
    #[arg(long, conflicts_with_all=["json","query","platform"])]
    html: bool,
    /// Use the Rex-first Mac shortcut preset with a separate Ghostty shortcut
    #[arg(long, conflicts_with = "from")]
    rex: bool,
    /// Show the workstation preset with fresh windows, quick terminal and clipboard history
    #[arg(long, conflicts_with_all = ["from", "rex"])]
    workstation: bool,
    /// Read a profile's rendered keys.json in place of the built-in catalog
    #[arg(long)]
    from: Option<PathBuf>,
}
#[derive(Copy, Clone, ValueEnum)]
enum Platform {
    Both,
    Macos,
    Linux,
}

#[derive(Deserialize, Serialize)]
struct Binding {
    group: String,
    action: String,
    #[serde(default)]
    macos: Vec<String>,
    #[serde(default)]
    linux: Vec<String>,
    #[serde(default)]
    note: String,
    #[serde(default)]
    optional: bool,
}

#[derive(Deserialize, Serialize)]
#[serde(rename_all = "camelCase")]
struct Guide {
    schema_version: u8,
    bindings: Vec<Binding>,
}
impl Guide {
    fn parse(text: &str, external: bool) -> io::Result<Self> {
        let result: Self = if external {
            serde_json::from_str(text)?
        } else {
            Self {
                schema_version: 1,
                bindings: serde_json::from_str(text)?,
            }
        };
        if result.schema_version != 1 || result.bindings.is_empty() {
            return Err(io::Error::other(
                "Expected a nonempty version 1 keyboard guide",
            ));
        }
        for b in &result.bindings {
            if b.action.trim().is_empty()
                || b.group.trim().is_empty()
                || (b.macos.is_empty() && b.linux.is_empty())
                || b.macos.iter().chain(&b.linux).any(|k| k.trim().is_empty())
                || b.macos
                    .iter()
                    .chain(&b.linux)
                    .chain([&b.group, &b.action, &b.note])
                    .any(|s| s.chars().any(char::is_control))
            {
                return Err(io::Error::other("Invalid keyboard guide entry"));
            }
        }
        Ok(result)
    }
    fn html(&self) -> io::Result<String> {
        let data = serde_json::to_string(self)?
            .replace('<', "\\u003c")
            .replace('>', "\\u003e")
            .replace('&', "\\u0026");
        Ok(GUIDE.replacen("__KEYS_JSON__", &data, 1))
    }
}

// Mirror the guide's keyboard vocabulary. Right Option is a modifier, not
// a match for a request to move right.
fn normalize(text: &str) -> String {
    text.to_lowercase()
        .replace("right option", "option")
        .replace('⌥', " option ")
        .replace('⇧', " shift ")
        .replace('⌃', " ctrl ")
        .replace('←', " left ")
        .replace('→', " right ")
        .replace('↓', " down ")
        .replace('↑', " up ")
        .replace(['+', '_'], " ")
        .split_whitespace()
        .map(|word| if word == "control" { "ctrl" } else { word })
        .collect::<Vec<_>>()
        .join(" ")
}

fn matches_search(b: &Binding, query: &str, chord: bool) -> bool {
    if query.is_empty() {
        return true;
    }
    let keys = b
        .macos
        .iter()
        .chain(&b.linux)
        .map(|s| normalize(s))
        .collect::<Vec<_>>();
    if chord {
        let exact = format!(" {query} ");
        return keys.iter().any(|key| format!(" {key} ").contains(&exact));
    }
    let text = normalize(&format!(
        "{} {} {} {}",
        b.group,
        b.action,
        b.note,
        keys.join(" ")
    ));
    query.split_whitespace().all(|word| {
        if word.len() == 1 {
            keys.iter().any(|s| s.split_whitespace().any(|k| k == word))
        } else {
            text.contains(word)
        }
    })
}

pub fn run(opts: Options) -> io::Result<bool> {
    let mut data = if let Some(file) = opts.from {
        use io::Read;
        let mut text = String::new();
        fs::File::open(file)?
            .take(1_048_577)
            .read_to_string(&mut text)?;
        if text.len() > 1_048_576 {
            return Err(io::Error::other("Keyboard guide exceeds 1 MiB"));
        }
        Guide::parse(&text, true)?
    } else {
        let mut guide = Guide::parse(DEFAULTS, false)?;
        if opts.rex || opts.workstation {
            let index = guide
                .bindings
                .iter()
                .position(|b| b.action == "Open terminal")
                .ok_or_else(|| io::Error::other("Missing default terminal action"))?;
            guide
                .bindings
                .splice(index..=index, Guide::parse(REX, false)?.bindings);
        }
        if opts.workstation {
            for row in Guide::parse(WORKSTATION, false)?.bindings {
                if let Some(slot) = guide.bindings.iter_mut().find(|b| b.action == row.action) {
                    *slot = row;
                } else {
                    guide.bindings.push(row);
                }
            }
        }
        guide
    };
    let mut out = io::stdout().lock();
    if opts.html {
        write!(out, "{}", data.html()?)?;
        return Ok(true);
    }
    let original = opts.query.unwrap_or_default();
    let query = normalize(&original);
    data.bindings.retain_mut(|b| {
        match opts.platform {
            Platform::Macos => b.linux.clear(),
            Platform::Linux => b.macos.clear(),
            Platform::Both => (),
        }
        if b.macos.is_empty() && b.linux.is_empty() {
            return false;
        }
        matches_search(b, &query, original.contains('+'))
    });
    if opts.json {
        serde_json::to_writer_pretty(&mut out, &data)?;
        writeln!(out)?;
    } else {
        let mut last = "";
        for b in &data.bindings {
            if last != b.group {
                writeln!(out, "\n{}", b.group)?;
                last = &b.group;
            }
            writeln!(
                out,
                "  {}{}",
                b.action,
                if b.optional { " (opt-in)" } else { "" }
            )?;
            for (label, chords) in [("Mac", &b.macos), ("Linux", &b.linux)] {
                if !chords.is_empty() {
                    writeln!(out, "    {label:<6} {}", chords.join(" or "))?;
                }
            }
            if !b.note.is_empty() {
                writeln!(out, "    {}", b.note)?;
            }
        }
    }
    if data.bindings.is_empty() && !opts.json {
        eprintln!("No matching shortcuts.");
    }
    Ok(!data.bindings.is_empty())
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn safe_embedded_data() {
        let mut g = Guide::parse(DEFAULTS, false).unwrap();
        g.bindings[0].note = "</script><svg>".into();
        let html = g.html().unwrap();
        assert!(!html.contains("</script><svg>"));
        assert!(html.contains("\\u003c/script\\u003e"));
        assert!(!html.contains("__KEYS_JSON__"));
        assert_eq!(GUIDE.matches("__KEYS_JSON__").count(), 1);
    }
    #[test]
    fn invalid_guide_rejected() {
        for text in [
            r#"{"schemaVersion":2,"bindings":[]}"#,
            r#"{"schemaVersion":1,"bindings":[{"group":"Launch","action":"App","linux":["\u001b[0m"]}]}"#,
            r#"{"schemaVersion":1,"bindings":[{"group":"Group","action":"Action"}]}"#,
        ] {
            assert!(Guide::parse(text, true).is_err());
        }
    }
}
