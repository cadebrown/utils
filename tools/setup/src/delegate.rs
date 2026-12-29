use clap::{Args, ValueEnum};
use std::{
    io::{self, IsTerminal, Write},
    path::PathBuf,
    process::{Command, Stdio},
};

#[derive(Clone, Copy, Debug, ValueEnum)]
enum Client {
    Codex,
    Claude,
    Pi,
}

#[derive(Args)]
pub struct Options {
    /// Client to launch (must be installed and authenticated separately)
    client: Client,
    /// Working directory for the child
    #[arg(long)]
    cwd: PathBuf,
    /// Client-specific model identifier
    #[arg(long)]
    model: Option<String>,
    /// Use the client's read-only sandbox, when supported
    #[arg(long)]
    read_only: bool,
    /// Dispatch the task from standard input; without this flag only print a plan
    #[arg(long)]
    run: bool,
}

pub fn run(opts: Options) -> io::Result<bool> {
    if !opts.cwd.is_dir() {
        return Err(io::Error::new(
            io::ErrorKind::InvalidInput,
            "--cwd must name an existing directory",
        ));
    }
    if opts.read_only && !matches!(opts.client, Client::Codex) {
        return Err(io::Error::new(
            io::ErrorKind::InvalidInput,
            "read-only scope is supported only for codex; use an isolated environment for other clients",
        ));
    }
    let (program, mut args): (&str, Vec<&str>) = match opts.client {
        Client::Codex => ("codex", vec!["exec"]),
        Client::Claude => ("claude", vec!["--print"]),
        Client::Pi => ("pi", vec!["--print"]),
    };
    if opts.read_only {
        args.extend(["--sandbox", "read-only"]);
    }
    if let Some(model) = &opts.model {
        if model.is_empty() || model.starts_with('-') {
            return Err(io::Error::new(
                io::ErrorKind::InvalidInput,
                "--model must be a nonempty model identifier",
            ));
        }
        args.extend(["--model", model]);
    }
    if matches!(opts.client, Client::Codex) {
        args.push("-");
    }
    if !opts.run {
        let mut out = io::stdout().lock();
        writeln!(out, "Working directory: {:?}", opts.cwd)?;
        writeln!(out, "Program: {program}")?;
        writeln!(out, "Arguments: {args:?}")?;
        writeln!(out, "Task: standard input (not read in plan mode)")?;
        writeln!(
            out,
            "Add --run to dispatch; client settings and permissions remain in effect."
        )?;
        return Ok(true);
    }
    if io::stdin().is_terminal() {
        return Err(io::Error::new(
            io::ErrorKind::InvalidInput,
            "pipe the task on standard input when using --run",
        ));
    }
    let status = Command::new(program)
        .args(args)
        .current_dir(opts.cwd)
        .stdin(Stdio::inherit())
        .stdout(Stdio::inherit())
        .stderr(Stdio::inherit())
        .status()?;
    Ok(status.success())
}
