//! Local PR preparation. Never send a diff or contact a remote service.
use clap::Args;
use std::{collections::BTreeMap, fs, io, path::PathBuf, process::Command};

#[derive(Args)]
pub struct Review {
    /// Compare HEAD with the merge base of this revision
    #[arg(long, default_value = "origin/main")]
    base: String,
    #[arg(long, default_value = "HEAD")]
    head: String,
    /// Print the repository's PR template and a summary of changed areas
    #[arg(long, conflicts_with = "body")]
    draft: bool,
    /// Check a completed Markdown description
    #[arg(long)]
    body: Option<PathBuf>,
}

fn git(args: &[&str]) -> io::Result<Vec<u8>> {
    let output = Command::new("git").args(args).output()?;
    if !output.status.success() {
        return Err(io::Error::other(format!(
            "git {} failed. Check the revisions and fetch the base branch if needed.",
            args[0]
        )));
    }
    Ok(output.stdout)
}

fn revision(name: &str) -> io::Result<String> {
    let id = git(&[
        "rev-parse",
        "--verify",
        "--end-of-options",
        &format!("{name}^{{commit}}"),
    ])?;
    Ok(String::from_utf8_lossy(&id).trim().into())
}

fn area(file: &str) -> (&'static str, &'static str) {
    if file.starts_with("systems/hosts/") {
        return (
            "Host settings",
            "Check boot, storage, network access and recovery before any switch.",
        );
    }
    match file.split('/').next().unwrap_or_default() {
        "web" | "desktop" | "editors" | "shell" => (
            "Interface",
            "Check the actual workflow at two sizes and inspect a failure state.",
        ),
        "monitoring" => (
            "Monitoring",
            "Check missing and stale readings, units and device permissions.",
        ),
        "development" => (
            "Toolchains",
            "Check package provenance, executable collisions and examples on both platforms.",
        ),
        "git" => (
            "Git",
            "Check identity, ignore rules, conflict recovery and project hook ownership.",
        ),
        "media" => (
            "Media",
            "Verify application and CLI ownership, then render and inspect a sample.",
        ),
        "templates" => (
            "Templates",
            "Try a fresh consumer without local files from the author's environment.",
        ),
        "tools" | "crates" | "Cargo.toml" | "Cargo.lock" => (
            "CLI",
            "Check output, exit codes and the behavior with an empty user home.",
        ),
        "systems" | "nix" | "flake.nix" | "flake.lock" | "utils" | ".gitmodules" => (
            "Configuration",
            "Verify pins, input boundaries and a path back to the previous generation.",
        ),
        "agents" | "harnesses" | "integrations" | ".agents" | "AGENTS.md" => (
            "Agents",
            "Review tool scopes, credentials and preservation of local preferences.",
        ),
        "infra" | "remote" | "containers" => (
            "Operations",
            "Check access, persistent state and recovery after interruption.",
        ),
        "wiki" | "docs" | "README.md" | "book.toml" => (
            "Documentation",
            "Check links, screenshots and privacy of examples.",
        ),
        ".github" | "justfile" => (
            "Automation",
            "Review permissions, pinned dependencies and behavior on failed checks.",
        ),
        _ => (
            "Other capabilities",
            "Check compatibility and targeted examples.",
        ),
    }
}

fn visible(file: &str) -> bool {
    file.starts_with("web/src/")
        || file.starts_with("web/public/")
        || matches!(
            file,
            "tools/setup/src/display.rs"
                | "tools/setup/src/tui.rs"
                | "desktop/niri.kdl"
                | "desktop/guide.html"
                | "desktop/bindings.json"
                | "tools/setup/src/keys.rs"
                | "desktop/settings.luau"
                | "monitoring/btop.conf"
                | "shell/default.nix"
                | "editors/default.nix"
        )
}

const SECTIONS: [&str; 5] = [
    "Walkthrough",
    "Visual evidence",
    "Verification",
    "Risks and rollback",
    "Review request",
];

fn check_body(body: &str, visual: bool) -> Vec<String> {
    let mut problems = vec![];
    let mut parts = BTreeMap::<String, String>::new();
    let mut key = String::new();
    let mut comment = false;
    let mut fence = false;
    for line in body.lines() {
        let mut rest = line;
        let mut text = String::new();
        while !rest.is_empty() {
            let delimiter = if comment { "-->" } else { "<!--" };
            let (chunk, next) = rest.split_once(delimiter).unwrap_or((rest, ""));
            if !comment {
                text.push_str(chunk);
            }
            if rest.contains(delimiter) {
                comment = !comment;
            }
            rest = next;
        }
        let line = text.trim();
        if !fence && line == "<details>" {
            key = "expanded detail".into();
            continue;
        }
        if line.starts_with("```") {
            fence = !fence;
        }
        if !fence && let Some(heading) = line.strip_prefix("## ") {
            key = heading.trim().to_owned();
            continue;
        }
        if !line.is_empty() {
            let section = parts.entry(key.clone()).or_default();
            section.push_str(line);
            section.push('\n');
        }
    }
    let lead = parts
        .get("")
        .and_then(|s| s.lines().next())
        .unwrap_or_default();
    if !lead
        .strip_prefix("**TL;DR**")
        .is_some_and(|s| s.split_whitespace().count() >= 3)
    {
        problems.push("Lead with **TL;DR** and a short outcome.".into());
    }
    for name in SECTIONS {
        match parts.get(name) {
            Some(s) if s.split_whitespace().count() >= 3 && !s.contains("TODO") => (),
            _ => problems.push(format!("Complete the {name} section.")),
        }
    }
    if visual {
        let proof = parts
            .get("Visual evidence")
            .map(String::as_str)
            .unwrap_or("");
        let image = proof.split("![").skip(1).any(|s| {
            s.split_once("](").is_some_and(|(alt, url)| {
                !alt.trim().is_empty()
                    && url
                        .split_once(')')
                        .is_some_and(|(target, _)| !target.trim().is_empty())
            })
        });
        if !(image || proof.contains("```mermaid") || proof.starts_with("No visual change — ")) {
            problems.push("Show the interface with a captioned image or Mermaid diagram, or explain ‘No visual change — …’.".into());
        }
    }
    if comment || fence {
        problems.push("Close the Markdown comment or code fence.".into());
    }
    problems
}

pub fn run(args: Review) -> io::Result<bool> {
    let base = revision(&args.base)?;
    let head = revision(&args.head)?;
    let range = format!("{base}...{head}");
    let diff = git(&["diff", "--no-renames", "--name-only", "-z", &range, "--"])?;
    let mut areas = BTreeMap::new();
    let mut visual = false;
    let mut files = 0;
    for path in diff.split(|b| *b == 0).filter(|b| !b.is_empty()) {
        let name = String::from_utf8_lossy(path);
        *areas.entry(area(&name)).or_insert(0) += 1;
        visual |= visible(&name);
        files += 1;
    }
    if files == 0 {
        return Err(io::Error::other("No changes since the merge base."));
    }
    let mut report = String::new();
    if args.draft {
        let template = git(&["show", &format!("{head}:.github/pull_request_template.md")])?;
        report.push_str(&String::from_utf8_lossy(&template));
        report.push_str("\n<details>\n<summary>Changed areas and review guide</summary>\n\n");
    }
    report.push_str(&format!("## Change map\n\n{files} changed paths across {} areas at `{}`.\n\n| Area | Paths | Review focus |\n|---|---:|---|\n", areas.len(),&head[..10]));
    for ((name, focus), n) in areas {
        report.push_str(&format!("| {name} | {n} | {focus} |\n"));
    }
    if args.draft {
        report.push_str("\n</details>\n");
    }
    let mut problems = vec![];
    if let Some(file) = args.body {
        problems = check_body(&fs::read_to_string(file)?, visual);
        report.push_str("\n## Description checks\n\n");
        if problems.is_empty() {
            report.push_str("Required sections present. A reviewer still needs to verify the claims and evidence.\n");
        }
        for issue in &problems {
            report.push_str(&format!("- {issue}\n"));
        }
    }
    use std::io::Write;
    io::stdout().lock().write_all(report.as_bytes())?;
    Ok(problems.is_empty())
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn rejects_instructions_and_ignores_fake_headings() {
        assert_eq!(check_body("**TL;DR** <!-- explain the change -->\n<!--\n## Review request\nreview this example\n-->",false).len(),6);
    }
    #[test]
    fn requires_evidence_for_interfaces() {
        let mut body = String::from("**TL;DR** Inspect work before merging.\n");
        for section in SECTIONS {
            body.push_str(&format!("## {section}\nAn observed result.\n"));
        }
        assert!(check_body(&body, false).is_empty());
        assert_eq!(check_body(&body, true).len(), 1);
        assert!(
            check_body(
                &body.replace(
                    "## Visual evidence",
                    "## Visual evidence\n![Preview of the terminal](assets/example.png)"
                ),
                true
            )
            .is_empty()
        );
        assert!(
            check_body(
                &body.replace(
                    "## Visual evidence",
                    "## Visual evidence\nNo visual change — formatting only."
                ),
                true
            )
            .is_empty()
        );
    }
}
