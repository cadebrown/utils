//! Explicit, reversible desktop associations for source and data files.
use clap::{Args, Subcommand, ValueEnum};
use serde::{Deserialize, Serialize};
use std::{
    collections::BTreeMap,
    env,
    fs::{self, OpenOptions},
    io::{self, Write},
    os::unix::fs::{OpenOptionsExt, PermissionsExt},
    path::PathBuf,
    process::Command,
};

#[derive(Args)]
pub struct Options {
    #[command(subcommand)]
    action: Action,
}
#[derive(Subcommand)]
enum Action {
    /// Inspect detected types and existing associations without changing them
    Diff(Common),
    /// Apply reviewed associations, saving their previous handlers
    Apply(Common),
    /// Restore unchanged associations from the receipt
    Rollback(Rollback),
}
#[derive(Args)]
struct Common {
    /// Installed desktop entry, for example code.desktop
    #[arg(long)]
    editor: Option<String>,
    #[command(flatten)]
    common: Flags,
}
#[derive(Args)]
struct Rollback {
    #[command(flatten)]
    common: Flags,
}
#[derive(Args)]
struct Flags {
    /// Print a machine-readable report
    #[arg(long)]
    json: bool,
    /// Override the receipt directory
    #[arg(long)]
    state_dir: Option<PathBuf>,
    /// Select the desktop association adapter
    #[arg(long, value_enum, default_value_t = Platform::native())]
    platform: Platform,
}
#[derive(Clone, Copy, ValueEnum)]
enum Platform {
    Linux,
    Macos,
}
impl Platform {
    fn native() -> Self {
        if cfg!(target_os = "macos") {
            Self::Macos
        } else {
            Self::Linux
        }
    }
}

// Each suffix is accepted only when the installed shared-mime-info database
// identifies it as one of these specific document types. In particular .ts
// may mean MPEG transport stream and is accepted only as TypeScript.
const SUFFIXES: &[(&str, &[&str])] = &[
    ("conf", &["text/plain"]),
    ("ini", &["text/plain"]),
    ("cfg", &["text/plain"]),
    ("log", &["text/plain"]),
    ("rst", &["text/x-rst"]),
    ("adoc", &["text/asciidoc"]),
    ("tex", &["text/x-tex"]),
    ("bib", &["text/x-bibtex"]),
    ("org", &["text/org"]),
    ("sql", &["text/x-sql"]),
    ("graphql", &["application/graphql"]),
    ("proto", &["text/x-protobuf"]),
    ("swift", &["text/x-swift"]),
    ("kt", &["text/x-kotlin"]),
    ("kts", &["text/x-kotlin"]),
    ("scala", &["text/x-scala"]),
    ("sc", &["text/x-scala"]),
    ("rb", &["application/x-ruby"]),
    ("erb", &["application/x-erb"]),
    ("php", &["application/x-php"]),
    ("pl", &["application/x-perl"]),
    ("pm", &["application/x-perl"]),
    ("lua", &["text/x-lua"]),
    ("r", &["text/x-r-source"]),
    ("jl", &["text/x-julia"]),
    ("hs", &["text/x-haskell"]),
    ("lhs", &["text/x-literate-haskell"]),
    ("clj", &["text/x-clojure"]),
    ("cljs", &["text/x-clojure"]),
    ("cljc", &["text/x-clojure"]),
    ("ex", &["text/x-elixir"]),
    ("exs", &["text/x-elixir"]),
    ("erl", &["text/x-erlang"]),
    ("hrl", &["text/x-erlang"]),
    ("elm", &["text/x-elm"]),
    ("dart", &["text/x-dart"]),
    ("zig", &["text/x-zig"]),
    ("nim", &["text/x-nim"]),
    ("nix", &["text/x-nix"]),
    ("lean", &["text/x-lean"]),
    ("mlir", &["text/x-mlir"]),
    ("td", &["text/x-tablegen"]),
    ("pdll", &["text/x-pdll"]),
    ("cu", &["text/x-cuda", "text/x-c++src"]),
    ("cuh", &["text/x-cuda", "text/x-c++hdr"]),
    ("typ", &["text/x-typst"]),
    ("qmd", &["text/markdown", "text/x-quarto"]),
    ("svg", &["image/svg+xml"]),
    ("mjs", &["text/javascript", "application/javascript"]),
    ("cjs", &["text/javascript", "application/javascript"]),
    ("mts", &["text/typescript"]),
    ("cts", &["text/typescript"]),
    ("kdl", &["text/x-kdl"]),
    ("ron", &["text/x-ron"]),
    ("luau", &["text/x-lua"]),
    ("nu", &["text/x-nushell"]),
    ("svelte", &["text/x-svelte"]),
    ("astro", &["text/x-astro"]),
    ("ll", &["text/x-llvm"]),
    ("bzl", &["text/x-starlark"]),
    ("fish", &["application/x-shellscript"]),
    ("bash", &["application/x-shellscript"]),
    ("zsh", &["application/x-shellscript"]),
    ("awk", &["application/x-awk"]),
    ("sed", &["application/x-sed"]),
    ("ps1", &["text/x-powershell"]),
    ("cxx", &["text/x-c++src"]),
    ("hh", &["text/x-c++hdr"]),
    ("hxx", &["text/x-c++hdr"]),
    ("m", &["text/x-objcsrc"]),
    ("mm", &["text/x-objc++src"]),
    ("cs", &["text/x-csharp"]),
    ("fs", &["text/x-fsharp"]),
    ("fsi", &["text/x-fsharp"]),
    ("fsx", &["text/x-fsharp"]),
    ("vb", &["text/x-vb"]),
    ("groovy", &["text/x-groovy"]),
    ("gradle", &["text/x-groovy"]),
    ("vue", &["text/x-vue"]),
    ("scss", &["text/x-scss"]),
    ("sass", &["text/x-sass"]),
    ("less", &["text/x-less"]),
    ("htm", &["text/html"]),
    ("xhtml", &["application/xhtml+xml"]),
    ("xsl", &["application/xml"]),
    ("xslt", &["application/xml"]),
    ("xsd", &["application/xml"]),
    ("dtd", &["application/xml-dtd"]),
    ("jsonl", &["application/x-ndjson"]),
    ("ndjson", &["application/x-ndjson"]),
    ("json5", &["application/json5"]),
    ("jsonc", &["application/json"]),
    ("properties", &["text/x-java-properties"]),
    ("service", &["text/plain"]),
    ("timer", &["text/plain"]),
    ("env", &["text/plain"]),
    ("patch", &["text/x-diff"]),
    ("diff", &["text/x-diff"]),
    ("cmake", &["text/x-cmake"]),
    ("make", &["text/x-makefile"]),
    ("mk", &["text/x-makefile"]),
    ("dockerfile", &["text/x-dockerfile"]),
    ("tf", &["text/x-terraform"]),
    ("hcl", &["text/x-hcl"]),
    ("lock", &["text/plain"]),
    ("tsv", &["text/tab-separated-values"]),
    ("psv", &["text/plain"]),
    ("v", &["text/x-verilog"]),
    ("sv", &["text/x-systemverilog"]),
    ("svh", &["text/x-systemverilog"]),
    ("vhd", &["text/x-vhdl"]),
    ("vhdl", &["text/x-vhdl"]),
    ("f", &["text/x-fortran"]),
    ("f90", &["text/x-fortran"]),
    ("f95", &["text/x-fortran"]),
    ("pas", &["text/x-pascal"]),
    ("ada", &["text/x-adasrc"]),
    ("adb", &["text/x-adasrc"]),
    ("ads", &["text/x-adasrc"]),
    ("lisp", &["text/x-common-lisp"]),
    ("el", &["text/x-emacs-lisp"]),
    ("scm", &["text/x-scheme"]),
    ("rkt", &["text/x-racket"]),
    ("ml", &["text/x-ocaml"]),
    ("mli", &["text/x-ocaml"]),
    ("sol", &["text/x-solidity"]),
    ("gd", &["text/x-gdscript"]),
    ("shader", &["text/plain"]),
    ("wgsl", &["text/x-wgsl"]),
    ("vert", &["text/x-glsl"]),
    ("frag", &["text/x-glsl"]),
    ("glsl", &["text/x-glsl"]),
    ("matlab", &["text/x-matlab"]),
    ("txt", &["text/plain"]),
    ("md", &["text/markdown", "text/x-markdown", "text/plain"]),
    ("csv", &["text/csv", "text/plain"]),
    ("json", &["application/json"]),
    ("yaml", &["application/yaml", "text/yaml", "text/x-yaml"]),
    ("yml", &["application/yaml", "text/yaml", "text/x-yaml"]),
    ("toml", &["application/toml", "text/x-toml"]),
    ("xml", &["application/xml", "text/xml"]),
    ("rs", &["text/rust", "text/x-rust"]),
    ("py", &["text/x-python", "application/x-python"]),
    (
        "js",
        &[
            "text/javascript",
            "application/javascript",
            "application/x-javascript",
        ],
    ),
    (
        "ts",
        &[
            "text/typescript",
            "application/typescript",
            "text/x-typescript",
        ],
    ),
    ("jsx", &["text/jsx"]),
    ("tsx", &["text/tsx"]),
    ("c", &["text/x-csrc"]),
    ("h", &["text/x-chdr"]),
    ("cc", &["text/x-c++src"]),
    ("cpp", &["text/x-c++src"]),
    ("hpp", &["text/x-c++hdr"]),
    ("go", &["text/x-go"]),
    ("java", &["text/x-java"]),
    ("css", &["text/css"]),
    ("html", &["text/html"]),
    ("sh", &["application/x-shellscript", "text/x-shellscript"]),
    (
        "ipynb",
        &["application/x-ipynb+json", "application/vnd.jupyter"],
    ),
];
#[derive(Serialize)]
struct Item {
    suffix: String,
    detected: String,
    proposed: String,
    current: Option<String>,
    status: String,
    shared_with: Vec<String>,
}
#[derive(Serialize)]
struct Report {
    schema_version: u8,
    platform: &'static str,
    items: Vec<Item>,
    note: &'static str,
}
#[derive(Serialize, Deserialize)]
struct Receipt {
    version: u8,
    platform: String,
    editor: String,
    entries: Vec<Entry>,
}
#[derive(Serialize, Deserialize)]
struct Entry {
    #[serde(default)]
    suffixes: Vec<String>,
    mime: String,
    previous: String,
}

fn cmd(args: &[&str]) -> io::Result<String> {
    let out = Command::new("xdg-mime").args(args).output()?;
    if !out.status.success() {
        return Err(io::Error::other(format!(
            "xdg-mime {} failed: {}",
            args.join(" "),
            String::from_utf8_lossy(&out.stderr).trim()
        )));
    }
    let s = String::from_utf8(out.stdout).map_err(io::Error::other)?;
    Ok(s.trim().to_string())
}
fn state_dir(flags: &Flags) -> io::Result<PathBuf> {
    if let Some(p) = &flags.state_dir {
        return Ok(p.clone());
    }
    if let Some(p) = env::var_os("XDG_STATE_HOME").filter(|p| !p.is_empty()) {
        return Ok(PathBuf::from(p).join("setup/openers"));
    }
    Ok(
        PathBuf::from(env::var_os("HOME").ok_or_else(|| io::Error::other("HOME is not set"))?)
            .join(".local/state/setup/openers"),
    )
}
fn validate_editor(editor: &str) -> io::Result<()> {
    if !editor.ends_with(".desktop")
        || editor.len() <= 8
        || !editor
            .bytes()
            .all(|c| c.is_ascii_alphanumeric() || b"._-".contains(&c))
    {
        return Err(io::Error::other("editor must be a desktop file ID"));
    }
    let mut dirs = vec![
        env::var_os("XDG_DATA_HOME")
            .map(PathBuf::from)
            .unwrap_or_else(|| {
                PathBuf::from(env::var_os("HOME").unwrap_or_default()).join(".local/share")
            }),
    ];
    dirs.extend(env::split_paths(
        &env::var_os("XDG_DATA_DIRS").unwrap_or_else(|| "/usr/local/share:/usr/share".into()),
    ));
    if !dirs
        .iter()
        .any(|d| d.join("applications").join(editor).is_file())
    {
        return Err(io::Error::other(format!(
            "desktop entry {editor} not found in XDG data directories"
        )));
    }
    Ok(())
}
struct Scratch(PathBuf);
impl Drop for Scratch {
    fn drop(&mut self) {
        let _ = fs::remove_dir_all(&self.0);
    }
}
fn scratch() -> io::Result<Scratch> {
    for n in 0..1000 {
        let p = env::temp_dir().join(format!("setup-openers-{}-{n}", std::process::id()));
        match fs::create_dir(&p) {
            Ok(()) => {
                fs::set_permissions(&p, fs::Permissions::from_mode(0o700))?;
                return Ok(Scratch(p));
            }
            Err(e) if e.kind() == io::ErrorKind::AlreadyExists => continue,
            Err(e) => return Err(e),
        }
    }
    Err(io::Error::other("cannot allocate temporary directory"))
}
fn inspect_linux(editor: &str) -> io::Result<Report> {
    validate_editor(editor)?;
    let tmp = scratch()?;
    let mut items = Vec::new();
    for (ext, allowed) in SUFFIXES {
        let p = tmp.0.join(format!("sample.{ext}"));
        // Empty files can resolve to inode/x-empty regardless of their suffix.
        fs::write(&p, b"example\n")?;
        let detected = cmd(&[
            "query",
            "filetype",
            p.to_str()
                .ok_or_else(|| io::Error::other("non-UTF-8 temporary path"))?,
        ])?;
        let (current, status) = if allowed.contains(&detected.as_str())
            || detected == format!("text/x-workstation-{ext}")
        {
            let value = cmd(&["query", "default", &detected])?;
            if value.is_empty() {
                (None, "skip: no restorable default")
            } else {
                (Some(value), "ready")
            }
        } else {
            (None, "skip: unrecognized or unsafe type")
        };
        items.push(Item {
            suffix: ext.to_string(),
            detected,
            proposed: editor.to_string(),
            current,
            status: status.into(),
            shared_with: vec![],
        });
    }
    for i in 0..items.len() {
        items[i].shared_with = items
            .iter()
            .enumerate()
            .filter(|(j, x)| *j != i && x.detected == items[i].detected && x.status == "ready")
            .map(|(_, x)| x.suffix.clone())
            .collect();
    }
    Ok(Report {
        schema_version: 1,
        platform: "linux",
        items,
        note: "Associations apply to the entire detected MIME type, including other suffixes not listed here. TypeScript takes precedence for .ts. Shared video registrations are skipped.",
    })
}
fn print_report<T: Serialize>(
    value: &T,
    json: bool,
    text: impl FnOnce() -> String,
) -> io::Result<()> {
    let mut out = io::stdout().lock();
    if json {
        serde_json::to_writer_pretty(&mut out, value)?;
        writeln!(out)
    } else {
        write!(out, "{}", text())
    }
}
fn report(report: &Report, json: bool) -> io::Result<()> {
    print_report(report, json, || {
        let mut s = String::new();
        for i in &report.items {
            s.push_str(&format!(
                ".{:8} {:30} {} -> {} [{}] shared: {}\n",
                i.suffix,
                i.detected,
                i.current.as_deref().unwrap_or("unknown"),
                i.proposed,
                i.status,
                if i.shared_with.is_empty() {
                    "other files of this type".into()
                } else {
                    i.shared_with.join(", ")
                }
            ));
        }
        s.push_str(report.note);
        s.push('\n');
        s
    })
}

fn editor(opts: &Common) -> &str {
    opts.editor
        .as_deref()
        .unwrap_or(match opts.common.platform {
            Platform::Linux => "code.desktop",
            Platform::Macos => "com.microsoft.VSCode",
        })
}
fn current_macos(entry: &Entry, editor: &str) -> io::Result<String> {
    if entry.suffixes.is_empty() {
        return Err(io::Error::other("receipt has no sample extensions"));
    }
    let samples: Vec<_> = entry.suffixes.iter().map(String::as_str).collect();
    let check = mac_samples(editor, &samples)?;
    let mut handlers = check.iter().filter_map(|i| i.current.as_ref());
    let first = handlers
        .next()
        .ok_or_else(|| io::Error::other("sample no longer has a handler"))?;
    if check
        .iter()
        .any(|i| i.detected != entry.mime || i.status != "ready")
        || handlers.any(|h| !first.eq_ignore_ascii_case(h))
    {
        return Err(io::Error::other(
            "the sampled type or handler changed; receipt retained",
        ));
    }
    Ok(first.to_owned())
}

fn set_macos(handler: &str, kind: &str) -> io::Result<()> {
    let script = include_str!("../../../editors/openers/SetHandler.swift");
    let out = Command::new("swift")
        .args(["-e", script, "set-handler", handler, kind])
        .output()?;
    if !out.status.success() {
        return Err(io::Error::other(format!(
            "macOS did not finish changing {kind}; receipt retained: {}",
            String::from_utf8_lossy(&out.stderr)
        )));
    }
    Ok(())
}
fn inspect(platform: Platform, editor: &str) -> io::Result<Report> {
    match platform {
        Platform::Linux => inspect_linux(editor),
        Platform::Macos => inspect_macos(editor),
    }
}
fn mac_samples(editor: &str, suffixes: &[&str]) -> io::Result<Vec<Item>> {
    if editor.is_empty()
        || !editor
            .bytes()
            .all(|c| c.is_ascii_alphanumeric() || b"._-".contains(&c))
    {
        return Err(io::Error::other("editor must be a bundle identifier"));
    }
    let script = include_str!("../../../editors/openers/Probe.swift");
    let mut command = Command::new("swift");
    command.args(["-e", script, editor]);
    for ext in suffixes {
        if !SUFFIXES.iter().any(|(known, _)| known == ext) {
            return Err(io::Error::other("unrecognized extension in receipt"));
        }
        command.arg(ext);
    }
    let out = command.output()?;
    if !out.status.success() {
        return Err(io::Error::other(format!(
            "macOS type detection failed: {}",
            String::from_utf8_lossy(&out.stderr)
        )));
    }
    let output = String::from_utf8(out.stdout).map_err(io::Error::other)?;
    let mut items = Vec::new();
    for line in output.lines() {
        let fields: Vec<_> = line.split('\t').collect();
        if fields.len() != 4
            || suffixes.get(items.len()) != Some(&fields[0])
            || !fields[1]
                .bytes()
                .all(|b| b.is_ascii_alphanumeric() || b"._-".contains(&b))
            || fields[3].chars().any(char::is_control)
        {
            return Err(io::Error::other("invalid macOS type detection output"));
        }
        let current = (!fields[3].is_empty()).then(|| fields[3].to_string());
        let status = if fields[2] != "yes" {
            "skip: unsafe type"
        } else if current.is_none() {
            "skip: no restorable handler"
        } else {
            "ready"
        };
        items.push(Item {
            suffix: fields[0].into(),
            detected: fields[1].into(),
            proposed: editor.into(),
            current,
            status: status.into(),
            shared_with: vec![],
        });
    }
    if items.len() != suffixes.len() {
        return Err(io::Error::other("incomplete macOS type detection"));
    }
    Ok(items)
}
fn inspect_macos(editor: &str) -> io::Result<Report> {
    let suffixes: Vec<_> = SUFFIXES.iter().map(|(ext, _)| *ext).collect();
    let mut items = mac_samples(editor, &suffixes)?;
    for i in 0..items.len() {
        // macOS can treat a public.html change as a default browser change.
        if items[i].detected == "public.html" {
            items[i].status = "skip: web browser registration".into();
            continue;
        }
        // One registration cannot restore two sample handlers.
        if items[i].status == "ready"
            && items.iter().any(|row| {
                row.detected == items[i].detected
                    && (row.current != items[i].current || row.status != "ready")
            })
        {
            items[i].status = "skip: shared type with inconsistent handlers".into();
        }
        items[i].shared_with = items
            .iter()
            .enumerate()
            .filter(|(j, x)| *j != i && x.detected == items[i].detected && x.status == "ready")
            .map(|(_, x)| x.suffix.clone())
            .collect();
    }
    Ok(Report {
        schema_version: 1,
        platform: "macos",
        items,
        note: "Associations apply to the entire detected type, including other suffixes not listed here. Rollback restores the sampled default as an explicit association for all roles. Individual role preferences and inheritance may change. TypeScript takes precedence for .ts. Shared video registrations are skipped.",
    })
}
fn receipt_path(flags: &Flags) -> io::Result<PathBuf> {
    Ok(state_dir(flags)?.join("receipt.json"))
}
#[derive(Serialize, Deserialize)]
struct LinuxReceipt {
    version: u8,
    platform: String,
    path: PathBuf,
    before: Option<String>,
    after: String,
    mode: u32,
    entries: Vec<Entry>,
    editor: String,
}
fn config_file() -> io::Result<PathBuf> {
    let dir = env::var_os("XDG_CONFIG_HOME")
        .filter(|s| !s.is_empty())
        .map(PathBuf::from)
        .unwrap_or_else(|| PathBuf::from(env::var_os("HOME").unwrap_or_default()).join(".config"));
    if !dir.is_dir() {
        return Err(io::Error::other("XDG config directory must already exist"));
    }
    Ok(dir.join("mimeapps.list"))
}
fn read_optional(path: &std::path::Path) -> io::Result<Option<String>> {
    match fs::symlink_metadata(path) {
        Ok(meta) if meta.file_type().is_file() => Ok(Some(fs::read_to_string(path)?)),
        Ok(_) => Err(io::Error::other(
            "mimeapps.list must be a regular file, not a symlink",
        )),
        Err(e) if e.kind() == io::ErrorKind::NotFound => Ok(None),
        Err(e) => Err(e),
    }
}
fn patch_defaults(before: &str, entries: &[Entry], editor: &str) -> io::Result<String> {
    use std::collections::BTreeSet;
    let wanted: BTreeSet<&str> = entries.iter().map(|e| e.mime.as_str()).collect();
    let mut seen = BTreeSet::new();
    let mut out = String::new();
    let mut in_group = false;
    let mut found = false;
    for line in before.split_inclusive('\n') {
        let content = line.trim_end_matches(['\r', '\n']);
        let trimmed = content.trim();
        if trimmed.starts_with('[') && trimmed.ends_with(']') {
            if in_group {
                for key in wanted.difference(&seen) {
                    out.push_str(&format!("{key}={editor};\n"));
                }
                in_group = false;
            }
            if trimmed == "[Default Applications]" {
                if found {
                    return Err(io::Error::other("duplicate Default Applications group"));
                }
                found = true;
                in_group = true;
            }
        }
        if in_group
            && !trimmed.starts_with('#')
            && let Some((key, existing)) = content.split_once('=')
        {
            let key = key.trim();
            if wanted.contains(key) {
                if !seen.insert(key) {
                    return Err(io::Error::other(format!("duplicate default for {key}")));
                }
                out.push_str(&format!("{key}={editor};"));
                for fallback in existing
                    .split(';')
                    .map(str::trim)
                    .filter(|s| !s.is_empty() && *s != editor)
                {
                    out.push_str(fallback);
                    out.push(';');
                }
                out.push('\n');
                continue;
            }
        }
        out.push_str(line);
        if !line.ends_with('\n') {
            out.push('\n');
        }
    }
    if !found {
        out.push_str("[Default Applications]\n");
        in_group = true;
    }
    if in_group {
        for key in wanted.difference(&seen) {
            out.push_str(&format!("{key}={editor};\n"));
        }
    }
    Ok(out)
}
fn private_dir(dir: &std::path::Path) -> io::Result<()> {
    if dir.is_symlink() {
        return Err(io::Error::other("receipt directory cannot be a symlink"));
    }
    if !dir.exists() {
        fs::create_dir_all(dir)?;
        fs::set_permissions(dir, fs::Permissions::from_mode(0o700))?;
    } else if !dir.is_dir() || fs::metadata(dir)?.permissions().mode() & 0o077 != 0 {
        return Err(io::Error::other(
            "receipt directory must be private (mode 0700)",
        ));
    }
    Ok(())
}
fn write_atomic(path: &std::path::Path, contents: &str, mode: u32) -> io::Result<()> {
    let dir = path
        .parent()
        .ok_or_else(|| io::Error::other("missing parent"))?;
    let mut temporary = None;
    for n in 0..1000 {
        let p = dir.join(format!(".setup-openers-{}-{n}", std::process::id()));
        match OpenOptions::new()
            .write(true)
            .create_new(true)
            .mode(mode)
            .open(&p)
        {
            Ok(mut f) => {
                f.set_permissions(fs::Permissions::from_mode(mode))?;
                if let Err(e) = f.write_all(contents.as_bytes()).and_then(|_| f.sync_all()) {
                    let _ = fs::remove_file(&p);
                    return Err(e);
                }
                temporary = Some(p);
                break;
            }
            Err(e) if e.kind() == io::ErrorKind::AlreadyExists => continue,
            Err(e) => return Err(e),
        }
    }
    let p = temporary.ok_or_else(|| io::Error::other("cannot create temporary config"))?;
    if let Err(e) = fs::rename(&p, path) {
        let _ = fs::remove_file(p);
        return Err(e);
    }
    Ok(())
}
fn apply_linux(opts: &Common) -> io::Result<bool> {
    let editor = editor(opts);
    let report_data = inspect_linux(editor)?;
    report(&report_data, opts.common.json)?;
    let mut values = BTreeMap::new();
    for item in report_data.items {
        if let Some(previous) = item.current
            && !previous.eq_ignore_ascii_case(editor)
        {
            values.insert(item.detected, previous);
        }
    }
    let entries: Vec<Entry> = values
        .into_iter()
        .map(|(mime, previous)| Entry {
            mime,
            previous,
            suffixes: vec![],
        })
        .collect();
    if entries.is_empty() {
        return Ok(true);
    }
    let path = config_file()?;
    let before = read_optional(&path)?;
    let mode = if before.is_some() {
        fs::metadata(&path)?.permissions().mode() & 0o777
    } else {
        0o600
    };
    let after = patch_defaults(before.as_deref().unwrap_or(""), &entries, editor)?;
    let receipt = LinuxReceipt {
        version: 1,
        platform: "linux".into(),
        path: path.clone(),
        before,
        after,
        mode,
        entries,
        editor: editor.into(),
    };
    let dir = state_dir(&opts.common)?;
    private_dir(&dir)?;
    let mut f = OpenOptions::new()
        .write(true)
        .create_new(true)
        .mode(0o600)
        .open(dir.join("receipt.json"))?;
    serde_json::to_writer_pretty(&mut f, &receipt)?;
    f.write_all(b"\n")?;
    f.sync_all()?;
    if read_optional(&path)? != receipt.before {
        return Err(io::Error::other(
            "mimeapps.list changed during apply; receipt retained",
        ));
    }
    write_atomic(&path, &receipt.after, mode)?;
    for entry in &receipt.entries {
        if cmd(&["query", "default", &entry.mime])? != editor {
            return Err(io::Error::other(format!(
                "{} did not resolve to requested handler; receipt retained",
                entry.mime
            )));
        }
    }
    Ok(true)
}
fn rollback_linux(opts: &Rollback) -> io::Result<bool> {
    let path = receipt_path(&opts.common)?;
    let receipt: LinuxReceipt = serde_json::from_slice(&fs::read(&path)?)?;
    if receipt.version != 1 || receipt.platform != "linux" || receipt.path != config_file()? {
        return Err(io::Error::other(
            "receipt does not match this Linux configuration",
        ));
    }
    let current = read_optional(&receipt.path)?;
    if current == receipt.before {
        fs::remove_file(path)?;
        return Ok(true);
    }
    if current.as_deref() != Some(receipt.after.as_str()) {
        return Err(io::Error::other(
            "mimeapps.list changed since apply; preserving manual changes and receipt",
        ));
    }
    match &receipt.before {
        Some(before) => write_atomic(&receipt.path, before, receipt.mode)?,
        None => fs::remove_file(&receipt.path)?,
    }
    // Verify the original effective defaults after restoring the exact file.
    for entry in &receipt.entries {
        if cmd(&["query", "default", &entry.mime])? != entry.previous {
            return Err(io::Error::other(format!(
                "{} no longer resolves to its previous handler; receipt retained",
                entry.mime
            )));
        }
    }
    fs::remove_file(path)?;
    if opts.common.json {
        println!("{{\"status\":\"restored\"}}");
    } else {
        println!("Restored the previous mimeapps.list");
    }
    Ok(true)
}
fn apply(opts: &Common) -> io::Result<bool> {
    if matches!(opts.common.platform, Platform::Linux) {
        return apply_linux(opts);
    }
    let editor = editor(opts);
    let report_data = inspect(opts.common.platform, editor)?;
    report(&report_data, opts.common.json)?;
    let mut entries = BTreeMap::new();
    for item in report_data.items {
        if item.status == "ready"
            && let Some(previous) = item.current
            && !previous.eq_ignore_ascii_case(editor)
        {
            entries
                .entry(item.detected.clone())
                .or_insert_with(|| Entry {
                    mime: item.detected,
                    previous,
                    suffixes: Vec::new(),
                })
                .suffixes
                .push(item.suffix);
        }
    }
    if entries.is_empty() {
        return Ok(true);
    }
    let receipt = Receipt {
        version: 1,
        platform: match opts.common.platform {
            Platform::Linux => "linux",
            Platform::Macos => "macos",
        }
        .into(),
        editor: editor.to_string(),
        entries: entries.into_values().collect(),
    };
    let dir = state_dir(&opts.common)?;
    private_dir(&dir)?;
    let mut f = OpenOptions::new()
        .write(true)
        .create_new(true)
        .mode(0o600)
        .open(dir.join("receipt.json"))?;
    serde_json::to_writer_pretty(&mut f, &receipt)?;
    f.write_all(b"\n")?;
    f.sync_all()?;
    for entry in &receipt.entries {
        // Recheck immediately before changing a setting observed during preview.
        if !current_macos(entry, &receipt.editor)?.eq_ignore_ascii_case(&entry.previous) {
            return Err(io::Error::other(format!(
                "{} changed during apply; receipt retained",
                entry.mime
            )));
        }
        set_macos(&receipt.editor, &entry.mime)?;
        if !current_macos(entry, &receipt.editor)?.eq_ignore_ascii_case(&receipt.editor) {
            return Err(io::Error::other(format!(
                "{} did not accept the requested handler; receipt retained",
                entry.mime
            )));
        }
    }
    Ok(true)
}
fn rollback(opts: &Rollback) -> io::Result<bool> {
    if matches!(opts.common.platform, Platform::Linux) {
        return rollback_linux(opts);
    }
    let path = receipt_path(&opts.common)?;
    let receipt: Receipt = serde_json::from_slice(&fs::read(&path)?)?;
    if receipt.version != 1
        || receipt.platform
            != match opts.common.platform {
                Platform::Linux => "linux",
                Platform::Macos => "macos",
            }
    {
        return Err(io::Error::other("unsupported receipt version"));
    }
    let mut results = Vec::new();
    let mut clean = true;
    for entry in &receipt.entries {
        let current = current_macos(entry, &receipt.editor)?;
        let status = if current == entry.previous {
            "already restored"
        } else if !current.eq_ignore_ascii_case(&receipt.editor) {
            clean = false;
            "preserved manual change"
        } else {
            set_macos(&entry.previous, &entry.mime)?;
            if !current_macos(entry, &receipt.editor)?.eq_ignore_ascii_case(&entry.previous) {
                return Err(io::Error::other(format!(
                    "{} restore was not accepted; receipt retained",
                    entry.mime
                )));
            }
            "restored"
        };
        results.push(serde_json::json!({"type":entry.mime,"current":current,"previous":entry.previous,"status":status}));
    }
    print_report(&results, opts.common.json, || {
        results
            .iter()
            .map(|v| {
                format!(
                    "{}: {}\n",
                    v["type"].as_str().unwrap(),
                    v["status"].as_str().unwrap()
                )
            })
            .collect()
    })?;
    if clean {
        fs::remove_file(path)?;
    }
    Ok(clean)
}
pub fn run(opts: Options) -> io::Result<bool> {
    match opts.action {
        Action::Diff(o) => {
            report(&inspect(o.common.platform, editor(&o))?, o.common.json)?;
            Ok(true)
        }
        Action::Apply(o) => apply(&o),
        Action::Rollback(o) => rollback(&o),
    }
}
