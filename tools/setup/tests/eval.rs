use std::{fs, process::Command};

#[test]
fn blind_view_controls_and_recorded_answers() {
    let dir = tempfile::tempdir().unwrap();
    let case = dir.path().join("case.json");
    let answer = dir.path().join("answer.json");
    let valid = serde_json::json!({
        "id": "fixture", "prompt": "Solve the task", "rubric": "Reviewer only",
        "checks": [{"field":"result", "equals": 3}, {"field":"ready", "equals": false}],
        "positive": {"result": 3, "ready": false},
        "negatives": [{"result": 4, "ready": false}, {"result": 3, "ready": true}]
    });
    fs::write(&case, valid.to_string()).unwrap();
    let run = |verb: &str, input: Option<&std::path::Path>| {
        let mut cmd = Command::new(env!("CARGO_BIN_EXE_setup"));
        cmd.args(["agents", "eval", verb]).arg(&case);
        if let Some(path) = input {
            cmd.arg(path);
        }
        cmd.output().unwrap()
    };
    let view = run("view", None);
    assert!(view.status.success());
    let view: serde_json::Value = serde_json::from_slice(&view.stdout).unwrap();
    assert_eq!(
        view,
        serde_json::json!({"id":"fixture", "prompt":"Solve the task"})
    );
    let rubric = run("rubric", None);
    assert!(rubric.status.success());
    assert!(
        String::from_utf8(rubric.stdout)
            .unwrap()
            .contains("Reviewer only")
    );
    fs::write(
        &answer,
        r#"{"result":3,"ready":false,"extra":"sensitive-marker"}"#,
    )
    .unwrap();
    let result = run("check", Some(&answer));
    assert!(result.status.success());
    assert!(
        !String::from_utf8(result.stdout)
            .unwrap()
            .contains("sensitive-marker")
    );
    fs::write(&answer, r#"{"result":3,"ready":true}"#).unwrap();
    let result = run("check", Some(&answer));
    assert_eq!(result.status.code(), Some(1));
    let output: serde_json::Value = serde_json::from_slice(&result.stdout).unwrap();
    assert_eq!(output["checks"], serde_json::json!([true, false]));
    let mut broken = valid;
    broken["negatives"][0]["ready"] = true.into();
    fs::write(&case, broken.to_string()).unwrap();
    assert!(!run("view", None).status.success());
    fs::write(&case, "not json").unwrap();
    assert!(!run("view", None).status.success());
}
