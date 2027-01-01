//! Explicit headless 1Password access. This identity is separate from
//! personal logins, OAuth and SSH. Only the selected vault can use it.
use super::{Selection, error, machine, probe};
use clap::Subcommand;
use serde_json::Value;
use std::{
    env, io,
    os::unix::fs::MetadataExt,
    path::PathBuf,
    process::Command,
    time::{SystemTime, UNIX_EPOCH},
};

#[derive(Subcommand)]
pub(super) enum MachineAction {
    /// Check protected storage with a disposable fixture before creating a service account
    Preflight,
    /// Read a newly issued read-only token from a pipe into the OS credential store
    Enroll {
        /// Match the provider expiry. Zero means the owner selected no scheduled expiration
        #[arg(long,value_parser=clap::value_parser!(u32).range(0..=3650))]
        days: u32,
    },
    /// Show local enrollment and expected expiry without reading a credential
    Status,
    /// Verify the one approved vault without retrieving any item values
    Verify,
}

fn now() -> io::Result<u64> {
    Ok(SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map_err(|_| error("System clock error"))?
        .as_secs())
}

fn remaining() -> io::Result<Option<u64>> {
    let t = now()?;
    Ok(machine::expires_at()?.map(|expires| expires.saturating_sub(t)))
}

pub(super) fn hint() -> String {
    if machine::enrolled().ok() != Some(true) {
        return "Review setup auth machine preflight before enrollment".into();
    }
    match remaining() {
        Ok(Some(0)) => "Expired. Review the service account.".into(),
        Ok(Some(t)) if t <= 14 * 86400 => {
            format!("Renew soon · {} days remaining", t.div_ceil(86400))
        }
        _ => "setup auth machine verify".into(),
    }
}

fn vault(s: &Selection) -> io::Result<&str> {
    let name = s.machine_vault.as_deref().ok_or_else(|| {
        error("Select a dedicated machine_vault in the private integrations manifest")
    })?;
    if name.is_empty()
        || name.trim() != name
        || name.len() > 128
        || !name
            .bytes()
            .all(|b| b.is_ascii_alphanumeric() || b" ._-".contains(&b))
        || matches!(
            name.to_ascii_lowercase().as_str(),
            "personal" | "private" | "shared" | "employee"
        )
    {
        return Err(error("Expected a dedicated vault name"));
    }
    Ok(name)
}

pub(super) fn uses_machine(s: &Selection, reference: &str) -> bool {
    s.machine_vault.as_deref().is_some_and(|name| {
        reference
            .strip_prefix("op://")
            .and_then(|s| s.split_once('/'))
            .is_some_and(|(v, _)| v == name)
    })
}

pub(super) fn validate(s: &Selection) -> io::Result<()> {
    if s.machine_vault.is_none() {
        return Ok(());
    }
    let name = vault(s)?;
    let mut matched = false;
    for reference in s.references.values() {
        let selected = reference
            .strip_prefix("op://")
            .and_then(|r| r.split_once('/'))
            .map(|(v, _)| v)
            .ok_or_else(|| error("Invalid vault reference"))?;
        if selected == name {
            matched = true;
        } else if selected.trim().eq_ignore_ascii_case(name) {
            return Err(error(
                "Use the exact machine_vault spelling in every reference",
            ));
        }
    }
    if !matched {
        return Err(error(
            "No reference matches machine_vault. Check the exact vault name.",
        ));
    }
    Ok(())
}

struct ManagedTools {
    op: PathBuf,
    bin: PathBuf,
}

fn managed_tools() -> io::Result<ManagedTools> {
    // A project-local executable must never receive the machine credential.
    let root = env::var_os("XDG_STATE_HOME")
        .map(PathBuf::from)
        .filter(|p| p.is_absolute())
        .or_else(|| super::home_path(".local/state"))
        .ok_or_else(|| error("No home state directory"))?;
    // NixOS can install the profile under /etc/profiles/per-user without
    // creating ~/.nix-profile. Get both op and its sibling commands from
    // the same active generation, independently of the caller's PATH.
    let bin = root
        .join("home-manager/gcroots/current-home/home-path/bin")
        .canonicalize()
        .map_err(|_| error("Cannot locate the active Home Manager profile"))?;
    let meta = bin.metadata()?;
    if !bin.starts_with("/nix/store")
        || !meta.is_dir()
        || meta.uid() != 0
        || meta.mode() & 0o022 != 0
    {
        return Err(error("Expected a managed Home Manager profile"));
    }
    let op = bin
        .join("op")
        .canonicalize()
        .map_err(|_| error("The active Home Manager profile needs the 1Password CLI"))?;
    let inside = op
        .strip_prefix("/nix/store")
        .map_err(|_| error("Expected the managed 1Password CLI"))?;
    let mut parts = inside.components();
    let package = parts
        .next()
        .and_then(|v| v.as_os_str().to_str())
        .unwrap_or("");
    let metadata = op.metadata()?;
    if !package
        .get(32..)
        .is_some_and(|p| p.starts_with("-1password-cli-"))
        || parts.as_path() != std::path::Path::new("bin/op")
        || !metadata.is_file()
        || metadata.uid() != 0
        || metadata.mode() & 0o022 != 0
    {
        return Err(error("Unrecognized 1Password CLI installation"));
    }
    Ok(ManagedTools { op, bin })
}

fn service_env() -> io::Result<Command> {
    if !machine::enrolled()? {
        return Err(error(
            "No machine credential enrolled. Use setup auth machine status",
        ));
    }
    if remaining()? == Some(0) {
        return Err(error(
            "The machine enrollment has expired. Review service account rotation.",
        ));
    }
    let tools = managed_tools()?;
    let token = machine::load()?.ok_or_else(|| error("Machine credential unavailable"))?;
    let mut cmd = Command::new(tools.op);
    let path = env::join_paths([
        tools.bin,
        PathBuf::from("/run/current-system/sw/bin"),
        PathBuf::from("/usr/bin"),
        PathBuf::from("/bin"),
    ])
    .map_err(|_| error("Invalid profile path"))?;
    cmd.env_clear()
        .env("PATH", path)
        .env("NO_COLOR", "1")
        .env("OP_SERVICE_ACCOUNT_TOKEN", token.expose());
    for k in ["HOME", "TMPDIR", "LANG", "LC_ALL", "USER", "LOGNAME"] {
        if let Some(v) = env::var_os(k).filter(|v| !v.as_encoded_bytes().starts_with(b"op://")) {
            cmd.env(k, v);
        }
    }
    Ok(cmd)
}

pub(super) fn check(s: &Selection) -> io::Result<()> {
    let expected = vault(s)?;
    let mut cmd = service_env()?;
    cmd.args(["vault", "list", "--format=json"]);
    let bytes = probe(cmd)
        .map_err(|_| error("Check machine enrollment, provider access and rate limits"))?;
    let v: Value =
        serde_json::from_slice(&bytes).map_err(|_| error("Unexpected vault response"))?;
    if !single_vault(&v, expected) {
        return Err(error(
            "The service account must see exactly the selected automation vault",
        ));
    }
    Ok(())
}

fn single_vault(v: &Value, expected: &str) -> bool {
    v.as_array()
        .is_some_and(|a| a.len() == 1 && a[0]["name"] == expected)
}

pub(super) fn run(action: MachineAction, s: &Selection) -> io::Result<bool> {
    match action {
        MachineAction::Status => {
            if !machine::enrolled()? {
                println!("No machine credential enrolled. Desktop sign-in remains independent.");
                return Ok(false);
            }
            let left = remaining()?;
            match left {
                None => println!("Machine credential enrolled · manual rotation"),
                Some(0) => println!("Enrollment expired. Review service account rotation."),
                Some(t) => println!(
                    "Enrolled · {} day(s) left{}",
                    t.div_ceil(86400),
                    if t <= 14 * 86400 {
                        " · renew soon"
                    } else {
                        ""
                    }
                ),
            }
            println!("Expiry is local metadata. Verify access with setup auth machine verify.");
            return Ok(left != Some(0));
        }
        MachineAction::Preflight => {
            managed_tools()?;
            machine::preflight()?;
            println!("Managed CLI and protected storage ready. No account was created.");
        }
        MachineAction::Enroll { days } => {
            vault(s)?;
            managed_tools()?;
            machine::enroll(days)?;
            println!("Machine credential saved. Verify the selected vault before use.");
        }
        MachineAction::Verify => {
            check(s)?;
            println!(
                "One matching vault visible. API fields and write permissions were not tested."
            );
        }
    }
    Ok(true)
}

pub(super) fn reference_command(s: &Selection, ref_uri: &str, var: &str) -> io::Result<Command> {
    if !uses_machine(s, ref_uri) {
        let mut c = super::vault_command();
        c.env(var, ref_uri).args(["run", "--"]);
        return Ok(c);
    }
    vault(s)?;
    let mut c = service_env()?;
    // The service credential must not reach the workload. Only pass the
    // one named reference. Never inherit ambient op:// references.
    c.env(var, ref_uri).args([
        "run",
        "--",
        "/usr/bin/env",
        "-u",
        "OP_SERVICE_ACCOUNT_TOKEN",
    ]);
    Ok(c)
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    #[test]
    fn require_a_single_exact_vault_match() {
        let vault = json!({"name":"Automation"});
        assert!(single_vault(&json!([vault]), "Automation"));
        for response in [
            json!([]),
            json!([vault, vault]),
            json!([{"name":"Private"}]),
            json!([{"name":"automation"}]),
            json!({"error":"offline"}),
        ] {
            assert!(!single_vault(&response, "Automation"));
        }
    }
}
