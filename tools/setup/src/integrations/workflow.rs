//! The queue and TUI share these decisions. Never use a failed connection
//! or the presence of a settings file as evidence of a missing credential.
use super::{
    Action, Login, PROVIDERS, Row, Selection, check, claude, clients, error, google, login_command,
    mcp, offline, print_rows, provider_cmd, selection, tui,
};
use clap::Args;
use std::{
    collections::HashSet,
    env,
    io::{self, IsTerminal, Write},
    process::Command,
};

#[derive(Args)]
pub(super) struct Targets {
    /// Route ids, in the requested order. Default checks all except the bot and individual vault fields.
    accounts: Vec<String>,
    /// Check only the selected vault routes. May prompt once for access.
    #[arg(long, conflicts_with_all = ["accounts", "all"])]
    vault: bool,
    /// Include agent harnesses with their own sign-in
    #[arg(long, conflicts_with = "accounts")]
    all: bool,
    /// Emit a redacted JSON report (no provider output)
    #[arg(long)]
    json: bool,
}

pub(super) fn over_ssh() -> bool {
    ["SSH_CONNECTION", "SSH_TTY", "SSH_CLIENT"]
        .iter()
        .any(|name| env::var_os(name).is_some_and(|v| !v.is_empty()))
}

impl Row {
    pub(super) fn category(&self) -> &'static str {
        if self.id.starts_with("mcp-") || self.id.starts_with("claude-mcp") {
            return "MCP";
        }
        if self.id.starts_with("harness-") {
            return "Harness";
        }
        match self.identity {
            "1Password" => "Vault",
            "bot" => "Bot",
            "device" => "Device",
            _ => "CLI",
        }
    }

    pub(super) fn can_login(&self) -> bool {
        if self.installed != Some(true) {
            return false;
        }
        match self.category() {
            "MCP" => mcp::can_login(self) || claude::can_login(self),
            "Harness" => clients::supports_login(&self.id),
            "CLI" | "Device" => PROVIDERS
                .iter()
                .any(|p| p.id == self.id && !p.login.is_empty()),
            _ => false,
        }
    }

    pub(super) fn can_refresh(&self) -> bool {
        self.can_login()
            && matches!(
                self.id.as_str(),
                "github" | "google" | "1password" | "cloudflare"
            )
    }
}

fn targets(s: &Selection, names: &[String], all: bool) -> io::Result<Vec<Row>> {
    let mut rows = offline(s);
    if all || names.iter().any(|id| id.starts_with("harness-")) {
        rows.extend(clients::offline());
    }
    if names.is_empty() {
        return Ok(rows);
    }
    let mut seen = HashSet::new();
    names
        .iter()
        .filter(|name| seen.insert(name.as_str()))
        .map(|name| {
            rows.iter().find(|r| &r.id == name).cloned().ok_or_else(|| {
                error("Unknown or unselected account. Use setup login --plan --all.")
            })
        })
        .collect()
}

pub(super) fn inspect(s: &Selection, rows: &mut [Row], named: bool, vault: bool) {
    mcp::inspect(rows);
    let mut personal = None;
    let mut machine = None;
    for r in rows {
        match r.category() {
            "MCP" if r.id.starts_with("mcp-") => continue,
            "Bot" if !named => continue,
            "Vault" if !named && !vault => {
                if r.id != "1password-machine" {
                    r.next = format!("setup auth verify {}", r.id);
                }
                continue;
            }
            "Vault" if r.id == "1password-machine" => {
                check(s, r);
                machine = Some(r.check == "passed");
            }
            "Vault" => {
                let via_machine = s
                    .references
                    .get(&r.id)
                    .is_some_and(|v| super::service::uses_machine(s, v));
                let unlocked = if via_machine {
                    &mut machine
                } else {
                    &mut personal
                };
                let ready = *unlocked.get_or_insert_with(|| {
                    if via_machine {
                        return super::service::check(s).is_ok();
                    }
                    let p = PROVIDERS.iter().find(|p| p.id == "1password").unwrap();
                    let mut c = provider_cmd(p);
                    c.args(p.probe);
                    super::probe(c).is_ok_and(|bytes| {
                        serde_json::from_slice::<serde_json::Value>(&bytes)
                            .is_ok_and(|v| super::personal_account(&v))
                    })
                });
                if !ready {
                    r.auth = if via_machine {
                        "machine unavailable"
                    } else {
                        "vault locked"
                    };
                    r.check = "blocked";
                    r.next = if via_machine {
                        "Run setup auth machine verify"
                    } else {
                        "Run setup login 1password in this terminal"
                    }
                    .into();
                    continue;
                }
                check(s, r);
                if r.auth == "timed out" {
                    *unlocked = Some(false)
                }
            }
            _ if r.id == "1password" => {
                check(s, r);
                personal = Some(r.check == "passed");
            }
            _ => check(s, r),
        }
    }
}

pub(super) fn verify_one(id: String, json: bool) -> io::Result<bool> {
    report(
        Targets {
            accounts: vec![id],
            json,
            all: false,
            vault: false,
        },
        false,
    )
}

pub(super) fn report(args: Targets, diagnose: bool) -> io::Result<bool> {
    let s = selection()?;
    let mut items = targets(&s, &args.accounts, args.all || diagnose)?;
    if args.vault {
        items.retain(|r| r.category() == "Vault");
        if items.is_empty() {
            return Err(error("No vault routes are selected"));
        }
    }
    let named = !args.accounts.is_empty();
    inspect(&s, &mut items, named, args.vault);
    let passed = items.iter().filter(|r| r.check == "passed").count();
    let ok = passed > 0
        && items.iter().all(|row| {
            row.check == "passed"
                || (!named
                    && row.check == "untested"
                    && (row.category() == "Bot" || (row.category() == "Vault" && !args.vault)))
        });
    if args.json {
        if diagnose {
            crate::output_json(
                &serde_json::json!({"schemaVersion":1,"passed":passed,"total":items.len(),"routes":items}),
            )?;
        } else {
            crate::output_json(&items)?;
        }
    } else {
        print_rows(&items)?;
        if diagnose {
            println!(
                "\n{passed}/{} checks passed. Use setup auth tui to review one route.",
                items.len()
            );
            println!(
                "A stored credential or connector registration alone does not establish access."
            );
        }
    }
    Ok(ok)
}

fn interactive() -> io::Result<()> {
    if io::stdin().is_terminal() && io::stdout().is_terminal() {
        Ok(())
    } else {
        Err(error(
            "Use an interactive terminal, or inspect setup login --plan",
        ))
    }
}

fn command(s: &Selection, row: &Row, action: Action) -> io::Result<Command> {
    let unavailable = || error("No supported interactive action for this route");
    if matches!(action, Action::Verify)
        || !row.can_login()
        || (action == Action::Refresh && !row.can_refresh())
    {
        return Err(unavailable());
    }
    if let Some(server) = row.id.strip_prefix("mcp-") {
        let mut c = Command::new("codex");
        c.args(["mcp", "login", server]);
        if over_ssh() {
            c.arg("--no-browser");
        }
        return Ok(c);
    }
    if let Some(server) = row.id.strip_prefix("claude-mcp-") {
        return Ok(claude::login(server, over_ssh()));
    }
    if row.category() == "Harness" {
        return clients::login(&row.id).ok_or_else(unavailable);
    }
    let p = PROVIDERS
        .iter()
        .find(|p| p.id == row.id)
        .ok_or_else(unavailable)?;
    if action == Action::Refresh {
        match p.id {
            "github" => {
                let mut c = provider_cmd(p);
                c.args(["auth", "refresh", "--hostname", "github.com"]);
                if over_ssh() {
                    c.env("GH_PROMPT_DISABLED", "1").arg("--clipboard=false");
                }
                return Ok(c);
            }
            "google" => {
                let mut c = provider_cmd(p);
                c.args(["auth", "refresh"])
                    .stdout(std::process::Stdio::null())
                    .stderr(std::process::Stdio::null());
                return Ok(c);
            }
            "cloudflare" => {
                let mut c = login_command(p, over_ssh());
                c.arg("--force");
                return Ok(c);
            }
            // Desktop op signin is idempotent. Never print or export a session token.
            "1password" => {}
            _ => return Err(unavailable()),
        }
    }
    if p.id == "google" {
        return Ok(google::login(p, s, row.auth));
    }
    Ok(login_command(p, over_ssh()))
}

fn explain(row: &Row) {
    if over_ssh() {
        match row.id.as_str() {
            "github" => println!(
                "Open https://github.com/login/device on your local device. Keep this terminal open and use only the code displayed by gh."
            ),
            "google" => println!(
                "Workspace needs its existing AI-agent OAuth client and the localhost callback on this machine."
            ),
            "1password" => println!(
                "This signs in your personal account on the remote host. For unattended jobs use setup auth machine status and verify the automation vault separately."
            ),
            _ => {}
        }
    }
}

fn invoke(s: &Selection, mut row: Row, action: Action) -> io::Result<Row> {
    interactive()?;
    if matches!(row.auth, "timed out" | "wrong account") {
        row.next = "Resolve the account or connectivity issue before retrying".into();
        return Ok(row);
    }
    if row.id == claude::SERVERS && action == Action::Login {
        claude::register()?;
        check(s, &mut row);
        return Ok(row);
    }
    let mut cmd = command(s, &row, action)?;
    println!(
        "{} · {} using the native client",
        row.name,
        if action == Action::Refresh {
            "Refresh"
        } else {
            "Sign in"
        }
    );
    explain(&row);
    if row.id == "google" && action == Action::Login && row.auth == "signed out" {
        google::explain();
    }
    let status = cmd.status()?;
    if !status.success() {
        row.check = "failed";
        row.auth = "incomplete";
        row.next = format!(
            "Review the native sign-in, then setup auth verify {}",
            row.id
        );
        if row.id == "google" && action == Action::Login {
            row.next = google::plan(s);
        }
        return Ok(row);
    }
    check(s, &mut row);
    Ok(row)
}

pub(super) fn dashboard() -> io::Result<bool> {
    let s = selection()?;
    let items = targets(&s, &[], true)?;
    tui::run(items, |action, id| {
        let mut row = targets(&s, &[id.to_owned()], false)?.remove(0);
        inspect(&s, std::slice::from_mut(&mut row), true, false);
        if action == Action::Verify
            || (action == Action::Login && row.check == "passed")
            || !row.can_login()
        {
            return Ok(row);
        }
        if row.id == "google" && action == Action::Login && s.google_edit {
            println!("{}", google::EDIT_ACCESS);
        }
        invoke(&s, row, action)
    })
}

pub(super) fn refresh(names: Vec<String>) -> io::Result<bool> {
    let s = selection()?;
    let rows = targets(&s, &names, false)?;
    if rows.iter().any(|r| !r.can_refresh()) {
        return Err(error(
            "Only installed accounts with a native renewal flow can refresh. Review them in setup auth tui.",
        ));
    }
    interactive()?;
    let mut ok = true;
    for mut row in rows {
        check(&s, &mut row);
        let updated = invoke(&s, row, Action::Refresh)?;
        println!("{} · {} · {}", updated.id, updated.auth, updated.next);
        ok &= updated.check == "passed";
    }
    Ok(ok)
}

pub(super) fn login(l: Login) -> io::Result<bool> {
    if l.tui {
        return dashboard();
    }
    let s = selection()?;
    let mut items = targets(&s, &l.accounts, l.all)?;
    if l.plan {
        for row in items {
            println!("{:<30}  {}", row.id, row.next);
        }
        return Ok(true);
    }
    interactive()?;
    let named = !l.accounts.is_empty();
    mcp::inspect(&mut items);
    let mut failed = 0;
    let mut review = 0;
    let mut done = 0;
    let mut deferred = 0;
    for mut row in items {
        let category = row.category();
        if matches!(category, "Vault" | "Bot") {
            println!("{} · separate check · {}", row.id, row.next);
            if named {
                review += 1
            } else {
                deferred += 1
            }
            continue;
        }
        if !row.id.starts_with("mcp-") {
            check(&s, &mut row)
        }
        if row.check == "passed" && !l.force {
            println!("{} · {}", row.id, row.auth);
            done += 1;
            continue;
        }
        let explicit_only = category == "Harness" && row.auth != "signed out";
        if !row.can_login()
            || matches!(row.auth, "timed out" | "wrong account")
            || (explicit_only && !named)
            || (l.auto && !matches!(row.auth, "signed out" | "sign in" | claude::MISSING))
        {
            println!("{} · {} · {}", row.id, row.auth, row.next);
            review += 1;
            continue;
        }
        if row.id == claude::SERVERS {
            claude::explain();
        }
        if row.id == "google" && !l.auto && row.check != "passed" {
            println!("{}", row.next);
        }
        if row.id == "google" && s.google_edit {
            println!("{}", google::EDIT_ACCESS);
        }
        if !l.auto {
            print!(
                "{} ({}) · Enter to {}, s to skip, q to finish: ",
                row.name,
                row.auth,
                if row.id == claude::SERVERS {
                    "apply"
                } else {
                    "sign in"
                }
            );
            io::stdout().flush()?;
            let mut choice = String::new();
            if io::stdin().read_line(&mut choice)? == 0 || choice.trim().eq_ignore_ascii_case("q") {
                review += 1;
                break;
            }
            if !choice.trim().is_empty() {
                review += 1;
                continue;
            }
        }
        // Revalidate endpoint and grant state after the interactive prompt.
        if category == "MCP" {
            check(&s, &mut row);
            if !row.can_login() {
                println!("{} · {}", row.id, row.next);
                review += 1;
                continue;
            }
        }
        match invoke(&s, row, Action::Login) {
            Ok(checked) => {
                println!("{} · {} · {}", checked.id, checked.auth, checked.next);
                match checked.check {
                    "passed" => done += 1,
                    "failed" => failed += 1,
                    _ => review += 1,
                }
            }
            Err(_) => {
                eprintln!("The native sign-in could not start. Check the installed client.");
                failed += 1
            }
        }
    }
    println!(
        "\n{done} verified · {review} need review · {failed} failed · {deferred} separate checks"
    );
    Ok(failed == 0 && review == 0 && done > 0)
}
