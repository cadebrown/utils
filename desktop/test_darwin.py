#!/usr/bin/env python3
"""Exercise the defaults selection without changing macOS preferences."""
import hashlib
import json
import os
from pathlib import Path
import subprocess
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
