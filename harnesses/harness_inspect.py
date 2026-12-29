#!/usr/bin/env python3
"""Keep the original harness-inspect arguments and JSON layout on the shared scanner."""
import argparse
import json
import os
from pathlib import Path
import subprocess
import sys


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--registry", default=os.environ.get("HARNESS_REGISTRY"))
    parser.add_argument("--home", type=Path, default=Path.home(), help="home to inspect")
    args = parser.parse_args()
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
        print(json.dumps(clients, indent=2, sort_keys=True))
        return 0
    except (OSError, ValueError, KeyError, TypeError):
        print("harness-inspect: a compatible setup binary is required", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
