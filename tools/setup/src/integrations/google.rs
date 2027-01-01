//! Workspace uses one OAuth client and one account per OS user. Scope
//! expansion belongs to native sign-in. Registration replaces existing grants.
use super::{Provider, Row, Selection, probe, provider_cmd, result};
use serde_json::Value;
use std::{io, process::Command};

const GMAIL_PROBE: &[&str] = &[
    "gmail",
    "search_threads",
    "--view=THREAD_VIEW_IDS_ONLY",
    "--pageSize=1",
];
const DRIVE_ONLY: &str = "Drive only";
const GMAIL_ONLY: &str = "Gmail only";
const SETUP: &str = "New client? Use Google Personal Mode or an AI-enabled Desktop client. Run gwscli auth setup once. Replacing a client signs you out.";

pub(super) const EDIT_ACCESS: &str = "Edit Docs, Sheets, Slides and Tasks. Manage Calendar and Gmail, including sending mail and changing filters. People is read-only. Drive allows reading files and writing files created or opened with the app.";
const EDIT_SERVICES: &[&str] = &[
    "drive", "gmail", "docs", "sheets", "slides", "calendar", "tasks", "people",
];

// Review these alongside the pinned gwscli release. They are the output of
// auth login <EDIT_SERVICES> --print-scope-only, without the common prefix.
// Never infer write access from a successful read or request Chat by default.
const EDIT_SCOPES: &[&str] = &[
    "calendar",
    "calendar.events.readonly",
    "calendar.readonly",
    "contacts.readonly",
    "directory.readonly",
    "userinfo.profile",
    "documents",
    "documents.readonly",
    "drive.file",
    "drive.metadata.readonly",
    "drive.readonly",
    "gmail.compose",
    "gmail.labels",
    "gmail.labels.readonly",
    "gmail.messages.modify",
    "gmail.messages.readonly",
    "gmail.modify",
    "gmail.readonly",
    "gmail.send",
    "gmail.settings.basic",
    "presentations",
    "presentations.readonly",
    "spreadsheets",
    "spreadsheets.readonly",
    "tasks",
    "tasks.readonly",
];

pub(super) fn plan(s: &Selection) -> String {
    let services = if s.google_edit {
        EDIT_ACCESS
    } else if s.google_gmail {
        "Drive + Gmail read-only"
    } else {
        "Drive read-only"
    };
    format!("setup login google · {services} · {SETUP}")
}

pub(super) fn explain() {
    println!("Already registered? Continue with your existing client.");
    println!(
        "For a personal account, create an AI-enabled Desktop client in Google Personal Mode."
    );
    println!(
        "https://console.cloud.google.com/auth/overview/personal?apis=ws,wsmcp,tasksmcp&clientType=desktop&isAgent=true"
    );
    println!(
        "Download its JSON file and run gwscli auth setup in a terminal. Replacing a client clears existing grants."
    );
}

pub(super) fn login(p: &Provider, s: &Selection, auth: &str) -> Command {
    let mut cmd = provider_cmd(p);
    // Each operation must be a single argument when combining Google scopes.
    if s.google_edit {
        cmd.args(["auth", "login"]).args(EDIT_SERVICES);
    } else if s.google_gmail && auth == DRIVE_ONLY {
        cmd.args(["auth", "login", "gmail search_threads"]);
    } else {
        cmd.args(p.login);
        if s.google_gmail && auth != GMAIL_ONLY {
            cmd.arg("gmail search_threads");
        }
    }
    cmd
}

// An API or network failure does not establish that the user is signed out.
// Stop on timeout so one unavailable keyring cannot stall an entire batch.
fn response(p: &Provider, args: &[&str]) -> io::Result<Vec<u8>> {
    let mut cmd = provider_cmd(p);
    cmd.args(args);
    match probe(cmd) {
        Err(e) if e.kind() == io::ErrorKind::TimedOut => Err(e),
        other => Ok(other.unwrap_or_default()),
    }
}

fn page(bytes: &[u8], field: &str) -> bool {
    let Ok(data) = serde_json::from_slice::<Value>(bytes) else {
        return false;
    };
    // Explicitly empty arrays are valid. A bare {} provides no independent
    // evidence and some pages can contain only a continuation token.
    if data.get("error").is_some() {
        return false;
    }
    if let Some(items) = data[field].as_array() {
        return items
            .iter()
            .all(|item| item["id"].as_str().is_some_and(|id| !id.trim().is_empty()));
    }
    data.get("files").is_none()
        && data.get("threads").is_none()
        && data["nextPageToken"]
            .as_str()
            .is_some_and(|s| !s.trim().is_empty())
}

fn signed_out(status: &str) -> bool {
    status
        .trim()
        .trim_end_matches('.')
        .replace('-', " ")
        .eq_ignore_ascii_case("No logged in user found")
}

// Parse only the scope list. Never include provider output, account names
// or unrecognized strings in diagnostics, even when the format changes.
fn missing_scopes(status: &str) -> Option<Vec<&'static str>> {
    let mut lines = status.lines().map(str::trim);
    lines.find(|line| *line == "Granted the following scopes:")?;
    let mut granted = std::collections::HashSet::new();
    for line in lines {
        if line.is_empty() || line.starts_with("Logged in as ") {
            break;
        }
        let scope = line.strip_prefix("- https://www.googleapis.com/auth/")?;
        if scope.is_empty() || scope.contains(char::is_whitespace) {
            return None;
        }
        granted.insert(scope);
    }
    if granted.is_empty() {
        return None;
    }
    let missing: Vec<_> = EDIT_SCOPES
        .iter()
        .copied()
        .filter(|name| !granted.contains(name))
        .collect();
    // The full selection includes userinfo.profile, so an enrollment with
    // all of its scopes should also identify a signed-in user.
    if missing.is_empty()
        && !status.lines().any(|line| {
            line.trim()
                .strip_prefix("Logged in as ")
                .is_some_and(|s| !s.is_empty())
        })
    {
        return None;
    }
    Some(missing)
}

fn edit_status(row: &mut Row, status: &str, drive: bool, mail: bool) {
    let reads = match (drive, mail) {
        (true, true) => "Drive and Gmail reads passed.",
        (true, false) => "Drive passed. Gmail read unverified.",
        (false, true) => "Gmail passed. Drive read unverified.",
        (false, false) => "Drive and Gmail reads unverified.",
    };
    match missing_scopes(status) {
        None => {
            row.auth = "scopes unknown";
            row.next = format!("{reads} Review gwscli auth status before requesting access.");
        }
        Some(missing) if !missing.is_empty() => {
            result(row, false, "missing scopes");
            row.next = format!(
                "{reads} Missing {}. Run setup login google for edit access.",
                missing.join(", ")
            );
        }
        Some(_) if !drive || !mail => {
            row.auth = "reads unverified";
            row.next =
                format!("{reads} Scopes present. Check the network and enabled Workspace APIs.");
        }
        Some(_) => {
            result(row, true, "scopes verified");
            row.next =
                "Drive and Gmail reads passed. Edit scopes present. No writes tested.".into();
        }
    }
}

fn verify(p: &Provider, s: &Selection, row: &mut Row) -> io::Result<()> {
    let gmail = s.google_edit || s.google_gmail;
    let drive = page(&response(p, p.probe)?, "files");
    let mail = gmail && page(&response(p, GMAIL_PROBE)?, "threads");
    if s.google_edit || (!drive && !mail) {
        let out = response(p, &["auth", "status"])?;
        let status = std::str::from_utf8(&out).unwrap_or_default();
        if !drive && !mail && signed_out(status) {
            result(row, false, "signed out");
            row.next = format!("{SETUP} Then run setup login google.");
        } else if s.google_edit {
            edit_status(row, status, drive, mail);
        } else {
            row.auth = "unverified";
            row.next =
                "Review gwscli auth status, network access and Workspace APIs before retrying."
                    .into();
        }
    } else if drive && (!gmail || mail) {
        result(row, true, "verified");
    } else {
        row.configured = Some(true);
        let (auth, missing) = if drive {
            (DRIVE_ONLY, "Gmail")
        } else {
            (GMAIL_ONLY, "Drive")
        };
        row.auth = auth;
        row.next = format!(
            "Check {missing} APIs and consent. Use setup login google to request only {missing} access."
        );
    }
    Ok(())
}

pub(super) fn check(p: &Provider, s: &Selection, row: &mut Row) {
    row.check = "unknown";
    row.configured = None;
    if verify(p, s, row).is_err() {
        row.auth = "timed out";
        row.next =
            "Check network access and the login keyring before verifying Google again.".into();
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn edit_login_names_exactly_the_selected_services() {
        let p = super::super::PROVIDERS
            .iter()
            .find(|p| p.id == "google")
            .unwrap();
        let s = serde_json::from_value(
            serde_json::json!({"schema":1,"integrations":["google"],"google_edit":true}),
        )
        .unwrap();
        let cmd = login(p, &s, "missing scopes");
        assert_eq!(cmd.get_program(), "gwscli");
        assert_eq!(
            cmd.get_args().collect::<Vec<_>>(),
            [
                "auth", "login", "drive", "gmail", "docs", "sheets", "slides", "calendar", "tasks",
                "people"
            ]
        );
    }

    #[test]
    fn consent_is_incremental_and_never_registers_or_replaces_a_client() {
        let p = super::super::PROVIDERS
            .iter()
            .find(|p| p.id == "google")
            .unwrap();
        for (gmail, state, expected) in [
            (false, "signed out", vec!["drive search_files"]),
            (true, DRIVE_ONLY, vec!["gmail search_threads"]),
            (true, GMAIL_ONLY, vec!["drive search_files"]),
            (
                true,
                "signed out",
                vec!["drive search_files", "gmail search_threads"],
            ),
        ] {
            let s = serde_json::from_value(
                serde_json::json!({"schema":1,"integrations":["google"],"google_gmail":gmail}),
            )
            .unwrap();
            let cmd = login(p, &s, state);
            assert_eq!(cmd.get_program(), "gwscli");
            assert_eq!(
                cmd.get_args().collect::<Vec<_>>(),
                ["auth", "login"]
                    .into_iter()
                    .chain(expected)
                    .collect::<Vec<_>>()
            );
        }
    }
}
