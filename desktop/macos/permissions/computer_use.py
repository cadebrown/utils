#!/usr/bin/env python3
"""Read-only computer-use readiness report for OpenCode (MCP declarations and Peekaboo grants).

Never grants permissions, launches apps, or reads credentials. With --live, invokes
`peekaboo permissions --all-sources` with a bounded timeout and no side effects.
"""
import argparse
import json
import os
from pathlib import Path
import subprocess
import sys

FIELDS = {
    "Screen Recording (Required)": "screenRecording",
    "Accessibility (Required)": "accessibility",
    "Event Synthesizing (Optional)": "eventSynthesizing",
}


def parse_permissions(text):
    """Parse `peekaboo permissions --all-sources` output into per-source booleans."""
    sources = {}
    current = None
    for raw in text.splitlines():
        line = raw.strip()
        if line.startswith("Source:"):
            label = line[len("Source:"):].strip().lower()
            current = "bridge" if "bridge" in label else "local"
            sources.setdefault(current, {})
            continue
        for prefix, key in FIELDS.items():
            if line.startswith(prefix + ":") and current is not None:
                value = line[len(prefix) + 1:].strip()
                sources[current][key] = True if value == "Granted" else False if value == "Not Granted" else None
    return sources


def load_servers(path):
    """Read mcp.servers (OpenCode v2) or mcpServers / mcp map from a config file."""
    data = json.loads(Path(path).read_text())
    if "mcp" in data and isinstance(data["mcp"], dict):
        return data["mcp"].get("servers", data["mcp"])
    if "mcpServers" in data:
        return data["mcpServers"]
    return data


def report(servers, permissions, live_attempted=False):
    declared = {"peekaboo": "peekaboo" in servers, "chrome-devtools": "chrome-devtools" in servers}
    # OpenCode launches `peekaboo mcp serve` which delegates UI actions through the bridge when present.
    bridge = permissions.get("bridge") or {}
    local = permissions.get("local") or {}
    native_granted = bool(bridge.get("accessibility") and bridge.get("screenRecording")) or (
        not bridge and bool(local.get("accessibility") and local.get("screenRecording"))
    )
    steps = []
    if not declared["peekaboo"] or not declared["chrome-devtools"]:
        steps.append("Apply the generated opencode-mcp.json declarations (`setup agents connections`) after review.")
    if not native_granted:
        steps.append("Run `peekaboo permissions request accessibility` and `peekaboo permissions request screen-recording`.")
        steps.append("In System Settings → Privacy & Security → Accessibility (Device Control) and Screen & System Audio Recording, enable `peekaboo`.")
    steps.append("Verify with `peekaboo permissions --all-sources` and `opencode mcp list`.")
    return {
        "mcpDeclared": declared,
        "permissions": permissions,
        "livePermissionsChecked": live_attempted,
        "nativeComputerUseReady": native_granted and declared["peekaboo"],
        "browserComputerUseDeclared": declared["chrome-devtools"],
        "nextSteps": steps,
    }


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--config", type=Path, default=Path(os.path.expanduser("~/.config/opencode/opencode.json")))
    parser.add_argument("--live", action="store_true", help="Query `peekaboo permissions --all-sources` read-only")
    parser.add_argument("--json", action="store_true")
    parser.add_argument("--require-native", action="store_true", help="Exit 1 unless native computer use is declared and granted")
    args = parser.parse_args(argv)

    servers = load_servers(args.config) if args.config.exists() else {}
    live_attempted = False
    permissions = {}
    if args.live:
        live_attempted = True
        try:
            result = subprocess.run(["peekaboo", "permissions", "--all-sources"], capture_output=True, text=True, timeout=20, check=False)
            permissions = parse_permissions(result.stdout + "\n" + result.stderr)
        except (OSError, subprocess.TimeoutExpired) as exc:
            print(f"peekaboo permission check unavailable: {type(exc).__name__}", file=sys.stderr)
    result = report(servers, permissions, live_attempted)
    if args.json:
        print(json.dumps(result, indent=2, sort_keys=True))
    else:
        print(f"OpenCode MCP declared: peekaboo={result['mcpDeclared']['peekaboo']} chrome-devtools={result['mcpDeclared']['chrome-devtools']}")
        print(f"Native Peekaboo permissions granted: {result['nativeComputerUseReady']} (live checked={live_attempted})")
        for step in result["nextSteps"]:
            print(f"- {step}")
    if args.require_native and not result["nativeComputerUseReady"]:
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
