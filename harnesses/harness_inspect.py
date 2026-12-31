#!/usr/bin/env python3
"""Keep the original harness-inspect arguments and JSON layout on the shared scanner."""
import argparse
import json
import os
from pathlib import Path
import re
import stat
import subprocess
import sys


def local_file(home, parts):
    """Open components relative to a private root without following links."""
    flags = os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK
    fd = os.open(home, flags | os.O_DIRECTORY)
    try:
        for name in parts:
            if not re.fullmatch(r"[a-zA-Z0-9_][a-zA-Z0-9_.-]*", name.lstrip(".")) or name in (".", ".."):
                raise ValueError("invalid plugin path")
            child = os.open(name, flags, dir_fd=fd)
            os.close(fd)
            fd = child
        info = os.fstat(fd)
        if stat.S_ISDIR(info.st_mode):
            return bool(os.listdir(fd))
        if not stat.S_ISREG(info.st_mode) or info.st_size > 4 * 1024 * 1024:
            raise ValueError("invalid plugin registry")
        with os.fdopen(fd, "rb", closefd=False) as f:
            return json.load(f)
    finally:
        os.close(fd)


def plugin_plan(home, policy, clients):
    """Return only selected IDs and status. A cache is not a load test."""
    if policy.get("schemaVersion") != 1:
        raise ValueError("invalid plugin policy")
    try:
        installed = local_file(home, [".claude", "plugins", "installed_plugins.json"])["plugins"]
        if not isinstance(installed, dict):
            raise ValueError("invalid plugin registry")
    except FileNotFoundError:
        installed = {}
    except (KeyError, ValueError, OSError, TypeError):
        installed = None
    result = []
    for identifier, choice in sorted(policy["entries"].items()):
        client, mode = choice["client"], choice["mode"]
        if (client not in ("codex", "claude-code") or mode not in ("bundled", "native", "review")
                or not re.fullmatch(r"[A-Za-z0-9_-]+@[A-Za-z0-9_-]+", identifier)):
            raise ValueError("invalid plugin selection")
        name, market = identifier.split("@")
        if market != choice["marketplace"]:
            raise ValueError("invalid marketplace")
        actual = clients[client]["plugins"]
        records = [item for item in actual.get("plugins", []) if item["id"] == identifier]
        if actual["status"] not in ("present", "absent") or len(records) > 1:
            setting = "unknown"
        elif not records:
            setting = "absent"
        else:
            setting = {True: "enabled", False: "disabled", None: "unknown"}[records[0]["enabled"]]
        if client == "codex":
            try:
                exists = local_file(home, [".codex", "plugins", "cache", market, name])
                evidence = "cache" if exists is True else "unknown"
            except FileNotFoundError:
                evidence = "absent"
            except (OSError, ValueError):
                evidence = "unknown"
        else:
            entries = installed.get(identifier, []) if installed is not None else None
            if not isinstance(entries, list) or any(not isinstance(i, dict) for i in entries):
                evidence = "unknown"
            else:
                evidence = "user receipt" if any(i.get("scope") == "user" for i in entries) else "absent"
        result.append({"id": identifier, "client": client, "mode": mode,
                       "preference": setting, "evidence": evidence})
    return {"schemaVersion": 1, "selections": result}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--registry", default=os.environ.get("HARNESS_REGISTRY"))
    parser.add_argument("--home", type=Path, default=Path.home(), help="home to inspect")
    parser.add_argument("--plugin-plan", action="store_true",
                        help="compare selected plugin owners, preference flags and local installation evidence")
    parser.add_argument("--policy", type=Path, help="explicit generated plugin-policy.json for --plugin-plan")
    args = parser.parse_args()
    if args.policy and not args.plugin_plan:
        parser.error("--policy requires --plugin-plan")
    command = [os.environ.get("SETUP_BIN", "setup"), "agents", "plugins",
               "--json", "--home", args.home]
    if args.registry:
        command.extend(["--registry", args.registry])
    try:
        result = subprocess.run(command, stdout=subprocess.PIPE, check=False)
        # The original inspector reported incomplete probes in-band.
        if result.returncode not in (0, 1):
            return 1
        report = json.loads(result.stdout)
        if report["schemaVersion"] != 1:
            raise ValueError
        clients = {}
        for name, entry in report["harnesses"].items():
            plugins = entry["plugins"]
            inventory = {"status": plugins["status"]}
            if plugins["status"] == "present":
                inventory["plugins"] = [
                    {"id": item["id"], "enabled": item["enabled"]}
                    for item in plugins["entries"]
                ]
            clients[name] = {"command_present": entry["commandPresent"],
                             "config": entry["config"], "plugins": inventory}
        if args.plugin_plan:
            path = args.policy or args.home / ".config/agents/plugin-policy.json"
            if not path.is_file() or path.stat().st_size > 1024 * 1024:
                print("harness-inspect: expected a generated plugin-policy.json", file=sys.stderr)
                return 1
            clients = plugin_plan(args.home, json.loads(path.read_text()), clients)
        print(json.dumps(clients, indent=2, sort_keys=True))
        return 0
    except (OSError, ValueError, KeyError, TypeError, AttributeError):
        print("harness-inspect: a compatible setup binary is required", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
