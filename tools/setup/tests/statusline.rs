use std::io::Write;
use std::process::{Command, Stdio};

fn run(input: &[u8]) -> std::process::Output {
    let mut child = Command::new(env!("CARGO_BIN_EXE_setup"))
        .args(["agents", "statusline"])
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .stderr(Stdio::piped())
        .spawn()
        .unwrap();
    let _ = child.stdin.take().unwrap().write_all(input);
    child.wait_with_output().unwrap()
}

#[test]
fn formats_input_and_rejects_invalid_or_oversized_events() {
    let output = run(br#"{"model":{"display_name":"Opus"},"cwd":"/tmp/example","context_window":{"used_percentage":20}}"#);
    assert!(output.status.success());
    assert_eq!(
        String::from_utf8(output.stdout).unwrap(),
        "Opus | example | ctx [##--------] 20%\n"
    );
    assert!(!run(b"{").status.success());
    assert!(!run(&vec![b' '; 65_537]).status.success());
}
