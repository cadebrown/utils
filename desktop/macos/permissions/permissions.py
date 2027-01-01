"""Read-only application inventory. Consent and successful feature use are separate checks."""

import argparse
import json
import plistlib
import re
import signal
import subprocess
from pathlib import Path
from xml.parsers.expat import ExpatError

try:
    import tomllib
except ImportError:  # Standalone Python 3.10 has no standard TOML parser.
    tomllib = None

MANIFEST = Path(__file__).with_name("manifest.json")
REFERENCE = MANIFEST.with_name("update-reference.json")
REQUIREMENTS = Path("/etc/codex/requirements.toml")
# Only the installed build can invoke the pinned inventory helper. Never use PATH.
ORIGINS = None
USAGE = {
    "location": ("NSLocationUsageDescription", "NSLocationWhenInUseUsageDescription",
                 "NSLocationAlwaysAndWhenInUseUsageDescription", "NSLocationAlwaysUsageDescription"),
    "bluetooth": ("NSBluetoothAlwaysUsageDescription", "NSBluetoothPeripheralUsageDescription"),
    "screen": ("NSScreenCaptureUsageDescription",),
}
ORIGIN_ISSUES = {
    "duplicate", "missing", "version-mismatch", "signature-unverified",
    "unexpected-managed-app", "running-unmatched", "running-elsewhere", "secondary-unverified",
}


def load(path, decode):
    """Treat a missing or broken file as unknown. Never include its raw values in errors."""
    try:
        if not path.is_file():
            return None
        with path.open("rb") as source:
            raw = source.read(1_048_577)
        if len(raw) > 1_048_576:
            return None
        data = decode(raw)
        return data if isinstance(data, dict) else None
    except (OSError, ValueError, TypeError, OverflowError, RecursionError, ExpatError, plistlib.InvalidFileException):
        return None


def execute(args, timeout=15):
    """Never relay a native tool's output or exceptions to a public-facing report."""
    try:
        return subprocess.run(args, stdin=subprocess.DEVNULL, capture_output=True, timeout=timeout, check=False,
                              env={"PATH": "/usr/bin:/bin", "LANG": "C", "LC_ALL": "C"})
    except (OSError, subprocess.TimeoutExpired):
        return None


def origins():
    if not ORIGINS:
        return None
    result = execute([ORIGINS, "--json"], timeout=60)
    if not result or result.returncode not in (0, 1):
        return None
    try:
        report = json.loads(result.stdout)
        if report.get("schemaVersion") != 1:
            return None
        return {item["id"]: item for item in report["apps"]}
    except (KeyError, AttributeError, TypeError, ValueError):
        return None


def signing(path, app):
    teams = app.get("teams", [app["team"]] if "team" in app else [])
    args = ["/usr/bin/codesign", "--verify", "--all-architectures", "--strict"]
    if teams:
        # Only fixed manifest values enter this requirement. Never derive an expected
        # identity from the bundle being checked.
        rules = " or ".join(f'certificate leaf[subject.OU] = "{team}"' for team in teams)
        args.append(f'-R=anchor apple generic and identifier "{app["bundleId"]}" and ({rules})')
    result = execute([*args, str(path)], timeout=75)
    if result is None:
        return "unavailable"
    if result.returncode != 0:
        return "verification-failed"
    return "team-matches" if teams else "integrity-only"


def candidates(root, app):
    """Only inspect fixed bundle paths and known versioned installation formats."""
    name = app["name"] + ".app"
    if "relativeParent" in app:
        yield root / app["relativeParent"] / name
        return
    for previous in app.get("alternateNames", []):
        yield root / (previous + ".app")
    yield root / name
    try:
        if app.get("versionedNames"):
            for path in sorted(root.glob(app["name"] + " *.app")):
                if re.fullmatch(re.escape(app["name"]) + r" [0-9.]+\.app", path.name):
                    yield path
        if prefix := app.get("versionedFolders"):
            for folder in sorted(root.glob(prefix + "*")):
                version = str(folder.relative_to(root))[len(prefix):].strip()
                if re.fullmatch(r"[0-9][0-9a-z.]*", version):
                    yield folder / name
    except OSError:
        return


def inspect_copy(root, folder, path, app, verify, origin):
    relative = path.relative_to(root)
    try:
        # Path.is_dir can hide permission errors as absence on Python 3.14.
        path.stat()
        if not path.is_dir():
            return None
        if path.resolve() != root.resolve() / relative:
            return {"folder": folder, "status": "unexpected-link"}
        plist = path / "Contents" / "Info.plist"
        if plist.resolve() != path.resolve() / "Contents" / "Info.plist":
            return {"folder": folder, "status": "unexpected-link"}
    except (FileNotFoundError, NotADirectoryError):
        return None
    except (OSError, RuntimeError):
        return {"folder": folder, "status": "unreadable"}
    info = load(plist, plistlib.loads)
    result = {"folder": folder, "status": "unreadable"}
    if not info:
        return result
    if info.get("CFBundleIdentifier") != app["bundleId"]:
        return {**result, "status": "unexpected-identifier"}
    version = str(info.get("CFBundleShortVersionString", "")).removeprefix("Unity version ")
    if not re.fullmatch(r"[0-9]+(?:[.][0-9]+){0,4}(?:[fub][0-9]+| R[0-9]+|_[0-9a-f]+u)?", version):
        version = None
    declared = {}
    for key in sorted({item["usage"] for item in app["checks"] if "usage" in item}):
        declared[key] = any(isinstance(info.get(k), str) and info[k].strip() for k in USAGE[key])
    for module in sorted({item["module"] for item in app["checks"] if "module" in item}):
        framework = "Net" if module == "Network" else module
        resource = path / "Contents/Frameworks" / (framework + ".framework/Resources/config.plist")
        result.setdefault("moduleResources", {})[module] = resource.is_file()
    if app["bundleId"] == "org.workstation.source":
        document_types = info.get("CFBundleDocumentTypes")
        result["declaresDocumentHandler"] = isinstance(document_types, list) and any(
            isinstance(item, dict) and item.get("CFBundleTypeRole") == "Viewer"
            and item.get("LSHandlerRank") == "Alternate"
            and isinstance(item.get("LSItemContentTypes"), list)
            and any(isinstance(t, str) and t.startswith("org.workstation.source.")
                    for t in item["LSItemContentTypes"])
            for item in document_types
        )
    if verify:
        result["signature"] = signing(path, app)
        label = f"{folder}/{relative.as_posix()}"
        copy = next((c for c in origin.get("copies", []) if c.get("path") == label), {})
        result["running"] = copy.get("running")
        target = origin.get("expected", {})
        expected = target.get("path")
        result["matchesPin"] = (version == target["info"]["version"]
                                if version and target.get("info", {}).get("version") else None)
        result["expectedLocation"] = label == expected if expected else None
    reference = app.get("referenceVersion")
    return {**result, "status": "identifier-matches", "version": version,
            "matchesReference": version == reference if version and reference else None,
            "declaresUsage": declared}


def preference(domain, key, target):
    # Query only narrow, documented updater keys in the immutable reference.
    # A missing value, a failed read and an unsupported domain all remain unknown.
    kind = execute(["/usr/bin/defaults", "read-type", domain, key])
    value = execute(["/usr/bin/defaults", "read", domain, key])
    if not kind or not value or kind.returncode or value.returncode:
        return "unknown"
    expected_type, expected = (b"boolean", b"1" if target else b"0") if type(target) is bool else (
        b"string", target.encode("utf-8"))
    if not kind.stdout.strip().endswith(b" " + expected_type):
        return "different-type"
    return "matches" if value.stdout.strip() == expected else "different"


def codex_requirement():
    # Parse TOML rather than matching comments, strings or unrelated sections.
    if tomllib is None:
        return "unknown"
    config = load(REQUIREMENTS, lambda raw: tomllib.loads(raw.decode("utf-8"))) or {}
    features = config.get("features")
    if not isinstance(features, dict) or "in_app_updates" not in features:
        return "unknown"
    value = features["in_app_updates"]
    if type(value) is not bool:
        return "different-type"
    return "different" if value else "matches"


def updates(app, reference, verify):
    mode = app["updateMode"]
    domain = app["bundleId"]
    if mode == "requirements" and domain == "com.openai.codex":
        # These are observations, never writes to undocumented app preferences.
        return {
            "features.in_app_updates": codex_requirement() if verify else "not-probed",
            **{key: preference(domain, key, False) if verify else "not-probed"
               for key in ("SUEnableAutomaticChecks", "SUAutomaticallyUpdate")},
        }
    if mode == "system-policy":
        domain = "/Library/Preferences/" + domain
        keys = reference.get("systemPreferences", {}).get(domain, {})
    elif mode == "native":
        keys = reference.get("preferences", {}).get(domain, {})
        if domain == "eu.exelban.Stats":
            keys = {"update-interval": "Never"}
    else:
        keys = {}
    return {key: preference(domain, key, target) if verify else "not-probed"
            for key, target in keys.items()}


def report(manifest, home, system, selected=None, verify=False):
    roots = (
        (home / "Applications/Home Manager Apps", "~/Applications/Home Manager Apps"),
        (system, "/Applications"),
        (home / "Applications", "~/Applications"),
    )
    profile = {}
    if selected in (None, "stats"):
        profile = load(home / ".config/setup/templates/macos-defaults.json", json.loads) or {}
    inventory = origins() if verify else None
    reference = load(REFERENCE, json.loads) or {}
    apps = {}
    for key, app in manifest["apps"].items():
        if selected and key != selected:
            continue
        origin = (inventory or {}).get(app["bundleId"], {})
        copies = [row for root, label in roots for path in candidates(root, app)
                  if (row := inspect_copy(root, label, path, app, verify, origin))]
        checks = []
        for item in app["checks"]:
            check = dict(item)
            if "module" in item:
                prefs = profile.get(app["bundleId"])
                flag = prefs.get(item["module"] + "_state") if isinstance(prefs, dict) else None
                check["selected"] = flag if isinstance(flag, bool) else None
            checks.append(check)
        issues = sorted(ORIGIN_ISSUES.intersection(origin.get("issues", [])))
        availability = "unavailable" if not copies else "unverified"
        if copies and (issues or len(copies) > 1 or any(
            c["status"] != "identifier-matches" or c.get("signature") == "verification-failed"
            for c in copies
        )):
            availability = "review-identity"
        identified = any(c["status"] == "identifier-matches" for c in copies)
        update_checks = updates(app, reference, verify and identified)
        entry = {**app, "copies": copies, "checks": checks, "availability": availability,
                 "originIssues": issues, "updateChecks": update_checks}
        if "features.in_app_updates" in update_checks:
            # A known mismatch is actionable even if the second switch is absent.
            policy = update_checks["features.in_app_updates"]
            stored = {v for k, v in update_checks.items() if k.startswith("SU")}
            opposite = {"matches": "different", "different": "matches"}.get(policy)
            entry["updateConflict"] = (True if opposite in stored
                                       else False if opposite and stored == {policy} else None)
        # The pinned origin checker alone decides whether a configured support
        # copy is valid. Never discover arbitrary user support paths here.
        secondary = origin.get("expected", {}).get("secondaryPaths", [])
        if secondary:
            approved = [c for c in origin.get("copies", [])
                        if c.get("approvedSecondary") is True and c.get("path") in secondary]
            entry["supportCopies"] = {
                "approved": len(approved),
                "running": sum(c.get("running") is True for c in approved),
            }
        apps[key] = entry
    status = ("checked" if inventory is not None else "unavailable") if verify else "not-probed"
    known = {app["bundleId"] for app in manifest["apps"].values()}
    unmatched = None if inventory is None else sum(
        item.get("expected") is not None and key not in known for key, item in inventory.items()
    )
    return {"schemaVersion": 1, "permissionStatus": "unknown", "readings": "not-probed",
            "originStatus": status, "selectedWithoutChecklist": unmatched, "apps": apps}


def display(data):
    print("Manual review required. Permissions unknown. No hardware or widget readings collected.")
    print("Accessibility may appear as Device Control and Data Access.")
    print("Screen Recording may appear as Screen & System Audio Recording.")
    print("Application origins · " + data["originStatus"])
    if data["selectedWithoutChecklist"]:
        print(f'{data["selectedWithoutChecklist"]} selected apps have no checklist. Review workstation-app-origins --all.')
    for app in data["apps"].values():
        print()
        print(f'{app["name"]} · {app["bundleId"]} · {app["availability"]}')
        print(f'  Updates · {app["updateMode"]} · {app["updateCheck"]}')
        for name, value in app["updateChecks"].items():
            print(f"    {name} · {value}")
        if app.get("updateConflict") is True:
            print("    Review conflicting system and Sparkle updater values. Effective policy unknown.")
        if "supportCopies" in app:
            support = app["supportCopies"]
            print(f'  Verified support copies · {support["approved"]} · running {support["running"]}')
        if app["originIssues"]:
            print("  Origin review · " + ", ".join(app["originIssues"]))
        if not app["copies"]:
            print("  No copy found in the standard app folders.")
        if len(app["copies"]) > 1:
            print("  Multiple copies found. Verify the active app before changing access.")
        for copy in app["copies"]:
            detail = copy["status"]
            if "version" in copy:
                detail = copy["version"] or "unknown version"
                if copy["matchesReference"] is False:
                    detail += " (different version)"
                for name, present in copy["declaresUsage"].items():
                    detail += f' · {name} usage text {"present" if present else "absent"}'
            if "signature" in copy:
                if copy.get("matchesPin") is False:
                    detail += " · different from selected pin"
                detail += " · " + copy["signature"]
                detail += " · running " + {True: "yes", False: "no", None: "unknown"}[copy["running"]]
            print(f'  {copy["folder"]} · {detail}')
            if "declaresDocumentHandler" in copy:
                found = "present" if copy["declaresDocumentHandler"] else "absent"
                print("    Alternate source document declaration · " + found)
            if "moduleResources" in copy:
                found = [k for k, present in copy["moduleResources"].items() if present]
                print("    Module resources found · " + (", ".join(found) or "none"))
        for check in app["checks"]:
            info = ""
            if "selected" in check:
                state = {True: "on", False: "off", None: "unknown"}[check["selected"]]
                info = f' · {check["module"]} profile {state}'
            print(f'  • {check["feature"]}{info}')
            print(f'    {check["setting"]}')
            print(f'    {check["check"]}')


def main(argv=None, *, home=None, system=Path("/Applications")):
    manifest = json.loads(MANIFEST.read_text(encoding="utf-8"))
    parser = argparse.ArgumentParser(prog="workstation-permissions",
        description="Review signed apps and setup prerequisites without changing permissions.")
    parser.add_argument("--version", action="version", version="%(prog)s 1.2.0")
    parser.add_argument("--app", choices=manifest["apps"], help="Limit the checklist to one application.")
    parser.add_argument("--verify", action="store_true",
                        help="Verify local signatures, active copies and selected updater keys. May take time.")
    parser.add_argument("--json", action="store_true", help="Emit a versioned report with reference URLs.")
    args = parser.parse_args(argv)
    data = report(manifest, home or Path.home(), system, args.app, args.verify)
    if args.json:
        print(json.dumps(data, ensure_ascii=False, indent=2))
    else:
        display(data)


if __name__ == "__main__":
    signal.signal(signal.SIGPIPE, signal.SIG_DFL)
    main()
