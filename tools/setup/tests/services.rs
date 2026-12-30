use serde_json::{Value, json};
use std::{fs, process::Command};

fn invoke(manifest: &std::path::Path, args: &[&str]) -> std::process::Output {
    Command::new(env!("CARGO_BIN_EXE_setup"))
        .env("SETUP_SERVICES", manifest)
        .args(args)
        .output()
        .unwrap()
}

#[test]
fn inventory_and_explicit_health_checks() {
    let temp = tempfile::tempdir().unwrap();
    let file = temp.path().join("services.json");
    let listener = std::net::TcpListener::bind("127.0.0.1:0").unwrap();
    let address = listener.local_addr().unwrap().to_string();
    fs::write(&file, json!({"schemaVersion":1,"services":[
        {"id":"reachable","name":"Reachable","kind":"infrastructure","state":"existing","next":"Inspect","health":{"tcp":address}},
        {"id":"planned","name":"Planned","kind":"infrastructure","state":"planned","next":"Review"}
    ]}).to_string()).unwrap();
    let output = invoke(&file, &["services", "--json"]);
    assert!(
        output.status.success(),
        "{}",
        String::from_utf8_lossy(&output.stderr)
    );
    let rows: Value = serde_json::from_slice(&output.stdout).unwrap();
    assert_eq!(rows[0]["state"], "unknown");
    assert_eq!(rows[0]["check"], "untested");
    assert_eq!(rows[1]["state"], "planned");
    assert_eq!(rows[0].as_object().unwrap().len(), 6);
    let output = invoke(&file, &["services", "--json", "check", "reachable"]);
    assert!(output.status.success());
    let rows: Value = serde_json::from_slice(&output.stdout).unwrap();
    assert_eq!(rows[0]["check"], "passed");
    drop(listener);
    let failed = invoke(&file, &["services", "--json", "check", "reachable"]);
    assert!(!failed.status.success());
    let failed_rows: Value = serde_json::from_slice(&failed.stdout).unwrap();
    assert_eq!(failed_rows[0]["check"], "failed");
    assert!(
        !invoke(&file, &["services", "start", "planned", "--yes"])
            .status
            .success()
    );
    assert!(
        !invoke(&file, &["services", "check", "missing"])
            .status
            .success()
    );
}

#[test]
fn rejects_invalid_manifest() {
    let temp = tempfile::tempdir().unwrap();
    let file = temp.path().join("services.json");
    fs::write(&file, json!({"schemaVersion":1,"services":[{"id":"--bad","name":"Bad","kind":"user","state":"existing","next":"Review","adapter":"systemd","unit":"--bad"}]}).to_string()).unwrap();
    assert!(!invoke(&file, &["services"]).status.success());
}

#[cfg(unix)]
#[test]
fn local_adapter_is_explicit_and_confirmation_is_required() {
    use std::os::unix::fs::PermissionsExt;
    let temp = tempfile::tempdir().unwrap();
    let file = temp.path().join("services.json");
    let calls = temp.path().join("calls");
    let (adapter, executable, unit) = if cfg!(target_os = "macos") {
        ("launchd", "launchctl", "example.worker")
    } else if cfg!(target_os = "linux") {
        ("systemd", "systemctl", "example.service")
    } else {
        return;
    };
    let fake = temp.path().join(executable);
    fs::write(
        &fake,
        "#!/bin/sh\nprintf '%s\\n' \"$*\" >> \"$TEST_CALLS\"\nprintf 'active\\n'\n",
    )
    .unwrap();
    fs::set_permissions(&fake, fs::Permissions::from_mode(0o755)).unwrap();
    fs::write(&file, json!({"schemaVersion":1,"services":[{"id":"worker","name":"Worker","kind":"user","state":"existing","next":"Inspect","adapter":adapter,"unit":unit,"manage":true}]}).to_string()).unwrap();
    let run = |args: &[&str]| {
        Command::new(env!("CARGO_BIN_EXE_setup"))
            .env("SETUP_SERVICES", &file)
            .env("TEST_CALLS", &calls)
            .env("PATH", format!("{}:/usr/bin:/bin", temp.path().display()))
            .args(args)
            .output()
            .unwrap()
    };
    assert!(!run(&["services", "start", "worker"]).status.success());
    assert!(!calls.exists());
    assert!(
        run(&["services", "start", "worker", "--yes"])
            .status
            .success()
    );
    let log = fs::read_to_string(&calls).unwrap();
    if adapter == "systemd" {
        assert!(log.contains("start -- example.service"));
    } else {
        assert!(log.contains("kickstart gui/") && log.contains("/example.worker"));
    }
}

#[test]
fn checks_reject_unverified_existing_and_planned_entries() {
    let temp = tempfile::tempdir().unwrap();
    let file = temp.path().join("services.json");
    fs::write(&file, json!({"schemaVersion":1,"services":[
        {"id":"unknown","name":"Unknown","kind":"user","state":"existing","next":"Configure a check"},
        {"id":"future","name":"Future","kind":"infrastructure","state":"planned","next":"Review"}
    ]}).to_string()).unwrap();
    for id in ["unknown", "future"] {
        let output = invoke(&file, &["services", "--json", "check", id]);
        assert!(!output.status.success());
        let rows: Value = serde_json::from_slice(&output.stdout).unwrap();
        assert_eq!(
            rows[0]["check"],
            if id == "future" {
                "untested"
            } else {
                "unknown"
            }
        );
        assert!(String::from_utf8_lossy(&output.stderr).contains(id));
    }
    assert!(!invoke(&file, &["services", "check"]).status.success());
    fs::write(&file, json!({"schemaVersion":1,"services":[]}).to_string()).unwrap();
    assert!(!invoke(&file, &["services", "check"]).status.success());
}

#[cfg(unix)]
#[test]
fn manager_probe_and_disabled_controls() {
    use std::os::unix::fs::PermissionsExt;
    let temp = tempfile::tempdir().unwrap();
    let file = temp.path().join("services.json");
    let calls = temp.path().join("calls");
    let (adapter, executable) = if cfg!(target_os = "macos") {
        ("launchd", "launchctl")
    } else if cfg!(target_os = "linux") {
        ("systemd", "systemctl")
    } else {
        return;
    };
    let fake = temp.path().join(executable);
    fs::write(
        &fake,
        "#!/bin/sh\nprintf '%s\\n' \"$*\" >> \"$TEST_CALLS\"\nprintf 'loaded\\n'\n",
    )
    .unwrap();
    fs::set_permissions(&fake, fs::Permissions::from_mode(0o755)).unwrap();
    fs::write(&file, json!({"schemaVersion":1,"services":[{"id":"agent","name":"Agent","kind":"user","state":"existing","next":"Inspect","adapter":adapter,"unit":"example.agent","health":{"manager":true}}]}).to_string()).unwrap();
    let run = |args: &[&str]| {
        Command::new(env!("CARGO_BIN_EXE_setup"))
            .env("SETUP_SERVICES", &file)
            .env("TEST_CALLS", &calls)
            .env("PATH", format!("{}:/usr/bin:/bin", temp.path().display()))
            .args(args)
            .output()
            .unwrap()
    };
    let output = run(&["services", "--json", "check", "agent"]);
    assert!(
        output.status.success(),
        "{}",
        String::from_utf8_lossy(&output.stderr)
    );
    let rows: Value = serde_json::from_slice(&output.stdout).unwrap();
    assert_eq!(rows[0]["check"], "passed");
    fs::remove_file(&calls).unwrap();
    assert!(
        !run(&["services", "stop", "agent", "--yes"])
            .status
            .success()
    );
    assert!(!calls.exists());
}
