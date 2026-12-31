//! Compare a fresh install with this home. Only fixed template identifiers,
//! statuses and counts leave this module. Even a key may be a private path.
use super::{App, Format, MouseSchemes, Node, Selection, Spec, destination, empty, merge, parse};
use serde::Serialize;
use std::{
    collections::BTreeMap,
    io::{self, Write},
    path::Path,
};

#[derive(Default, Serialize)]
#[serde(rename_all = "camelCase")]
struct Counts {
    managed: usize,
    matched: usize,
    missing: usize,
    different: usize,
    local_only: usize,
    #[serde(skip_serializing_if = "Option::is_none")]
    mouse_scope: Option<&'static str>,
    #[serde(skip_serializing_if = "Option::is_none")]
    extra_mouse_rules: Option<usize>,
}

// Arrays and empty nested objects are single settings. Dot-containing names
// stay literal. A changed type counts as drift for the desired subtree.
fn leaves(node: &Node) -> usize {
    match node {
        Node::Fields(map) if !map.is_empty() => map.values().map(leaves).sum(),
        _ => 1,
    }
}

impl Counts {
    fn compare(&mut self, desired: &Node, live: &Node) {
        let (Node::Fields(want), Node::Fields(have)) = (desired, live) else {
            // An object on one side and a scalar on the other is type drift.
            if live == desired {
                self.matched += 1;
            } else {
                self.different += leaves(desired);
            }
            return;
        };
        for (key, value) in want {
            match have.get(key) {
                None => self.missing += leaves(value),
                Some(actual) => {
                    if matches!(value, Node::Fields(m) if m.is_empty())
                        && matches!(actual, Node::Fields(_))
                    {
                        self.matched += 1;
                    }
                    self.compare(value, actual);
                }
            }
        }
        for (key, value) in have {
            if !want.contains_key(key) {
                self.local_only += leaves(value);
            }
        }
    }
}

#[derive(Serialize)]
struct Row {
    format: &'static str,
    status: &'static str,
    #[serde(flatten)]
    counts: Option<Counts>,
}

fn count(spec: &Spec, wanted: &str, live: Option<&str>) -> Result<Counts, &'static str> {
    let mut counts = Counts::default();
    if matches!(spec.format, Format::Whole) {
        counts.managed = 1;
        match live {
            None => counts.missing = 1,
            Some(text) if text == wanted => counts.matched = 1,
            Some(_) => counts.different = 1,
        }
        return Ok(counts);
    }

    let current = live.unwrap_or(empty(spec.format));
    let parse_pair = |desired: &str, observed: &str| -> Result<_, &'static str> {
        Ok((
            parse(spec.format, desired).map_err(|_| "invalid-template")?,
            parse(spec.format, observed).map_err(|_| "invalid-live")?,
        ))
    };
    let (desired, observed) = if spec.app == App::Linearmouse
        && let Some(template) =
            MouseSchemes::generic_template(wanted).map_err(|_| "invalid-template")?
    {
        let observed = MouseSchemes::read(current).map_err(|_| "invalid-live")?;
        counts.mouse_scope = Some("generic");
        counts.extra_mouse_rules = Some(observed.others.len());
        parse_pair(&template.projected, &observed.projected)?
    } else {
        if spec.app == App::Linearmouse {
            counts.mouse_scope = Some("atomic");
        }
        parse_pair(wanted, current)?
    };
    counts.compare(&desired, &observed);
    counts.managed = counts.matched + counts.missing + counts.different;
    Ok(counts)
}

fn inspect(spec: &Spec, home: &Path, preview: Option<&Path>) -> Row {
    let format = match spec.format {
        Format::Whole => "whole-file",
        Format::Toml => "toml",
        Format::ObsUpdates => "obs-updates",
        Format::Jsonc if spec.app == App::Linearmouse => "linearmouse",
        Format::Jsonc => "jsonc",
    };
    let failed = |status| Row {
        format,
        status,
        counts: None,
    };
    let wanted = match spec.desired(home, preview) {
        Ok(Some(text)) => text,
        Ok(None) => return failed("missing-template"),
        Err(_) => return failed("unreadable-template"),
    };
    let Ok(live) = destination(home, spec).and_then(|path| merge::snapshot(home, &path)) else {
        return failed("unreadable-live");
    };
    let c = match count(spec, &wanted, live.as_deref()) {
        Ok(c) => c,
        Err(status) => return failed(status),
    };
    let status = if live.is_none() {
        "missing-live"
    } else if c.different + c.missing + c.local_only + c.extra_mouse_rules.unwrap_or(0) > 0 {
        "review"
    } else {
        "match"
    };
    Row {
        format,
        status,
        counts: Some(c),
    }
}

pub(super) fn run(
    home: &Path,
    selection: &Selection,
    preview: Option<&Path>,
    json: bool,
    out: &mut impl Write,
) -> io::Result<bool> {
    let mut targets = BTreeMap::new();
    if !cfg!(target_os = "macos") && selection.app.contains(&App::ClaudeDesktop) {
        targets.insert(
            "claude-desktop-settings.json",
            Row {
                format: "jsonc",
                status: "unsupported-platform",
                counts: None,
            },
        );
    }
    if !cfg!(target_os = "macos") && selection.app.contains(&App::Obs) {
        targets.insert(
            "obs-updates.ini",
            Row {
                format: "obs-updates",
                status: "unsupported-platform",
                counts: None,
            },
        );
    }
    for spec in selection.specs() {
        let row = inspect(&spec, home, preview);
        if row.status != "missing-template" || !selection.app.is_empty() {
            targets.insert(spec.template, row);
        }
    }
    if json {
        serde_json::to_writer_pretty(
            &mut *out,
            &serde_json::json!({"schemaVersion": 1, "targets": targets}),
        )?;
        writeln!(out)?;
    } else if targets.is_empty() {
        writeln!(out, "No selected settings templates found.")?;
    } else {
        for (name, row) in &targets {
            write!(out, "{name}: {}", row.status)?;
            if let Some(c) = &row.counts {
                if row.format == "whole-file" {
                    let detail = if c.different != 0 {
                        "whole file differs"
                    } else {
                        "whole file only"
                    };
                    write!(out, " · {detail}, no key counts")?;
                } else {
                    write!(
                        out,
                        " · {}/{} matched, {} missing, {} different, {} local-only",
                        c.matched, c.managed, c.missing, c.different, c.local_only
                    )?;
                    if let Some(n) = c.extra_mouse_rules {
                        write!(out, " · generic mouse only, other rules: {n}")?;
                    } else if row.format == "linearmouse" {
                        write!(out, " · custom schemes compared as one array")?;
                    }
                }
            }
            writeln!(out)?;
        }
        writeln!(
            out,
            "Read-only. Counts compare templates with local files. Arrays count once."
        )?;
    }
    Ok(!targets.is_empty() && targets.values().all(|row| row.status == "match"))
}
