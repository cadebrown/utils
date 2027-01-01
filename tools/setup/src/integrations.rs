//! Online identities. Offline inventory only inspects paths. Provider output
//! stays private even when a check fails or the caller requested JSON.
use clap::{Args, Subcommand};
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use std::{
    collections::{BTreeMap, HashSet},
    env, fs,
    io::{self, IsTerminal, Read, Write},
    os::unix::fs::PermissionsExt,
    path::PathBuf,
    process::{Command, Stdio},
    thread,
    time::{Duration, Instant},
};

mod claude;

#[derive(Args)]
pub struct Integrations {
    #[arg(long, global = true)]
    json: bool,
    #[command(subcommand)]
    action: Option<Query>,
}

#[derive(Subcommand)]
enum Query {
    /// Run a bounded identity check (may contact providers)
    Check { id: Option<String> },
}

#[derive(Args)]
pub struct Auth {
    #[command(subcommand)]
    action: AuthAction,
}

#[derive(Subcommand)]
enum AuthAction {
    /// Inspect local configuration without contacting providers
    Status {
        #[arg(long)]
        json: bool,
    },
    /// Walk through selected accounts, skipping verified logins
    Login(Login),
    /// Run a command with a single configured 1Password reference
    Run {
        id: String,
        #[arg(last = true, required = true)]
        command: Vec<String>,
    },
}

#[derive(Args)]
pub struct Login {
    /// Account names in login order. Omit to walk through all selected accounts
    accounts: Vec<String>,
    /// Print steps offline, without starting a provider
    #[arg(long)]
    plan: bool,
    /// Start the requested sign-in even if its identity check passes
    #[arg(long)]
    force: bool,
    /// Start missing sign-ins in sequence, retaining provider consent and MFA
    #[arg(long, conflicts_with = "plan")]
    auto: bool,
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct Selection {
    schema: u8,
    integrations: Vec<String>,
    #[serde(default)]
    github_user: Option<String>,
    #[serde(default)]
    github_repo: Option<String>,
    #[serde(default)]
    references: BTreeMap<String, String>,
    #[serde(default)]
    mcp: Vec<String>,
}

#[derive(Clone, Copy)]
struct Provider {
    id: &'static str,
    name: &'static str,
    exe: &'static str,
    file: &'static str,
    probe: &'static [&'static str],
    login: &'static [&'static str],
}

// Keep commands in reviewed code. A manifest can select them, never supply a shell pipeline.
const PROVIDERS: &[Provider] = &[
    Provider {
        id: "1password",
        name: "1Password",
        exe: "op",
        file: ".config/op/config",
        probe: &["whoami", "--format=json"],
        login: &["signin"],
    },
    Provider {
        id: "github",
        name: "GitHub CLI",
        exe: "gh",
        file: ".config/gh/hosts.yml",
        probe: &["api", "--hostname", "github.com", "user", "--jq", ".login"],
        login: &[
            "auth",
            "login",
            "--hostname",
            "github.com",
            "--web",
            "--git-protocol",
            "ssh",
            "--skip-ssh-key",
        ],
    },
    Provider {
        id: "github-app",
        name: "GitHub App",
        exe: "",
        file: ".config/setup/github-app.json",
        probe: &[],
        login: &[],
    },
    Provider {
        id: "google",
        name: "Google Drive",
        exe: "gwscli",
        file: "",
        probe: &[
            "drive",
            "search_files",
            "--query=title contains 'setup-identity-check'",
            "--pageSize=1",
            "--excludeContentSnippets",
        ],
        login: &["auth", "login", "drive", "search_files"],
    },
    Provider {
        id: "google-cloud",
        name: "Google Cloud",
        exe: "gcloud",
        file: ".config/gcloud",
        // Listing accounts succeeds after a sign-in expires. Refresh it instead.
        probe: &["auth", "print-access-token"],
        login: &["auth", "login"],
    },
    Provider {
        id: "cloudflare",
        name: "Cloudflare",
        exe: "cf",
        file: "",
        probe: &["auth", "whoami"],
        login: &["auth", "login"],
    },
    Provider {
        id: "gitlab",
        name: "GitLab CLI",
        exe: "glab",
        file: ".config/glab-cli/config.yml",
        probe: &["api", "user", "--hostname", "gitlab.com"],
        login: &["auth", "login", "--hostname", "gitlab.com", "--web"],
    },
    Provider {
        id: "codex",
        name: "Codex",
        exe: "codex",
        file: ".codex/auth.json",
        probe: &["login", "status"],
        login: &["login"],
    },
    Provider {
        id: "claude",
        name: "Claude Code",
        exe: "claude",
        file: ".claude.json",
        probe: &["auth", "status", "--json"],
        login: &["auth", "login"],
    },
    Provider {
        id: "tailscale",
        name: "Tailscale",
        exe: "tailscale",
        file: "",
        probe: &["status", "--json"],
        login: &["login"],
    },
    Provider {
        id: "huggingface",
        name: "Hugging Face",
        exe: "hf",
        file: ".cache/huggingface/token",
        probe: &["auth", "whoami", "--json"],
        login: &["auth", "login"],
    },
];

const API_KEYS: &[(&str, &str, &str)] = &[
    ("context7", "Context7", "CONTEXT7_API_KEY"),
    ("exa", "Exa", "EXA_API_KEY"),
    ("firecrawl", "Firecrawl", "FIRECRAWL_API_KEY"),
    ("tavily", "Tavily", "TAVILY_API_KEY"),
    ("deepgram", "Deepgram", "DEEPGRAM_API_KEY"),
    ("elevenlabs", "ElevenLabs", "ELEVENLABS_API_KEY"),
    ("resend", "Resend", "RESEND_API_KEY"),
    ("gemini", "Gemini API", "GEMINI_API_KEY"),
    ("wolframalpha", "Wolfram Alpha", "WOLFRAM_ALPHA_APPID"),
    ("openai", "OpenAI API", "OPENAI_API_KEY"),
    ("anthropic", "Anthropic API", "ANTHROPIC_API_KEY"),
    ("cloudflare-api", "Cloudflare API", "CLOUDFLARE_API_TOKEN"),
    ("huggingface-api", "Hugging Face API", "HF_TOKEN"),
];

fn error(msg: &str) -> io::Error {
    io::Error::other(msg)
}
fn valid_id(s: &str) -> bool {
    !s.is_empty()
        && s.len() <= 100
        && s != "."
        && s != ".."
        && s.as_bytes()[0].is_ascii_alphanumeric()
        && s.bytes()
            .all(|b| b.is_ascii_alphanumeric() || b"._-".contains(&b))
}
fn home_path(name: &str) -> Option<PathBuf> {
    env::var_os("HOME")
        .map(PathBuf::from)
        .filter(|h| h.is_absolute())
        .map(|h| h.join(name))
}
fn selection() -> io::Result<Selection> {
    let custom = env::var_os("SETUP_INTEGRATIONS").map(PathBuf::from);
    let path = custom
        .clone()
        .or_else(|| home_path(".config/setup/integrations.json"))
        .ok_or_else(|| error("Set HOME or SETUP_INTEGRATIONS"))?;
    if custom.is_none() && !path.is_symlink() && !path.try_exists()? {
        return Ok(Selection {
            schema: 1,
            integrations: PROVIDERS.iter().map(|p| p.id.to_owned()).collect(),
            github_user: None,
            github_repo: None,
            references: BTreeMap::new(),
            mcp: Vec::new(),
        });
    }
    let meta = path.metadata()?;
    if !meta.is_file() || meta.len() > 131072 {
        return Err(error(
            "Expected a regular integration manifest up to 128 KiB",
        ));
    }
    let data = fs::read(path)?;
    let s: Selection =
        serde_json::from_slice(&data).map_err(|_| error("Invalid integration manifest"))?;
    let mut ids = HashSet::new();
    if s.schema != 1
        || s.integrations
            .iter()
            .any(|v| !PROVIDERS.iter().any(|p| p.id == v) || !ids.insert(v.clone()))
        || s.mcp
            .iter()
            .any(|v| !valid_id(v) || !ids.insert(format!("mcp-{v}")))
        || s.github_user
            .iter()
            .chain(s.github_repo.iter())
            .any(|v| !valid_id(v))
        || s.references.iter().any(|(id, v)| {
            !API_KEYS.iter().any(|(k, _, _)| k == id)
                || !v.starts_with("op://")
                || v[5..].split('/').count() < 3
                || v[5..].split('/').any(str::is_empty)
                || v.chars().any(char::is_control)
                || v.len() > 512
        })
    {
        return Err(error(
            "Invalid schema, duplicate or unsupported provider, name or secret reference",
        ));
    }
    Ok(s)
}
fn executable(name: &str) -> bool {
    name.is_empty()
        || env::var_os("PATH").is_some_and(|paths| {
            env::split_paths(&paths).any(|dir| {
                dir.is_absolute()
                    && dir
                        .join(name)
                        .metadata()
                        .is_ok_and(|m| m.is_file() && m.permissions().mode() & 0o111 != 0)
            })
        })
}
#[derive(Serialize)]
struct Row {
    id: String,
    name: String,
    installed: Option<bool>,
    configured: Option<bool>,
    auth: &'static str,
    check: &'static str,
    next: String,
    identity: &'static str,
}
fn offline(s: &Selection) -> Vec<Row> {
    let mut rows = Vec::new();
    for id in &s.integrations {
        let p = PROVIDERS
            .iter()
            .find(|p| p.id == id)
            .expect("validated selection");
        let app = p.id == "github-app";
        let path = if app {
            env::var_os("SETUP_GITHUB_APP")
                .map(PathBuf::from)
                .or_else(|| home_path(p.file))
        } else {
            home_path(p.file)
        };
        let installed = executable(p.exe);
        let configured = if p.file.is_empty() {
            None
        } else {
            path.map(|f| f.exists())
        };
        let next = if !installed {
            format!("Install {}", p.exe)
        } else if app {
            if configured == Some(true) {
                s.github_repo
                    .as_ref()
                    .map_or("setup github verify".into(), |r| {
                        format!("setup github --repo {r} verify")
                    })
            } else {
                "Register the GitHub App and configure its signing key".into()
            }
        } else {
            format!("setup auth login {id}")
        };
        rows.push(Row {
            id: id.clone(),
            name: p.name.into(),
            installed: Some(installed),
            configured,
            auth: "unknown",
            check: "untested",
            next,
            identity: if app {
                "bot"
            } else if id == "tailscale" {
                "device"
            } else {
                "personal"
            },
        });
    }
    for (id, name, _) in API_KEYS {
        if s.references.contains_key(*id) {
            rows.push(Row {
                id: id.to_string(),
                name: name.to_string(),
                installed: Some(executable("op")),
                configured: Some(true),
                auth: "reference only",
                check: "untested",
                next: format!("setup integrations check {id}"),
                identity: "1Password",
            });
        }
    }
    for name in &s.mcp {
        rows.push(Row {
            id: format!("mcp-{name}"),
            name: format!("MCP · {name}"),
            installed: Some(executable("codex")),
            configured: None,
            auth: "client managed",
            check: "untested",
            next: format!("setup auth login mcp-{name}"),
            identity: "Codex",
        });
    }
    if s.integrations.iter().any(|id| id == "claude") {
        claude_rows(s, &mut rows);
    }
    rows
}
const NEEDS_CLIENT: &str = "needs OAuth client";
const CLIENT_HELP: &str =
    "Use the provider's CLI or a claude.ai connector, or register an OAuth client";
fn claude_rows(s: &Selection, rows: &mut Vec<Row>) {
    let Some(declared) = claude::declared() else {
        return;
    };
    let live = claude::live();
    let mut push = |id: String, name: String, configured, next| {
        rows.push(Row {
            id,
            name,
            installed: Some(executable("claude")),
            configured,
            auth: "client managed",
            check: "untested",
            next,
            identity: "Claude Code",
        });
    };
    let (ready, next) = match claude::plan(&declared) {
        Ok(plan) => (Some(plan.done()), plan.summary()),
        Err(_) => (None, "Review the Claude Code settings file".into()),
    };
    push(
        "claude-mcp".into(),
        "Claude MCP servers".into(),
        ready,
        next,
    );
    for name in &s.mcp {
        let Some(entry) = declared.get(name) else {
            continue;
        };
        let current = live.as_ref().ok().and_then(|live| live.get(name));
        // A header command uses a sign-in that already has its own row. Leave out
        // servers that were never added because they cannot sign in.
        let blocked = claude::needs_client(current.unwrap_or(entry));
        if entry["headersHelper"].is_string() || (blocked && current.is_none()) {
            continue;
        }
        push(
            format!("claude-mcp-{name}"),
            format!("Claude MCP · {name}"),
            live.as_ref().ok().map(|_| current.is_some()),
            if blocked {
                CLIENT_HELP.into()
            } else {
                format!("setup auth login claude-mcp-{name}")
            },
        );
    }
}
/// No local browser can open here. Print sign-in addresses instead.
fn headless() -> bool {
    cfg!(target_os = "linux")
        && ["DISPLAY", "WAYLAND_DISPLAY"]
            .iter()
            .all(|name| env::var_os(name).is_none_or(|value| value.is_empty()))
}
fn provider_cmd(p: &Provider) -> Command {
    let mut cmd = Command::new(p.exe);
    cmd.env("NO_COLOR", "1")
        .env_remove("GH_FORCE_TTY")
        .env_remove("GH_DEBUG")
        .env_remove("DEBUG");
    if p.id == "github" {
        for name in [
            "GH_TOKEN",
            "GITHUB_TOKEN",
            "GH_HOST",
            "GITHUB_ENTERPRISE_TOKEN",
            "GH_ENTERPRISE_TOKEN",
        ] {
            cmd.env_remove(name);
        }
    }
    if p.id == "1password" {
        cmd.env_remove("OP_SERVICE_ACCOUNT_TOKEN")
            .env_remove("OP_CONNECT_TOKEN")
            .env_remove("OP_CONNECT_HOST");
    }
    cmd
}

// Drain output in parallel with the deadline. Never print a provider response.
// A child retaining the pipe after the direct process exits cannot block us.
fn probe(mut cmd: Command) -> io::Result<Vec<u8>> {
    use std::sync::mpsc;
    let mut child = cmd
        .stdin(Stdio::null())
        .stdout(Stdio::piped())
        .stderr(Stdio::null())
        .env("GH_PROMPT_DISABLED", "1")
        .env("CLOUDSDK_CORE_DISABLE_PROMPTS", "1")
        .spawn()?;
    let stdout = child.stdout.take().expect("piped");
    let (send, recv) = mpsc::channel();
    thread::spawn(move || {
        let mut buf = Vec::new();
        let result = stdout
            .take(1024 * 1024 + 1)
            .read_to_end(&mut buf)
            .map(|_| buf);
        let _ = send.send(result);
    });
    let deadline = Instant::now() + Duration::from_secs(20);
    loop {
        if let Some(status) = child.try_wait()? {
            if !status.success() {
                return Err(error("Provider check failed"));
            }
            let buf = recv
                .recv_timeout(Duration::from_millis(500))
                .map_err(|_| error("Incomplete provider response"))??;
            return if buf.len() <= 1024 * 1024 {
                Ok(buf)
            } else {
                Err(error("Response too large"))
            };
        }
        if Instant::now() >= deadline {
            let _ = child.kill();
            let _ = child.wait();
            return Err(error("Provider check timed out"));
        }
        thread::sleep(Duration::from_millis(30));
    }
}
fn result(r: &mut Row, ok: bool, auth: &'static str) {
    r.check = if ok { "passed" } else { "failed" };
    r.auth = auth;
    if ok {
        r.next = "No action needed".into();
        r.configured = Some(true);
    }
}
// op run also resolves ambient reference URIs. Do not turn an inherited
// shell reference into another credential for the requested child.
fn vault_command() -> Command {
    let mut c = Command::new("op");
    for (key, value) in env::vars_os() {
        if value.as_encoded_bytes().starts_with(b"op://") {
            c.env_remove(key);
        }
    }
    for (_, _, var) in API_KEYS {
        c.env_remove(var);
    }
    for key in [
        "GH_TOKEN",
        "GITHUB_TOKEN",
        "GOOGLE_OAUTH_CLIENT_SECRET",
        "OP_CONNECT_HOST",
        "OP_CONNECT_TOKEN",
        "OP_SERVICE_ACCOUNT_TOKEN",
    ] {
        c.env_remove(key);
    }
    c
}

fn check(s: &Selection, r: &mut Row) {
    if r.installed != Some(true) {
        r.check = "unavailable";
        return;
    }
    if let Some(name) = r.id.strip_prefix("mcp-") {
        let mut c = Command::new("codex");
        c.args(["mcp", "get", name, "--json"]);
        let config = probe(c)
            .ok()
            .and_then(|v| serde_json::from_slice::<Value>(&v).ok())
            .unwrap_or_default();
        let ok = config["enabled"] == true;
        r.configured = Some(ok);
        if !ok {
            r.next = "Review the MCP route in Codex first".into();
        } else {
            let transport = &config["transport"];
            let entry = json!({"url": transport["url"]});
            if transport["type"] != "streamable_http"
                || !transport["http_headers_helper"].is_null()
                || !transport["bearer_token_env_var"].is_null()
                || !transport["env_http_headers"].is_null()
                || !transport["http_headers"].is_null()
            {
                r.next = "Verify the existing client-managed connection".into();
                r.auth = "external helper";
            } else if claude::needs_client(&entry) && !codex_client(name) {
                r.next = "Review setup agents diff, or register an OAuth client".into();
                r.auth = NEEDS_CLIENT;
            } else if codex_signed_in(name) {
                result(r, true, "signed in");
                return;
            }
        }
        r.check = if ok { "unknown" } else { "unavailable" };
        return;
    }
    if r.id == "claude-mcp" {
        let plan = claude::declared().and_then(|declared| claude::plan(&declared).ok());
        let ok = plan.as_ref().is_some_and(claude::Plan::done);
        result(r, ok, if ok { "registered" } else { "incomplete" });
        r.configured = Some(ok);
        r.next = plan.map_or_else(
            || "Review the Claude Code settings file".into(),
            |plan| plan.summary(),
        );
        return;
    }
    if let Some(name) = r.id.strip_prefix("claude-mcp-") {
        let live = claude::live().unwrap_or_default();
        let Some(entry) = live.get(name) else {
            r.configured = Some(false);
            r.check = "unavailable";
            r.next = "setup login claude-mcp".into();
            return;
        };
        if claude::needs_client(entry) {
            // Google answers anonymous clients, so a connection proves nothing.
            r.check = "failed";
            r.auth = NEEDS_CLIENT;
            return;
        }
        let (auth, check) = claude::status(name);
        result(r, check == "passed", auth);
        return;
    }
    if let Some(reference) = s.references.get(&r.id) {
        // op run resolves only the selected reference in an isolated child's environment.
        let mut c = vault_command();
        c.env("SETUP_CHECK_VALUE", reference).args([
            "run",
            "--",
            "/bin/sh",
            "-c",
            "test -n \"$SETUP_CHECK_VALUE\"",
        ]);
        let ok = probe(c).is_ok();
        result(
            r,
            ok,
            if ok {
                "item readable"
            } else {
                "item unavailable"
            },
        );
        if !ok {
            r.next = format!("Check the {} item in 1Password", r.name);
        }
        return;
    }
    let p = PROVIDERS.iter().find(|p| p.id == r.id).unwrap();
    let mut c = if p.id == "github-app" {
        if r.configured != Some(true) {
            r.check = "unavailable";
            return;
        }
        let Ok(exe) = env::current_exe() else {
            r.check = "failed";
            return;
        };
        let mut c = Command::new(exe);
        c.arg("github");
        if let Some(name) = &s.github_repo {
            match crate::github::use_repo_arg(name) {
                Ok(true) => {
                    c.args(["--repo", name]);
                }
                Ok(false) => (),
                Err(_) => {
                    result(r, false, "check config");
                    return;
                }
            }
        }
        c.arg("verify");
        c
    } else {
        let mut c = provider_cmd(p);
        c.args(p.probe);
        c
    };
    if p.id == "cloudflare" {
        c.current_dir(env::temp_dir());
    }
    let Ok(out) = probe(c) else {
        result(r, false, "check failed");
        return;
    };
    let data: Value = serde_json::from_slice(&out).unwrap_or(Value::Null);
    let text = String::from_utf8_lossy(&out);
    let ok = match p.id {
        "github" => {
            valid_id(text.trim())
                && s.github_user
                    .as_ref()
                    .is_none_or(|u| u.eq_ignore_ascii_case(text.trim()))
        }
        "github-app" => data["verified"] == true,
        "gitlab" => data["id"].as_u64().is_some(),
        "1password" => {
            data.is_object()
                && (data.get("user_uuid").is_some()
                    || data.get("user_id").is_some()
                    || data.get("account_uuid").is_some()
                    || data.get("user_type").is_some()
                    || data.get("account_id").is_some())
        }
        "google" => {
            data["files"].is_array()
                || (data.is_object()
                    && data.get("error").is_none()
                    && data.get("nextPageToken").is_some())
        }
        "google-cloud" => !text.trim().is_empty(),
        "cloudflare" => data["authenticated"] == true && data["tokenValid"] == true,
        "claude" => data["loggedIn"] == true,
        "tailscale" => data["BackendState"] == "Running",
        "huggingface" => data["user"].as_str().is_some_and(|u| !u.is_empty()),
        "codex" => true,
        _ => false,
    };
    let label = match p.id {
        "github" if !ok && valid_id(text.trim()) => "wrong account",
        _ if !ok => "unverified",
        "codex" | "claude" | "google-cloud" => "signed in",
        "tailscale" => "connected",
        "cloudflare"
            if data["authSource"]
                .as_str()
                .is_some_and(|a| a.contains("environment")) =>
        {
            r.identity = "environment";
            "token valid"
        }
        _ => "verified",
    };
    result(r, ok, label);
}

fn rows(s: &Selection, id: Option<&str>, live: bool) -> io::Result<Vec<Row>> {
    let mut items = offline(s);
    if let Some(id) = id {
        items.retain(|r| r.id == id);
        if items.is_empty() {
            return Err(error("Unknown or unselected integration"));
        }
    }
    if live {
        // Keep interactive vault prompts sequential. Never read an entire vault to populate an overview.
        for r in &mut items {
            if id.is_none() && (s.references.contains_key(&r.id) || r.id == "github-app") {
                continue;
            }
            check(s, r);
        }
    }
    Ok(items)
}

fn print_rows(items: &[Row]) -> io::Result<()> {
    let flag = |v| match v {
        Some(true) => "yes",
        Some(false) => "no",
        None => "?",
    };
    let mut out = io::stdout().lock();
    writeln!(
        out,
        "{:<26} {:<6} {:<7} {:<13} {:<18} {:<12} Next step",
        "Integration", "Tool", "Config", "Identity", "Authentication", "Check"
    )?;
    for r in items {
        writeln!(
            out,
            "{:<26} {:<6} {:<7} {:<13} {:<18} {:<12} {}",
            r.name,
            flag(r.installed),
            flag(r.configured),
            r.identity,
            r.auth,
            r.check,
            r.next
        )?;
    }
    Ok(())
}

pub fn list(a: Integrations) -> io::Result<bool> {
    let (live, id) = match &a.action {
        None => (false, None),
        Some(Query::Check { id }) => (true, id.as_deref()),
    };
    let items = rows(&selection()?, id, live)?;
    if a.json {
        super::output_json(&items)?;
    } else {
        print_rows(&items)?;
    }
    Ok(!live || (!items.is_empty() && items.iter().all(|r| r.check == "passed")))
}
pub fn auth(a: Auth) -> io::Result<bool> {
    match a.action {
        AuthAction::Status { json } => list(Integrations { json, action: None }),
        AuthAction::Login(l) => login(l),
        AuthAction::Run { id, command } => {
            let s = selection()?;
            let reference = s
                .references
                .get(&id)
                .ok_or_else(|| error("No 1Password reference selected for this integration"))?;
            let (_, _, var) = API_KEYS.iter().find(|(key, _, _)| *key == id).unwrap();
            let mut cmd = vault_command();
            let status = cmd
                .env(var, reference)
                .args(["run", "--"])
                .args(command)
                .status()?;
            Ok(status.success())
        }
    }
}
/// A registered client is visible only in the settings file, not in the report.
fn codex_client(name: &str) -> bool {
    env::var_os("CODEX_HOME")
        .filter(|dir| !dir.is_empty())
        .map(|dir| PathBuf::from(dir).join("config.toml"))
        .or_else(|| home_path(".codex/config.toml"))
        .and_then(|path| fs::read_to_string(path).ok())
        .and_then(|text| text.parse::<toml::Table>().ok())
        .and_then(|table| {
            table
                .get("mcp_servers")?
                .get(name)?
                .get("oauth")?
                .get("client_id")?
                .as_str()
                .map(|id| !id.is_empty())
        })
        .unwrap_or(false)
}
fn codex_signed_in(name: &str) -> bool {
    let mut c = Command::new("codex");
    c.args(["mcp", "list", "--json"]);
    probe(c)
        .ok()
        .and_then(|out| serde_json::from_slice::<Value>(&out).ok())
        .and_then(|list| {
            let row = list.as_array()?.iter().find(|row| row["name"] == name)?;
            Some(row["auth_status"].as_str()?.replace('_', "") == "oauth")
        })
        .unwrap_or(false)
}
fn mcp_login(client: &str, name: &str, remote: bool) -> Command {
    let mut cmd = if client == "claude" {
        claude::command()
    } else {
        Command::new(client)
    };
    cmd.args(["mcp", "login", name]);
    if remote {
        // Print the address. Approve it on the device in front of you.
        cmd.arg("--no-browser");
    }
    cmd
}
fn login_command(p: &Provider, over_ssh: bool) -> Command {
    let mut cmd = provider_cmd(p);
    cmd.args(p.login);
    if p.id == "github" && over_ssh {
        // gh displays the device URL and polls for approval. Do not ask the
        // remote window system to copy a code or open an authentication URL.
        cmd.env("GH_PROMPT_DISABLED", "1").arg("--clipboard=false");
    }
    if p.id == "1password" {
        cmd.stdout(Stdio::null());
    }
    if p.id == "cloudflare" {
        cmd.current_dir(env::temp_dir());
    }
    cmd
}

#[test]
fn only_remote_github_login_needs_the_headless_device_flow() {
    for p in PROVIDERS {
        for ssh in [true, false] {
            let cmd = login_command(p, ssh);
            let remote = ssh && p.id == "github";
            let args: Vec<_> = cmd.get_args().collect();
            assert_eq!(args.iter().any(|s| *s == "--clipboard=false"), remote);
            assert_eq!(
                cmd.get_envs()
                    .any(|(k, v)| k == "GH_PROMPT_DISABLED" && v == Some("1".as_ref())),
                remote
            );
            if p.id == "github" {
                assert!(args.iter().any(|s| *s == "--web"));
                assert!(args.iter().any(|s| *s == "--skip-ssh-key"));
            }
        }
    }
}

pub fn login(l: Login) -> io::Result<bool> {
    let s = selection()?;
    let inventory = offline(&s);
    let names = if l.accounts.is_empty() {
        inventory.iter().map(|r| r.id.clone()).collect::<Vec<_>>()
    } else {
        l.accounts
    };
    if names.iter().any(|n| !inventory.iter().any(|r| r.id == *n)) {
        return Err(error("Unknown or unselected integration; no login started"));
    }
    if l.plan {
        for id in names {
            let row = inventory.iter().find(|r| r.id == id).unwrap();
            println!("{id:<24}  {}", row.next);
        }
        return Ok(true);
    }
    if !io::stdin().is_terminal() || !io::stdout().is_terminal() {
        return Err(error("Sign in from an interactive terminal or use --plan"));
    }
    let mut ok = true;
    let mut seen = HashSet::new();
    for id in names {
        if !seen.insert(id.clone()) {
            continue;
        }
        let mut row = offline(&s).into_iter().find(|r| r.id == id).unwrap();
        if s.references.contains_key(&id) || id == "github-app" {
            println!("{id}: manual · {}", row.next);
            continue;
        }
        if row.installed != Some(true) {
            println!("{id}: {}", row.next);
            ok = false;
            continue;
        }
        check(&s, &mut row);
        if row.check == "passed" && !l.force {
            println!("{id}: {}", row.auth);
            continue;
        }
        if row.auth == "external helper" {
            println!("{id}: {} · {}", row.auth, row.next);
            continue;
        }
        if row.auth == NEEDS_CLIENT
            || ((id.starts_with("mcp-") || id.starts_with("claude-mcp-"))
                && row.configured != Some(true))
        {
            println!("{id}: {}", row.next);
            ok = false;
            continue;
        }
        let list = (id == "claude-mcp")
            .then(|| claude::declared().and_then(|declared| claude::plan(&declared).ok()))
            .flatten();
        if let Some(plan) = &list {
            println!("{}", row.name);
            plan.explain();
        }
        if id == "claude-mcp" && !list.as_ref().is_some_and(claude::Plan::pending) {
            ok &= row.check == "passed";
            continue;
        }
        if !l.auto || row.auth == "wrong account" {
            print!(
                "{} ({}) · Enter to {}, s to skip, q to finish: ",
                row.name,
                row.auth,
                if list.is_some() { "apply" } else { "sign in" }
            );
            io::stdout().flush()?;
            let mut choice = String::new();
            if io::stdin().read_line(&mut choice)? == 0 || choice.trim().eq_ignore_ascii_case("q") {
                return Ok(false);
            }
            if !choice.trim().is_empty() {
                ok = false;
                continue;
            }
        }
        if let Some(plan) = list {
            ok &= plan.apply(claude::command);
            check(&s, &mut row);
            println!("{id}: {} ({})", row.auth, row.check);
            ok &= row.check == "passed";
            continue;
        }
        println!("Signing in to {}", row.name);
        let ssh = ["SSH_CONNECTION", "SSH_TTY", "SSH_CLIENT"]
            .iter()
            .any(|name| env::var_os(name).is_some_and(|value| !value.is_empty()));
        let mut c = if let Some(name) = id.strip_prefix("claude-mcp-") {
            mcp_login("claude", name, ssh || headless())
        } else if let Some(name) = id.strip_prefix("mcp-") {
            mcp_login("codex", name, ssh || headless())
        } else {
            let p = PROVIDERS.iter().find(|p| p.id == id).unwrap();
            if p.id == "github" && ssh {
                println!(
                    "Open https://github.com/login/device on your local device. Enter the code shown by gh there and keep this terminal open."
                );
            }
            login_command(p, ssh)
        };
        let status = c.status()?;
        if !status.success() {
            eprintln!("{id}: sign-in failed. Continue with the next provider.");
            ok = false;
            continue;
        }
        check(&s, &mut row);
        println!("{id}: {} ({})", row.auth, row.check);
        ok &= row.check == "passed";
    }
    Ok(ok)
}

pub fn doctor(status: &crate::state::Status, live: bool, json_output: bool) -> io::Result<bool> {
    let integrations = rows(&selection()?, None, live)?;
    let services = crate::services::report(live).map_err(io::Error::other)?;
    let mut details = Vec::new();
    let machine_ok = super::machine_checks(status, &mut details)?;
    if json_output {
        super::output_json(
            &json!({"schema":1,"host":status.hostname.as_deref().unwrap_or("unknown"),
            "machine_ok":machine_ok,"integrations":integrations,"services":services}),
        )?;
    } else {
        io::stdout().write_all(&details)?;
        print_rows(&integrations)?;
        for r in &services {
            println!(
                "{:<26} {:<15} {:<12} {}",
                r["name"].as_str().unwrap_or_default(),
                r["state"].as_str().unwrap_or_default(),
                r["check"].as_str().unwrap_or_default(),
                r["next"].as_str().unwrap_or_default()
            );
        }
    }
    Ok(machine_ok
        && (!live
            || (integrations.iter().all(|r| r.check == "passed")
                && services.iter().all(|r| {
                    r["check"] == "passed" || r["state"] == "planned" || r["state"] == "unmanaged"
                }))))
}
