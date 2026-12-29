use std::process::Command;

fn completion(shell: &str) -> String {
    let output = Command::new(env!("CARGO_BIN_EXE_setup"))
        .args(["completions", shell])
        .output()
        .unwrap();
    assert!(output.status.success());
    assert!(output.stderr.is_empty());
    String::from_utf8(output.stdout).unwrap()
}

#[test]
fn four_shells_include_current_commands() {
    for shell in ["fish", "bash", "zsh", "nushell"] {
        let script = completion(shell);
        for token in ["setup", "agents", "skills", "connections", "rex"] {
            assert!(script.contains(token), "{shell} missed {token}");
        }
    }
    let nu = completion("nu");
    assert_eq!(nu, completion("nushell"));
    assert!(nu.contains("export extern \"setup agents list\""));
}
