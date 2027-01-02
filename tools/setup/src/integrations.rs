//! Online identities. Offline inventory only inspects paths. Provider output
//! stays private even when a check fails or the caller requested JSON.
use clap::{Args, Subcommand};
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use std::{
    collections::{BTreeMap, HashSet},
    env, fs,
    io::{self, Read, Write},
    os::unix::fs::PermissionsExt,
    path::PathBuf,
    process::{Command, Stdio},
    thread,
    time::{Duration, Instant},
};

pub mod accounts;
mod claude;
mod clients;
mod google;
mod machine;
mod mcp;
mod service;
mod tui;
mod workflow;

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
enum Action {
    Verify,
    Login,
    Refresh,
}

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
    /// Open the account dashboard. No provider is contacted on startup
    Tui,
    /// Check named routes or all non-vault providers. Return failure if any requested proof is missing
    Verify(workflow::Targets),
    /// Diagnose enrollment gaps and show the next safe action
    Doctor(workflow::Targets),
    /// Renew named sessions with the provider's own interactive flow
    Refresh {
        #[arg(required = true)]
        accounts: Vec<String>,
    },
    /// Enroll or verify an independent, read-only 1Password service account
    #[command(subcommand)]
    Machine(service::MachineAction),
    /// Run a command with a single configured 1Password reference
    Run {
        /// Require a dedicated machine vault. Do not fall back to a personal sign-in.
        #[arg(long)]
        machine: bool,
        id: String,
        #[arg(last = true, required = true)]
        command: Vec<String>,
    },
}

#[derive(Args)]
pub struct Login {
    /// Account names in login order. Omit to walk through all selected accounts
    accounts: Vec<String>,
    /// Open the interactive dashboard instead of running the sign-in queue
    #[arg(long, conflicts_with_all = ["accounts","plan","auto","force","all"])]
    tui: bool,
    /// Also include agent-specific sign-ins and manual checks
    #[arg(long, conflicts_with = "accounts")]
    all: bool,
    /// Print steps offline, without starting a provider
    #[arg(long)]
    plan: bool,
    /// Start the requested sign-in even if its identity check passes
    #[arg(long, requires = "accounts", conflicts_with_all = ["auto", "plan"])]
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
    google_gmail: bool,
    #[serde(default)]
    google_edit: bool,
    #[serde(default)]
    references: BTreeMap<String, String>,
    #[serde(default)]
    machine_vault: Option<String>,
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
            "list_recent_files",
            "--pageSize=1",
            "--excludeContentSnippets",
        ],
        login: &["auth", "login", "drive search_files"],
    },
    Provider {
        id: "google-cloud",
        name: "Google Cloud",
        exe: "gcloud",
        file: ".config/gcloud",
        probe: &[
            "auth",
            "list",
            "--filter=status:ACTIVE",
            "--format=value(account)",
        ],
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
    ("openrouter", "OpenRouter", "OPENROUTER_API_KEY"),
    ("baseten", "Baseten", "BASETEN_API_KEY"),
    ("runway", "Runway", "RUNWAYML_API_SECRET"),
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
    ("gitlab-api", "GitLab API", "GITLAB_TOKEN"),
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
            google_gmail: false,
            google_edit: false,
            references: BTreeMap::new(),
            machine_vault: None,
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
        || ((s.google_edit || s.google_gmail) && !s.integrations.iter().any(|id| id == "google"))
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
    service::validate(&s)?;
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
#[derive(Clone, Serialize)]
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
        } else if p.id == "google" {
            google::plan(s)
        } else {
            format!("setup auth login {id}")
        };
        rows.push(Row {
            id: id.clone(),
            name: if p.id == "google" && s.google_edit {
                "Google Workspace · edit".into()
            } else if p.id == "google" && s.google_gmail {
                "Google Drive + Gmail".into()
            } else {
                p.name.into()
            },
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
    if s.machine_vault.is_some() {
        let enrolled = machine::enrolled().ok();
        rows.push(Row {
            id: "1password-machine".into(),
            name: "1Password machine".into(),
            installed: Some(executable("op")),
            configured: enrolled,
            auth: "unknown",
            check: "untested",
            next: service::hint(),
            identity: "1Password",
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
        rows.extend(claude::offline(&s.mcp));
    }
    rows
}
fn provider_cmd(p: &Provider) -> Command {
    let mut cmd = Command::new(p.exe);
    // Verify the interactive provider independently of the machine grant.
    cmd.env("NO_COLOR", "1")
        .env("SETUP_NATIVE_AUTH", "1")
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
    // A project CI credential is not evidence of a reusable personal login.
    let overrides: &[&str] = match p.id {
        "gitlab" => &[
            "GITLAB_TOKEN",
            "GITLAB_ACCESS_TOKEN",
            "OAUTH_TOKEN",
            "CI_JOB_TOKEN",
        ],
        "huggingface" => &["HF_TOKEN", "HUGGING_FACE_HUB_TOKEN"],
        "google" => &["GOOGLE_WORKSPACE_CLI_TOKEN", "GOOGLE_OAUTH_ACCESS_TOKEN"],
        "claude" => &[
            "ANTHROPIC_API_KEY",
            "ANTHROPIC_AUTH_TOKEN",
            "CLAUDE_CODE_OAUTH_TOKEN",
        ],
        "codex" => &["OPENAI_API_KEY", "CODEX_API_KEY"],
        _ => &[],
    };
    for key in overrides {
        cmd.env_remove(key);
    }
    cmd
}

/// MCP helpers must use the same native identity as the interactive checks.
pub(crate) fn mcp_probe(id: &str, args: &[&str]) -> io::Result<Vec<u8>> {
    let provider = PROVIDERS
        .iter()
        .find(|p| p.id == id)
        .ok_or_else(|| error("Unknown provider"))?;
    let mut command = provider_cmd(provider);
    command.current_dir("/").args(args);
    for var in [
        "CLOUDSDK_AUTH_ACCESS_TOKEN",
        "CLOUDSDK_AUTH_ACCESS_TOKEN_FILE",
        "CLOUDSDK_AUTH_CREDENTIAL_FILE_OVERRIDE",
        "CLOUDSDK_AUTH_IMPERSONATE_SERVICE_ACCOUNT",
        "GOOGLE_APPLICATION_CREDENTIALS",
        "GOOGLE_CLOUD_QUOTA_PROJECT",
        "HF_ENDPOINT",
    ] {
        command.env_remove(var);
    }
    probe(command)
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
            return Err(io::Error::new(
                io::ErrorKind::TimedOut,
                "Provider check timed out",
            ));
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

fn personal_account(v: &Value) -> bool {
    v.get("error").is_none()
        && ["account_uuid", "account_id"]
            .iter()
            .any(|k| v[*k].as_str().is_some_and(|x| !x.trim().is_empty()))
}
fn check(s: &Selection, r: &mut Row) {
    if r.installed != Some(true) {
        r.check = "unavailable";
        return;
    }
    if r.id.starts_with("mcp-") {
        return mcp::inspect(std::slice::from_mut(r));
    }
    if r.id.starts_with("claude-mcp") {
        return claude::check(r);
    }
    if r.id.starts_with("harness-") {
        return clients::check(r);
    }
    if r.id == "1password-machine" {
        let ok = service::check(s).is_ok();
        result(r, ok, if ok { "vault verified" } else { "unavailable" });
        if !ok {
            r.next = "Check setup auth machine status or re-enroll after review".into();
        }
        return;
    }
    if let Some(reference) = s.references.get(&r.id) {
        // op run resolves only the selected reference in an isolated child's environment.
        let Ok(mut c) = service::reference_command(s, reference, "SETUP_CHECK_VALUE") else {
            r.check = "blocked";
            r.auth = "machine unavailable";
            r.next = "Check setup auth machine status and verify the selected vault".into();
            return;
        };
        c.args(["/bin/sh", "-c", "test -n \"$SETUP_CHECK_VALUE\""]);
        let response = probe(c);
        if response
            .as_ref()
            .is_err_and(|e| e.kind() == io::ErrorKind::TimedOut)
        {
            r.check = "blocked";
            r.auth = "timed out";
            r.next = "Check 1Password access before testing another reference".into();
            return;
        }
        let ok = response.is_ok();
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
    if p.id == "google" {
        return google::check(p, s, r);
    }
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
    let out = match probe(c) {
        Ok(bytes) => bytes,
        Err(e) if e.kind() == io::ErrorKind::TimedOut => {
            r.check = "unknown";
            r.auth = "timed out";
            r.next = if p.id == "github" && workflow::over_ssh() {
                "Check network access and unlock the login keyring on the remote desktop. Retry verification.".into()
            } else {
                "Check the network and credential manager, then verify again".into()
            };
            return;
        }
        Err(_) => {
            result(r, false, "check failed");
            r.next = format!(
                "Verify {} access and account state before signing in again",
                p.name
            );
            if p.id == "1password" && workflow::over_ssh() {
                r.next = "For unattended jobs check setup auth machine status. Personal sign-in is separate.".into();
            }
            return;
        }
    };
    let data: Value = serde_json::from_slice(&out).unwrap_or(Value::Null);
    let text = String::from_utf8_lossy(&out);
    if p.id == "google-cloud" && !text.trim().is_empty() {
        // A listed account can have an expired session. Ask gcloud for a fresh token
        // and discard it. A failure can also mean a network problem.
        let mut c = provider_cmd(p);
        c.args(["auth", "print-access-token"]);
        match probe(c) {
            Ok(token) if token.trim_ascii().len() >= 20 && !token.trim_ascii().contains(&b' ') => {
                result(r, true, "signed in");
                r.next = "Check access to the target project separately".into();
            }
            Ok(_) => {
                r.auth = "active profile";
                r.check = "unknown";
                r.next = "Confirm the target project and verify access with a read-only operation"
                    .into();
            }
            Err(_) => {
                r.auth = "session unverified";
                r.check = "failed";
                r.next = "Check the network. If it works, sign in again".into();
            }
        }
        return;
    }
    let ok = data.get("error").is_none()
        && match p.id {
            "github" => {
                valid_id(text.trim())
                    && s.github_user
                        .as_ref()
                        .is_none_or(|u| u.eq_ignore_ascii_case(text.trim()))
            }
            "github-app" => data["verified"] == true,
            "gitlab" => data["id"].as_u64().is_some(),
            "1password" => personal_account(&data),
            "cloudflare" => data["authenticated"] == true && data["tokenValid"] == true,
            "claude" => data["loggedIn"] == true,
            "tailscale" => data["BackendState"] == "Running",
            "huggingface" => data["user"].as_str().is_some_and(|u| !u.is_empty()),
            "codex" => true,
            _ => false,
        };
    let label = match p.id {
        "github" if !ok && valid_id(text.trim()) => "wrong account",
        "cloudflare" if data["authenticated"] == false => "signed out",
        "claude" if data["loggedIn"] == false => "signed out",
        "tailscale" if data["BackendState"] == "NeedsLogin" => "signed out",
        _ if !ok => "unverified",
        "codex" | "claude" => "signed in",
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
    if label == "wrong account" {
        r.next = "Select the intended GitHub account with gh auth switch, then verify it".into();
    } else if p.id == "1password" && !ok {
        r.next = "Unlock the local desktop app and verify personal CLI integration".into();
    }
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
        workflow::inspect(s, &mut items, id.is_some(), false);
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
        AuthAction::Machine(action) => service::run(action, &selection()?),
        AuthAction::Tui => workflow::dashboard(),
        AuthAction::Verify(t) => workflow::report(t, false),
        AuthAction::Doctor(t) => workflow::report(t, true),
        AuthAction::Refresh { accounts } => workflow::refresh(accounts),
        AuthAction::Run {
            machine,
            id,
            command,
        } => {
            // /usr/bin/env treats options or assignments without a program
            // as a request to display the environment.
            if command
                .first()
                .is_none_or(|name| name.is_empty() || name.starts_with('-') || name.contains('='))
            {
                return Err(error("Specify a program after -- before its arguments"));
            }
            let s = selection()?;
            let reference = s
                .references
                .get(&id)
                .ok_or_else(|| error("No 1Password reference selected for this integration"))?;
            let (_, _, var) = API_KEYS.iter().find(|(key, _, _)| *key == id).unwrap();
            if service::uses_machine(&s, reference) {
                service::check(&s)?;
            } else if machine {
                return Err(error("Select the dedicated machine vault for this route"));
            }
            let mut cmd = service::reference_command(&s, reference, var)?;
            if machine {
                use std::os::unix::process::CommandExt;
                // The variable name comes from the compiled list. Its value never
                // appears in the arguments. An empty item must not fall back to OAuth.
                let gate = format!(
                    r#"test -n "${var}" || {{ echo 'Empty machine credential' >&2; exit 1; }}; exec "$@""#
                );
                return Err(cmd
                    .args(["/bin/sh", "-c", &gate, "setup"])
                    .args(command)
                    .exec());
            }
            let status = cmd.args(command).status()?;
            Ok(status.success())
        }
    }
}
fn login_command(p: &Provider, over_ssh: bool) -> Command {
    let mut cmd = provider_cmd(p);
    cmd.args(p.login);
    if p.id == "github" && over_ssh {
        // gh displays the device URL and polls for approval. Do not ask the
        // remote window system to copy a code or open an authentication URL.
        cmd.env("GH_PROMPT_DISABLED", "1").arg("--clipboard=false");
    }
    if over_ssh {
        match p.id {
            "cloudflare" => {
                cmd.args(["--device", "--no-browser", "--use-keyring"]);
            }
            "google-cloud" => {
                cmd.arg("--no-launch-browser");
            }
            "codex" => {
                cmd.arg("--device-auth");
            }
            _ => {}
        }
    }
    if p.id == "gitlab" {
        let mut glab = provider_cmd(p);
        glab.args([
            "auth",
            "login",
            "--hostname",
            "gitlab.com",
            if over_ssh { "--device" } else { "--web" },
        ]);
        cmd = glab;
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
    workflow::login(l)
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
                && crate::services::checks_ok(&services))))
}
