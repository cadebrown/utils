#!/usr/bin/env python3
"""Report client presence and selected non-secret config fields without invoking clients."""
import argparse
import json
import os
import re
from pathlib import Path
import shutil
import sys

# Only these keys and scalar values are reported. Never traverse arbitrary config.
SAFE_FIELDS = {
    "gemini-cli": ("selectedAuthType",),  # authentication method, never credentials
    "zed": ("vim_mode",),
}


def plugin_inventory(home, spec):
    relative = spec.get("pluginFile")
    if not relative:
        return {"status": "unsupported"}
    path = Path(relative)
    if path.is_absolute() or ".." in path.parts:
        raise ValueError("invalid plugin inventory path")
    path = home / path
    if not path.is_file():
        return {"status": "absent"}
    try:
        if path.stat().st_size > 1048576:
            raise ValueError("inventory exceeds size limit")
        data = json.loads(path.read_text(encoding="utf-8"))
        fmt = spec.get("pluginFormat")
        if fmt == "claude-enabled" and isinstance(data, dict):
            enabled = data.get("enabledPlugins", {})
            if not isinstance(enabled, dict):
                raise ValueError("invalid plugin map")
            entries = [(key, value) for key, value in enabled.items() if isinstance(value, bool)]
        elif fmt == "editor-extensions" and isinstance(data, list):
            entries = [(item.get("identifier", {}).get("id"), None)
                       for item in data if isinstance(item, dict) and isinstance(item.get("identifier"), dict)]
        else:
            raise ValueError("unsupported plugin format")
        entries = [(key, value) for key, value in entries
                   if isinstance(key, str) and re.fullmatch(r"[A-Za-z0-9_.@-]{1,160}", key)]
        if len(entries) > 500:
            raise ValueError("inventory exceeds entry limit")
        return {"status": "present", "plugins": [{"id": key, "enabled": value} for key, value in sorted(entries)]}
    except (OSError, ValueError, UnicodeError, TypeError):
        return {"status": "unreadable"}


def inspect(registry, home):
    result = {}
    for name, spec in sorted(registry.items()):
        entry = {"command_present": bool(shutil.which(spec["command"])), "config": "unlisted"}
        relative = spec.get("config")
        if relative:
            path = Path(relative)
            if path.is_absolute() or ".." in path.parts:
                raise ValueError(f"invalid relative config path for {name}")
            config = home / path
            entry["config"] = "present" if config.is_file() else "absent"
            if entry["config"] == "present" and name in SAFE_FIELDS and config.suffix == ".json":
                try:
                    if config.stat().st_size > 1048576:
                        raise ValueError("config exceeds size limit")
                    data = json.loads(config.read_text(encoding="utf-8"))
                    if isinstance(data, dict):
                        entry["fields"] = {key: data[key] for key in SAFE_FIELDS[name]
                                           if key in data and isinstance(data[key], bool)}
                except (OSError, ValueError, UnicodeError):
                    entry["config"] = "unreadable"
        entry["plugins"] = plugin_inventory(home, spec)
        result[name] = entry
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--registry", default=os.environ.get("HARNESS_REGISTRY"), required=not os.environ.get("HARNESS_REGISTRY"))
    parser.add_argument("--home", type=Path, default=Path.home(), help="home to inspect (default: current home)")
    args = parser.parse_args()
    try:
        registry = json.loads(Path(args.registry).read_text(encoding="utf-8"))
        print(json.dumps(inspect(registry, args.home), indent=2, sort_keys=True))
    except (OSError, ValueError, KeyError, TypeError) as error:
        print(f"harness-inspect: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
