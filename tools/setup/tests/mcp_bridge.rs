#![cfg(unix)]
use serde_json::{Value, json};
use std::{fs, os::unix::fs::PermissionsExt, path::Path, process::Command};

fn tool(bin: &Path, name: &str, body: &str) {
    let file = bin.join(name);
    fs::write(&file, format!("#!/bin/sh\n{body}\n")).unwrap();
    fs::set_permissions(&file, fs::Permissions::from_mode(0o755)).unwrap();
}

fn header(home: &Path, bin: &Path, provider: &str) -> (i32, String) {
    let out = Command::new(env!("CARGO_BIN_EXE_setup"))
        .env_clear()
        .env("HOME", home)
        .env("GH_TOKEN", "synthetic-project-override")
        .env("PATH", bin)
        .args(["agents", "mcp-header", provider])
        .output()
        .unwrap();
    assert!(!String::from_utf8_lossy(&out.stderr).contains("synthetic-"));
    (
        out.status.code().unwrap(),
        String::from_utf8(out.stdout).unwrap(),
    )
}

#[test]
fn headers_come_from_each_providers_own_cli() {
    let tmp = tempfile::tempdir().unwrap();
    let (home, bin) = (tmp.path().join("home"), tmp.path().join("bin"));
    fs::create_dir_all(&home).unwrap();
    fs::create_dir(&bin).unwrap();
    fs::create_dir_all(home.join(".config/gcloud")).unwrap();
    fs::write(
        home.join(".config/gcloud/application_default_credentials.json"),
        r#"{"quota_project_id":"different-project"}"#,
    )
    .unwrap();
    tool(
        &bin,
        "gh",
        r#"test "$PWD" = / && test -z "$GH_TOKEN$GITHUB_TOKEN" || exit 1
echo synthetic-github-credential"#,
    );
    tool(&bin, "hf", "echo synthetic-hub-credential");
    tool(
        &bin,
        "gcloud",
        r#"case "$*" in
  "auth print-access-token") echo synthetic-cloud-credential ;;
  "config get-value project") echo sample-project ;;
  *) exit 1 ;;
esac"#,
    );
    let parse = |p: &str| -> Value { serde_json::from_str(&header(&home, &bin, p).1).unwrap() };
    assert_eq!(
        parse("github"),
        json!({"Authorization": "Bearer synthetic-github-credential"})
    );
    assert_eq!(
        parse("huggingface"),
        json!({"Authorization": "Bearer synthetic-hub-credential"})
    );
    assert_eq!(
        parse("google-cloud"),
        json!({"Authorization": "Bearer synthetic-cloud-credential"})
    );
}

#[test]
fn signed_out_or_malformed_output_prints_nothing() {
    let tmp = tempfile::tempdir().unwrap();
    let (home, bin) = (tmp.path().join("home"), tmp.path().join("bin"));
    fs::create_dir_all(&home).unwrap();
    fs::create_dir(&bin).unwrap();
    tool(&bin, "gh", "exit 1");
    tool(&bin, "hf", "echo 'two words here and more than sixteen'");
    for provider in ["github", "huggingface", "google-cloud", "google-workspace"] {
        let (code, stdout) = header(&home, &bin, provider);
        assert_eq!(code, 3, "{provider}");
        assert!(stdout.is_empty(), "{provider}");
    }
}

#[test]
fn workspace_token_is_read_until_it_nears_expiry_then_renewed() {
    let tmp = tempfile::tempdir().unwrap();
    let (home, bin) = (tmp.path().join("home"), tmp.path().join("bin"));
    fs::create_dir(&bin).unwrap();
    let dir = if cfg!(target_os = "macos") {
        home.join("Library/Application Support/gwscli")
    } else {
        home.join(".config/gwscli")
    };
    fs::create_dir_all(&dir).unwrap();
    let write = |token: &str, expiry: &str| {
        fs::write(
            dir.join("token.json"),
            json!({"token": {"access_token": token, "expiry": expiry}}).to_string(),
        )
        .unwrap();
    };
    write("synthetic-fresh-workspace-token", "2999-01-01T00:00:00Z");
    tool(&bin, "gwscli", "exit 9");
    let (code, out) = header(&home, &bin, "google-workspace");
    assert_eq!(code, 0);
    assert!(out.contains("synthetic-fresh-workspace-token"));
    // An old expiry makes the bridge call gwscli, which rewrites the file.
    write("synthetic-stale-workspace-token", "2001-01-01T00:00:00Z");
    let renewed = json!({"token": {"access_token": "synthetic-renewed-workspace", "expiry": "2999-01-01T00:00:00Z"}});
    tool(
        &bin,
        "gwscli",
        &format!(
            "printf '%s' '{renewed}' > '{}'",
            dir.join("token.json").display()
        ),
    );
    let (code, out) = header(&home, &bin, "google-workspace");
    assert_eq!(code, 0);
    assert!(out.contains("synthetic-renewed-workspace"));
    // A failed renewal never returns the stale token.
    write("synthetic-stale-workspace-token", "2001-01-01T00:00:00Z");
    tool(&bin, "gwscli", "exit 1");
    assert_eq!(header(&home, &bin, "google-workspace").0, 3);
}

#[test]
fn proxy_rejects_unknown_servers_before_any_request() {
    let out = Command::new(env!("CARGO_BIN_EXE_setup"))
        .env_clear()
        .args(["agents", "mcp-proxy", "cloudflare"])
        .output()
        .unwrap();
    assert_eq!(out.status.code(), Some(3));
    assert!(out.stdout.is_empty());
}
