use serde_json::{Value, json};
use std::{fs, process::Command};

fn run(home: &std::path::Path, args: &[&str]) -> std::process::Output {
    Command::new(env!("CARGO_BIN_EXE_setup"))
        .args(args)
        .env("HOME", home)
        .env_remove("XDG_CONFIG_HOME")
        .output()
        .unwrap()
}

#[test]
fn catalog_queries_and_errors() {
    let home = tempfile::tempdir().unwrap();
    let dir = home.path().join(".config/setup/environment");
    fs::create_dir_all(&dir).unwrap();
    let catalog = json!({"schemaVersion":1,"groups":{"native":{"description":"Native tools","packages":["compiler","other"],"external":["SDK"]}},"packages":{
        "compiler":{"version":"1","description":"Unicode 编译 compiler","commands":["cc++","shared"],"docs":["/store/doc"],"homepage":"https://example.org","skill":"/store/SKILL.md"},
        "other":{"version":"2","description":"cc++ and compiler helper","commands":["a-cc++","shared"],"docs":["/nix/store/uniquestorehash-doc"],"homepage":null,"skill":null}
    }});
    let file = dir.join("catalog.json");
    fs::write(&file, catalog.to_string()).unwrap();
    let output = run(
        home.path(),
        &[
            "tools",
            "--commands",
            "--group",
            "NATIVE",
            "编译 CC++",
            "--json",
        ],
    );
    assert!(output.status.success(), "{:?}", output);
    let value: Value = serde_json::from_slice(&output.stdout).unwrap();
    assert_eq!(
        value["commands"],
        json!([{"name":"cc++","packages":["compiler"]}])
    );
    let output = run(home.path(), &["tools", "--commands", "shared", "--json"]);
    let value: Value = serde_json::from_slice(&output.stdout).unwrap();
    assert_eq!(
        value["commands"][0]["packages"],
        json!(["compiler", "other"])
    );
    let output = run(home.path(), &["tools", "--commands", "cc++", "--json"]);
    let value: Value = serde_json::from_slice(&output.stdout).unwrap();
    assert_eq!(value["commands"][0]["name"], "cc++");
    let output = run(home.path(), &["tools", "--docs", "compiler", "--json"]);
    let value: Value = serde_json::from_slice(&output.stdout).unwrap();
    assert_eq!(value["docs"][0]["name"], "compiler");
    let output = run(
        home.path(),
        &["tools", "--docs", "uniquestorehash", "--json"],
    );
    let value: Value = serde_json::from_slice(&output.stdout).unwrap();
    assert_eq!(value["docs"], json!([]));
    let output = run(home.path(), &["tools", "--docs", "compiler"]);
    let text = String::from_utf8(output.stdout).unwrap();
    assert!(
        text.contains("/store/doc")
            && text.contains("/store/SKILL.md")
            && text.contains("https://example.org")
    );
    let output = run(home.path(), &["tools", "--groups", "cc++", "--json"]);
    let filtered: Value = serde_json::from_slice(&output.stdout).unwrap();
    assert_eq!(filtered["groups"][0]["name"], "native");
    let output = run(home.path(), &["tools", "--group", "native", "--json"]);
    let inventory: Value = serde_json::from_slice(&output.stdout).unwrap();
    assert_eq!(inventory["packages"].as_array().unwrap().len(), 2);
    assert_eq!(
        inventory["packages"][0]["commands"],
        json!(["cc++", "shared"])
    );
    assert_eq!(inventory["packages"][0]["groups"], json!(["native"]));
    assert_eq!(
        run(home.path(), &["tools", "--commands", "bad\u{1b}query"])
            .status
            .code(),
        Some(3)
    );
    assert_eq!(
        run(home.path(), &["tools", "--groups", "--commands"])
            .status
            .code(),
        Some(2)
    );
    let output = run(home.path(), &["tools", "--groups", "--json"]);
    let value: Value = serde_json::from_slice(&output.stdout).unwrap();
    assert_eq!(value["groups"][0]["count"], 2);
    assert_eq!(value["groups"][0]["external"], json!(["SDK"]));
    assert_eq!(
        run(home.path(), &["tools", "--group", "missing"])
            .status
            .code(),
        Some(3)
    );
    let explicit = file.to_str().unwrap();
    assert!(
        run(home.path(), &["tools", "--docs", "--from", explicit])
            .status
            .success()
    );
    #[cfg(unix)]
    {
        let link = dir.join("linked.json");
        std::os::unix::fs::symlink(&file, &link).unwrap();
        assert!(
            run(
                home.path(),
                &["tools", "--groups", "--from", link.to_str().unwrap()]
            )
            .status
            .success()
        );
    }
    fs::write(&file, "{bad").unwrap();
    assert_eq!(
        run(home.path(), &["tools", "--groups"]).status.code(),
        Some(3)
    );
    fs::write(
        &file,
        catalog.to_string().replace("Native tools", "\\u001b[2J"),
    )
    .unwrap();
    assert_eq!(
        run(home.path(), &["tools", "--groups"]).status.code(),
        Some(3)
    );
    fs::write(&file, vec![b' '; 8 * 1024 * 1024 + 1]).unwrap();
    assert_eq!(
        run(home.path(), &["tools", "--groups"]).status.code(),
        Some(3)
    );
}

#[test]
fn manuals_are_searchable_and_input_provenance_survives_export() {
    let home = tempfile::tempdir().unwrap();
    let dir = home.path().join(".config/setup/environment");
    fs::create_dir_all(&dir).unwrap();
    let data = json!({
        "schemaVersion":1,
        "groups":{"demo":{"description":"Sample","packages":["example"],"workflow":"Inspect a fixed file."}},
        "packages":{"example":{
            "version":"1","description":"Sample tool","commands":["ex"],
            "manualPages":["sample(1)","other(5)"],"docs":["/store/pkg/package.nix"],
            "hasInput":true,"inputKind":"archive","hasBinary":true,"examples":["ex --offline"]
        }}
    });
    fs::write(dir.join("catalog.json"), data.to_string()).unwrap();
    let output = run(home.path(), &["tools", "--docs", "other(5)", "--json"]);
    let rows: Value = serde_json::from_slice(&output.stdout).unwrap();
    let row = &rows["docs"][0];
    assert_eq!(row["manualPages"], json!(["sample(1)", "other(5)"]));
    assert_eq!(row["hasBinary"], true);
    assert_eq!(row["inputKind"], "archive");
    assert_eq!(row["examples"][0], "ex --offline");
    let output = run(
        home.path(),
        &["tools", "--docs", "--group", "demo", "other(5)"],
    );
    let text = String::from_utf8(output.stdout).unwrap();
    assert!(text.contains("manual pages (2): other(5)"));
    assert!(text.contains("workflow: Inspect a fixed file."));
    assert!(text.contains("recipe: /store/pkg/package.nix"));
    assert!(text.contains("pinned input: example (archive)"));
    assert!(text.contains("prebuilt components"));
}

#[test]
fn active_profile_check_detects_shadowing_without_executing_anything() {
    use std::os::unix::fs::{PermissionsExt, symlink};
    let dir = tempfile::tempdir().unwrap();
    let home = dir.path();
    let root = home.join(".local/state/home-manager/gcroots/current-home");
    let bin = root.join("home-path/bin");
    let catalog = root.join("home-files/.config/setup/environment/catalog.json");
    let first = home.join("overrides");
    let second = home.join("current");
    for p in [&bin, &first, &second, catalog.parent().unwrap()] {
        fs::create_dir_all(p).unwrap();
    }
    let make = |commands: &[&str]| {
        fs::write(&catalog,json!({"schemaVersion":1,"groups":{},"packages":{"demo":{"version":"1","description":"demo","commands":commands}}}).to_string()).unwrap()
    };
    make(&["match", "override", "missing", "absent"]);
    for target in [
        bin.join("match"),
        bin.join("override"),
        bin.join("missing"),
        first.join("override"),
    ] {
        fs::write(&target, "#!/bin/sh\n: > \"$HOME/ran\"\n").unwrap();
        fs::set_permissions(&target, fs::Permissions::from_mode(0o755)).unwrap();
    }
    symlink(bin.join("match"), second.join("match")).unwrap();
    symlink(bin.join("override"), second.join("override")).unwrap();
    let check = |args: &[&str]| {
        Command::new(env!("CARGO_BIN_EXE_setup"))
            .env_clear()
            .env("HOME", home)
            .env("PATH", std::env::join_paths([&first, &second]).unwrap())
            .args(["tools", "--check"])
            .args(args)
            .output()
            .unwrap()
    };
    let out = check(&["--json"]);
    assert_eq!(out.status.code(), Some(1));
    let report: Value = serde_json::from_slice(&out.stdout).unwrap();
    assert_eq!(report["checked"], 4);
    assert_eq!(report["matched"], 1);
    assert_eq!(report["commands"][0]["status"], "absent-from-profile");
    assert_eq!(report["commands"][2]["status"], "missing-from-path");
    assert_eq!(report["commands"][3]["status"], "shadowed");
    assert!(
        !String::from_utf8(out.stdout)
            .unwrap()
            .contains(home.to_str().unwrap())
    );
    assert!(check(&["match"]).status.success());
    let custom = Command::new(env!("CARGO_BIN_EXE_setup"))
        .env_clear()
        .env("XDG_STATE_HOME", home.join(".local/state"))
        .env("PATH", &second)
        .args(["tools", "--check", "match"])
        .output()
        .unwrap();
    assert!(custom.status.success());
    assert_eq!(check(&["--from", "anything"]).status.code(), Some(2));
    make(&["../escape"]);
    assert_eq!(check(&[]).status.code(), Some(3));
    assert!(!home.join("ran").exists());
}
