use serde_json::{Value, json};
use std::{
    fs,
    process::{Command, Output},
};

struct Home(tempfile::TempDir);

impl Home {
    fn new(case: &str) -> Self {
        Self(
            tempfile::Builder::new()
                .prefix(&format!("setup {case} "))
                .tempdir()
                .unwrap(),
        )
    }

    fn write(&self, data: &str) {
        let dir = self.0.path().join(".config/setup");
        fs::create_dir_all(&dir).unwrap();
        fs::write(dir.join("inventory.json"), data).unwrap();
    }

    fn run(&self, args: &[&str], code: i32) -> Output {
        let output = Command::new(env!("CARGO_BIN_EXE_setup"))
            .args(args)
            .current_dir(self.0.path())
            .env("HOME", self.0.path())
            .env_remove("XDG_CONFIG_HOME")
            .output()
            .unwrap();
        assert_eq!(
            output.status.code(),
            Some(code),
            "command {args:?}: {output:?}"
        );
        output
    }

    fn json(&self, args: &[&str]) -> Value {
        serde_json::from_slice(&self.run(args, 0).stdout).unwrap()
    }
}

#[test]
fn no_inventory_no_writes() {
    let home = Home::new("missing");
    let s = home.json(&["status", "--json"]);
    assert_eq!(s["schemaVersion"], 1);
    assert_eq!(s["load"].as_array().unwrap().len(), 3);
    assert!(s["inventory"].is_null() && s["inventoryError"].is_null());
    assert!(s["sourceAgeSeconds"].is_null());
    let banner = home.run(&["motd"], 0);
    assert!(!banner.stdout.contains(&0x1b));
    assert!(banner.stderr.is_empty());
    home.run(&["doctor"], 1);
    home.run(&["tools"], 3);
    home.run(&["tui"], 3);
    assert_eq!(fs::read_dir(home.0.path()).unwrap().count(), 0);
}

#[test]
fn reports_selection_without_guessing_activation_time() {
    let home = Home::new("selected");
    home.write(r#"{"host":"demo","revision":"abc123","tools":["git","git-lfs","fish"],"capabilities":["shell"],"versions":{"git":"1.0","fish":"2.0"}}"#);
    let s = home.json(&["status", "--json"]);
    assert_eq!(s["inventory"]["host"], "demo");
    assert!(s["sourceAgeSeconds"].is_null());
    assert_eq!(
        home.json(&["tools", "GIT", "--json"]),
        json!({"schemaVersion":1,"tools":["git","git-lfs"]})
    );
    assert_eq!(
        home.json(&["tools", "git", "--versions", "--json"])["versions"],
        json!({"git":"1.0","git-lfs":null})
    );
    assert_eq!(
        home.run(&["tools", "fish", "--versions"], 0).stdout,
        b"fish\t2.0\n"
    );
    assert!(home.run(&["tools", "missing"], 0).stdout.is_empty());
    assert_eq!(home.run(&["tools", "fish"], 0).stdout, b"fish\n");
}

#[test]
fn age_requires_a_plausible_timestamp() {
    let home = Home::new("clock");
    for (timestamp, expect_age) in [(1, true), (u64::MAX, false)] {
        home.write(&json!({"host":"demo","revision":"a1","sourceTimestamp":timestamp,"tools":[],"capabilities":[]}).to_string());
        let s = home.json(&["status", "--json"]);
        assert_eq!(s["sourceAgeSeconds"].is_u64(), expect_age);
        if !expect_age {
            home.run(&["doctor"], 1);
        }
    }
}

#[test]
fn rejects_untrusted_or_oversized_inventory_without_echoing_it() {
    let home = Home::new("invalid");
    for data in [
        r#"{"host":"do-not-print"}"#,
        r#"{"host":"do-not-print\u001b[2J","tools":[],"revision":"abc","capabilities":[]}"#,
        &"x".repeat(1_048_577),
    ] {
        home.write(data);
        let s = home.json(&["status", "--json"]);
        assert!(s["inventoryError"].is_string() && s["inventory"].is_null());
        assert!(!s.to_string().contains("do-not-print"));
        home.run(&["doctor"], 1);
        let tools = home.run(&["tools", "--json"], 3);
        assert!(!String::from_utf8_lossy(&tools.stderr).contains("do-not-print"));
    }
}

#[test]
fn completions_are_offline_and_shell_specific() {
    let home = Home::new("completion");
    for shell in ["fish", "bash", "zsh"] {
        let script = home.run(&["completions", shell], 0);
        let text = String::from_utf8(script.stdout).unwrap();
        assert!(text.contains("setup") && text.contains("motd"));
    }
    home.run(&["completions", "other"], 2);
}

#[test]
fn agents_require_explicit_apply_and_do_not_partially_apply_conflicts() {
    use std::os::unix::fs::symlink;
    let home = Home::new("agent merge");
    let root = home.0.path();
    let desired = root.join(".config/setup/desired");
    let codex = root.join(".codex/config.toml");
    let claude = root.join(".claude/settings.json");
    let state = root.join(".local/state/setup/agents");
    let model = root.join("profile.toml");
    let preferences = root.join("profile.json");
    fs::create_dir_all(&desired).unwrap();
    fs::create_dir_all(codex.parent().unwrap()).unwrap();
    fs::write(&codex, "# keep me\nlocal = true\n").unwrap();
    fs::write(&model, "[agents]\nmax_depth = 2\n").unwrap();
    fs::write(&preferences, r#"{"theme":"light"}"#).unwrap();
    symlink(&model, desired.join("codex.toml")).unwrap();
    symlink(&preferences, desired.join("claude.json")).unwrap();

    home.run(&["agents", "diff"], 0);
    assert_eq!(
        fs::read_to_string(&codex).unwrap(),
        "# keep me\nlocal = true\n"
    );
    assert!(!claude.exists() && !state.exists());
    home.run(&["agents", "apply"], 0);
    let initial = fs::read_to_string(&codex).unwrap();
    assert!(initial.contains("# keep me") && initial.contains("local = true"));
    assert_eq!(
        initial.parse::<toml::Table>().unwrap()["agents"]["max_depth"].as_integer(),
        Some(2)
    );
    let settings = fs::read_to_string(&claude).unwrap();
    assert_eq!(
        serde_json::from_str::<Value>(&settings).unwrap()["theme"],
        "light"
    );
    assert!(state.join("codex.toml").is_file() && state.join("claude.json").is_file());
    home.run(&["agents", "apply"], 0);
    assert_eq!(fs::read_to_string(&codex).unwrap(), initial);
    assert_eq!(fs::read_to_string(&claude).unwrap(), settings);

    fs::write(&model, "[agents]\nmax_depth = 3\n").unwrap();
    fs::write(&preferences, r#"{"theme":"dark"}"#).unwrap();
    fs::write(&claude, r#"{"theme":"local"}"#).unwrap();
    home.run(&["agents", "diff"], 1);
    home.run(&["agents", "apply"], 1);
    assert_eq!(fs::read_to_string(&codex).unwrap(), initial);
    assert_eq!(fs::read_to_string(&claude).unwrap(), r#"{"theme":"local"}"#);
}
