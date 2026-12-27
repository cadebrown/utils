use std::process::Command;

fn run(input: &str) -> std::process::Output {
    Command::new(env!("CARGO_BIN_EXE_sum-pad"))
        .arg(input)
        .output()
        .unwrap()
}

#[test]
fn prints_only_the_sum_to_stdout() {
    let result = run("10 + 32");
    assert!(result.status.success());
    assert_eq!(result.stdout, b"42\n");
    assert!(result.stderr.is_empty());
}

#[test]
fn reports_unicode_input_without_ansi_in_a_pipe() {
    let result = run("1 + λ");
    assert_eq!(result.status.code(), Some(2));
    assert!(result.stdout.is_empty());
    let diagnostic = String::from_utf8(result.stderr).unwrap();
    assert!(diagnostic.contains("invalid sum"));
    assert!(diagnostic.contains('λ'));
    assert!(!diagnostic.contains('\x1b'));
}

#[test]
fn refuses_a_noninteractive_tui() {
    let result = run("--tui");
    assert!(!result.status.success());
    assert!(result.stdout.is_empty());
    assert!(
        String::from_utf8(result.stderr)
            .unwrap()
            .contains("interactive terminal")
    );
}
