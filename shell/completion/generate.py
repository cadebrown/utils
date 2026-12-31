"""Compile selected Carapace specs into plain, inert argument tables."""
import json
import re
import subprocess
import sys
from pathlib import Path

import yaml

# Keys in the evaluated package inventory sometimes differ from their binaries.
PROVIDERS = {
    "1password-cli": ["op"], "awscli2": ["aws"], "claude-code": ["claude"],
    "elan": ["lake"], "google-cloud-sdk": ["gcloud", "bq"], "helix": ["hx"],
    "nodejs": ["node", "npm", "npx"], "nodejs-slim": ["node", "npm", "npx"],
    "nushell": ["nu"], "ripgrep": ["rg"], "rustup": ["cargo", "rustc"],
    "bash-interactive": ["bash"],
}
NAME = re.compile(r"[A-Za-z0-9_][A-Za-z0-9_.+-]*")
OPTION = re.compile(r"-{1,2}[A-Za-z0-9][A-Za-z0-9_-]*")


def options(mapping):
    for label in mapping or {}:
        if "&" in label:
            continue
        for name in label.rstrip("=*?!").split(","):
            name = name.strip()
            if OPTION.fullmatch(name):
                yield name, "=" in label


def collect(table, route, spec, persistent=None):
    inherited = {**(persistent or {}), **dict(options(spec.get("persistentflags")))}
    table[route] = {**inherited, **dict(options(spec.get("flags")))}
    for sub in spec.get("commands") or []:
        name = sub["name"].strip().partition(" ")[0]
        if NAME.fullmatch(name) and sub.get("hidden") != "true":
            table[route][name] = False
            collect(table, route + " " + name, sub, inherited)


def generate(out, packages, carapace, extra):
    # No bridges, app clients, user specs, project files or shell evaluation.
    def export(*args):
        return subprocess.check_output(
            [carapace, *args], cwd=out,
            env={"HOME": str(out), "PATH": "", "XDG_CONFIG_HOME": str(out)},
            text=True, timeout=10,
        )

    known = json.loads(export("--list"))
    selected = {cmd for package in packages for cmd in [package, *PROVIDERS.get(package, [])]
                if NAME.fullmatch(cmd)}
    commands = []
    for cmd in sorted(selected):
        routes = {}
        if cmd in known:
            collect(routes, cmd, yaml.load(export(cmd, "spec"), Loader=yaml.BaseLoader))
        for route, additions in extra.items():
            if route.split()[0] != cmd:
                continue
            parent = cmd
            for part in route.split()[1:]:
                assert NAME.fullmatch(part), part
                routes.setdefault(parent, {})[part] = False
                parent += " " + part
            row = routes.setdefault(route, {})
            for item in additions.split():
                value = item.endswith("=")
                name = item.removesuffix("=")
                assert NAME.fullmatch(name) or OPTION.fullmatch(name), name
                row[name] = value
        if not routes.get(cmd):
            continue
        commands.append(cmd)
        with (out / "routes" / cmd).open("w") as stream:
            for key, values in sorted(routes.items()):
                choices = " ".join(sorted(values))
                takes_value = " ".join(sorted(k for k, v in values.items() if v))
                print(key, choices, takes_value, sep="\t", file=stream)
        # Shell definitions are autoloaded by native completion paths.
        (out / "fish" / f"{cmd}.fish").write_text(
            f"complete -c {cmd} -a '(__setup_offline_choices)'\n")
        (out / "bash" / "completions" / cmd).write_text(
            f"complete -o default -F _setup_offline_choices {cmd}\n")
    (out / "commands").write_text("\n".join(commands) + "\n")


if __name__ == "__main__":
    output = Path(sys.argv[1])
    for name in ("routes", "fish", "bash/completions"):
        (output / name).mkdir(parents=True)
    generate(output, json.loads(Path(sys.argv[2]).read_text()), sys.argv[3],
             json.loads(Path(sys.argv[4]).read_text()))
