// Offline Tab handler. Read words on stdin, so command arguments never show
// up in an auxiliary process's command line. Never run a completion target.
use std::fs;
use std::io::{self, Read};
use std::path::Path;

const LIMIT: u64 = 64 * 1024;

fn choices<'a>(table: &'a str, words: &[&str]) -> Vec<&'a str> {
    let Some((&partial, prefix)) = words.split_last() else {
        return vec![];
    };
    let mut route = String::new();
    let mut options = "";
    let mut values = "";
    let mut expecting = false;
    let mut positional = false;
    for word in prefix {
        if expecting {
            expecting = false;
            continue;
        }
        if *word == "--" {
            return vec![];
        }
        if word.starts_with('-') {
            expecting = values.split_ascii_whitespace().any(|v| v == *word);
            continue;
        }
        if word.starts_with('+') && route == "lake" {
            continue;
        }
        if positional {
            continue;
        }
        if !route.is_empty() {
            if !options.split_ascii_whitespace().any(|s| s == *word) {
                positional = true;
                continue;
            }
            route.push(' ');
        }
        route.push_str(word);
        let Some((_, row)) = table
            .lines()
            .filter_map(|line| line.split_once('\t'))
            .find(|(key, _)| *key == route)
        else {
            return vec![];
        };
        (options, values) = row.split_once('\t').unwrap_or_default();
    }
    if expecting || (positional && !partial.starts_with('-')) {
        return vec![];
    }
    options
        .split_ascii_whitespace()
        .filter(|s| s.starts_with(partial))
        .collect()
}

fn main() {
    let mut input = String::new();
    if io::stdin()
        .take(LIMIT + 1)
        .read_to_string(&mut input)
        .is_err()
        || input.len() > LIMIT as usize
    {
        return;
    }
    let Some(line) = input.strip_suffix('\0') else {
        return;
    };
    let words: Vec<_> = line.split('\0').collect();
    let command = words[0];
    if words.len() < 2 || command.starts_with('.') || command.contains('/') || command.len() > 255 {
        return;
    }
    let file = Path::new(env!("ROUTES")).join(command);
    if let Ok(data) = fs::read_to_string(file) {
        for value in choices(&data, &words) {
            println!("{value}");
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    const SPEC: &str = "demo\trun --project\t--project\ndemo run\t--help --plugin\t--plugin\n";

    #[test]
    fn subcommands_and_arguments() {
        assert_eq!(choices(SPEC, &["demo", "r"]), ["run"]);
        for arg in ["one two", "$(not-a-command)", "--", "*", "item\nnext"] {
            assert_eq!(
                choices(SPEC, &["demo", "--project", arg, "run", "--pl"]),
                ["--plugin"]
            );
        }
        assert_eq!(
            choices(SPEC, &["demo", "--project=x", "run", "input", "--h"]),
            ["--help"]
        );
        assert!(choices(SPEC, &["demo", "--project", "r"]).is_empty());
        assert!(choices(SPEC, &["demo", "--", "run", "--h"]).is_empty());
        assert!(choices(SPEC, &["demo", "missing", "r"]).is_empty());
        assert!(choices(SPEC, &["demo", "run", "--plugin", ""]).is_empty());
    }
}
