use serde_json::Value;
use std::io::{self, Read, Write};

const MAX_INPUT: u64 = 64 * 1024;

// Keep untrusted event strings short and exclude control and terminal escape sequences.
fn label(value: &str) -> Option<String> {
    let text: String = value
        .chars()
        .filter(|c| c.is_ascii_graphic() || *c == ' ')
        .take(32)
        .collect();
    let text = text.trim();
    (!text.is_empty()).then(|| text.to_owned())
}

fn field(event: &Value, pointer: &str) -> Option<String> {
    event.pointer(pointer)?.as_str().and_then(label)
}

fn render(event: &Value) -> String {
    let model = field(event, "/model/display_name").unwrap_or_else(|| "Claude".into());
    let mut parts = vec![model];
    if let Some(dir) = event
        .pointer("/workspace/current_dir")
        .and_then(Value::as_str)
        .or_else(|| event.get("cwd").and_then(Value::as_str))
    {
        let name = dir.trim_end_matches('/').rsplit('/').next().unwrap_or("");
        if let Some(name) = label(if name.is_empty() && dir.starts_with('/') {
            "/"
        } else {
            name
        }) {
            parts.push(name);
        }
    }
    if let Some(branch) = field(event, "/worktree/branch") {
        parts.push(format!("git:{branch}"));
    }
    if let Some(pct) = event
        .pointer("/context_window/used_percentage")
        .and_then(Value::as_f64)
        .filter(|v| v.is_finite() && *v >= 0.0)
    {
        let pct = pct.min(100.0);
        let filled = (pct / 10.0).round() as usize;
        parts.push(format!(
            "ctx [{}{}] {:.0}%",
            "#".repeat(filled),
            "-".repeat(10 - filled),
            pct
        ));
    }
    if let Some(ms) = event
        .pointer("/cost/total_duration_ms")
        .and_then(Value::as_u64)
    {
        let minutes = ms / 60_000;
        parts.push(if minutes >= 60 {
            format!("{}h{}m", minutes / 60, minutes % 60)
        } else {
            format!("{minutes}m")
        });
    }
    if let Some(cost) = event
        .pointer("/cost/total_cost_usd")
        .and_then(Value::as_f64)
        .filter(|v| v.is_finite() && *v >= 0.0 && *v <= 1_000_000.0)
    {
        parts.push(format!("${cost:.2}"));
    }
    if let Some(agent) = field(event, "/agent/name") {
        parts.push(format!("agent:{agent}"));
    }
    parts.join(" | ")
}

pub fn run() -> io::Result<bool> {
    let mut bytes = Vec::new();
    io::stdin()
        .lock()
        .take(MAX_INPUT + 1)
        .read_to_end(&mut bytes)?;
    if bytes.len() as u64 > MAX_INPUT {
        return Err(io::Error::new(
            io::ErrorKind::InvalidData,
            "status line input exceeds 64 KiB",
        ));
    }
    let event: Value = serde_json::from_slice(&bytes)
        .map_err(|e| io::Error::new(io::ErrorKind::InvalidData, e))?;
    writeln!(io::stdout().lock(), "{}", render(&event))?;
    Ok(true)
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    #[test]
    fn full_event() {
        let event = json!({"model":{"display_name":"Opus"},"workspace":{"current_dir":"/tmp/project/"},"worktree":{"branch":"feature"},"context_window":{"used_percentage":35},"cost":{"total_duration_ms":3_900_000,"total_cost_usd":0.125},"agent":{"name":"reviewer"}});
        assert_eq!(
            render(&event),
            "Opus | project | git:feature | ctx [####------] 35% | 1h5m | $0.12 | agent:reviewer"
        );
    }

    #[test]
    fn partial_and_untrusted_values() {
        assert_eq!(render(&json!({})), "Claude");
        assert_eq!(
            render(
                &json!({"cwd":"/", "model":{"display_name":"x\u{1b}\n[31m"},"context_window":{"used_percentage":null}})
            ),
            "x[31m | /"
        );
        assert_eq!(
            render(&json!({"context_window":{"used_percentage":120}})),
            "Claude | ctx [##########] 100%"
        );
        assert_eq!(
            render(&json!({"context_window":{"used_percentage":-1}})),
            "Claude"
        );
        assert!(render(&json!({"agent":{"name":"a".repeat(1000)}})).len() < 100);
    }
}
