# /// script
# requires-python = ">=3.11"
# dependencies = []
# ///
"""Inspect studio resources and plan jobs. No editor or plug-in is loaded."""

import argparse
import json
import os
import plistlib
import re
import shutil
import subprocess
import sys
import tomllib
import xml.etree.ElementTree as ET
from collections import Counter
from pathlib import Path
from xml.parsers.expat import ExpatError

FORMATS = {"AU": "Components", "VST": "VST", "VST3": "VST3"}
SUFFIX = {"AU": ".component", "VST": ".vst", "VST3": ".vst3"}
RESOURCES = (
    "Projects",
    "Projects/Backup",
    "Projects/Templates",
    "Presets",
    "Presets/Plugin database",
    "Settings/Hardware",
    "Audio",
)


def app(key):
    """Only consider the installation accepted by the managed verifier."""
    exe = os.environ.get("STUDIO_VERIFIER") or shutil.which("workstation-mac-apps")
    if not exe or not Path(exe).is_absolute():
        raise ValueError("Install the managed workstation-mac-apps verifier.")
    result = subprocess.run(
        [exe, "check", key],
        capture_output=True,
        text=True,
        check=False,
        stdin=subprocess.DEVNULL,
        timeout=120,
    )
    fields = result.stdout.rstrip("\n").split("\t")
    if (
        result.returncode
        or len(fields) != 4
        or fields[0] != key
        or fields[3] != "verified"
        or not Path(fields[1]).is_absolute()
    ):
        raise ValueError(
            f"Review the installation with workstation-mac-apps check {key}"
        )
    return {"bundle": fields[1], "version": fields[2].removeprefix("Unity version ")}


def plugins(home, system=Path("/Library")):
    """Bound scans to vendor folders. Never descend into a plugin or follow links."""
    records, issues = [], Counter()
    for scope, root in (("system", system), ("user", home / "Library")):
        for kind, folder in FORMATS.items():
            start = root / "Audio/Plug-Ins" / folder
            if not start.exists():
                continue
            if start.resolve() != start:
                issues["linkedDirectories"] += 1
                continue
            pending = [(start, 0)]
            while pending:
                current, depth = pending.pop()
                try:
                    children = sorted(current.iterdir())
                except OSError:
                    issues["unreadableDirectories"] += 1
                    continue
                for path in children:
                    if path.name.startswith("."):
                        continue
                    if path.is_symlink():
                        issues["linkedEntries"] += 1
                        continue
                    if path.suffix.lower() == SUFFIX[kind]:
                        entry = {"name": path.stem, "format": kind, "scope": scope}
                        records.append(entry)
                        try:
                            p = path / "Contents/Info.plist"
                            if (
                                p.resolve() != p
                                or not p.is_file()
                                or p.stat().st_size > 2**20
                            ):
                                raise ValueError()
                            info = plistlib.loads(p.read_bytes())
                            for field, key in (
                                ("id", "CFBundleIdentifier"),
                                ("version", "CFBundleShortVersionString"),
                                ("build", "CFBundleVersion"),
                            ):
                                if isinstance(info, dict) and isinstance(
                                    info.get(key), str
                                ):
                                    entry[field] = info[key]
                            if not entry.get("id") or not (
                                entry.get("version") or entry.get("build")
                            ):
                                raise ValueError()
                            if not entry.get("version"):
                                issues["buildOnly"] += 1
                        except (
                            OSError,
                            ValueError,
                            plistlib.InvalidFileException,
                            ExpatError,
                            OverflowError,
                        ):
                            issues["incompleteMetadata"] += 1
                    elif path.is_dir():
                        if depth >= 6:
                            issues["depthLimit"] += 1
                        else:
                            pending.append((path, depth + 1))
    return records, dict(issues)


def check_requirements(path, entries, resources):
    wanted = tomllib.loads(read_metadata(path.parent.resolve() / path.name))
    folders = wanted.get("folders", [])
    plugins_wanted = wanted.get("plugins", [])
    if (
        set(wanted) - {"folders", "plugins"}
        or not isinstance(folders, list)
        or not isinstance(plugins_wanted, list)
        or not (folders or plugins_wanted)
        or any(f not in RESOURCES for f in folders)
    ):
        raise ValueError("Check the folder and plugin lists against the example TOML.")
    issues = [{"folder": f, "issue": "missing"} for f in folders if not resources[f]]
    for i, item in enumerate(plugins_wanted):
        if (
            not isinstance(item, dict)
            or set(item) - {"id", "format", "version", "build"}
            or not all(isinstance(v, str) and v.strip() for v in item.values())
            or item.get("format") not in FORMATS
            or not item.get("id")
        ):
            raise ValueError(
                "Each plugin needs format, id and optionally version or build."
            )
        matches = [
            e
            for e in entries
            if item["format"] == e["format"] and e.get("id") == item["id"]
        ]
        if len(matches) != 1:
            issues.append(
                {"pluginIndex": i, "issue": "ambiguous" if matches else "missing"}
            )
        else:
            for field in ("version", "build"):
                if field in item and matches[0].get(field) != item[field]:
                    issues.append({"pluginIndex": i, "issue": f"{field} mismatch"})
    return issues


def inventory(home, data_root, detailed, requirements):
    root = data_root or home / "Documents/Image-Line/FL Studio"
    entries, issues = plugins(home)
    ids = Counter((e["format"], e["id"]) for e in entries if e.get("id"))
    info = {
        "flData": {k: (root / k).is_dir() for k in RESOURCES},
        "plugins": {k: sum(e["format"] == k for e in entries) for k in FORMATS},
        "duplicatePluginIdsWithinFormat": sum(1 for n in ids.values() if n > 1),
        "scanNotes": issues,
    }
    if detailed:
        info["bundles"] = entries
    if requirements:
        info["requirementsIssues"] = check_requirements(
            requirements, entries, info["flData"]
        )
    return info


def fl_plan(project, install):
    """Single file in a staged directory. No bulk recursion or output overwrite."""
    if (
        project.is_symlink()
        or not project.is_file()
        or project.suffix.lower() != ".flp"
        or not project.stat().st_size
    ):
        raise ValueError("Select one regular .flp file in a staged copy.")
    project = project.resolve(strict=True)
    dest = project.with_suffix(".wav")
    if any(p.name.casefold() == dest.name.casefold() for p in project.parent.iterdir()):
        raise ValueError("WAV target exists. Prepare a fresh staging directory.")
    return {
        "editor": install["version"],
        "expectedOutput": str(dest),
        "argv": [
            "/usr/bin/open",
            install["bundle"],
            "--args",
            "-R",
            "-Ewav",
            "-F" + str(project),
        ],
    }


def read_metadata(path):
    if path.resolve() != path or not path.is_file() or path.stat().st_size > 2**20:
        raise ValueError(
            "Expected a regular metadata file of at most 1 MiB without links."
        )
    return path.read_text(encoding="utf-8-sig")


def unity_plan(project, output, mode, install):
    project = project.resolve(strict=True)
    output = output.resolve(strict=True)
    if not (project / "Assets").is_dir():
        raise ValueError("Choose the project root containing Assets.")
    version = read_metadata(project / "ProjectSettings/ProjectVersion.txt")
    versions = [
        value.strip()
        for value in re.findall(r"^m_EditorVersion:(.*)$", version, re.MULTILINE)
    ]
    if versions != [install["version"]]:
        raise ValueError(
            "Project version differs from the managed Editor or is ambiguous. Review before opening."
        )
    if os.path.lexists(project / "Temp/UnityLockfile"):
        raise ValueError("Check the project lock and current Editor session first.")
    if not output.is_dir() or output.is_relative_to(project) or any(output.iterdir()):
        raise ValueError("Choose a fresh empty result directory outside the project.")
    dependencies = json.loads(read_metadata(project / "Packages/manifest.json"))
    if not isinstance(dependencies, dict) or not isinstance(
        dependencies.get("dependencies"), dict
    ):
        raise TypeError("Expected a Unity package manifest with dependencies.")
    direct = "com.unity.test-framework" in dependencies["dependencies"]
    editor = Path(install["bundle"]) / "Contents/MacOS/Unity"
    if (
        editor.resolve() != editor
        or not editor.is_file()
        or not os.access(editor, os.X_OK)
    ):
        raise ValueError(
            "The selected Unity Editor executable is missing or inaccessible."
        )
    return {
        "editor": versions[0],
        "testFrameworkDirectDependency": direct,
        "argv": [
            str(editor),
            "-batchmode",
            "-projectPath",
            str(project),
            "-runTests",
            "-testPlatform",
            mode,
            "-testResults",
            str(output / "results.xml"),
            "-logFile",
            str(output / "editor.log"),
        ],
    }


def test_report(path):
    """Report aggregate NUnit 3 results only, excluding project logs and names."""
    if path.is_symlink() or not path.is_file() or path.stat().st_size > 64 * 1024**2:
        raise ValueError("Select a regular NUnit 3 XML file up to 64 MiB.")
    text = path.read_text(encoding="utf-8-sig")
    if "<!DOCTYPE" in text or "<!ENTITY" in text:
        raise ValueError("Unexpected declaration in test results.")
    root = ET.fromstring(text)
    counts = ("total", "passed", "failed", "inconclusive", "skipped")
    if root.tag != "test-run" or not all(
        re.fullmatch(r"[0-9]{1,10}", root.get(key, "")) for key in counts
    ):
        raise ValueError("Expected NUnit 3 test-run totals.")
    stats = {key: int(root.get(key)) for key in counts}
    if stats["total"] != sum(stats[k] for k in counts[1:]):
        raise ValueError("Inconsistent test totals.")
    passed = root.get("result") == "Passed" and stats["total"] == stats["passed"] > 0
    return {"allPassed": passed, "counts": stats}


def main():
    parser = argparse.ArgumentParser(prog="studio-inspect", description=__doc__)
    cmds = parser.add_subparsers(dest="operation", required=True)
    status = cmds.add_parser(
        "inventory", help="Check managed apps and count plug-in bundles"
    )
    status.add_argument(
        "--plugins", action="store_true", help="Include names, bundle IDs and versions"
    )
    status.add_argument(
        "--fl-data", type=Path, help="FL Studio user data folder override"
    )
    status.add_argument(
        "--requirements", type=Path, help="Compare with a private TOML resource list"
    )
    fl = cmds.add_parser(
        "fl-plan", help="Plan a single WAV export beside a staged FLP file"
    )
    fl.add_argument("project", type=Path)
    unity = cmds.add_parser("unity-plan", help="Plan tests using the matching Editor")
    unity.add_argument("project", type=Path)
    unity.add_argument(
        "--results",
        type=Path,
        required=True,
        help="Existing empty folder outside project",
    )
    unity.add_argument("--mode", choices=("EditMode", "PlayMode"), default="EditMode")
    report = cmds.add_parser(
        "unity-results", help="Verify NUnit 3 test totals without printing logs"
    )
    report.add_argument("results", type=Path)
    args = parser.parse_args()
    result = {"schemaVersion": 1, "operation": args.operation}
    try:
        if args.operation == "unity-results":
            result.update(test_report(args.results))
        elif args.operation == "inventory":
            result.update(
                inventory(Path.home(), args.fl_data, args.plugins, args.requirements)
            )
            result["apps"] = {}
            for key in ("fl-studio", "unity-editor", "unity-hub"):
                try:
                    result["apps"][key] = app(key)["version"]
                except ValueError:
                    result["apps"][key] = None
        elif args.operation == "fl-plan":
            result.update(fl_plan(args.project, app("fl-studio")))
        else:
            result.update(
                unity_plan(args.project, args.results, args.mode, app("unity-editor"))
            )
    except (
        ValueError,
        TypeError,
        OSError,
        ET.ParseError,
        subprocess.TimeoutExpired,
    ) as exc:
        detail = (
            str(exc)
            if type(exc) in (ValueError, TypeError)
            else "Check file access, metadata format and verifier availability."
        )
        print(f"studio-inspect: {detail}", file=sys.stderr)
        return 2
    print(json.dumps(result, ensure_ascii=True))
    return int(
        result.get("allPassed") is False
        or bool(result.get("requirementsIssues"))
        or any(v is None for v in result.get("apps", {}).values())
        or any(
            result.get("scanNotes", {}).get(k)
            for k in ("unreadableDirectories", "depthLimit")
        )
    )


if __name__ == "__main__":
    sys.exit(main())
