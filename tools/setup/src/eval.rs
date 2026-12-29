//! Offline, explicitly supplied evaluation cases and recorded answers.
use clap::{Args, Subcommand};
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use std::{collections::HashSet, fs, io, path::PathBuf};

#[derive(Args)]
pub struct Options {
    #[command(subcommand)]
    command: Action,
}

#[derive(Subcommand)]
enum Action {
    /// Print only the material intended for the solver
    View { case: PathBuf },
    /// Print the separate human reviewer rubric and objective checks
    Rubric { case: PathBuf },
    /// Check a recorded JSON answer; never invokes a solver
    Check { case: PathBuf, answer: PathBuf },
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
struct Case {
    id: String,
    prompt: String,
    rubric: String,
    checks: Vec<Check>,
    positive: Value,
    negatives: Vec<Value>,
}

#[derive(Deserialize, Serialize)]
#[serde(deny_unknown_fields)]
struct Check {
    field: String,
    equals: Value,
}

fn invalid(message: &'static str) -> io::Error {
    io::Error::new(io::ErrorKind::InvalidData, message)
}

fn read_json<T: serde::de::DeserializeOwned>(path: &PathBuf) -> io::Result<T> {
    let bytes =
        fs::read(path).map_err(|e| io::Error::new(e.kind(), "could not read input file"))?;
    serde_json::from_slice(&bytes)
        .map_err(|_| invalid("input is not valid JSON for the expected schema"))
}

fn matches(check: &Check, answer: &Value) -> bool {
    answer.as_object().and_then(|o| o.get(&check.field)) == Some(&check.equals)
}

fn load(path: &PathBuf) -> io::Result<Case> {
    let case: Case = read_json(path)?;
    if case.id.trim().is_empty()
        || case.prompt.trim().is_empty()
        || case.rubric.trim().is_empty()
        || case.checks.is_empty()
        || case.negatives.len() != case.checks.len()
        || !case.positive.is_object()
        || case.negatives.iter().any(|v| !v.is_object())
    {
        return Err(invalid(
            "case needs an id, prompt, rubric, checks, and one negative control per check",
        ));
    }
    let mut fields = HashSet::new();
    if case
        .checks
        .iter()
        .any(|c| c.field.trim().is_empty() || !fields.insert(&c.field))
    {
        return Err(invalid("check fields must be nonempty and unique"));
    }
    if case.checks.iter().any(|c| !matches(c, &case.positive)) {
        return Err(invalid("positive control must pass every check"));
    }
    for (i, negative) in case.negatives.iter().enumerate() {
        if case
            .checks
            .iter()
            .enumerate()
            .any(|(j, c)| matches(c, negative) != (i != j))
        {
            return Err(invalid(
                "each negative control must fail only its corresponding check",
            ));
        }
    }
    Ok(case)
}

fn print_json(value: &Value) -> io::Result<()> {
    use std::io::Write;
    let mut out = io::stdout().lock();
    serde_json::to_writer_pretty(&mut out, value)?;
    writeln!(out)
}

pub fn run(args: Options) -> io::Result<bool> {
    match args.command {
        Action::View { case } => {
            let case = load(&case)?;
            print_json(&json!({"id": case.id, "prompt": case.prompt}))?;
            Ok(true)
        }
        Action::Rubric { case } => {
            let case = load(&case)?;
            print_json(&json!({"id": case.id, "rubric": case.rubric, "checks": case.checks}))?;
            Ok(true)
        }
        Action::Check { case, answer } => {
            let case = load(&case)?;
            let answer: Value = read_json(&answer)?;
            if !answer.is_object() {
                return Err(invalid("answer must be a JSON object"));
            }
            let passed: Vec<bool> = case.checks.iter().map(|c| matches(c, &answer)).collect();
            let success = passed.iter().all(|v| *v);
            print_json(&json!({"id": case.id, "passed": success, "checks": passed}))?;
            Ok(success)
        }
    }
}
