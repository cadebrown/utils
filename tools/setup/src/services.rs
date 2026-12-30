use clap::{Args, Subcommand};
use serde::Deserialize;
use serde_json::{Value, json};
use std::{
    collections::HashSet,
    env, fs,
    io::{self, Read, Write},
    net::{SocketAddr, TcpStream},
    path::PathBuf,
    process::{Command, Stdio},
    time::Duration,
};

#[derive(Args)]
pub struct Services {
    /// Output the inventory as JSON
    #[arg(long)]
    json: bool,
    #[command(subcommand)]
    command: Option<Action>,
}

#[derive(Subcommand)]
enum Action {
    /// Explicitly run configured health checks
    Check { id: Option<String> },
    /// Display local service logs
    Logs { id: String },
    /// Start a local managed service
    Start {
        id: String,
        #[arg(long)]
        yes: bool,
    },
    /// Stop a local managed service
    Stop {
        id: String,
        #[arg(long)]
        yes: bool,
    },
    /// Restart a local managed service
    Restart {
        id: String,
        #[arg(long)]
        yes: bool,
    },
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields, rename_all = "camelCase")]
struct Manifest {
    schema_version: u32,
    services: Vec<Service>,
}
#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct Service {
    id: String,
    name: String,
    kind: String,
    /// existing, planned, or unmanaged
    state: String,
    next: String,
    adapter: Option<String>,
    unit: Option<String>,
    log_subsystem: Option<String>,
    #[serde(default)]
    manage: bool,
    /// Explicit TCP endpoint; checked only on request.
    health: Option<Health>,
}
#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct Health {
    tcp: Option<SocketAddr>,
    #[serde(default)]
    manager: bool,
}

fn manifest() -> Result<Manifest, String> {
    let path = env::var_os("SETUP_SERVICES")
        .map(PathBuf::from)
        .or_else(|| {
            env::var_os("HOME").map(|h| PathBuf::from(h).join(".config/setup/services.json"))
        })
        .ok_or("Set SETUP_SERVICES or HOME")?;
    let metadata = fs::metadata(&path)
        .map_err(|e| format!("Cannot inspect services manifest: {}", e.kind()))?;
    if !metadata.is_file() {
        return Err("Services manifest must be a regular file".into());
    }
    let mut data = Vec::new();
    fs::File::open(path)
        .map_err(|e| format!("Cannot open services manifest: {}", e.kind()))?
        .take(1_048_577)
        .read_to_end(&mut data)
        .map_err(|e| format!("Cannot read services manifest: {}", e.kind()))?;
    if data.len() > 1_048_576 {
        return Err("Services manifest exceeds 1 MiB".into());
    }
    let m: Manifest =
        serde_json::from_slice(&data).map_err(|_| "Invalid services manifest JSON or structure")?;
    if m.schema_version != 1 {
        return Err("Unsupported services schema version".into());
    }
    let mut ids = HashSet::new();
    for s in &m.services {
        let clean = |x: &str| !x.is_empty() && !x.chars().any(char::is_control);
        let token = |x: &str| {
            clean(x)
                && !x.starts_with('-')
                && x.bytes()
                    .all(|b| b.is_ascii_alphanumeric() || b"._@:-".contains(&b))
        };
        if !token(&s.id)
            || !ids.insert(&s.id)
            || !clean(&s.name)
            || !clean(&s.next)
            || !matches!(s.kind.as_str(), "user" | "system" | "infrastructure")
            || !matches!(s.state.as_str(), "existing" | "planned" | "unmanaged")
        {
            return Err("Invalid services entry or duplicate id".into());
        }
        if s.log_subsystem
            .as_ref()
            .is_some_and(|v| !token(v) || s.adapter.as_deref() != Some("launchd"))
        {
            return Err("Invalid log subsystem".into());
        }
        if s.manage && s.adapter.is_none() {
            return Err("Manage requires a local adapter".into());
        }
        if let Some(h) = &s.health
            && (h.tcp.is_some() == h.manager || (h.manager && s.adapter.is_none()))
        {
            return Err("Health requires exactly one TCP or local manager check".into());
        }
        match (&s.adapter, &s.unit) {
            (None, None) => (),
            (Some(a), Some(u))
                if matches!(a.as_str(), "systemd" | "launchd")
                    && token(u)
                    && s.kind != "infrastructure"
                    && s.state == "existing" => {}
            _ => return Err("Invalid service adapter or unit".into()),
        }
    }
    Ok(m)
}

fn available(s: &Service) -> bool {
    matches!(
        (s.adapter.as_deref(), env::consts::OS),
        (Some("systemd"), "linux") | (Some("launchd"), "macos")
    )
}

fn cmd(s: &Service, operation: &str) -> Result<Command, String> {
    if !available(s) {
        return Err("Service adapter is unavailable on this platform".into());
    }
    let unit = s.unit.as_deref().ok_or("Service has no unit")?;
    let mut c;
    if s.adapter.as_deref() == Some("systemd") {
        c = Command::new(if operation == "logs" {
            "journalctl"
        } else {
            "systemctl"
        });
        if s.kind == "user" {
            c.arg("--user");
        }
        if operation == "logs" {
            c.args(["--no-pager", "-n", "100", "--unit", unit]);
        } else if operation == "status" || operation == "loaded" {
            let property = if operation == "loaded" {
                "--property=LoadState"
            } else {
                "--property=ActiveState"
            };
            c.args(["show", property, "--value", "--", unit]);
        } else {
            c.args([operation, "--", unit]);
        }
    } else {
        if operation == "logs" {
            let subsystem = s
                .log_subsystem
                .as_deref()
                .ok_or("No log subsystem configured for this service")?;
            let mut logs = Command::new("log");
            logs.args([
                "show",
                "--last",
                "1h",
                "--style",
                "compact",
                "--no-pager",
                "--predicate",
                &format!("subsystem == \"{subsystem}\""),
            ]);
            return Ok(logs);
        }
        c = Command::new("launchctl");
        // launchctl accepts a service target for print and kickstart. Stop uses kill.
        let domain = if s.kind == "system" {
            "system".to_string()
        } else {
            let out = Command::new("id")
                .arg("-u")
                .output()
                .map_err(|_| "Cannot determine user ID")?;
            if !out.status.success() {
                return Err("Cannot determine user ID".into());
            }
            format!("gui/{}", String::from_utf8_lossy(&out.stdout).trim())
        };
        let target = format!("{domain}/{unit}");
        match operation {
            "status" | "loaded" => {
                c.args(["print", &target]);
            }
            "start" => {
                c.args(["kickstart", &target]);
            }
            "restart" => {
                c.args(["kickstart", "-k", &target]);
            }
            "stop" => {
                c.args(["kill", "SIGTERM", &target]);
            }
            _ => return Err("Unknown operation".into()),
        }
    }
    Ok(c)
}

fn row(s: &Service, check: bool) -> Value {
    let state = if s.state != "existing" {
        s.state.clone()
    } else if s.adapter.is_none() {
        "unknown".into()
    } else if !available(s) {
        "unavailable".into()
    } else {
        match cmd(s, "status").and_then(|mut c| c.output().map_err(|_| "unavailable".to_string())) {
            Ok(o) if o.status.success() && s.adapter.as_deref() == Some("systemd") => {
                let v = String::from_utf8_lossy(&o.stdout).trim().to_string();
                if matches!(
                    v.as_str(),
                    "active" | "inactive" | "failed" | "activating" | "deactivating" | "reloading"
                ) {
                    v
                } else {
                    "unknown".into()
                }
            }
            // launchctl explicitly says print output is not a stable API.
            Ok(o) if o.status.success() => "unknown".into(),
            _ => "unavailable".into(),
        }
    };
    let health = if !check || s.state != "existing" {
        "untested"
    } else if let Some(h) = &s.health {
        if let Some(address) = h.tcp {
            if TcpStream::connect_timeout(&address, Duration::from_secs(2)).is_ok() {
                "passed"
            } else {
                "failed"
            }
        } else if !available(s) {
            "unavailable"
        } else {
            match cmd(s, "loaded")
                .and_then(|mut c| c.output().map_err(|_| "unavailable".to_string()))
            {
                Ok(o) if !o.status.success() => "unavailable",
                Ok(o) if s.adapter.as_deref() == Some("systemd") => {
                    if String::from_utf8_lossy(&o.stdout).trim() == "loaded" {
                        "passed"
                    } else {
                        "failed"
                    }
                }
                Ok(_) => "passed",
                Err(_) => "unavailable",
            }
        }
    } else {
        "unknown"
    };
    json!({"id":s.id,"name":s.name,"kind":s.kind,"state":state,"check":health,"next":s.next})
}

pub fn report(check: bool) -> Result<Vec<Value>, String> {
    if env::var_os("SETUP_SERVICES").is_none()
        && let Some(home) = env::var_os("HOME")
    {
        let path = PathBuf::from(home).join(".config/setup/services.json");
        if matches!(fs::metadata(path), Err(ref e) if e.kind() == io::ErrorKind::NotFound) {
            return Ok(Vec::new());
        }
    }
    Ok(manifest()?.services.iter().map(|s| row(s, check)).collect())
}

fn show(rows: &[Value], json_output: bool) -> Result<(), String> {
    if json_output {
        println!(
            "{}",
            serde_json::to_string_pretty(rows).map_err(|e| e.to_string())?
        );
    } else {
        for r in rows {
            println!(
                "{}\t{}\t{}\t{}\t{}\t{}",
                r["id"].as_str().unwrap(),
                r["name"].as_str().unwrap(),
                r["kind"].as_str().unwrap(),
                r["state"].as_str().unwrap(),
                r["check"].as_str().unwrap(),
                r["next"].as_str().unwrap()
            );
        }
    }
    Ok(())
}

pub fn run(args: Services) -> Result<(), String> {
    let m = manifest()?;
    match args.command {
        None => show(
            &m.services.iter().map(|s| row(s, false)).collect::<Vec<_>>(),
            args.json,
        ),
        Some(Action::Check { id }) => {
            if id
                .as_ref()
                .is_some_and(|id| !m.services.iter().any(|s| &s.id == id))
            {
                return Err("Unknown service id".into());
            }
            let rows: Vec<_> = m
                .services
                .iter()
                .filter(|s| id.as_ref().is_none_or(|id| &s.id == id))
                .map(|s| row(s, true))
                .collect();
            show(&rows, args.json)?;
            if let Some(id) = id {
                if rows[0]["check"] != "passed" {
                    return Err(format!(
                        "Service {id} check did not pass ({})",
                        rows[0]["check"].as_str().unwrap()
                    ));
                }
            } else {
                let existing: Vec<_> = m
                    .services
                    .iter()
                    .zip(rows.iter())
                    .filter(|(s, _)| s.state == "existing")
                    .collect();
                if existing.is_empty() {
                    return Err("No existing services to check".into());
                }
                let unsuccessful: Vec<_> = existing
                    .iter()
                    .filter(|(_, r)| r["check"] != "passed")
                    .map(|(s, r)| format!("{} ({})", s.id, r["check"].as_str().unwrap()))
                    .collect();
                if !unsuccessful.is_empty() {
                    return Err(format!(
                        "Service checks did not pass: {}",
                        unsuccessful.join(", ")
                    ));
                }
            }
            Ok(())
        }
        Some(action) => {
            let (id, operation, yes) = match action {
                Action::Logs { id } => (id, "logs", true),
                Action::Start { id, yes } => (id, "start", yes),
                Action::Stop { id, yes } => (id, "stop", yes),
                Action::Restart { id, yes } => (id, "restart", yes),
                _ => unreachable!(),
            };
            let service = m
                .services
                .iter()
                .find(|s| s.id == id)
                .ok_or("Unknown service id")?;
            if !available(service) || service.state != "existing" {
                return Err("Service is not locally manageable".into());
            }
            if operation != "logs" && !service.manage {
                return Err("Service controls are disabled in the manifest".into());
            }
            if !yes {
                eprint!(
                    "{operation} {} ({})? Type yes to continue: ",
                    service.name, service.id
                );
                io::stderr().flush().map_err(|e| e.to_string())?;
                let mut answer = String::new();
                io::stdin()
                    .read_line(&mut answer)
                    .map_err(|e| e.to_string())?;
                if answer.trim() != "yes" {
                    return Err("Cancelled".into());
                }
            }
            let status = cmd(service, operation)?
                .stdin(Stdio::null())
                .status()
                .map_err(|e| format!("Cannot run service adapter: {}", e.kind()))?;
            if !status.success() {
                return Err(format!("Service {operation} failed"));
            }
            Ok(())
        }
    }
}
