"""Read a fixed list of app metadata and the selected Stats modules, without launching apps."""

import argparse
import json
from pathlib import Path
import plistlib
import re
from xml.parsers.expat import ExpatError


MANIFEST = Path(__file__).with_name("manifest.json")
USAGE = {
    "location": ("NSLocationUsageDescription", "NSLocationWhenInUseUsageDescription",
                 "NSLocationAlwaysAndWhenInUseUsageDescription", "NSLocationAlwaysUsageDescription"),
    "bluetooth": ("NSBluetoothAlwaysUsageDescription", "NSBluetoothPeripheralUsageDescription"),
    "screen": ("NSScreenCaptureUsageDescription",),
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


def inspect_copy(root, folder, app):
    path = root / (app["name"] + ".app")
    if not path.is_dir():
        return None
    info = load(path / "Contents" / "Info.plist", plistlib.loads)
    result = {"folder": folder, "status": "unreadable"}
    if not info:
        return result
    if info.get("CFBundleIdentifier") != app["bundleId"]:
        return {**result, "status": "unexpected-identifier"}
    version = str(info.get("CFBundleShortVersionString", ""))
    if not re.fullmatch(r"[0-9]+(?:[.][0-9]+){0,4}", version):
        version = None
    declared = {}
    for key in sorted({item["usage"] for item in app["checks"] if "usage" in item}):
        declared[key] = any(isinstance(info.get(k), str) and info[k].strip() for k in USAGE[key])
    # The app calls its Network framework Net. A bundled module can still be
    # disabled, have no supported hardware, or report no sample.
    for module in sorted({item["module"] for item in app["checks"] if "module" in item}):
        framework = "Net" if module == "Network" else module
        resource = path / "Contents/Frameworks" / (framework + ".framework/Resources/config.plist")
        result.setdefault("moduleResources", {})[module] = resource.is_file()
    return {**result, "status": "identifier-matches", "version": version,
            "matchesReference": version == app["referenceVersion"] if version else None,
            "declaresUsage": declared}


def report(manifest, home, system, selected=None):
    roots = (
        (home / "Applications/Home Manager Apps", "~/Applications/Home Manager Apps"),
        (system, "/Applications"),
        (home / "Applications", "~/Applications"),
    )
    profile = {}
    if selected in (None, "stats"):
        profile = load(home / ".config/setup/templates/macos-defaults.json", json.loads) or {}
    apps = {}
    for key, app in manifest["apps"].items():
        if selected and key != selected:
            continue
        copies = [row for root, label in roots if (row := inspect_copy(root, label, app))]
        checks = []
        for item in app["checks"]:
            check = dict(item)
            if "module" in item:
                prefs = profile.get(app["bundleId"])
                flag = prefs.get(item["module"] + "_state") if isinstance(prefs, dict) else None
                check["selected"] = flag if isinstance(flag, bool) else None
            checks.append(check)
        apps[key] = {**app, "copies": copies, "checks": checks}
    return {"schemaVersion": 1, "permissionStatus": "unknown", "readings": "not-probed", "apps": apps}


def display(data):
    print("Manual review required. Permissions unknown. No hardware or widget readings collected.")
    print("Accessibility may appear as Device Control and Data Access.")
    print("Screen Recording may appear as Screen & System Audio Recording.")
    for app in data["apps"].values():
        print()
        print(f'{app["name"]} · {app["bundleId"]} · reference {app["referenceVersion"]}')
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
            print(f'  {copy["folder"]} · {detail}')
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
        description="Review app metadata and setup prerequisites. Never reads or changes permission grants.")
    parser.add_argument("--version", action="version", version="%(prog)s 1.0.0")
    parser.add_argument("--app", choices=manifest["apps"], help="Limit the checklist to one application.")
    parser.add_argument("--json", action="store_true", help="Emit a versioned report with reference URLs.")
    args = parser.parse_args(argv)
    data = report(manifest, home or Path.home(), system, args.app)
    if args.json:
        print(json.dumps(data, ensure_ascii=False, indent=2))
    else:
        display(data)


if __name__ == "__main__":
    main()
