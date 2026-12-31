use serde_json::{Value, json};
use std::{fs, path::Path, process::Command};

fn fixture() -> Value {
    let empty = json!({
        "version":"1.2", "groups":["editor"], "files":[], "templates":[],
        "environment":[], "native":[], "integrations":[], "manual":[]
    });
    let mut shell = empty.clone();
    shell["groups"] = json!(["shell", "editor"]);
    shell["files"] = json!([".config/demo/editor.conf"]);
    shell["templates"] = json!([".config/setup/templates/demo.json"]);
    shell["environment"] = json!(["DEMO_COLOR"]);
    let mut manual = empty.clone();
    manual["integrations"] = json!(["launch menu"]);
    manual["manual"] = json!(["Sign in locally."]);
    let mut native = empty.clone();
    native["native"] = json!(["org.example.viewer"]);
    json!({
        "schemaVersion":1, "system":"aarch64-darwin",
        "packages":{"demo":shell,"reader":empty,"helper":manual,"viewer":native}
    })
}

fn settings(home: &Path) -> Command {
    let mut cmd = Command::new(env!("CARGO_BIN_EXE_setup"));
    cmd.current_dir(home)
        .env_clear()
        .env("HOME", home)
        .args(["tools", "--settings"]);
    cmd
}

fn report(cmd: &mut Command) -> Value {
    let result = cmd.arg("--json").output().unwrap();
    assert!(result.status.success(), "{result:?}");
    assert!(result.stderr.is_empty());
    serde_json::from_slice(&result.stdout).unwrap()
}

#[test]
fn reads_declarations_without_opening_files_or_expanding_env() {
    let home = tempfile::tempdir().unwrap();
    let dir = home.path().join(".config/setup");
    fs::create_dir_all(&dir).unwrap();
    let manifest = fixture();
    let file = dir.join("package-settings.json");
    fs::write(&file, manifest.to_string()).unwrap();
    let target = home.path().join(".config/demo/editor.conf");
    fs::create_dir(target.parent().unwrap()).unwrap();
    fs::write(&target, "synthetic-local-value").unwrap();
    let value = report(settings(home.path()).env("DEMO_COLOR", "synthetic-env-value"));
    assert_eq!(value["schemaVersion"], 1);
    assert_eq!(value["system"], "aarch64-darwin");
    assert_eq!(value["packages"], manifest["packages"]);
    assert_eq!(value["summary"], json!({"total":4, "withoutBindings":2}));

    let output = settings(home.path())
        .env("DEMO_COLOR", "synthetic-env-value")
        .output()
        .unwrap();
    assert!(output.status.success());
    assert!(output.stderr.is_empty());
    let text = String::from_utf8(output.stdout).unwrap();
    assert!(text.contains("4 matched · 2 without a recorded settings binding"));
    for expected in [
        "files: .config/demo/editor.conf",
        "templates: .config/setup/templates/demo.json",
        "environment: DEMO_COLOR",
        "native: org.example.viewer",
        "integrations: launch menu",
        "manual: Sign in locally.",
    ] {
        assert!(text.contains(expected), "{text}");
    }
    assert!(!text.contains("synthetic-"));
    assert_eq!(
        fs::read_to_string(&target).unwrap(),
        "synthetic-local-value"
    );
    assert_eq!(fs::read_to_string(&file).unwrap(), manifest.to_string());
    assert_eq!(fs::read_dir(&dir).unwrap().count(), 1);
}

#[test]
fn filters_evidence_group_and_explicit_manifest() {
    let home = tempfile::tempdir().unwrap();
    let xdg = home.path().join("other config");
    fs::create_dir_all(xdg.join("setup")).unwrap();
    let file = xdg.join("setup/package-settings.json");
    fs::write(&file, fixture().to_string()).unwrap();
    let result = report(settings(home.path()).env("XDG_CONFIG_HOME", &xdg).args([
        "--group",
        "SHELL",
        "EDITOR.CONF demo_COLOR",
    ]));
    assert_eq!(result["summary"], json!({"total":1, "withoutBindings":0}));
    assert_eq!(
        result["packages"]["demo"]["groups"],
        json!(["shell", "editor"])
    );
    let explicit = file.to_str().unwrap();
    let selected = report(settings(home.path()).args(["--from", explicit, "signin"]));
    assert_eq!(selected["packages"], json!({}));
    assert_eq!(selected["summary"], json!({"total":0, "withoutBindings":0}));
    let selected = report(settings(home.path()).args(["--from", explicit, "LAUNCH locally"]));
    assert_eq!(selected["summary"], json!({"total":1, "withoutBindings":1}));
    assert_eq!(
        selected["packages"]["helper"],
        fixture()["packages"]["helper"]
    );
    for bad in [
        ["--group", "nonexistent"],
        ["--group", "shell\n"],
        ["--group", "\u{1b}"],
    ] {
        let out = settings(home.path())
            .args(["--from", explicit])
            .args(bad)
            .output()
            .unwrap();
        assert_eq!(out.status.code(), Some(3));
        assert!(out.stdout.is_empty());
    }
    for other in ["--groups", "--versions", "--commands", "--docs"] {
        assert_eq!(
            settings(home.path())
                .arg(other)
                .output()
                .unwrap()
                .status
                .code(),
            Some(2)
        );
    }
}

#[test]
fn refuses_malformed_oversized_and_private_values_before_any_output() {
    let home = tempfile::tempdir().unwrap();
    let file = home.path().join("example.json");
    let check = || {
        let output = settings(home.path())
            .arg("--from")
            .arg(&file)
            .args(["demo", "--json"])
            .output()
            .unwrap();
        assert_eq!(output.status.code(), Some(3));
        assert!(output.stdout.is_empty());
        assert!(!String::from_utf8_lossy(&output.stderr).contains("hidden-demo"));
    };
    check();
    let source = fixture().to_string();
    for bad in [
        "{hidden-demo".into(),
        source.replace("\"schemaVersion\":1", "\"schemaVersion\":2"),
        source.replace(
            "\"schemaVersion\":1",
            "\"schemaVersion\":1,\"schemaVersion\":1",
        ),
        source.replace("viewer\"", "hidden-demo\\u001b\""),
        source.replace("\"system\":", "\"extraneous\":\"hidden-demo\",\"system\":"),
        source.replace("\"reader\":{", "\"reader\":{\"settings\":\"hidden-demo\","),
        source.replace(
            "\"environment\":[]",
            "\"environment\":{\"X\":\"hidden-demo\"}",
        ),
        source.replace("DEMO_COLOR", "DEMO_COLOR=hidden-demo"),
        source.replace(".config/demo/editor.conf", "/private/hidden-demo"),
        source.replace(".config/demo/editor.conf", "../hidden-demo"),
        source.replace("Sign in locally.", "hidden-demo\\nnext"),
        " ".repeat(8 * 1024 * 1024 + 1),
    ] {
        fs::write(&file, bad).unwrap();
        check();
    }
}
