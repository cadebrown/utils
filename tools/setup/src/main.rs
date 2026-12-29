mod display;
mod keys;
mod merge;
mod review;
mod state;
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
    /// Show hardware, load and local configuration evidence
    Status {
        #[arg(long)]
        json: bool,
    },
    /// Print a compact login summary without probing for updates
    Motd,
    /// Watch CPU activity and browse selected tools
    Tui,
    /// List selected tools, optionally matching part of a name
    Tools {
        filter: Option<String>,
        /// Include package versions declared by the profile
        #[arg(long)]
        versions: bool,
        #[arg(long)]
        json: bool,
    },
    /// Look up desktop shortcuts or export a searchable offline guide
    Keys(keys::Options),
    /// Check local inventory, system measurements and generation consistency
    Doctor,
    /// Review or apply managed agent settings
    #[command(subcommand)]
    Agents(AgentCommand),
    /// Summarize committed changes, draft a PR or check a description
    Review(review::Review),
    /// Print a shell completion script to standard output
    Completions { shell: Shell },
}

#[derive(Subcommand)]
enum AgentCommand {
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
}

fn output_json(value: &impl Serialize) -> io::Result<()> {
    let mut out = io::stdout().lock();
    serde_json::to_writer_pretty(&mut out, value)?;
    writeln!(out)
}

fn doctor(s: &Status) -> io::Result<bool> {
    let mut out = io::stdout().lock();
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
        Command::Status { json: true } => output_json(&Status::collect(&mut System::new()))?,
        Command::Status { json: false } | Command::Motd => {
            let status = Status::collect(&mut System::new());
            display::print(&status, matches!(command, Command::Motd))?;
        }
        Command::Doctor => return doctor(&Status::collect(&mut System::new())),
        Command::Tools {
            filter,
            json,
            versions,
        } => {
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
        Command::Agents(AgentCommand::Diff {
            from: Some(directory),
        }) => return merge::preview_from(&directory),
        Command::Agents(action) => return merge::run(matches!(action, AgentCommand::Apply)),
        Command::Completions { shell } => {
            let generator = match shell {
                Shell::Fish => clap_complete::Shell::Fish,
                Shell::Bash => clap_complete::Shell::Bash,
                Shell::Zsh => clap_complete::Shell::Zsh,
            };
            let mut bytes = Vec::new();
            clap_complete::generate(generator, &mut Cli::command(), "setup", &mut bytes);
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
