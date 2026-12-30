use std::{fs, process::Command};

#[test]
fn draft_requires_a_real_question_even_with_an_automatic_change_map() {
    let repo = tempfile::tempdir().unwrap();
    let dir = repo.path();
    let git = |args: &[&str]| {
        let result = Command::new("git")
            .current_dir(dir)
            .args([
                "-c",
                "user.name=Fixture",
                "-c",
                "user.email=test@example.invalid",
                "-c",
                "commit.gpgsign=false",
            ])
            .args(args)
            .output()
            .unwrap();
        assert!(result.status.success(), "git {args:?} failed");
    };
    git(&["init", "-q"]);
    git(&["commit", "-qm", "base", "--allow-empty"]);
    fs::create_dir(dir.join(".github")).unwrap();
    fs::write(dir.join(".github/pull_request_template.md"), "**TL;DR** Read a clear result.\n\n## Walkthrough\nTry the sample input.\n## Visual evidence\n![Example showing two screens](demo.png)\n## Verification\nChecked both screens locally.\n## Risks and rollback\nRevert the display change.\n## Review request\n<!-- Share your question. -->\n").unwrap();
    fs::create_dir_all(dir.join("web/src")).unwrap();
    fs::write(dir.join("web/src/page.ts"), "example").unwrap();
    for file in [
        "development/groups/example.nix",
        "systems/hosts/example.nix",
        "git/config",
        "monitoring/reader.jq",
        "media/example.nix",
        "templates/setup/README.md",
    ] {
        let target = dir.join(file);
        fs::create_dir_all(target.parent().unwrap()).unwrap();
        fs::write(&target, "fixture").unwrap();
        git(&["add", file]);
    }
    git(&["add", ".github", "web"]);
    git(&["commit", "-qm", "example"]);
    let run = |args: &[&str]| {
        Command::new(env!("CARGO_BIN_EXE_setup"))
            .current_dir(dir)
            .args(["review", "--base", "HEAD^"])
            .args(args)
            .output()
            .unwrap()
    };
    let draft = run(&["--draft"]);
    assert!(draft.status.success());
    let body = String::from_utf8(draft.stdout).unwrap();
    for name in [
        "Interface",
        "Toolchains",
        "Host settings",
        "Git",
        "Monitoring",
        "Media",
        "Templates",
    ] {
        assert!(body.contains(&format!("| {name} | 1 |")), "{name}");
    }
    assert!(!body.contains("Other capabilities"));
    fs::write(dir.join("body.md"), &body).unwrap();
    let checked = run(&["--body", "body.md"]);
    assert_eq!(checked.status.code(), Some(1));
    assert!(
        String::from_utf8(checked.stdout)
            .unwrap()
            .contains("Complete the Review request")
    );
    fs::write(
        dir.join("body.md"),
        body.replace("<!-- Share your question. -->", "Do the screens read well?"),
    )
    .unwrap();
    assert!(run(&["--body", "body.md"]).status.success());
    assert!(!run(&["--head", "no-such-revision"]).status.success());
}
