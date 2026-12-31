#!/usr/bin/env python3
"""Exercise the defaults selection without changing macOS preferences."""
import hashlib
from contextlib import redirect_stdout
from io import StringIO
import json
import os
from pathlib import Path
import plistlib
import runpy
import subprocess
import tempfile
import unittest

MODULE = Path(__file__).with_name("darwin.nix")
NIX = os.environ.get("NIX", "nix")


def evaluate(sections=None, check=True):
    args = "{}" if sections is None else "{ sections = [ " + " ".join(json.dumps(s) for s in sections) + " ]; }"
    return subprocess.run(
        [NIX, "eval", "--impure", "--json", "--expr", f"import ./darwin.nix {args}"],
        cwd=MODULE.parent, capture_output=True, text=True, check=check,
    )


class DarwinDefaults(unittest.TestCase):
    def test_workstation_list_views_and_date_defaults(self):
        command = """let w = import ./macos/workstation.nix {};
            in import ./darwin.nix { inherit (w) sections finderList; }"""
        settings = json.loads(subprocess.check_output(
            [NIX, "eval", "--impure", "--json", "--expr", command], cwd=MODULE.parent))
        custom = settings["CustomUserPreferences"]
        self.assertEqual(custom["NSGlobalDomain"]["AppleICUDateFormatStrings"], {"1": "y-MM-dd"})
        self.assertIs(custom["NSGlobalDomain"]["AppleICUForce24HourTime"], True)
        finder = custom["com.apple.finder"]
        base = finder["StandardViewSettings"]["ExtendedListViewSettingsV2"]
        self.assertFalse(base["useRelativeDates"])
        self.assertEqual([c["identifier"] for c in base["columns"] if c["visible"]],
                         ["name", "dateModified", "size", "kind"])
        shared = {k: v for k, v in base.items() if k not in {"sortColumn", "viewOptionsVersion"}}
        for key in ("ComputerViewSettings", "NetworkViewSettings", "PackageViewSettings",
                    "SearchRecentsViewSettings", "SearchViewSettings", "TrashViewSettings",
                    "FK_StandardViewSettings"):
            self.assertEqual(finder[key], {"ExtendedListViewSettingsV2": shared})
        for key in ("FK_DefaultListViewSettingsV2", "FK_SearchListViewSettingsV2"):
            self.assertEqual(finder[key], shared)
        self.assertNotEqual(evaluate(["finder-locations"], check=False).returncode, 0)

    def test_display_check_fails_closed_without_names_or_serials(self):
        def check(items):
            report = {"SPDisplaysDataType": [{"spdisplays_ndrvs": items}]}
            return subprocess.run(["jq", "-ef", "macos/finder-display.jq"], cwd=MODULE.parent,
                                  input=json.dumps(report), capture_output=True, text=True)
        off = {"_name": "fixture", "spdisplays_ambient_brightness": "spdisplays_no"}
        on = {"spdisplays_ambient_brightness": "spdisplays_yes"}
        ok = check([off, off])
        self.assertEqual(ok.returncode, 0, ok.stderr)
        self.assertNotIn("fixture", ok.stdout)
        for items in ([], [off, {}], [off, on]):
            self.assertEqual(check(items).returncode, 1)

    def test_finder_action_forwards_selection_to_managed_code(self):
        directory = "Applications/Code & tools' folder"
        expression = """let pkgs = (import ../nix/test-nixpkgs.nix).legacyPackages.aarch64-darwin;
            in import ./macos/finder-action.nix { inherit (pkgs) lib; directory = %s; }"""
        def render(path):
            return subprocess.run([NIX, "eval", "--impure", "--json", "--expr", expression % json.dumps(path)],
                                  cwd=MODULE.parent, capture_output=True, text=True)
        result = render(directory)
        self.assertEqual(result.returncode, 0, result.stderr)
        files = {Path(k).name: plistlib.loads(v["text"].encode()) for k, v in json.loads(result.stdout).items()}
        service, = files["Info.plist"]["NSServices"]
        self.assertEqual(service["NSRequiredContext"]["NSApplicationIdentifier"], "com.apple.finder")
        self.assertEqual(service["NSSendFileTypes"], ["public.item"])
        job = files["document.wflow"]["actions"][0]["action"]["ActionParameters"]
        self.assertEqual(job["inputMethod"], 1)
        self.assertEqual(job["shell"], "/bin/sh")
        with tempfile.TemporaryDirectory() as home:
            code = Path(home) / directory / "Visual Studio Code.app/Contents/Resources/app/bin/code"
            code.parent.mkdir(parents=True)
            code.write_text('#!/bin/sh\nprintf "%s\\0" "$@"\n')
            code.chmod(0o700)
            def call(*args):
                return subprocess.run([job["shell"], "-c", job["COMMAND_STRING"], "workflow", *args],
                                      env={"HOME": home}, capture_output=True)
            selection = ["/tmp/hello world", "/tmp/line\nbreak", "/tmp/`uname`", "/tmp/-z", "/tmp/ß"]
            sent = call(*selection)
            self.assertEqual(sent.returncode, 0, sent.stderr)
            self.assertEqual(sent.stdout.decode().split("\0"), ["--reuse-window", *selection, ""])
            self.assertEqual(call().stdout, b"")
            self.assertNotEqual(call("--help").returncode, 0)
        for bad in ("../apps", "/Applications", "Apps/../untracked"):
            self.assertNotEqual(render(bad).returncode, 0)

    def test_q12_backup_is_the_original_keymap(self):
        source = MODULE.parent / "keyboard/q12-max-southpaw.json"
        self.assertEqual(hashlib.sha256(source.read_bytes()).hexdigest(),
                         "e46c25ad158d20bf46a743a9e5818ac9fcb8d4804bca28d69e2e478cde11fb6f")
        layout = json.loads(source.read_bytes())
        self.assertEqual(set(layout), {"id", "version", "keymap", "MD5", "knob"})
        self.assertEqual(layout["id"], 0x343408C3)
        self.assertEqual(len(layout["keymap"]), 4)
        for layer in layout["keymap"]:
            self.assertEqual([(e["row"], e["col"]) for e in layer], [divmod(i, 19) for i in range(126)])
            self.assertEqual(sum(e["val"] != 0 for e in layer), 103)
            self.assertTrue(all(e["val"] == 0 for e in layer[114:]))
        self.assertEqual(layout["knob"], [{"left": "KC_VOLD", "right": "KC_VOLU"},
                                          {"left": "RGB_VAD", "right": "RGB_VAI"}] * 2)

    def test_keyboard_preflight_rejects_mismatch_and_ambiguity(self):
        module = runpy.run_path(str(MODULE.parent / "keyboard/check.py"))
        record = {"VendorID": 0x3434, "ProductID": 0x08C3, "PrimaryUsagePage": 1,
                  "PrimaryUsage": 6, "Transport": "USB", "SerialNumber": "discard"}
        def check(*devices):
            result = StringIO()
            with redirect_stdout(result):
                code = module["check"]({"id": 0x343408C3}, module["mac_keyboards"](devices))
            self.assertNotIn("discard", result.getvalue())
            return code
        self.assertEqual(check(record, dict(record, PrimaryUsage=2)), 0)
        self.assertEqual(check(), 1)
        self.assertEqual(check(dict(record, ProductID=0x0BC0)), 1)
        self.assertEqual(check(record, record), 1)

    def test_desktop_sections_are_independent(self):
        chosen = json.loads(evaluate(["quiet-desktop", "finder-list", "web-development",
                                      "short-screenshot-name"]).stdout)
        prefs = chosen["CustomUserPreferences"]
        self.assertFalse(prefs["com.apple.Siri"]["VoiceTriggerUserEnabled"])
        self.assertTrue(prefs["com.apple.Safari"]["IncludeDevelopMenu"])
        self.assertEqual(prefs["com.apple.screencapture"]["name"], "shot")
        self.assertEqual(prefs["com.apple.finder"]["StandardViewSettings"]["ListViewSettings"]["textSize"], 13)
        self.assertNotIn("com.apple.TimeMachine", prefs)
        self.assertNotIn("WarnOnEmptyTrash", prefs["com.apple.finder"])
        self.assertNotIn("FXEnableRemoveFromICloudDriveWarning", prefs["com.apple.finder"])

    def test_baseline_is_unchanged(self):
        value = json.loads(evaluate().stdout)
        canonical = json.dumps(value, sort_keys=True, separators=(",", ":")).encode()
        self.assertEqual(hashlib.sha256(canonical).hexdigest(), "a0d852271c80f63bc3293a35391dda5d82016cf141eb00f358b9dceeba28ebc8")
        self.assertEqual(value, json.loads(evaluate(["baseline"]).stdout))

    def test_narrow_and_merged_selection(self):
        self.assertEqual(json.loads(evaluate([]).stdout), {})
        self.assertEqual(json.loads(evaluate(["finder-pathbar"]).stdout),
                         {"finder": {"ShowPathbar": True}})
        merged = json.loads(evaluate(["finder-pathbar", "finder-navigation", "text"]).stdout)
        self.assertEqual(merged["finder"], {"ShowPathbar": True, "NewWindowTarget": "Home", "_FXEnableColumnAutoSizing": True})
        self.assertFalse(merged["NSGlobalDomain"]["NSAutomaticInlinePredictionEnabled"])
        self.assertNotIn("CustomUserPreferences", merged)

    def test_additive_workstation_preferences(self):
        settings = json.loads(evaluate(["baseline", "navigation", "editor-tools", "menu-tools"]).stdout)
        apps = settings["CustomUserPreferences"]
        self.assertEqual(apps["com.apple.dt.Xcode"]["DVTTextPageGuideLocation"], 100)
        self.assertEqual(apps["com.apple.TextEdit"]["PlainTextEncoding"], 4)
        stats = apps["eu.exelban.Stats"]
        self.assertTrue(stats["CombinedModules"])
        self.assertFalse(stats["CombinedModules_icon"])
        self.assertEqual(stats["CombinedModules_spacing"], "2")
        for module, widget in {
            "CPU": "mini", "GPU": "mini", "RAM": "mini", "Network": "speed",
            "Disk": "speed", "Battery": "battery", "Bluetooth": "sensors", "Sensors": "sensors",
        }.items():
            self.assertIs(stats[module + "_state"], True)
            self.assertEqual(stats[module + "_widget"], widget)
        self.assertFalse(stats["Remote_state"])
        self.assertNotIn("WarnOnEmptyTrash", apps["com.apple.finder"])
        self.assertNotIn("com.apple.TimeMachine", apps)
        self.assertNotIn("com.apple.CrashReporter", apps)

    def test_menu_bar_visibility_is_independent_of_meters(self):
        meters = json.loads(evaluate(["menu-tools"]).stdout)["CustomUserPreferences"]
        self.assertNotIn("NSGlobalDomain", meters)
        combined = json.loads(evaluate(["visible-menu-bar", "menu-tools"]).stdout)["CustomUserPreferences"]
        self.assertEqual(combined.pop("NSGlobalDomain"), {
            "_HIHideMenuBar": False, "AppleMenuBarVisibleInFullscreen": True,
        })
        self.assertEqual(combined, meters)

    def test_stats_disables_the_native_updater_with_its_string_enum(self):
        prefs = json.loads(evaluate(["menu-tools", "stats-refresh"]).stdout)
        self.assertEqual(prefs["CustomUserPreferences"]["eu.exelban.Stats"]["update-interval"], "Never")

    def test_window_switcher_is_opt_in_and_preserves_login_ownership(self):
        domain = "com.lwouis.alt-tab-macos"
        def select(*groups):
            return json.loads(evaluate(groups).stdout)["CustomUserPreferences"][domain]
        login = select("managed-login")
        self.assertEqual(login, {"startAtLogin": "false"})
        windows = select("alt-tab-windows")
        self.assertEqual(select("alt-tab-windows", "managed-login"), windows | login)
        self.assertEqual(select("managed-login", "alt-tab-windows"), windows | login)
        self.assertTrue(all(isinstance(v, str) for v in windows.values()))
        self.assertEqual([windows[k] for k in ("appearanceStyle", "appearanceSize",
                                              "appearanceTheme", "windowDisplayDelay")], ["0", "1", "1", "0"])
        self.assertEqual([windows[k] for k in ("appsToShow", "screensToShow", "spacesToShow",
                                              "windowOrder", "updatePolicy")], ["0"] * 5)
        self.assertEqual([windows[k] for k in ("showMinimizedWindows", "showHiddenWindows",
                                              "showFullscreenWindows", "showWindowlessApps")], ["2", "2", "0", "1"])
        self.assertTrue(windows.keys().isdisjoint({"exceptions", "startAtLogin", "holdShortcut",
                                                  "nextWindowShortcut", "screenRecordingPermissionSkipped"}))

    def test_unknown_selection_fails(self):
        result = evaluate(["unknown"], check=False)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("Unknown macOS defaults section: unknown", result.stderr)


if __name__ == "__main__":
    unittest.main()
