use std::{fs, os::unix::fs::symlink, process::Command};

#[test]
fn audits_aliases_collisions_and_preserves_existing_files() {
    let temp = tempfile::tempdir().unwrap();
    let home = temp.path();
    let catalog = home.join("candidate.json");
    fs::write(&catalog, r#"{"schemaVersion":1,"sections":{"skills":{"alpha":"private description","beta":"another","gamma":"x","delta":"x","epsilon":"x"}}}"#).unwrap();
    let skills = home.join(".agents/skills");
    fs::create_dir_all(skills.join("alpha")).unwrap();
    fs::write(skills.join("alpha/SKILL.md"), "secret content").unwrap();
    fs::create_dir_all(skills.join("beta")).unwrap();
    fs::write(skills.join("gamma"), "old copy").unwrap();
    fs::write(skills.join("private-name"), "keep").unwrap();
    symlink(home.join("missing"), skills.join("epsilon")).unwrap();
    symlink(home.join(".agents"), home.join(".claude")).unwrap();
    let output = Command::new(env!("CARGO_BIN_EXE_setup"))
        .env("HOME", home)
        .args([
            "agents", "skills", "--root", ".agents", "--root", ".claude", "--root", ".agents",
            "--json", "--from",
        ])
        .arg(&catalog)
        .output()
        .unwrap();
    assert_eq!(output.status.code(), Some(1));
    let text = String::from_utf8(output.stdout).unwrap();
    for secret in [
        "private description",
        "private-name",
        "secret content",
        home.to_str().unwrap(),
    ] {
        assert!(!text.contains(secret));
    }
    let json: serde_json::Value = serde_json::from_str(&text).unwrap();
    let roots = json["roots"].as_array().unwrap();
    assert_eq!(roots.len(), 2);
    assert_eq!(roots[0]["aliases"][0], ".claude");
    assert_eq!(roots[0]["unmanagedEntries"], 1);
    assert_eq!(roots[0]["skills"]["alpha"], "unmanaged");
    assert_eq!(roots[0]["skills"]["beta"], "missing-file");
    assert_eq!(roots[0]["skills"]["gamma"], "collision");
    assert_eq!(roots[0]["skills"]["delta"], "absent");
    assert_eq!(roots[0]["skills"]["epsilon"], "dangling");
    assert_eq!(
        fs::read_to_string(skills.join("gamma")).unwrap(),
        "old copy"
    );
}

#[test]
fn rejects_untrusted_roots_and_catalog_names_without_disclosure() {
    let temp = tempfile::tempdir().unwrap();
    let catalog = temp.path().join("candidate.json");
    fs::write(
        &catalog,
        r#"{"schemaVersion":1,"sections":{"skills":{"../secret":"x"}}}"#,
    )
    .unwrap();
    let run = |root: &str| {
        Command::new(env!("CARGO_BIN_EXE_setup"))
            .env("HOME", temp.path())
            .args(["agents", "skills", "--root", root, "--from"])
            .arg(&catalog)
            .output()
            .unwrap()
    };
    let invalid = run(".agents");
    assert_eq!(invalid.status.code(), Some(3));
    assert!(!String::from_utf8_lossy(&invalid.stderr).contains("secret"));
    assert_eq!(run("../outside").status.code(), Some(2));
}
