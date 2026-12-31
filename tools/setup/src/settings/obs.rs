//! Only [General] EnableAutoUpdates in OBS's application-level configuration.
//! Keep every other byte, including comments, the UTF-8 BOM and CRLF, in place.
use super::{Node, err};
use std::io;

pub(super) const TEMPLATE: &str = "[General]\nEnableAutoUpdates=false\n";
const KEY: &str = "EnableAutoUpdates";

struct Field {
    after_header: Option<usize>,
    enabled: Option<bool>,
}

fn inspect(text: &str) -> io::Result<Field> {
    let mut field = Field {
        after_header: None,
        enabled: None,
    };
    let body = text.strip_prefix('\u{feff}').unwrap_or(text);
    let mut end = text.len() - body.len();
    let mut general = false;
    for line in body.split_inclusive('\n') {
        end += line.len();
        let line = line.strip_suffix('\n').unwrap_or(line);
        let line = line.strip_suffix('\r').unwrap_or(line);
        if line.contains(['\0', '\r', '\u{feff}']) {
            return Err(err("invalid OBS text"));
        }
        let trimmed = line.trim();
        if trimmed.starts_with('[') {
            let section = trimmed
                .strip_suffix(']')
                .ok_or_else(|| err("invalid OBS section"))?;
            general = section[1..].trim().eq_ignore_ascii_case("General");
            if general && (line != "[General]" || field.after_header.replace(end).is_some()) {
                return Err(err("ambiguous OBS General section"));
            }
        } else if general {
            let (key, value) = line.split_once('=').unwrap_or((line, ""));
            if key.trim().eq_ignore_ascii_case(KEY) {
                if key != KEY || field.enabled.is_some() {
                    return Err(err("ambiguous OBS update setting"));
                }
                field.enabled = Some(match value {
                    "true" => true,
                    "false" => false,
                    _ => return Err(err("expected a boolean OBS update setting")),
                });
            }
        }
    }
    Ok(field)
}

pub(super) fn parse(text: &str) -> io::Result<Node> {
    Ok(match inspect(text)?.enabled {
        Some(value) => serde_json::json!({"General.EnableAutoUpdates": value}),
        None => serde_json::json!({}),
    }
    .into())
}

// Initial adoption conflicts with an explicit local true. After adoption,
// a manual change stays local. The only automatic edit adds a missing key.
pub(super) fn insert(text: &str) -> io::Result<String> {
    let field = inspect(text)?;
    if field.enabled.is_some() {
        return Err(err("review the existing OBS update setting"));
    }
    let eol = if text.contains("\r\n") { "\r\n" } else { "\n" };
    let mut result = text.to_owned();
    let pos = field.after_header.unwrap_or(text.len());
    let mut lines = String::new();
    if !text[..pos].trim_start_matches('\u{feff}').is_empty() && !text[..pos].ends_with('\n') {
        lines.push_str(eol);
    }
    if field.after_header.is_none() {
        lines.push_str("[General]");
        lines.push_str(eol);
    }
    lines.push_str("EnableAutoUpdates=false");
    lines.push_str(eol);
    result.insert_str(pos, &lines);
    if inspect(&result)?.enabled != Some(false) {
        return Err(err("failed to verify OBS update setting"));
    }
    Ok(result)
}
