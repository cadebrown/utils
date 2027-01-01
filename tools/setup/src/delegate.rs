use clap::{Args, ValueEnum};
use std::{
    io::{self, IsTerminal, Read, Write},
    path::PathBuf,
    process::{Command, Stdio},
};

#[derive(Clone, Copy, Debug, ValueEnum)]
enum Client {
    Codex,
    Claude,
    #[value(name = "opencode")]
    OpenCode,
    Pi,
    Gemini,
    /// Legacy Grok Build agent (cursor-agent)
    Cursor,
    Kimi,
    Copilot,
    Antigravity,
    Devin,
    /// Grok Build terminal (grok)
    Grok,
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
        Client::OpenCode => ("opencode", vec!["run", "--format", "json"]),
        Client::Pi => ("pi", vec!["--print"]),
        Client::Gemini => ("gemini", vec![]),
        Client::Cursor => ("cursor-agent", vec!["--print"]),
        Client::Kimi => ("kimi", vec!["--prompt", "--stdin"]),
        Client::Copilot => ("copilot", vec![]),
        Client::Antigravity => (
            "agy",
            vec![
                "--input-format",
                "stream-json",
                "--output-format",
                "stream-json",
                "--print=",
            ],
        ),
        Client::Devin => ("devin", vec!["--print"]),
        Client::Grok => ("grok", vec![]),
    };
    if opts.read_only {
        args.extend(["--sandbox", "read-only"]);
    }
    // Keep the default portable. Only the exact, opt-in session value adds
    // client-specific flags, and the dry run always shows the resulting argv.
    if std::env::var("SETUP_DELEGATE_AUTONOMOUS").as_deref() == Ok("1") {
        match opts.client {
            Client::Gemini => args.push("--approval-mode=yolo"),
            Client::OpenCode => args.push("--auto"),
            Client::Antigravity => args.extend(["--effort", "high"]),
            _ => {}
        }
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
    if matches!(opts.client, Client::Devin | Client::Grok) {
        args.extend(["--prompt-file", "<private temporary file>"]);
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
    if matches!(opts.client, Client::Devin | Client::Grok) {
        let directory = tempfile::tempdir()?;
        #[cfg(unix)]
        {
            use std::os::unix::fs::PermissionsExt;
            std::fs::set_permissions(directory.path(), std::fs::Permissions::from_mode(0o700))?;
        }
        let mut task_file = tempfile::NamedTempFile::new_in(directory.path())?;
        io::copy(&mut io::stdin().lock(), &mut task_file)?;
        task_file.flush()?;
        args.pop();
        let status = Command::new(program)
            .args(args)
            .arg(task_file.path())
            .current_dir(opts.cwd)
            .stdin(Stdio::null())
            .stdout(Stdio::inherit())
            .stderr(Stdio::inherit())
            .status()?;
        return Ok(status.success());
    }
    if matches!(opts.client, Client::Antigravity) {
        let mut task = String::new();
        io::stdin().read_to_string(&mut task)?;
        let mut child = Command::new(program)
            .args(args)
            .current_dir(opts.cwd)
            .stdin(Stdio::piped())
            .stdout(Stdio::inherit())
            .stderr(Stdio::inherit())
            .spawn()?;
        let mut input = child.stdin.take().expect("piped child stdin");
        let result = serde_json::to_writer(
            &mut input,
            &serde_json::json!({
                "event": "user", "message": {"role": "user", "content": task}
            }),
        )
        .map_err(io::Error::other)
        .and_then(|_| writeln!(input));
        drop(input);
        if let Err(error) = result {
            let _ = child.kill();
            let _ = child.wait();
            return Err(error);
        }
        return Ok(child.wait()?.success());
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
