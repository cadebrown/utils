use crate::state::{Space, Status, VERSION};
use std::{
    env,
    io::{self, IsTerminal, Write},
};
use unicode_width::{UnicodeWidthChar, UnicodeWidthStr};

pub fn age(seconds: u64) -> String {
    match seconds {
        0..60 => format!("{seconds}s"),
        60..3600 => format!("{}m", seconds / 60),
        3600..86400 => format!("{}h {}m", seconds / 3600, seconds / 60 % 60),
        _ => format!("{}d {}h", seconds / 86400, seconds / 3600 % 24),
    }
}

fn clipped(s: &str, width: usize) -> String {
    if s.width() <= width {
        return s.to_owned();
    }
    if width == 0 {
        return String::new();
    }
    let mut remaining = width - 1;
    let mut result = String::new();
    for c in s.chars() {
        let Some(next) = remaining.checked_sub(c.width().unwrap_or(0)) else {
            break;
        };
        remaining = next;
        result.push(c);
    }
    result.push('…');
    result
}

fn space(space: Option<&Space>, width: usize, disk: bool) -> String {
    let Some(s) = space.filter(|s| s.total_bytes > 0) else {
        return "unknown".into();
    };
    let percent = (100.0 * s.used_bytes as f64 / s.total_bytes as f64).round() as usize;
    let cells = if width >= 50 {
        12
    } else if width >= 37 {
        6
    } else {
        0
    };
    let filled = (percent.min(100) * cells + 50) / 100;
    let bar = if cells > 0 {
        format!("{}{}  ", "━".repeat(filled), "┄".repeat(cells - filled))
    } else {
        String::new()
    };
    let gib = 1_073_741_824.0;
    if disk {
        let free = s.total_bytes.saturating_sub(s.used_bytes) as f64 / gib;
        return format!("{bar}{percent:>3}%  {free:.1} GiB free");
    }
    format!(
        "{bar}{percent:>3}%  {:.1}/{:.1} GiB",
        s.used_bytes as f64 / gib,
        s.total_bytes as f64 / gib
    )
}

pub fn rows(s: &Status, width: usize, compact: bool) -> Vec<(&'static str, String)> {
    let [one, five, fifteen] = s.load;
    let host = s.hostname.as_deref().unwrap_or("unknown");
    let os = s.os.as_deref().unwrap_or("unknown OS");
    let up = age(s.uptime_seconds);
    let cpu = s.cpu.as_deref().unwrap_or(s.architecture);
    let mut lines = vec![
        ("SETUP", format!("{host}  ·  {os}  ·  {}", s.architecture)),
        ("CPU", format!("{} logical  ·  {cpu}", s.logical_cpus)),
        (
            "LOAD",
            format!("{one:.2}  {five:.2}  {fifteen:.2}  ·  up {up}"),
        ),
        ("RAM", space(Some(&s.memory), width, false)),
        ("DISK /", space(s.disk.as_ref(), width, true)),
    ];
    let generation = s
        .generation
        .map(|v| v.to_string())
        .unwrap_or_else(|| "unknown".into());
    let profile = match s.running_matches_profile {
        Some(true) => " · running",
        Some(false) => " · differs from running",
        None => "",
    };
    lines.push((
        "PROFILE",
        format!("gen {generation}{profile}  ·  setup {VERSION}"),
    ));
    if let Some(inv) = &s.inventory {
        let revision = if compact {
            clipped(&inv.revision, 12)
        } else {
            inv.revision.clone()
        };
        let source_age = s
            .source_age_seconds
            .map(age)
            .unwrap_or_else(|| "unknown".into());
        lines.push(("SOURCE", format!("{revision}  ·  age {source_age}")));
        if !compact {
            lines.push((
                "TARGET",
                format!("{}  ·  {} selected tools", inv.host, inv.tools.len()),
            ));
            lines.push((
                "FEATURES",
                if inv.capabilities.is_empty() {
                    "none".into()
                } else {
                    inv.capabilities.join(", ")
                },
            ));
        }
    } else {
        lines.push((
            "SOURCE",
            s.inventory_error
                .clone()
                .unwrap_or_else(|| "no inventory".into()),
        ));
    }
    lines
}

pub fn print(s: &Status, compact: bool) -> io::Result<()> {
    let tty = io::stdout().is_terminal();
    let color =
        tty && env::var_os("NO_COLOR").is_none() && env::var("TERM").as_deref() != Ok("dumb");
    let width = if tty {
        crossterm::terminal::size().map_or(80, |(w, _)| w as usize)
    } else {
        100
    };
    let mut out = io::stdout().lock();
    for (name, value) in rows(s, width, compact) {
        let label = clipped(&format!("{name:<8}  "), width);
        let value = if tty {
            clipped(&value, width.saturating_sub(label.width()))
        } else {
            value
        };
        if color {
            let code = match name {
                "SETUP" => "1;96",
                "SOURCE" if s.inventory_error.is_some() => "1;33",
                "PROFILE" if s.running_matches_profile == Some(false) => "1;33",
                "DISK /"
                    if s.disk
                        .as_ref()
                        .is_some_and(|d| d.used_bytes as f64 / d.total_bytes as f64 >= 0.95) =>
                {
                    "1;33"
                }
                "RAM" | "DISK /" => "32",
                _ => "36",
            };
            writeln!(out, "\x1b[{code}m{label}\x1b[0m{value}")?;
        } else {
            writeln!(out, "{label}{value}")?;
        }
    }
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn width_respects_terminal_cells() {
        assert_eq!(clipped("日本語", 5), "日本…");
        assert_eq!(clipped("ab", 0), "");
        assert_eq!(clipped("abc", 3), "abc");
    }
    #[test]
    fn age_boundaries() {
        assert_eq!(age(0), "0s");
        assert_eq!(age(61), "1m");
        assert_eq!(age(3600), "1h 0m");
        assert_eq!(age(90000), "1d 1h");
    }
}
