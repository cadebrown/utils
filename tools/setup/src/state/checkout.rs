//! Opt-in local Git evidence. Never ask Git to inspect working file contents.
use serde::Serialize;
use std::{
    env, fs,
    io::{self, Write},
    path::Path,
    process::{Command, Output, Stdio},
};

#[derive(Debug, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct Checkout {
    head: String,
    matches_inventory: Option<bool>,
    staged_changes: Option<bool>,
    utils_pin: Option<String>,
    utils_head: Option<String>,
    utils_matches_pin: Option<bool>,
    utils_staged_changes: Option<bool>,
}

fn oid(value: &str) -> bool {
    matches!(value.len(), 40 | 64) && value.bytes().all(|b| b.is_ascii_hexdigit())
}

struct Git<'a> {
    executable: &'a Path,
    root: &'a Path,
}

impl Git<'_> {
    fn run(&self, args: &[&str]) -> Option<Output> {
        // An explicit gitdir also prevents a missing submodule from silently
        // resolving to the parent's HEAD. Git follows its own worktree files.
        let dir = self.root.join(".git");
        let meta = fs::symlink_metadata(&dir).ok()?;
        if !meta.is_dir() && !meta.is_file() {
            return None;
        }
        Command::new(self.executable)
            .current_dir("/")
            .env_clear()
            .env("GIT_DIR", dir)
            .env("GIT_WORK_TREE", self.root)
            .env("GIT_CONFIG_NOSYSTEM", "1")
            .env("GIT_CONFIG_GLOBAL", "/dev/null")
            .env("GIT_TERMINAL_PROMPT", "0")
            .env("GIT_ALLOW_PROTOCOL", "")
            .args([
                "--no-pager",
                "--no-lazy-fetch",
                "--no-optional-locks",
                "--no-replace-objects",
                "-c",
                "core.hooksPath=/dev/null",
                "-c",
                "core.fsmonitor=false",
            ])
            .args(args)
            .stdin(Stdio::null())
            .stderr(Stdio::null())
            .output()
            .ok()
    }

    fn text(&self, args: &[&str]) -> Option<String> {
        let out = self.run(args)?;
        out.status.success().then_some(())?;
        String::from_utf8(out.stdout).ok()
    }

    fn head(&self) -> Option<String> {
        let value = self.text(&["rev-parse", "--verify", "HEAD^{commit}"])?;
        oid(value.trim()).then(|| value.trim().to_owned())
    }

    fn pin(&self, head: &str) -> Option<String> {
        let entry = self.text(&["ls-tree", "--full-tree", "-z", head, "--", "utils"])?;
        let pin = entry
            .strip_prefix("160000 commit ")?
            .strip_suffix("\tutils\0")?;
        oid(pin).then(|| pin.to_owned())
    }

    fn staged(&self, head: &str) -> Option<bool> {
        // --cached compares index entries to tree entries without refreshing
        // the index or running clean filters on modified files.
        let out = self.run(&[
            "diff-index",
            "--cached",
            "--quiet",
            "--no-ext-diff",
            "--no-textconv",
            "--ignore-submodules=none",
            head,
            "--",
        ])?;
        match out.status.code()? {
            0 => Some(false),
            1 => Some(true),
            _ => None,
        }
    }
}

pub(super) fn inspect(path: &Path, revision: Option<&str>) -> io::Result<Checkout> {
    let root = path
        .canonicalize()
        .map_err(|_| io::Error::other("Cannot access checkout root"))?;
    let executable = env::split_paths(&env::var_os("PATH").unwrap_or_default())
        .filter(|p| p.is_absolute() && !p.starts_with(path))
        .filter_map(|p| p.canonicalize().ok())
        .filter(|p| !p.starts_with(&root))
        .filter_map(|p| p.join("git").canonicalize().ok())
        .find(|p| {
            p.is_file()
                && !p.starts_with(&root)
                && !(cfg!(target_os = "macos") && p == Path::new("/usr/bin/git"))
        })
        .ok_or_else(|| io::Error::other("No standalone Git outside the checkout on PATH"))?;
    let parent = Git {
        executable: &executable,
        root: &root,
    };
    let head = parent.head().ok_or_else(|| io::Error::other(
        "Cannot verify a local commit. Specify a checkout root and use Git with --no-lazy-fetch."
    ))?;
    let pin = parent.pin(&head);
    let child = Git {
        executable: &executable,
        root: &root.join("utils"),
    };
    let child_head = if pin.is_some() && child.root.symlink_metadata().is_ok_and(|m| m.is_dir()) {
        child.head()
    } else {
        None
    };
    Ok(Checkout {
        matches_inventory: revision
            .filter(|rev| oid(rev))
            .map(|rev| head.eq_ignore_ascii_case(rev)),
        staged_changes: parent.staged(&head),
        head,
        utils_matches_pin: pin.as_ref().zip(child_head.as_ref()).map(|(a, b)| a == b),
        utils_staged_changes: child_head.as_deref().and_then(|rev| child.staged(rev)),
        utils_pin: pin,
        utils_head: child_head,
    })
}

impl Checkout {
    pub fn print(&self) -> io::Result<()> {
        fn short(id: Option<&str>) -> &str {
            id.map(|v| &v[..12]).unwrap_or("unknown")
        }
        let compare = |v| match v {
            Some(true) => "matches",
            Some(false) => "differs",
            None => "unknown",
        };
        let staged = |v| match v {
            Some(true) => "yes",
            Some(false) => "no",
            None => "unknown",
        };
        let mut out = io::stdout().lock();
        writeln!(
            out,
            "CHECKOUT  {}  ·  inventory {}",
            &self.head[..12],
            compare(self.matches_inventory)
        )?;
        writeln!(
            out,
            "UTILS     pin {}  ·  HEAD {}  ·  {}",
            short(self.utils_pin.as_deref()),
            short(self.utils_head.as_deref()),
            compare(self.utils_matches_pin)
        )?;
        writeln!(
            out,
            "STAGED    setup {}  ·  utils {}  ·  unstaged and untracked files unchecked",
            staged(self.staged_changes),
            staged(self.utils_staged_changes)
        )
    }
}
