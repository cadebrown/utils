#!/usr/bin/env python3
"""Own one persistent Chrome profile for signed-in agent work.

The profile lives outside Chrome's default user-data directory so DevTools can
attach. This command never copies the daily Chrome profile, never prints
cookies or passwords, and never starts Chrome during a status or check.

  agent-chrome status [--json]
  agent-chrome check [--json]
  agent-chrome start
  agent-chrome stop
  agent-chrome setup
  agent-chrome ensure
  agent-chrome mcp-devtools [-- MCP_ARGS...]
  agent-chrome mcp-playwright [-- MCP_ARGS...]
"""

from __future__ import annotations

import argparse
import fcntl
import json
import os
import re
import shutil
import signal
import socket
import subprocess
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path

DEFAULT_PORT = 19222
ONEPASSWORD_EXTENSION = "aeblfdkhhhdcdjpifhhbdiojplfjncoa"
START_TIMEOUT = 20.0
STOP_TIMEOUT = 8.0
TRUE_VALUES = {"1", "true", "yes", "on"}
FALSE_VALUES = {"0", "false", "no", "off"}


class AgentChromeError(Exception):
    pass


def home() -> Path:
    return Path(os.environ.get("HOME") or Path.home())


def env_flag(name: str) -> bool | None:
    raw = os.environ.get(name)
    if raw is None or raw == "":
        return None
    value = raw.strip().lower()
    if value in TRUE_VALUES:
        return True
    if value in FALSE_VALUES:
        return False
    raise AgentChromeError(f"{name} must be a boolean value, not {raw!r}")


def state_root() -> Path:
    override = os.environ.get("AGENT_CHROME_DIR")
    if override:
        return Path(override).expanduser()
    state = os.environ.get("XDG_STATE_HOME")
    root = Path(state).expanduser() if state else home() / ".local/state"
    return root / "agent-chrome"


def profile_dir() -> Path:
    return state_root() / "profile"


def run_dir() -> Path:
    return state_root() / "run"


def debugging_port() -> int:
    raw = os.environ.get("AGENT_CHROME_PORT", str(DEFAULT_PORT))
    try:
        port = int(raw)
    except ValueError as exc:
        raise AgentChromeError(f"AGENT_CHROME_PORT must be an integer, not {raw!r}") from exc
    if not 1024 <= port <= 65535:
        raise AgentChromeError("AGENT_CHROME_PORT must be an unprivileged TCP port")
    return port


def start_timeout() -> float:
    raw = os.environ.get("AGENT_CHROME_START_TIMEOUT", str(START_TIMEOUT))
    try:
        timeout = float(raw)
    except ValueError as exc:
        raise AgentChromeError(
            f"AGENT_CHROME_START_TIMEOUT must be a number, not {raw!r}"
        ) from exc
    if timeout <= 0:
        raise AgentChromeError("AGENT_CHROME_START_TIMEOUT must be positive")
    return timeout


def stop_timeout() -> float:
    raw = os.environ.get("AGENT_CHROME_STOP_TIMEOUT", str(STOP_TIMEOUT))
    try:
        timeout = float(raw)
    except ValueError as exc:
        raise AgentChromeError(
            f"AGENT_CHROME_STOP_TIMEOUT must be a number, not {raw!r}"
        ) from exc
    if timeout <= 0:
        raise AgentChromeError("AGENT_CHROME_STOP_TIMEOUT must be positive")
    return timeout


def default_chrome_dirs() -> list[Path]:
    dirs = [
        home() / "Library/Application Support/Google/Chrome",
        home() / ".config/google-chrome",
        home() / ".config/chromium",
    ]
    resolved = []
    for path in dirs:
        try:
            resolved.append(path.resolve())
        except OSError:
            resolved.append(path)
    return resolved


def assert_safe_profile(path: Path) -> Path:
    resolved = path.expanduser().resolve()
    forbidden = set(default_chrome_dirs())
    if resolved in forbidden or resolved.parent in forbidden:
        raise AgentChromeError(
            "refusing Chrome's default user-data directory; agents need a separate profile"
        )
    return resolved


def chrome_binary() -> Path:
    override = os.environ.get("AGENT_CHROME_BIN")
    candidates = []
    if override:
        candidates.append(Path(override).expanduser())
    candidates.extend(
        [
            home()
            / "Applications/Home Manager Apps/Google Chrome.app/Contents/MacOS/Google Chrome",
            Path("/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"),
            home() / ".nix-profile/bin/google-chrome-stable",
            home() / ".nix-profile/bin/google-chrome",
            Path("/etc/profiles/per-user") / home().name / "bin/google-chrome-stable",
            Path("/run/current-system/sw/bin/google-chrome-stable"),
            Path("/usr/bin/google-chrome-stable"),
            Path("/usr/bin/google-chrome"),
        ]
    )
    for name in ("google-chrome-stable", "google-chrome", "chromium", "chromium-browser"):
        found = shutil.which(name)
        if found:
            candidates.append(Path(found))
    for candidate in candidates:
        if candidate.is_file() and os.access(candidate, os.X_OK):
            return candidate
    raise AgentChromeError(
        "Google Chrome was not found. Set AGENT_CHROME_BIN to the managed Chrome executable."
    )


def graphical_session() -> bool:
    override = env_flag("AGENT_CHROME_GRAPHICAL")
    if override is not None:
        return override
    if sys.platform == "darwin":
        try:
            subprocess.check_output(
                ["launchctl", "print", f"gui/{os.getuid()}"],
                stderr=subprocess.DEVNULL,
            )
            return True
        except (OSError, subprocess.CalledProcessError):
            return False
    return bool(os.environ.get("DISPLAY") or os.environ.get("WAYLAND_DISPLAY"))


def headless_requested(setup: bool = False) -> bool:
    forced = env_flag("AGENT_CHROME_HEADLESS")
    if setup:
        if forced:
            raise AgentChromeError(
                "agent-chrome setup needs a visible Chrome window; unset AGENT_CHROME_HEADLESS"
            )
        if not graphical_session():
            raise AgentChromeError(
                "agent-chrome setup needs a graphical session so a person can sign in"
            )
        return False
    if forced is not None:
        if not forced and not graphical_session():
            raise AgentChromeError(
                "headed agent Chrome needs a graphical session; unset AGENT_CHROME_HEADLESS to allow headless mode"
            )
        return forced
    return not graphical_session()


def cdp_url(port: int | None = None) -> str:
    return f"http://127.0.0.1:{port or debugging_port()}"


def cdp_payload(port: int | None = None) -> dict | None:
    try:
        with urllib.request.urlopen(cdp_url(port) + "/json/version", timeout=0.4) as response:
            payload = json.load(response)
    except (urllib.error.URLError, TimeoutError, json.JSONDecodeError, socket.timeout, OSError):
        return None
    if isinstance(payload, dict) and "webSocketDebuggerUrl" in payload:
        return payload
    return None


def cdp_ready(port: int | None = None) -> bool:
    return cdp_payload(port) is not None


def port_taken(port: int) -> bool:
    with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as sock:
        sock.settimeout(0.2)
        return sock.connect_ex(("127.0.0.1", port)) == 0


def extension_present(profile: Path) -> bool:
    root = profile / "Default" / "Extensions" / ONEPASSWORD_EXTENSION
    return root.is_dir() and any(root.glob("*/manifest.json"))


def google_signed_in(profile: Path) -> bool | None:
    preferences = profile / "Default" / "Preferences"
    if not preferences.is_file():
        return False
    try:
        data = json.loads(preferences.read_text())
    except (OSError, json.JSONDecodeError):
        return None
    account = data.get("account_info")
    return isinstance(account, list) and any(
        isinstance(item, dict) and item.get("email") for item in account
    )


def pid_path() -> Path:
    return run_dir() / "agent-chrome.pid"


def lock_path() -> Path:
    return run_dir() / "agent-chrome.lock"


def log_path() -> Path:
    return run_dir() / "agent-chrome.log"


def ensure_private_dir(path: Path) -> None:
    path.mkdir(parents=True, exist_ok=True)
    os.chmod(path, 0o700)


def process_table() -> list[tuple[int, str]]:
    try:
        output = subprocess.check_output(
            ["ps", "-ww", "-axo", "pid=,command="],
            text=True,
            stderr=subprocess.DEVNULL,
        )
    except (OSError, subprocess.CalledProcessError):
        return []
    rows = []
    for line in output.splitlines():
        stripped = line.strip()
        if not stripped:
            continue
        pid_text, _, command = stripped.partition(" ")
        try:
            pid = int(pid_text)
        except ValueError:
            continue
        rows.append((pid, command.strip()))
    return rows


def process_command(pid: int) -> str:
    for current, command in process_table():
        if current == pid:
            return command
    return ""


def owns_command(command: str, profile: Path) -> bool:
    candidates = []
    for path in (profile, profile.expanduser(), profile.resolve()):
        text = str(path)
        if text not in candidates:
            candidates.append(text)
    for candidate in candidates:
        pattern = r"(?:^|\s)--user-data-dir=(['\"]?)" + re.escape(candidate) + r"\1(?:\s|$)"
        if re.search(pattern, command):
            return True
    return False


def profile_processes(profile: Path) -> list[tuple[int, str]]:
    return [(pid, command) for pid, command in process_table() if owns_command(command, profile)]


def process_is_headless(profile: Path) -> bool:
    return any("--headless" in command for _, command in profile_processes(profile))


def main_processes(profile: Path) -> list[tuple[int, str]]:
    return [(pid, command) for pid, command in profile_processes(profile) if "--type=" not in command]


def launched_without_window(profile: Path) -> bool:
    commands = [command for _, command in main_processes(profile)]
    return bool(commands) and all("--no-startup-window" in command for command in commands)


def main_pid(profile: Path) -> int | None:
    processes = profile_processes(profile)
    mains = [pid for pid, _ in main_processes(profile)]
    if mains:
        return min(mains)
    recorded = read_pid()
    if recorded and any(pid == recorded for pid, _ in processes):
        return recorded
    return processes[0][0] if processes else None


def read_pid() -> int | None:
    path = pid_path()
    if not path.is_file():
        return None
    try:
        pid = int(path.read_text().strip())
    except (OSError, ValueError):
        return None
    return pid if pid > 1 else None


def write_pid(pid: int) -> None:
    ensure_private_dir(run_dir())
    pid_path().write_text(f"{pid}\n")
    os.chmod(pid_path(), 0o600)


def clear_pid() -> None:
    path = pid_path()
    if path.exists():
        path.unlink()


class ProfileLock:
    def __enter__(self):
        ensure_private_dir(state_root())
        ensure_private_dir(run_dir())
        self.handle = open(lock_path(), "a+")
        os.chmod(lock_path(), 0o600)
        fcntl.flock(self.handle.fileno(), fcntl.LOCK_EX)
        return self

    def __exit__(self, exc_type, exc, tb):
        fcntl.flock(self.handle.fileno(), fcntl.LOCK_UN)
        self.handle.close()


def owned_browser(profile: Path, port: int) -> bool:
    return bool(profile_processes(profile)) and cdp_ready(port)


def snapshot() -> dict:
    root = assert_safe_profile(state_root())
    profile = assert_safe_profile(profile_dir())
    port = debugging_port()
    processes = profile_processes(profile)
    pid = main_pid(profile)
    running = cdp_ready(port)
    signed_in = google_signed_in(profile)
    headless = bool(processes) and process_is_headless(profile)
    warnings = []
    if profile.is_dir() and not extension_present(profile):
        warnings.append("1Password extension is not installed in the agent profile")
    if signed_in is None:
        warnings.append("could not read whether the agent profile is signed in to Google")
    elif not signed_in:
        warnings.append("agent profile is not signed in to Google")
    if headless:
        warnings.append("agent Chrome is running headless; setup and 1Password unlock need a display")
    return {
        "root": str(root),
        "profile": str(profile),
        "port": port,
        "browserUrl": cdp_url(port),
        "profileExists": profile.is_dir(),
        "running": running,
        "ownedProcess": bool(processes),
        "headless": headless,
        "graphicalSession": graphical_session(),
        "pid": pid,
        "onePasswordExtension": extension_present(profile),
        "googleSignedIn": bool(signed_in),
        "googleSignInKnown": signed_in is not None,
        "warnings": warnings,
        "chrome": None,
    }


def require_owned_or_idle(profile: Path, port: int) -> None:
    running = cdp_ready(port)
    owned = bool(profile_processes(profile))
    if running and not owned:
        raise AgentChromeError(
            f"{cdp_url(port)} is already serving DevTools for a different browser"
        )
    if not running and port_taken(port):
        raise AgentChromeError(f"127.0.0.1:{port} is already in use by another process")


def launch_args(binary: Path, profile: Path, port: int, headless: bool, startup_window: bool) -> list[str]:
    command = [
        str(binary),
        f"--user-data-dir={profile}",
        f"--remote-debugging-port={port}",
        "--remote-debugging-address=127.0.0.1",
        "--no-first-run",
        "--no-default-browser-check",
    ]
    if not startup_window:
        command.append("--no-startup-window")
    if headless:
        command.append("--headless=new")
    return command


def signal_pids(pids: list[int], sig: int) -> None:
    for pid in pids:
        try:
            os.kill(pid, sig)
        except OSError:
            pass


def stop_locked(profile: Path) -> None:
    # Ask the browser process to exit first. Signalling helpers as well
    # prevents Chrome from flushing cookies and other profile state.
    processes = profile_processes(profile)
    mains = [pid for pid, _ in main_processes(profile)]
    recorded = read_pid()
    if (
        recorded
        and recorded not in mains
        and owns_command(process_command(recorded), profile)
        and "--type=" not in process_command(recorded)
    ):
        mains.append(recorded)
    targets = mains or [pid for pid, _ in processes]
    signal_pids(targets, signal.SIGTERM)
    deadline = time.time() + stop_timeout()
    while time.time() < deadline and profile_processes(profile):
        time.sleep(0.1)
    signal_pids([pid for pid, _ in profile_processes(profile)], signal.SIGKILL)
    time.sleep(0.1)
    clear_pid()


def needs_restart(profile: Path, setup: bool, headless: bool) -> bool:
    if setup:
        return process_is_headless(profile) or launched_without_window(profile)
    return (not headless) and process_is_headless(profile)


def start(setup: bool = False) -> dict:
    root = assert_safe_profile(state_root())
    profile = assert_safe_profile(profile_dir())
    port = debugging_port()
    headless = headless_requested(setup=setup)
    binary = chrome_binary()
    with ProfileLock():
        if owned_browser(profile, port):
            if needs_restart(profile, setup, headless):
                stop_locked(profile)
            else:
                state = snapshot()
                state["chrome"] = str(binary)
                return state
        require_owned_or_idle(profile, port)
        ensure_private_dir(root)
        ensure_private_dir(profile)
        ensure_private_dir(run_dir())
        log = open(log_path(), "ab")
        os.chmod(log_path(), 0o600)
        try:
            process = subprocess.Popen(
                launch_args(binary, profile, port, headless, startup_window=setup),
                stdout=log,
                stderr=log,
                start_new_session=True,
            )
        finally:
            log.close()
        write_pid(process.pid)
        deadline = time.time() + start_timeout()
        while time.time() < deadline:
            if process.poll() is not None and not profile_processes(profile):
                clear_pid()
                raise AgentChromeError(
                    f"agent Chrome exited before DevTools came up; see {log_path()}"
                )
            if owned_browser(profile, port):
                pid = main_pid(profile) or process.pid
                write_pid(pid)
                state = snapshot()
                state["chrome"] = str(binary)
                return state
            time.sleep(0.1)
        stop_locked(profile)
        raise AgentChromeError(f"agent Chrome did not open DevTools on {cdp_url(port)}")


def stop() -> dict:
    profile = assert_safe_profile(profile_dir())
    if not state_root().exists() and not profile_processes(profile):
        return snapshot()
    with ProfileLock():
        stop_locked(profile)
    return snapshot()


def ensure() -> dict:
    profile = assert_safe_profile(profile_dir())
    port = debugging_port()
    headless = headless_requested()
    if owned_browser(profile, port) and (headless or not process_is_headless(profile)):
        return snapshot()
    return start()


def emit(state: dict, as_json: bool) -> None:
    if as_json:
        json.dump(state, sys.stdout, indent=2)
        sys.stdout.write("\n")
        return
    print(f"profile: {state['profile']}")
    owner = "owned" if state["ownedProcess"] else "not owned"
    mode = "headless" if state["headless"] else "headed"
    print(
        f"devtools: {state['browserUrl']} ({'up' if state['running'] else 'down'}, {owner}, {mode})"
    )
    print(f"1Password extension: {'present' if state['onePasswordExtension'] else 'missing'}")
    if not state.get("googleSignInKnown", True):
        print("Google sign-in: unknown")
    else:
        print(f"Google sign-in: {'present' if state['googleSignedIn'] else 'not signed in'}")


def check(as_json: bool) -> int:
    state = snapshot()
    problems = []
    if not state["profileExists"]:
        problems.append("profile directory is missing; run agent-chrome setup")
    if state["running"] and not state["ownedProcess"]:
        problems.append("DevTools is up for a different browser on the agent Chrome port")
    state["ok"] = not problems
    state["problems"] = problems
    if as_json:
        emit(state, True)
    else:
        emit(state, False)
        for problem in problems:
            print(f"problem: {problem}")
        for warning in state["warnings"]:
            print(f"warning: {warning}")
        if not problems:
            print("agent Chrome profile is ready")
    return 0 if not problems else 1


def setup() -> int:
    state = start(setup=True)
    emit(state, False)
    print()
    print("One-time setup in this Chrome window:")
    print("1. Sign in to the personal Google account if you want bookmarks and Chrome settings.")
    print("2. Install and pin the 1Password extension, then connect it to the desktop app.")
    print("3. Sign in to the sites agents should reuse.")
    print("Leave this Chrome running, or let the next agent browser session start it again.")
    print("Sessions stay in this profile. They do not copy from daily Chrome.")
    print("Headless agent sessions can reuse the cookies, but 1Password unlock still needs a display.")
    return 0


def mcp_binary(kind: str) -> str:
    if kind == "devtools":
        override = os.environ.get("AGENT_CHROME_DEVTOOLS_MCP")
        found = override or shutil.which("chrome-devtools-mcp")
        if not found:
            raise AgentChromeError(
                "chrome-devtools-mcp is required; install the workstation package instead of fetching it at runtime"
            )
        return found
    override = os.environ.get("AGENT_CHROME_PLAYWRIGHT_MCP")
    found = override or shutil.which("playwright-mcp")
    if not found:
        raise AgentChromeError("playwright-mcp is required for the shared agent browser")
    return found


def mcp_command(kind: str, extra: list[str]) -> list[str]:
    binary = mcp_binary(kind)
    if kind == "devtools":
        return [
            binary,
            "--no-usage-statistics",
            "--no-performance-crux",
            "--backgroundNewPages",
            f"--browserUrl={cdp_url()}",
            *extra,
        ]
    return [binary, f"--cdp-endpoint={cdp_url()}", *extra]


def run_mcp(kind: str, extra: list[str]) -> None:
    ensure()
    command = mcp_command(kind, extra)
    os.environ.setdefault("CHROME_DEVTOOLS_MCP_NO_UPDATE_CHECKS", "1")
    os.environ.setdefault("CHROME_DEVTOOLS_MCP_NO_USAGE_STATISTICS", "1")
    os.execvp(command[0], command)


def parse(argv: list[str]) -> argparse.Namespace:
    parser = argparse.ArgumentParser(prog="agent-chrome", description=__doc__)
    parser.add_argument(
        "command",
        choices=[
            "status",
            "check",
            "start",
            "stop",
            "setup",
            "ensure",
            "mcp-devtools",
            "mcp-playwright",
        ],
    )
    parser.add_argument("--json", action="store_true")
    parser.add_argument("mcp_args", nargs=argparse.REMAINDER)
    as_json = "--json" in argv
    cleaned = [arg for arg in argv if arg != "--json"]
    args = parser.parse_args(cleaned)
    args.json = as_json
    return args


def main(argv: list[str] | None = None) -> int:
    args = parse(sys.argv[1:] if argv is None else argv)
    extra = args.mcp_args[1:] if args.mcp_args[:1] == ["--"] else args.mcp_args
    try:
        if args.command == "status":
            emit(snapshot(), args.json)
            return 0
        if args.command == "check":
            return check(args.json)
        if args.command == "start":
            emit(start(), args.json)
            return 0
        if args.command == "ensure":
            emit(ensure(), args.json)
            return 0
        if args.command == "stop":
            emit(stop(), args.json)
            return 0
        if args.command == "setup":
            return setup()
        if args.command == "mcp-devtools":
            run_mcp("devtools", extra)
        if args.command == "mcp-playwright":
            run_mcp("playwright", extra)
    except AgentChromeError as exc:
        print(f"agent-chrome: {exc}", file=sys.stderr)
        return 2
    return 2


if __name__ == "__main__":
    sys.exit(main())
