//! Read-only service evidence. Never inspect process arguments or environments.
use serde::Deserialize;
use std::{cell::OnceCell, env, path::Path, process::Command};

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
pub(super) struct Targets {
    macos: Option<Target>,
    linux: Option<Target>,
}

#[derive(Deserialize)]
#[serde(deny_unknown_fields)]
pub(super) struct Target {
    unit: String,
    host: Option<String>,
    /// Exact executable path relative to HOME for an app launched by a login job.
    executable: Option<String>,
}

impl Targets {
    pub(super) fn valid(&self, kind: &str, token: impl Fn(&str) -> bool) -> bool {
        let common = |target: &Target| {
            token(&target.unit)
                && target
                    .host
                    .as_ref()
                    .is_none_or(|h| token(h) && !h.contains('.'))
        };
        (self.macos.is_some() || self.linux.is_some())
            && self.macos.as_ref().is_none_or(|t| {
                kind == "user"
                    && common(t)
                    && t.executable.as_ref().is_none_or(|path| {
                        path.trim() == path
                            && !path.chars().any(char::is_control)
                            && path.split('/').all(|part| !matches!(part, "" | "." | ".."))
                    })
            })
            && self
                .linux
                .as_ref()
                .is_none_or(|t| common(t) && t.executable.is_none())
    }

    fn platform(&self, os: &str) -> Option<&Target> {
        match os {
            "macos" => self.macos.as_ref(),
            "linux" => self.linux.as_ref(),
            _ => None,
        }
    }

    pub(super) fn selected(&self, os: &str, host: Option<&str>) -> Option<&Target> {
        self.platform(os).filter(|t| {
            t.host.as_ref().is_none_or(|expected| {
                host.and_then(|h| h.split('.').next())
                    .is_some_and(|short| short.eq_ignore_ascii_case(expected))
            })
        })
    }
}

pub(super) struct Observation {
    pub(super) state: &'static str,
    loaded: Option<bool>,
}

impl Observation {
    fn known(state: &'static str) -> Self {
        Self {
            state,
            loaded: Some(!matches!(state, "not-loaded" | "app-only")),
        }
    }

    fn unavailable() -> Self {
        Self {
            state: "unavailable",
            loaded: None,
        }
    }

    pub(super) fn check(&self, running: bool) -> &'static str {
        match self.loaded {
            None => "unavailable",
            Some(false) => "failed",
            Some(true) if running && self.state == "unknown" => "unavailable",
            Some(true) if running && self.state != "running" => "failed",
            Some(true) => "passed",
        }
    }
}

/// Query each macOS table at most once per report, only if requested.
#[derive(Default)]
pub(super) struct Snapshot {
    jobs: OnceCell<Option<String>>,
    processes: OnceCell<Option<String>>,
}

fn read(command: &mut Command) -> Option<String> {
    let output = command.env("LC_ALL", "C").output().ok()?;
    output
        .status
        .success()
        .then(|| String::from_utf8_lossy(&output.stdout).into_owned())
}

impl Snapshot {
    pub(super) fn observe(&self, targets: &Targets, kind: &str) -> Observation {
        let Some(target) = targets.platform(env::consts::OS) else {
            return Observation::unavailable();
        };
        if cfg!(target_os = "macos") {
            let list = self
                .jobs
                .get_or_init(|| read(Command::new("/bin/launchctl").arg("list")));
            let Some(jobs) = list else {
                return Observation::unavailable();
            };
            let job = launchd(jobs, &target.unit);
            let Some(relative) = &target.executable else {
                return job;
            };
            let processes = self.processes.get_or_init(|| {
                let uid = rustix::process::getuid().as_raw().to_string();
                read(Command::new("/bin/ps").args(["-U", &uid, "-ww", "-o", "comm="]))
            });
            let home = env::var_os("HOME");
            app(
                job,
                processes.as_deref(),
                home.as_deref().map(Path::new),
                relative,
            )
        } else {
            read(&mut systemd_query(kind, &target.unit))
                .as_deref()
                .map(systemd)
                .unwrap_or_else(Observation::unavailable)
        }
    }
}

fn systemd_query(kind: &str, unit: &str) -> Command {
    let mut command = Command::new("systemctl");
    if kind == "user" {
        command.arg("--user");
    }
    command.args([
        "show",
        "--property=LoadState,ActiveState,SubState,MainPID",
        "--",
        unit,
    ]);
    command
}

fn launchd(table: &str, unit: &str) -> Observation {
    // A bare list contains PID, last exit status and label. Asking for a
    // named job instead can also return environment variables and arguments.
    let mut rows = table.lines();
    if rows.next() != Some("PID\tStatus\tLabel") {
        return Observation::unavailable();
    }
    for row in rows {
        let mut fields = row.splitn(3, '\t');
        let (Some(pid), Some(exit), Some(name)) = (fields.next(), fields.next(), fields.next())
        else {
            continue;
        };
        if name == unit {
            return Observation::known(match (pid, exit) {
                ("-", "0" | "-") => "idle",
                ("-", code) if code.parse::<i32>().is_ok() => "failed",
                (id, _) if id.parse::<u32>().is_ok_and(|pid| pid > 0) => "running",
                _ => "unknown",
            });
        }
    }
    Observation::known("not-loaded")
}

fn app(job: Observation, table: Option<&str>, home: Option<&Path>, relative: &str) -> Observation {
    let (Some(table), Some(home), Some(loaded)) =
        (table, home.filter(|p| p.is_absolute()), job.loaded)
    else {
        return Observation::unavailable();
    };
    let executable = home.join(relative);
    let present = table
        .lines()
        .any(|line| Path::new(line.trim_start()) == executable);
    Observation::known(match (loaded, present) {
        (true, true) => "running",
        (true, false) => "inactive",
        (false, true) => "app-only",
        (false, false) => "not-loaded",
    })
}

fn systemd(fields: &str) -> Observation {
    let get = |key: &str| fields.lines().find_map(|line| line.strip_prefix(key));
    match get("LoadState=") {
        Some("loaded") => (),
        Some("not-found" | "masked" | "error" | "bad-setting") => {
            return Observation::known("not-loaded");
        }
        _ => return Observation::unavailable(),
    }
    let state = match get("ActiveState=") {
        Some("active") if get("SubState=") == Some("running") => {
            if get("MainPID=")
                .and_then(|pid| pid.parse::<u32>().ok())
                .is_some_and(|p| p > 0)
            {
                "running"
            } else {
                "unknown"
            }
        }
        Some("active") => "active",
        Some("inactive") => "inactive",
        Some("failed") => "failed",
        Some("activating") => "activating",
        Some("deactivating") => "deactivating",
        Some("reloading") => "reloading",
        _ => "unknown",
    };
    Observation::known(state)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn systemd_only_requests_service_metadata_for_the_selected_domain() {
        for kind in ["user", "system"] {
            let command = systemd_query(kind, "example.service");
            let mut expected = vec![
                "show",
                "--property=LoadState,ActiveState,SubState,MainPID",
                "--",
                "example.service",
            ];
            if kind == "user" {
                expected.insert(0, "--user");
            }
            assert_eq!(command.get_program(), "systemctl");
            assert!(command.get_args().eq(expected));
        }
    }

    #[test]
    fn selects_only_the_local_host_and_platform() {
        let targets: Targets = serde_json::from_str(
            r#"{
            "macos":{"unit":"example.worker"},
            "linux":{"unit":"worker.service","host":"sample"}
        }"#,
        )
        .unwrap();
        assert_eq!(
            targets.selected("macos", None).unwrap().unit,
            "example.worker"
        );
        assert_eq!(
            targets
                .selected("linux", Some("Sample.local"))
                .unwrap()
                .unit,
            "worker.service"
        );
        assert!(targets.selected("linux", Some("other")).is_none());
        assert!(targets.selected("linux", None).is_none());
        assert!(targets.selected("other", Some("sample")).is_none());
    }

    #[test]
    fn launchd_matches_exact_labels_and_separates_loading_from_running() {
        let list =
            "PID\tStatus\tLabel\n44\t0\texample.worker\n-\t0\texample.open\n-\t9\texample.failed\n";
        assert_eq!(launchd(list, "example.worker").check(true), "passed");
        assert_eq!(launchd(list, "worker").check(false), "failed");
        let idle = launchd(list, "example.open");
        assert_eq!(idle.state, "idle");
        assert_eq!(idle.check(false), "passed");
        assert_eq!(idle.check(true), "failed");
        assert_eq!(launchd(list, "example.failed").state, "failed");
        assert_eq!(
            launchd("unexpected output", "example.worker").check(false),
            "unavailable"
        );
    }

    #[test]
    fn login_app_requires_the_exact_executable_not_a_helper_or_other_copy() {
        let relative = "Apps With Spaces/Example.app/Contents/MacOS/Example";
        let inspect = |state, processes| {
            app(
                Observation::known(state),
                processes,
                Some(Path::new("/home/test")),
                relative,
            )
        };
        let wrong = "/Applications/Example.app/Contents/MacOS/Example\n/home/test/Apps With Spaces/Example.app/Contents/MacOS/Example Helper";
        let exact = "/home/test/Apps With Spaces/Example.app/Contents/MacOS/Example\n";
        assert_eq!(inspect("running", Some(wrong)).state, "inactive");
        assert_eq!(inspect("idle", Some(exact)).check(true), "passed");
        assert_eq!(inspect("not-loaded", Some(exact)).state, "app-only");
        assert_eq!(inspect("not-loaded", Some(exact)).check(true), "failed");
        assert_eq!(inspect("idle", None).check(true), "unavailable");
    }

    #[test]
    fn systemd_requires_a_live_main_process_for_running_checks() {
        let base = "LoadState=loaded\nActiveState=active\n";
        let observed = |s: &str| systemd(&format!("{base}{s}"));
        assert_eq!(
            observed("MainPID=47\nSubState=running\n").check(true),
            "passed"
        );
        assert_eq!(
            observed("MainPID=0\nSubState=running\n").check(true),
            "unavailable"
        );
        assert_eq!(observed("SubState=exited\n").check(true), "failed");
        assert_eq!(observed("SubState=waiting\n").check(false), "passed");
        assert_eq!(systemd("LoadState=not-found\n").state, "not-loaded");
        assert_eq!(
            systemd("ActiveState=failed\nLoadState=loaded").state,
            "failed"
        );
        assert_eq!(systemd("unexpected output").check(false), "unavailable");
    }
}
