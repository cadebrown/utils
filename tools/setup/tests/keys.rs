use serde_json::Value;
use std::process::Command;

fn run(args: &[&str], code: i32) -> String {
    let p = Command::new(env!("CARGO_BIN_EXE_setup"))
        .arg("keys")
        .args(args)
        .output()
        .unwrap();
    assert_eq!(p.status.code(), Some(code), "{p:?}");
    String::from_utf8(p.stdout).unwrap()
}

#[test]
fn platform_search_and_physical_keys() {
    let v: Value = serde_json::from_str(&run(&["--json", "Shift+7"], 0)).unwrap();
    assert_eq!(v["schemaVersion"], 1);
    assert_eq!(v["bindings"].as_array().unwrap().len(), 1);
    assert_eq!(v["bindings"][0]["action"], "Move column to workspace 7");
    let right = run(&["right", "--platform", "macos"], 0);
    assert!(right.contains("Focus right"));
    assert!(!right.contains("Open terminal"));
    assert!(!right.contains("Super+"));
    assert!(run(&["super+shift+page up"], 0).contains("previous display"));
    assert!(run(&["⌥+⇧+7"], 0).contains("workspace 7"));
    assert!(run(&["clipboard", "--platform", "linux"], 0).contains("opt-in"));
    assert_eq!(run(&["clipboard", "--platform", "macos"], 1), "");
    let empty: Value = serde_json::from_str(&run(&["a missing binding", "--json"], 1)).unwrap();
    assert_eq!(empty["bindings"], serde_json::json!([]));
}
#[test]
fn exported_html_matches_json_and_rejects_invalid_files() {
    let draft = tempfile::tempdir().unwrap();
    let file = draft.path().join("catalog.json");
    let path = file.to_str().unwrap();
    let contents = run(&["--json"], 0);
    std::fs::write(&file, &contents).unwrap();
    let html = run(&["--from", path, "--html"], 0);
    let data = html
        .split_once("id=\"bindings\">")
        .unwrap()
        .1
        .split_once("</script>")
        .unwrap()
        .0;
    assert_eq!(
        serde_json::from_str::<Value>(data).unwrap(),
        serde_json::from_str::<Value>(&contents).unwrap()
    );
    std::fs::write(&file, "{}").unwrap();
    assert!(run(&["--from", path], 3).is_empty());
}

#[test]
fn rex_and_ghostty_have_independent_mac_shortcuts() {
    let primary = run(&["--rex", "Right Option+Return"], 0);
    assert!(primary.contains("Rex on macOS"));
    let fallback = run(&["--rex", "Right Option+Shift+Return"], 0);
    assert!(fallback.contains("Ghostty opens independently"));
    assert_eq!(
        run(&["--rex", "--platform", "linux", "Super+Shift+Return"], 0),
        run(&["--platform", "linux", "Super+Shift+Return"], 0)
    );
    assert!(run(&["--rex", "--html"], 0).contains("Open fallback terminal"));
    run(&["--rex", "--from", "unused"], 2);
}
