//! Private provider discovery. A selection can name supported routes, never a shell program to run.
use super::{Login, Row, clients, error, executable, offline, selection, valid_id, workflow};
use clap::{Args, Subcommand};
use serde::{Deserialize, Serialize};
use std::{
    collections::{BTreeMap, BTreeSet},
    env, fs, io,
    path::PathBuf,
};

#[derive(Args)]
pub struct Accounts {
    #[command(subcommand)]
    action: Option<Action>,
    /// Include only a category, such as finance
    #[arg(long, global = true)]
    group: Option<String>,
    /// Include only one policy, such as read
    #[arg(long, global = true)]
    access: Option<Access>,
    /// Machine-readable output. Contains the selected private provider names.
    #[arg(long, global = true)]
    json: bool,
}

#[derive(Subcommand)]
enum Action {
    /// Show each selected provider once (default)
    List,
    /// Find providers by capabilities, tools and keywords without contacting them
    Find {
        #[arg(required = true)]
        terms: Vec<String>,
    },
    /// Show the scope, commands, workflows and local prerequisites
    Show { id: String },
    /// Report missing commands, routes or workflow skills without contacting providers
    Gaps,
    /// Separate local prerequisites from sign-in evidence for each provider
    Audit {
        /// Check selected native identities without login, vault reads or connector probes
        #[arg(long)]
        live: bool,
    },
    /// Verify the machine grant, then make a bounded native identity read without desktop sign-in
    Headless { id: String },
    /// Explicitly verify one named account using the existing integration checker
    Verify {
        id: String,
        #[arg(long)]
        route: Option<String>,
    },
    /// Launch one of the existing interactive login flows
    Login {
        id: String,
        #[arg(long)]
        route: Option<String>,
        #[arg(long)]
        plan: bool,
    },
}
#[derive(Clone, Copy, PartialEq, Deserialize, Serialize, clap::ValueEnum)]
#[serde(rename_all = "lowercase")]
enum Access {
    Operate,
    Prepare,
    Read,
    Personal,
}
impl Access {
    fn as_str(self) -> &'static str {
        match self {
            Self::Operate => "operate",
            Self::Prepare => "prepare",
            Self::Read => "read",
            Self::Personal => "personal",
        }
    }
}
#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct Registry {
    schema: u8,
    provider: BTreeMap<String, Provider>,
}
#[derive(Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
struct Provider {
    name: String,
    group: String,
    access: Access,
    via: String,
    scope: String,
    #[serde(default)]
    routes: Vec<String>,
    #[serde(default)]
    tools: Vec<String>,
    #[serde(default, skip_serializing)]
    platform_tools: BTreeMap<String, Vec<String>>,
    #[serde(default)]
    skills: Vec<String>,
    #[serde(default)]
    record: Option<String>,
    #[serde(default)]
    labels: Vec<String>,
}
#[derive(Serialize)]
struct Description<'a> {
    id: &'a str,
    #[serde(flatten)]
    entry: &'a Provider,
    missing_tools: Vec<&'a str>,
    missing_routes: Vec<&'a str>,
    missing_skills: Vec<&'a str>,
}
impl Description<'_> {
    fn gaps(&self) -> bool {
        !(self.missing_tools.is_empty()
            && self.missing_routes.is_empty()
            && self.missing_skills.is_empty())
    }
}
fn registry() -> io::Result<Registry> {
    let file = env::var_os("SETUP_PROVIDERS")
        .map(PathBuf::from)
        .or_else(|| super::home_path(".config/setup/providers.toml"))
        .ok_or_else(|| error("Set HOME or SETUP_PROVIDERS"))?;
    if !file.is_absolute() {
        return Err(error("Set SETUP_PROVIDERS to an absolute file path"));
    }
    let md=file.metadata().map_err(|_|error("No private provider registry. Link ~/.config/setup/providers.toml or set SETUP_PROVIDERS."))?;
    if !md.is_file() || md.len() > 524288 {
        return Err(error("Expected a provider manifest of at most 512 KiB"));
    }
    let data = fs::read_to_string(file).map_err(|_| error("Cannot read provider registry"))?;
    let mut r: Registry = toml::from_str(&data)
        .map_err(|_| error("Invalid provider registry. Check the schema and field names."))?;
    fn text(s: &str) -> bool {
        !s.trim().is_empty()
            && s.len() <= 640
            && !s.chars().any(char::is_control)
            && !s.contains("op://")
    }
    fn ids(s: &[String]) -> bool {
        s.iter().all(|k| valid_id(k)) && s.iter().collect::<BTreeSet<_>>().len() == s.len()
    }
    for p in r.provider.values_mut() {
        if p.platform_tools
            .iter()
            .any(|(os, names)| !matches!(os.as_str(), "macos" | "linux") || !ids(names))
        {
            return Err(error("Invalid platform-specific provider tools"));
        }
        if let Some(extra) = p.platform_tools.remove(env::consts::OS) {
            p.tools.extend(extra);
        }
    }
    if r.schema != 1
        || r.provider.iter().any(|(id, p)| {
            !valid_id(id)
                || !valid_id(&p.group)
                || !valid_id(&p.via)
                || ![&p.name, &p.scope].into_iter().all(|s| text(s))
                || !ids(&p.tools)
                || !ids(&p.skills)
                || !ids(&p.routes)
                || !ids(&p.labels)
                || p.record.as_ref().is_some_and(|s| !text(s))
                || (p.access == Access::Personal && !p.routes.is_empty())
        })
    {
        return Err(error(
            "Invalid provider fields. Personal records cannot supply login routes.",
        ));
    }
    Ok(r)
}
fn matches(p: &Provider, id: &str, terms: &[String]) -> bool {
    let mut haystack = vec![id, &p.name, &p.via, &p.group, &p.scope, p.access.as_str()];
    haystack.extend(
        p.labels
            .iter()
            .chain(&p.tools)
            .chain(&p.skills)
            .chain(&p.routes)
            .map(String::as_str),
    );
    let folded = haystack.join(" ").to_lowercase();
    terms
        .iter()
        .flat_map(|t| t.split_whitespace())
        .all(|s| folded.contains(&s.to_lowercase()))
}
fn choose(p: &Provider, requested: Option<String>, rows: &[Row]) -> io::Result<String> {
    let route = match requested {
        Some(r) if p.routes.contains(&r) => r,
        None if p.routes.len() == 1 => p.routes[0].clone(),
        None if p.routes.len() > 1 => {
            return Err(error(
                "Choose a single route using --route. See setup accounts show ID.",
            ));
        }
        _ => {
            return Err(error(
                "No selected route. Review the provider's access method.",
            ));
        }
    };
    if !rows.iter().any(|v| v.id == route) {
        return Err(error("Integration route unavailable in this profile"));
    }
    Ok(route)
}

#[derive(Serialize)]
struct Audit<'a> {
    id: &'a str,
    via: &'a str,
    requested_access: Access,
    local_gaps: bool,
    verified_routes: Vec<&'a str>,
    unverified_routes: BTreeMap<&'a str, &'static str>,
    #[serde(skip_serializing_if = "Option::is_none")]
    unverified_path: Option<&'static str>,
}

fn audit(
    providers: &[Description<'_>],
    selection: &super::Selection,
    known: &mut [Row],
    live: bool,
    json: bool,
) -> io::Result<bool> {
    let mut checked = BTreeSet::new();
    let mut report = Vec::new();
    for d in providers {
        let p = d.entry;
        let mut row = Audit {
            id: d.id,
            via: &p.via,
            requested_access: p.access,
            local_gaps: d.gaps(),
            verified_routes: Vec::new(),
            unverified_routes: BTreeMap::new(),
            unverified_path: if p.access == Access::Personal {
                Some("owner only")
            } else if p.routes.is_empty() {
                Some("no named route")
            } else {
                None
            },
        };
        for id in &p.routes {
            // Check the provider's policy even if a previous row used the same route.
            let reason = match known.iter_mut().find(|r| r.id == *id) {
                None => "unselected",
                Some(_) if p.access == Access::Personal => "owner only",
                Some(r) if r.category() == "Bot" => "optional bot",
                Some(r) if r.category() == "Vault" || id == "1password" => "vault",
                Some(r) if r.category() == "MCP" => "connector",
                Some(_) if p.via != "native" => "non-native path",
                Some(r) if r.installed != Some(true) => "missing command",
                Some(_) if !live => "offline",
                Some(r) => {
                    if checked.insert(id) {
                        super::check(selection, r);
                    }
                    if r.check == "passed" {
                        row.verified_routes.push(id);
                        continue;
                    }
                    r.auth
                }
            };
            row.unverified_routes.insert(id, reason);
        }
        report.push(row);
    }
    if json {
        crate::output_json(&report)?;
    } else {
        let mode = if live { "live" } else { "offline" };
        println!("Account audit · {mode} · no write access verified");
        for r in &report {
            let local = if r.local_gaps {
                "local gaps"
            } else {
                "local checks passed"
            };
            println!("{} · {} · {local}", r.id, r.via);
            if let Some(reason) = r.unverified_path {
                println!("  unverified · {reason}");
            }
            for id in &r.verified_routes {
                println!("  verified   · {id}");
            }
            for (id, reason) in &r.unverified_routes {
                println!("  unverified · {id} · {reason}");
            }
        }
    }
    Ok(!live
        || (!report.is_empty()
            && report.iter().all(|r| {
                !r.local_gaps
                    && !r.verified_routes.is_empty()
                    && r.unverified_routes.is_empty()
                    && r.unverified_path.is_none()
            })))
}

pub fn run(args: Accounts) -> io::Result<bool> {
    let reg = registry()?;
    let selection = selection()?;
    let mut known = offline(&selection);
    known.extend(clients::offline());
    let within = |p: &Provider| {
        args.group.as_ref().is_none_or(|g| g == &p.group)
            && args.access.is_none_or(|a| a == p.access)
    };
    let action = args.action.unwrap_or(Action::List);
    let only = match &action {
        Action::Login { id, .. }
        | Action::Verify { id, .. }
        | Action::Show { id }
        | Action::Headless { id } => Some(id.as_str()),
        _ => None,
    };
    if let Some(name) = only {
        let p = reg
            .provider
            .get(name)
            .filter(|p| within(p))
            .ok_or_else(|| error("Provider outside this selection. See setup accounts."))?;
        match action {
            Action::Headless { id } => return headless(&id, p, &selection, args.json),
            Action::Verify { route, .. } => {
                return workflow::verify_one(choose(p, route, &known)?, args.json);
            }
            Action::Login { route, plan, .. } => {
                if args.json {
                    return Err(error(
                        "Use setup accounts show ID --json for offline details",
                    ));
                }
                let id = choose(p, route, &known)?;
                // MCP sign-in eligibility is known only after the queue
                // inspects the client. A plan must remain entirely offline.
                return workflow::login(Login {
                    accounts: vec![id],
                    plan,
                    tui: false,
                    all: false,
                    auto: false,
                    force: false,
                });
            }
            _ => {}
        }
    }
    let mut descriptions = vec![];
    for (id, p) in &reg.provider {
        if !within(p)
            || only.is_some_and(|x| x != id)
            || matches!(&action,Action::Find{terms} if !matches(p,id,terms))
        {
            continue;
        }
        let item = Description {
            id,
            entry: p,
            missing_tools: p
                .tools
                .iter()
                .filter(|x| !executable(x))
                .map(String::as_str)
                .collect(),
            missing_skills: p
                .skills
                .iter()
                .filter(|x| {
                    ![
                        ".agents/skills",
                        ".claude/skills",
                        ".cursor/skills",
                        ".gemini/skills",
                        ".pi/agent/skills",
                        ".config/opencode/skills",
                        ".copilot/skills",
                    ]
                    .iter()
                    .any(|dir| {
                        super::home_path(dir)
                            .is_some_and(|base| base.join(x).join("SKILL.md").is_file())
                    })
                })
                .map(String::as_str)
                .collect(),
            missing_routes: p
                .routes
                .iter()
                .filter(|x| {
                    !known
                        .iter()
                        .any(|r| &r.id == *x && r.installed == Some(true))
                })
                .map(String::as_str)
                .collect(),
        };
        if !matches!(action, Action::Gaps) || item.gaps() {
            descriptions.push(item)
        }
    }
    if let Action::Audit { live } = action {
        return audit(&descriptions, &selection, &mut known, live, args.json);
    }
    if args.json {
        crate::output_json(&descriptions)?;
    } else {
        println!(
            "Provider selection · {} · offline · access is a requested policy, not a live grant",
            descriptions.len()
        );
        for d in &descriptions {
            let p = d.entry;
            println!(
                "{:<21} {:<10} {:<13} {}{}",
                d.id,
                p.access.as_str(),
                p.group,
                p.name,
                if d.gaps() { "  [check]" } else { "" }
            );
            if matches!(action, Action::Show { .. } | Action::Find { .. }) {
                println!("  {}  ·  {}", p.via, p.scope);
                for (label, values) in [
                    ("Routes", &p.routes),
                    ("Commands", &p.tools),
                    ("Skills", &p.skills),
                    ("Labels", &p.labels),
                ] {
                    if !values.is_empty() {
                        println!("  {label}  {}", values.join(", "))
                    }
                }
                if let Some(record) = &p.record {
                    println!("  Record  {record}")
                }
            }
            if d.gaps() && !matches!(action, Action::List) {
                for (label, values) in [
                    ("commands", &d.missing_tools),
                    ("skills", &d.missing_skills),
                    ("routes", &d.missing_routes),
                ] {
                    if !values.is_empty() {
                        println!("  Missing {label}  {}", values.join(", "))
                    }
                }
            }
        }
    }
    Ok(!matches!(action, Action::Gaps) || descriptions.is_empty())
}

// Only fixed, non-mutating probes may receive a machine credential here.
// Do not use a locally cached profile to certify a missing service token.
fn headless(id: &str, p: &Provider, s: &super::Selection, json: bool) -> io::Result<bool> {
    use super::{probe, service};
    let (route, program, args): (&str, &str, &[&str]) = match id {
        "cloudflare" => ("cloudflare-api", "cf", &["user", "tokens", "verify"]),
        "gitlab" => (
            "gitlab-api",
            "glab",
            &["api", "user", "--hostname", "gitlab.com"],
        ),
        "huggingface" => ("huggingface-api", "hf", &["auth", "whoami", "--json"]),
        _ => {
            return Err(error(
                "No native machine probe. Use setup accounts show ID and verify its selected route.",
            ));
        }
    };
    if !p.routes.iter().any(|x| x == route) || p.access == Access::Personal {
        return Err(error("No selected machine route for this provider"));
    }
    let reference = s
        .references
        .get(route)
        .filter(|v| service::uses_machine(s, v))
        .ok_or_else(|| error("Select this route in the dedicated machine vault first"))?;
    let (_, _, var) = super::API_KEYS
        .iter()
        .find(|(name, _, _)| *name == route)
        .ok_or_else(|| error("Unknown machine route"))?;
    service::check(s)?;
    let mut command = service::reference_command(s, reference, var)?;
    // Avoid current-project settings and never print native output.
    // The fixed shell text rejects a blank reference before running the CLI.
    command
        .current_dir("/")
        .args([
            "/bin/sh",
            "-c",
            match id {
                "cloudflare" => r#"test -n "$CLOUDFLARE_API_TOKEN" && exec "$@""#,
                "gitlab" => r#"test -n "$GITLAB_TOKEN" && exec "$@""#,
                _ => r#"test -n "$HF_TOKEN" && exec "$@""#,
            },
            "provider-check",
            program,
        ])
        .args(args);
    let ok = probe(command).is_ok_and(|raw| valid_identity(id, &raw));
    if json {
        crate::output_json(
            &serde_json::json!({"provider":id,"route":route,"vault_verified":true,"identity_verified":ok}),
        )?;
    } else if ok {
        println!(
            "{id} · machine vault and provider identity passed. Resource permissions are separate."
        );
    } else {
        println!("{id} · machine vault passed. Check the field, provider access, CLI and network.");
    }
    Ok(ok)
}
fn valid_identity(id: &str, raw: &[u8]) -> bool {
    let Ok(v) = serde_json::from_slice::<serde_json::Value>(raw) else {
        return false;
    };
    if v.get("error").is_some() {
        return false;
    }
    match id {
        "cloudflare" => {
            let result = v.get("result").unwrap_or(&v);
            v["success"] != false
                && result["status"] == "active"
                && result["id"].as_str().is_some_and(|s| !s.trim().is_empty())
        }
        "gitlab" => v["id"].as_u64().is_some_and(|n| n > 0),
        "huggingface" => v["user"].as_str().is_some_and(|u| !u.trim().is_empty()),
        _ => false,
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn machine_identities_need_explicit_provider_evidence() {
        assert!(valid_identity("gitlab", br#"{"id":42}"#));
        assert!(valid_identity(
            "cloudflare",
            br#"{"id":"example","status":"active"}"#
        ));
        assert!(valid_identity(
            "cloudflare",
            br#"{"success":true,"result":{"id":"example","status":"active"}}"#
        ));
        assert!(!valid_identity(
            "cloudflare",
            br#"{"success":false,"result":{"id":"example","status":"active"}}"#
        ));
        assert!(!valid_identity(
            "cloudflare",
            br#"{"authenticated":true,"tokenValid":true}"#
        ));
        assert!(valid_identity("huggingface", br#"{"user":"example"}"#));
        for name in ["gitlab", "cloudflare", "huggingface"] {
            for bytes in [
                r#"{"id":0,"user":" ","authenticated":true,"tokenValid":false}"#,
                r#"{"error":"expired","authenticated":true,"tokenValid":true,"user":"user","id":42}"#,
                "{}",
                "",
            ] {
                assert!(!valid_identity(name, bytes.as_bytes()));
            }
        }
    }
}
