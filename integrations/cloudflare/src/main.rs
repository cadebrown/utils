//! Read the CLI's offline catalog. No discovered command is ever invoked.
use serde::{Deserialize, Serialize};
use std::{
    collections::{BTreeMap, BTreeSet},
    env,
    io::{self, IsTerminal, Read, Write},
    process::{Command, ExitCode, Stdio},
};

const REQUIRED: &str = include_str!("routes.txt");
const USAGE: &str = "cf-inventory [--json]                 List local Cloudflare API groups
cf-inventory find TERM... [--json]     Match all terms against commands and paths
cf-inventory check [--json]            Check the workstation's API routes offline
cf-inventory access [--json]           Summarize cf auth whoami --json from stdin

The catalog describes installed commands. Only the caller can request an account check.
No resource operation or account lookup is executed by this tool.";

#[derive(Deserialize, Serialize)]
#[serde(rename_all = "camelCase")]
struct Route {
    command: String,
    http_method: String,
    api_path: String,
}

fn catalog(bytes: &[u8]) -> io::Result<Vec<Route>> {
    let invalid =
        || io::Error::other("Unexpected cf schema --list format. Review the CLI version.");
    let rows: Vec<Route> = serde_json::from_slice(bytes).map_err(|_| invalid())?;
    let mut seen = BTreeSet::new();
    if rows.is_empty()
        || rows.iter().any(|r| {
            !r.command.starts_with("cf ")
                || r.command.split_ascii_whitespace().count() < 3
                || !r
                    .command
                    .bytes()
                    .all(|b| b.is_ascii_lowercase() || b.is_ascii_digit() || b" -".contains(&b))
                || !seen.insert(&r.command)
                || !matches!(
                    r.http_method.as_str(),
                    "GET" | "POST" | "PUT" | "PATCH" | "DELETE" | "HEAD" | "OPTIONS"
                )
                || !r.api_path.starts_with('/')
                || r.api_path.chars().any(char::is_control)
        })
    {
        return Err(invalid());
    }
    Ok(rows)
}

fn installed() -> io::Result<Vec<Route>> {
    let cli = option_env!("CF_INVENTORY_CLI").unwrap_or("cf");
    let out = Command::new(cli)
        .current_dir("/")
        .env_clear()
        .env("PATH", env::var_os("PATH").unwrap_or_default())
        .env("DO_NOT_TRACK", "1")
        .env("CI", "1")
        .env("HOME", "/var/empty")
        .args(["schema", "--list"])
        .stdin(Stdio::null())
        .stderr(Stdio::null())
        .output()
        .map_err(|_| io::Error::other("Cannot start cf. Check the installed Cloudflare CLI."))?;
    if !out.status.success() {
        return Err(io::Error::other("Cannot load cf schema --list."));
    }
    catalog(&out.stdout)
}

fn missing(routes: &[Route], required: &str) -> Vec<String> {
    let actual = routes
        .iter()
        .map(|r| format!("{} {}", r.http_method, &r.command[3..]))
        .collect::<BTreeSet<_>>();
    required
        .lines()
        .filter(|line| !actual.contains(*line))
        .map(str::to_owned)
        .collect()
}

#[derive(Default, Serialize)]
struct Group {
    operations: usize,
    get: usize,
}

fn groups(routes: &[Route]) -> BTreeMap<&str, Group> {
    let mut output = BTreeMap::<_, Group>::new();
    for r in routes {
        let group = output
            .entry(
                r.command
                    .split_ascii_whitespace()
                    .nth(1)
                    .expect("checked command"),
            )
            .or_default();
        group.operations += 1;
        group.get += usize::from(r.http_method == "GET");
    }
    output
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct Identity {
    authenticated: bool,
    token_valid: Option<bool>,
    accounts: Option<Vec<serde::de::IgnoredAny>>,
    scopes: Option<Vec<String>>,
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
struct Summary {
    authenticated: bool,
    token_valid: Option<bool>,
    accounts: Option<usize>,
    scopes: Option<usize>,
    write_scopes: Option<usize>,
}

fn access(input: impl Read) -> io::Result<Summary> {
    const MAX: u64 = 1024 * 1024;
    let mut bytes = Vec::new();
    input.take(MAX + 1).read_to_end(&mut bytes)?;
    if bytes.len() > MAX as usize {
        return Err(io::Error::other("Oversized identity report"));
    }
    let r: Identity = serde_json::from_slice(&bytes)
        .map_err(|_| io::Error::other("Supply JSON from cf auth whoami --json on stdin."))?;
    Ok(Summary {
        authenticated: r.authenticated,
        token_valid: r.token_valid,
        accounts: r.accounts.map(|a| a.len()),
        scopes: r.scopes.as_ref().map(Vec::len),
        write_scopes: r.scopes.map(|scopes| {
            scopes
                .iter()
                .filter(|s| s.ends_with(":write") || s.ends_with(".write"))
                .count()
        }),
    })
}

fn render(out: &mut impl Write, report: impl Serialize) -> io::Result<()> {
    serde_json::to_writer(&mut *out, &report)?;
    writeln!(out)
}

fn run(out: &mut impl Write, mut args: Vec<String>) -> io::Result<bool> {
    let json = args.iter().any(|v| v == "--json");
    args.retain(|v| v != "--json");
    let mode = args.first().map(String::as_str).unwrap_or("");
    match (mode, args.len()) {
        ("--help" | "-h", 1) => return writeln!(out, "{USAGE}").map(|_| true),
        ("--version", 1) => {
            return writeln!(out, "cf-inventory {}", env!("CARGO_PKG_VERSION")).map(|_| true);
        }
        ("access", 1) => {
            if io::stdin().is_terminal() {
                return Err(io::Error::other(
                    "Pipe cf auth whoami --json into cf-inventory access.",
                ));
            }
            let summary = access(io::stdin().lock())?;
            let valid = summary.authenticated && summary.token_valid == Some(true);
            if json {
                render(out, summary)?;
            } else {
                let count = |n: Option<usize>| {
                    n.map(|v| v.to_string())
                        .unwrap_or_else(|| "unknown".to_string())
                };
                writeln!(
                    out,
                    "Valid session: {} · Accounts: {} · Scopes: {} · Write scopes: {}",
                    if valid { "yes" } else { "unverified" },
                    count(summary.accounts),
                    count(summary.scopes),
                    count(summary.write_scopes)
                )?;
                writeln!(out, "A valid session does not confirm resource access.")?;
            }
            return Ok(valid);
        }
        ("", 0) | ("check", 1) => {}
        ("find", n)
            if n > 1
                && args[1..]
                    .iter()
                    .all(|v| !v.trim().is_empty() && !v.starts_with('-')) => {}
        _ => return Err(io::Error::new(io::ErrorKind::InvalidInput, USAGE)),
    }
    let routes = installed()?;
    if mode == "check" {
        let absent = missing(&routes, REQUIRED);
        let total = REQUIRED.lines().count();
        if json {
            render(
                out,
                serde_json::json!({"checked":total,"missing":absent,"operations":routes.len(),"groups":groups(&routes).len()}),
            )?;
        } else {
            writeln!(
                out,
                "{} operations in {} groups. {}/{} expected routes present.",
                routes.len(),
                groups(&routes).len(),
                total - absent.len(),
                total
            )?;
            for line in &absent {
                writeln!(out, "Missing or changed: {line}")?;
            }
        }
        Ok(absent.is_empty())
    } else if mode == "find" {
        let words = args[1..]
            .iter()
            .flat_map(|v| v.split_whitespace())
            .map(str::to_ascii_lowercase)
            .collect::<Vec<_>>();
        let found = routes
            .iter()
            .filter(|r| {
                let fields =
                    format!("{} {} {}", r.command, r.http_method, r.api_path).to_ascii_lowercase();
                words.iter().all(|s| fields.contains(s))
            })
            .collect::<Vec<_>>();
        if json {
            render(out, &found)?
        } else {
            for r in &found {
                writeln!(out, "{:<7} {}  {}", r.http_method, r.command, r.api_path)?;
            }
        }
        Ok(!found.is_empty())
    } else {
        let inventory = groups(&routes);
        if json {
            render(out, inventory)?
        } else {
            writeln!(
                out,
                "{} API groups · {} operations · local catalog only",
                inventory.len(),
                routes.len()
            )?;
            writeln!(out, "{:<34} {:>7} {:>7}", "Group", "All", "GET")?;
            for (name, s) in inventory {
                writeln!(out, "{name:<34} {:>7} {:>7}", s.operations, s.get)?;
            }
        }
        Ok(true)
    }
}

fn main() -> ExitCode {
    match run(&mut io::stdout().lock(), env::args().skip(1).collect()) {
        Ok(true) => ExitCode::SUCCESS,
        Ok(false) => ExitCode::FAILURE,
        Err(e) if e.kind() == io::ErrorKind::BrokenPipe => ExitCode::SUCCESS,
        Err(e) => {
            eprintln!("{e}");
            ExitCode::from(2)
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    const EXAMPLE: &str = r#"[{"command":"cf example listings list","httpMethod":"GET","apiPath":"/accounts/{account_id}/listings"},{"command":"cf example listings create","httpMethod":"POST","apiPath":"/accounts/{account_id}/listings"}]"#;

    #[test]
    fn method_changes_and_missing_routes_fail() {
        let r = catalog(EXAMPLE.as_bytes()).unwrap();
        assert_eq!(groups(&r)["example"].get, 1);
        assert_eq!(groups(&r)["example"].operations, 2);
        assert_eq!(
            missing(
                &r,
                "GET example listings list\nPUT example listings create\nGET other list"
            ),
            ["PUT example listings create", "GET other list"]
        );
    }

    #[test]
    fn empty_corrupt_and_ambiguous_catalogs_fail() {
        for source in [
            "[]".into(),
            "{}".into(),
            EXAMPLE.replace("create", "list"),
            EXAMPLE.replace("GET", "invalid"),
            EXAMPLE.replace("cf example", "cf ;example"),
        ] {
            assert!(catalog(source.as_bytes()).is_err());
        }
    }
    #[test]
    fn summaries_keep_only_counts_and_authentication_flags() {
        let r=access(br#"{"authenticated":true,"tokenValid":true,"email":"not-a-real-address","accounts":[{"id":"do-not-emit"}],"scopes":["fake:read","fake:write","sample.write","sample.write.history"]}"#.as_slice()).unwrap();
        assert_eq!(
            serde_json::to_value(r).unwrap(),
            serde_json::json!({"authenticated":true,"tokenValid":true,"accounts":1,"scopes":4,"writeScopes":2})
        );
    }
    #[test]
    fn absent_permissions_never_mean_zero_or_success() {
        let r = access(br#"{"authenticated":false}"#.as_slice()).unwrap();
        assert!(!r.authenticated);
        assert_eq!(r.token_valid, None);
        assert_eq!(r.write_scopes, None);
        for src in [b"{}".as_slice(), b"untrusted secret", b"null"] {
            assert!(!access(src).err().unwrap().to_string().contains("secret"));
        }
    }
}
