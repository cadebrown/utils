use std::{fs, process::Command};
#[test]
fn catalog_reads_are_offline_and_scoped() {
    let root = tempfile::tempdir().unwrap();
    let dir = root.path().join(".config/agents");
    fs::create_dir_all(&dir).unwrap();
    let run = |args: &[&str]| {
        Command::new(env!("CARGO_BIN_EXE_setup"))
            .env("HOME", root.path())
            .env_remove("XDG_CONFIG_HOME")
            .args(["agents", "list"])
            .args(args)
            .output()
            .unwrap()
    };
    assert_eq!(run(&[]).status.code(), Some(3));
    let input = dir.join("catalog.json");
    fs::write(&input,r#"{"schemaVersion":1,"sections":{"skills":{"lean":"Proof review","test":"Run tests"},"roles":{"reviewer":"Proof review"}}}"#).unwrap();
    let result = run(&["skills", "--json", "--find", "proof lEAN"]);
    assert!(result.status.success());
    let data: serde_json::Value = serde_json::from_slice(&result.stdout).unwrap();
    assert_eq!(
        data["sections"],
        serde_json::json!({"skills":{"lean":"Proof review"}})
    );
    assert_eq!(run(&["skills", "--find", "absent"]).status.code(), Some(1));
    assert!(
        run(&["--from", input.to_str().unwrap(), "roles"])
            .status
            .success()
    );
    fs::write(
        &input,
        r#"{"schemaVersion":1,"sections":{"roles":{"unsafe":"\u001b[2J"}}}"#,
    )
    .unwrap();
    assert_eq!(run(&[]).status.code(), Some(3));
    fs::write(
        &input,
        r#"{"schemaVersion":1,"sections":{"tools":{}},"private-example":"sensitive"}"#,
    )
    .unwrap();
    let output = run(&[]);
    assert_eq!(output.status.code(), Some(3));
    assert!(
        !String::from_utf8(output.stderr)
            .unwrap()
            .contains("sensitive")
    );
}
