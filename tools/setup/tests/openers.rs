use std::{
    fs,
    os::unix::fs::PermissionsExt,
    path::Path,
    process::{Command, Output},
};
use tempfile::TempDir;

fn fixture() -> TempDir {
    let t = tempfile::tempdir().unwrap();
    fs::create_dir(t.path().join("bin")).unwrap();
    fs::create_dir_all(t.path().join("data/applications")).unwrap();
    fs::create_dir(t.path().join("handlers")).unwrap();
    fs::write(
        t.path().join("data/applications/code.desktop"),
        "[Desktop Entry]\n",
    )
    .unwrap();
    let swift = r##"#!/bin/sh
if [ "$3" = "set-handler" ]; then
   if [ "$5" = "$FAIL_TYPE" ]; then exit 1; fi
   key=$(printf %s "$5" | tr / _)
   printf '%s\n' "$4" > "$HANDLERS/$key"
   exit 0
fi
shift 3
for ext in "$@"; do
   case "$ext" in
      txt) id=public.plain-text ;;
      htm|html) id=public.html ;;
      rs) id=public.rust-source ;;
      ts) printf '%s\t%s\t%s\t\n' "$ext" public.mpeg-2-transport-stream no; continue ;;
      *) printf '%s\t%s\t%s\t\n' "$ext" unknown no; continue ;;
   esac
   if [ -f "$HANDLERS/$id" ]; then handler=$(cat "$HANDLERS/$id"); else handler=old.desktop; fi
   printf '%s\t%s\t%s\t%s\n' "$ext" "$id" yes "$handler"
done
"##;
    let p = t.path().join("bin/swift");
    fs::write(&p, swift).unwrap();
    fs::set_permissions(p, fs::Permissions::from_mode(0o755)).unwrap();
    t
}
fn run(t: &Path, action: &str, fail: &str) -> Output {
    let path = format!(
        "{}:{}",
        t.join("bin").display(),
        std::env::var("PATH").unwrap()
    );
    Command::new(env!("CARGO_BIN_EXE_setup"))
        .args([
            "openers",
            action,
            "--platform",
            "macos",
            "--json",
            "--state-dir",
        ])
        .arg(t.join("state"))
        .env("PATH", path)
        .env("XDG_DATA_HOME", t.join("data"))
        .env("XDG_DATA_DIRS", t.join("empty"))
        .env("HANDLERS", t.join("handlers"))
        .env("FAIL_TYPE", fail)
        .output()
        .unwrap()
}
#[test]
fn preview_apply_manual_change_and_guarded_rollback() {
    let t = fixture();
    let p = t.path();
    let preview = run(p, "diff", "");
    assert!(
        preview.status.success(),
        "{}",
        String::from_utf8_lossy(&preview.stderr)
    );
    let report: serde_json::Value = serde_json::from_slice(&preview.stdout).unwrap();
    let ts = report["items"]
        .as_array()
        .unwrap()
        .iter()
        .find(|i| i["suffix"] == "ts")
        .unwrap();
    assert_eq!(ts["detected"], "public.mpeg-2-transport-stream");
    assert!(ts["current"].is_null());
    for suffix in ["htm", "html"] {
        assert!(report["items"].as_array().unwrap().iter().any(|item| {
            item["suffix"] == suffix && item["status"] == "skip: web browser registration"
        }));
    }
    assert!(run(p, "apply", "").status.success());
    assert!(!p.join("handlers/public.html").exists());
    let receipt = p.join("state/receipt.json");
    assert_eq!(
        fs::metadata(&receipt).unwrap().permissions().mode() & 0o777,
        0o600
    );
    assert_eq!(
        fs::read_to_string(p.join("handlers/public.rust-source"))
            .unwrap()
            .trim(),
        "com.microsoft.VSCode"
    );
    fs::write(p.join("handlers/public.rust-source"), "manual.desktop\n").unwrap();
    assert!(!run(p, "apply", "").status.success());
    assert!(!run(p, "rollback", "").status.success());
    assert_eq!(
        fs::read_to_string(p.join("handlers/public.rust-source"))
            .unwrap()
            .trim(),
        "manual.desktop"
    );
    assert_eq!(
        fs::read_to_string(p.join("handlers/public.plain-text"))
            .unwrap()
            .trim(),
        "old.desktop"
    );
    assert!(receipt.exists());
    fs::write(p.join("handlers/public.rust-source"), "old.desktop\n").unwrap();
    assert!(run(p, "rollback", "").status.success());
    assert!(!receipt.exists());
}
#[test]
fn failed_apply_keeps_receipt_for_recovery() {
    let t = fixture();
    let p = t.path();
    assert!(!run(p, "apply", "public.rust-source").status.success());
    assert!(p.join("state/receipt.json").exists());
    assert!(run(p, "rollback", "").status.success());
    assert_eq!(
        fs::read_to_string(p.join("handlers/public.plain-text"))
            .unwrap()
            .trim(),
        "old.desktop"
    );
}

#[test]
fn linux_preserves_original_file_and_guards_manual_edits() {
    let t = tempfile::tempdir().unwrap();
    let root = t.path();
    fs::create_dir_all(root.join("bin")).unwrap();
    fs::create_dir_all(root.join("data/applications")).unwrap();
    fs::create_dir_all(root.join("config")).unwrap();
    fs::write(
        root.join("data/applications/code.desktop"),
        "[Desktop Entry]\n",
    )
    .unwrap();
    let mock = r##"#!/bin/sh
if [ "$1:$2" = query:filetype ]; then
 case "$3" in *.txt) echo text/plain;; *.rs) echo text/rust;; *.ts) echo video/mp2t;; *) echo application/octet-stream;; esac
elif [ "$1:$2" = query:default ]; then
 result=$(awk -F= -v key="$3" '$1 == key {split($2,a,";"); print a[1]; exit}' "$XDG_CONFIG_HOME/mimeapps.list")
 echo "${result:-inherited.desktop}"
else exit 2; fi
"##;
    let bin = root.join("bin/xdg-mime");
    fs::write(&bin, mock).unwrap();
    fs::set_permissions(bin, fs::Permissions::from_mode(0o755)).unwrap();
    let config = root.join("config/mimeapps.list");
    let original = "[Default Applications]\ntext/plain=old.desktop;fallback.desktop;\n\n[Added Associations]\ntext/plain=other.desktop;\n";
    fs::write(&config, original).unwrap();
    let run = |action: &str| {
        Command::new(env!("CARGO_BIN_EXE_setup"))
            .args(["openers", action, "--platform", "linux", "--state-dir"])
            .arg(root.join("state"))
            .env(
                "PATH",
                format!(
                    "{}:{}",
                    root.join("bin").display(),
                    std::env::var("PATH").unwrap()
                ),
            )
            .env("XDG_CONFIG_HOME", root.join("config"))
            .env("XDG_DATA_HOME", root.join("data"))
            .env("XDG_DATA_DIRS", root.join("empty"))
            .output()
            .unwrap()
    };
    let out = run("apply");
    assert!(
        out.status.success(),
        "{}",
        String::from_utf8_lossy(&out.stderr)
    );
    let applied = fs::read_to_string(&config).unwrap();
    assert!(applied.contains("text/plain=code.desktop;old.desktop;fallback.desktop;"));
    assert!(applied.contains("text/rust=code.desktop;"));
    fs::write(&config, format!("{applied}# manual\n")).unwrap();
    let out = run("rollback");
    assert!(!out.status.success());
    assert!(fs::read_to_string(&config).unwrap().contains("# manual"));
    fs::write(&config, applied).unwrap();
    let out = run("rollback");
    assert!(
        out.status.success(),
        "{}",
        String::from_utf8_lossy(&out.stderr)
    );
    assert_eq!(fs::read_to_string(config).unwrap(), original);
}

// Runs the real shared-mime-info and xdg-mime stack in an isolated XDG home.
// Linux CI must provide xdg-utils and shared-mime-info.
#[cfg(target_os = "linux")]
#[test]
fn real_linux_xdg_roundtrip_in_disposable_home() {
    let t = tempfile::tempdir().unwrap();
    let root = t.path();
    fs::create_dir_all(root.join("config")).unwrap();
    fs::create_dir_all(root.join("data/applications")).unwrap();
    // xdg-mime ignores a desktop file if its Exec target is unavailable.
    // A sandboxed Nix build does not populate /bin/true.
    let editor = root.join("sample-editor");
    fs::write(&editor, "#!/bin/sh\nexit 1\n").unwrap();
    fs::set_permissions(&editor, fs::Permissions::from_mode(0o755)).unwrap();
    for app in ["old.desktop", "fallback.desktop", "code.desktop"] {
        fs::write(
            root.join("data/applications").join(app),
            format!(
                "[Desktop Entry]\nType=Application\nName={app}\nExec={} %f\nMimeType=text/plain;\n",
                editor.display()
            ),
        )
        .unwrap();
    }
    let config = root.join("config/mimeapps.list");
    let original = "[Default Applications]\ntext/plain=old.desktop;fallback.desktop;\n";
    fs::write(&config, original).unwrap();
    let run = |action: &str| {
        Command::new(env!("CARGO_BIN_EXE_setup"))
            .args(["openers", action, "--platform", "linux", "--state-dir"])
            .arg(root.join("state"))
            .env("HOME", root)
            .env("XDG_CONFIG_HOME", root.join("config"))
            .env("XDG_CONFIG_DIRS", root.join("empty-config"))
            .env("XDG_DATA_HOME", root.join("data"))
            .env(
                "XDG_DATA_DIRS",
                std::env::var("SETUP_TEST_XDG_DATA")
                    .unwrap_or_else(|_| "/usr/local/share:/usr/share".to_string()),
            )
            .env_remove("XDG_CURRENT_DESKTOP")
            .output()
            .unwrap()
    };
    let preview = run("diff");
    let rows = String::from_utf8_lossy(&preview.stdout);
    assert!(
        preview.status.success(),
        "{}",
        String::from_utf8_lossy(&preview.stderr)
    );
    let sample = rows.lines().find(|line| line.starts_with(".txt ")).unwrap();
    assert!(
        sample.contains("text/plain") && sample.contains("old.desktop -> code.desktop [ready]"),
        "unexpected initial XDG association: {sample}"
    );
    let result = run("apply");
    assert!(
        result.status.success(),
        "{}",
        String::from_utf8_lossy(&result.stderr)
    );
    assert!(
        fs::read_to_string(&config)
            .unwrap()
            .contains("text/plain=code.desktop;")
    );
    let result = run("rollback");
    assert!(
        result.status.success(),
        "{}",
        String::from_utf8_lossy(&result.stderr)
    );
    assert_eq!(fs::read_to_string(config).unwrap(), original);
}
