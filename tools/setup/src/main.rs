mod catalog;
mod connections;
mod delegate;
mod display;
mod eval;
mod events;
mod extensions;
mod github;
mod harness;
mod integrations;
mod keys;
mod mcp_bridge;
mod merge;
mod openers;
mod ownership;
mod review;
mod services;
mod settings;
mod state;
mod statements;
mod statusline;
mod tools;
mod tools_settings;
mod tui;

use clap::{CommandFactory, Parser, Subcommand, ValueEnum};
use serde::Serialize;
use state::{SCHEMA, Status, inventory};
use std::{
    io::{self, Write},
    process::ExitCode,
};
use sysinfo::System;

#[derive(Parser)]
#[command(
    version,
    about,
    after_help = "Examples:\n  setup status --json\n  setup tools git\n  setup tui"
)]
struct Cli {
    #[command(subcommand)]
    command: Command,
}

#[derive(Subcommand)]
enum Command {
    /// Browse provider workflows, selected access and authentication routes
    Accounts(integrations::accounts::Accounts),
    /// Review a private transaction CSV locally without modifying accounts
    Statements(statements::Statements),
    /// Act as a GitHub App on one selected repository
    Github(github::Github),
    /// Inspect or manage selected machine services and infrastructure
    Services(services::Services),
    /// Show hardware, load and local configuration evidence
    Status {
        #[arg(long)]
        json: bool,
        /// Compare an explicit checkout's HEAD and utils pin with local evidence
        #[arg(long, value_name = "PATH")]
        repo: Option<std::path::PathBuf>,
    },
    /// Print a compact login summary without probing for updates
    Motd,
    /// Watch CPU activity and browse selected tools
    Tui,
    /// Search selected packages or the local tool catalog
    Tools {
        /// Case-insensitive filter; catalog modes match all whitespace-separated words
        filter: Option<String>,
        /// Include package versions declared by the profile
        #[arg(long)]
        versions: bool,
        /// Emit structured JSON
        #[arg(long)]
        json: bool,
        /// List catalog groups
        #[arg(long, conflicts_with_all = ["group", "commands", "docs", "versions"])]
        groups: bool,
        /// Restrict the catalog to a group
        #[arg(long, conflicts_with = "versions")]
        group: Option<String>,
        /// List commands from the catalog
        #[arg(long, conflicts_with_all = ["docs", "versions"])]
        commands: bool,
        /// Compare this process's PATH to the active Home Manager generation without executing tools
        #[arg(long, conflicts_with_all = ["groups", "group", "commands", "docs", "versions", "settings", "from"])]
        check: bool,
        /// List documentation from the catalog
        #[arg(long, conflicts_with = "versions")]
        docs: bool,
        /// Show declared package settings and manual steps, without probing live apps
        #[arg(long, conflicts_with_all = ["groups", "commands", "docs", "versions"])]
        settings: bool,
        /// Read a specific catalog file or, with --settings, a package-settings.json manifest
        #[arg(long)]
        from: Option<std::path::PathBuf>,
    },
    /// Look up desktop shortcuts or export a searchable offline guide
    Keys(keys::Options),
    /// Review or restore the applications used to open local documents
    Openers(openers::Options),
    /// Compare and reconcile writable application settings
    Settings(settings::Options),
    /// Review local VS Code extensions and install missing selections
    Extensions(extensions::Options),
    /// Inspect local inventory, accounts and machine services
    Doctor {
        /// Explicitly check providers and service endpoints
        #[arg(long)]
        check: bool,
        #[arg(long)]
        json: bool,
    },
    /// List online accounts or verify selected integrations
    Integrations(integrations::Integrations),
    /// Inspect, authorize or use selected account integrations
    Auth(integrations::Auth),
    /// Walk through account sign-in in the selected order
    Login(integrations::Login),
    /// Inspect clients, discover capabilities, check evaluations or review preferences
    #[command(subcommand)]
    Agents(AgentCommand),
    /// Summarize committed changes, draft a PR or check a description
    Review(review::Review),
    /// Print a shell completion script to standard output
    Completions { shell: Shell },
}

#[derive(clap::Args)]
struct Inspector {
    /// Produce a versioned report
    #[arg(long)]
    json: bool,
    /// Inspect a different home directory
    #[arg(long)]
    home: Option<std::path::PathBuf>,
    /// Use a specific client registry
    #[arg(long)]
    registry: Option<std::path::PathBuf>,
}

#[derive(Subcommand)]
enum AgentCommand {
    /// Format a Claude Code status line event from stdin
    Statusline,
    /// Compare proposed MCP connections with user settings without starting a client
    Connections(connections::Options),
    /// Accept a local completion hook on stdin
    Event(events::Options),
    /// Print request headers from one provider's existing CLI sign-in
    McpHeader(mcp_bridge::HeaderOptions),
    /// Check shared MCP sign-ins without printing credentials
    McpAuth,
    /// Bridge a stdio MCP client to one selected hosted server using shared sign-ins
    McpProxy(mcp_bridge::ProxyOptions),
    /// Show locally recorded completion counts
    Usage(events::UsageOptions),
    /// Compare selected skills with local paths and identify shared directories.
    Skills(ownership::Options),
    /// Preview a bounded task or submit it over stdin to a selected client.
    Delegate(delegate::Options),
    /// Inspect available clients and configuration without launching them
    Doctor(Inspector),
    /// Show configured plugin identifiers and discovery gaps
    Plugins(Inspector),
    /// List declared roles, tools and integrations for a rendered profile
    List(catalog::Options),
    /// Read a blind prompt, review its rubric or check a saved answer offline
    Eval(eval::Options),
    /// Preview changes and conflicts without writing files
    Diff {
        /// Compare a candidate directory against user settings without installing it
        #[arg(long)]
        from: Option<std::path::PathBuf>,
    },
    /// Merge managed preferences into local agent settings
    Apply,
}

#[derive(ValueEnum, Clone)]
enum Shell {
    Fish,
    Bash,
    Zsh,
    #[value(alias = "nu")]
    Nushell,
}

fn output_json(value: &impl Serialize) -> io::Result<()> {
    let mut out = io::stdout().lock();
    serde_json::to_writer_pretty(&mut out, value)?;
    writeln!(out)
}

fn machine_checks(s: &Status, mut out: impl io::Write) -> io::Result<bool> {
    let mut ok = true;
    let mut check = |pass: bool, message: &str| {
        ok &= pass;
        writeln!(out, "{:5}  {message}", if pass { "ok" } else { "check" })
    };
    check(
        s.logical_cpus > 0 && s.memory.total_bytes > 0 && s.disk.is_some(),
        "CPU, memory and root volume measurements",
    )?;
    match &s.inventory {
        Some(inv) => {
            check(
                true,
                &format!(
                    "Inventory for {} · {} selected tools",
                    inv.host,
                    inv.tools.len()
                ),
            )?;
            if inv.source_timestamp.is_some() {
                check(
                    s.source_age_seconds.is_some(),
                    "Source timestamp is not in the future",
                )?;
            }
        }
        None => check(
            false,
            s.inventory_error
                .as_deref()
                .unwrap_or("Missing setup/inventory.json in the user config directory"),
        )?,
    }
    if let Some(matches) = s.running_matches_profile {
        check(matches, "Running system matches selected profile")?;
    } else if s.generation.is_some() {
        check(
            false,
            "Cannot compare selected generation with the running system",
        )?;
    } else {
        writeln!(out, "skip   No comparable Nix system profile")?;
    }
    Ok(ok)
}

fn run(command: Command) -> io::Result<bool> {
    match command {
        Command::Accounts(args) => return integrations::accounts::run(args),
        Command::Statements(args) => return statements::run(args),
        Command::Github(args) => github::run(args).map_err(io::Error::other)?,
        Command::Services(args) => services::run(args).map_err(io::Error::other)?,
        Command::Status { json, repo } => {
            let mut status = Status::collect(&mut System::new());
            if let Some(root) = repo {
                status.compare_checkout(&root)?;
            }
            if json {
                output_json(&status)?;
            } else {
                display::print(&status, false)?;
                if let Some(checkout) = status.checkout {
                    checkout.print()?;
                }
            }
        }
        Command::Motd => display::print(&Status::collect(&mut System::new()), true)?,
        Command::Doctor { check, json } => {
            return integrations::doctor(&Status::collect(&mut System::new()), check, json);
        }
        Command::Integrations(args) => return integrations::list(args),
        Command::Auth(args) => return integrations::auth(args),
        Command::Login(args) => return integrations::login(args),
        Command::Tools {
            filter,
            json,
            versions,
            groups,
            group,
            commands,
            check,
            docs,
            settings,
            from,
        } => {
            if check {
                return tools::check(filter, json);
            }
            if settings {
                return tools_settings::run(filter, json, group, from);
            }
            if groups || group.is_some() || commands || docs {
                return tools::run(filter, json, groups, group, commands, docs, from);
            }
            if from.is_some() {
                return Err(io::Error::other("--from requires a catalog mode"));
            }
            let mut inv = inventory().map_err(io::Error::other)?.ok_or_else(|| {
                io::Error::other("Missing setup/inventory.json in the user config directory")
            })?;
            if let Some(pattern) = filter {
                let pattern = pattern.to_lowercase();
                inv.tools
                    .retain(|name| name.to_lowercase().contains(&pattern));
            }
            if json {
                let mut result = serde_json::json!({"schemaVersion": SCHEMA, "tools": inv.tools});
                if versions {
                    let selected: std::collections::BTreeMap<_, _> = inv
                        .tools
                        .iter()
                        .map(|name| (name, inv.versions.get(name)))
                        .collect();
                    result["versions"] = serde_json::json!(selected);
                }
                output_json(&result)?;
            } else {
                let mut out = io::stdout().lock();
                for tool in inv.tools {
                    if versions {
                        let version = inv
                            .versions
                            .get(&tool)
                            .filter(|v| !v.is_empty())
                            .map_or("unknown", String::as_str);
                        writeln!(out, "{tool}\t{version}")?;
                    } else {
                        writeln!(out, "{tool}")?;
                    }
                }
            }
        }
        Command::Tui => tui::run()?,
        Command::Review(args) => return review::run(args),
        Command::Keys(args) => return keys::run(args),
        Command::Openers(args) => return openers::run(args),
        Command::Settings(args) => return settings::run(args),
        Command::Extensions(args) => return extensions::run(args),
        Command::Agents(AgentCommand::Doctor(o)) => {
            return harness::run(false, o.json, o.home, o.registry);
        }
        Command::Agents(AgentCommand::Plugins(o)) => {
            return harness::run(true, o.json, o.home, o.registry);
        }
        Command::Agents(AgentCommand::Connections(o)) => return connections::run(o),
        Command::Agents(AgentCommand::Statusline) => return statusline::run(),
        Command::Agents(AgentCommand::Event(o)) => return events::run(o),
        Command::Agents(AgentCommand::McpHeader(o)) => return mcp_bridge::header(o),
        Command::Agents(AgentCommand::McpAuth) => return mcp_bridge::auth_status(),
        Command::Agents(AgentCommand::McpProxy(o)) => return mcp_bridge::proxy(o),
        Command::Agents(AgentCommand::Usage(o)) => return events::usage(o),
        Command::Agents(AgentCommand::Skills(o)) => return ownership::run(o),
        Command::Agents(AgentCommand::Delegate(o)) => return delegate::run(o),
        Command::Agents(AgentCommand::List(o)) => return catalog::run(o),
        Command::Agents(AgentCommand::Eval(options)) => return eval::run(options),
        Command::Agents(AgentCommand::Diff {
            from: Some(directory),
        }) => return merge::preview_from(&directory),
        Command::Agents(AgentCommand::Diff { from: None }) => return merge::run(false),
        Command::Agents(AgentCommand::Apply) => return merge::run(true),
        Command::Completions { shell } => {
            let mut bytes = Vec::new();
            let mut app = Cli::command();
            match shell {
                Shell::Fish => clap_complete::generate(
                    clap_complete::Shell::Fish,
                    &mut app,
                    "setup",
                    &mut bytes,
                ),
                Shell::Bash => clap_complete::generate(
                    clap_complete::Shell::Bash,
                    &mut app,
                    "setup",
                    &mut bytes,
                ),
                Shell::Zsh => clap_complete::generate(
                    clap_complete::Shell::Zsh,
                    &mut app,
                    "setup",
                    &mut bytes,
                ),
                Shell::Nushell => clap_complete::generate(
                    clap_complete_nushell::Nushell,
                    &mut app,
                    "setup",
                    &mut bytes,
                ),
            }
            io::stdout().write_all(&bytes)?;
        }
    }
    Ok(true)
}

fn main() -> ExitCode {
    let command = Cli::parse().command;
    let applying = matches!(command, Command::Agents(AgentCommand::Apply));
    match run(command) {
        Ok(true) => ExitCode::SUCCESS,
        Ok(false) => ExitCode::FAILURE,
        Err(error) if !applying && error.kind() == io::ErrorKind::BrokenPipe => ExitCode::SUCCESS,
        Err(error) => {
            eprintln!("setup: {error}");
            ExitCode::from(3)
        }
    }
}
