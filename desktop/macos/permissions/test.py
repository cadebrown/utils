"""Hermetic command tests. Only synthetic application bundles and settings are inspected."""

import contextlib
import io
import json
from pathlib import Path
import plistlib
import tempfile
import unittest
from unittest.mock import patch

import permissions


class Tests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.home = self.root / "sample"
        self.system = self.root / "system"
        self.managed = self.home / "Applications/Home Manager Apps"
        self.settings = self.home / ".config/setup/templates/macos-defaults.json"
        self.settings.parent.mkdir(parents=True)

    def run_cli(self, *args):
        output = io.StringIO()
        with contextlib.redirect_stdout(output), patch("subprocess.Popen", side_effect=AssertionError), \
                patch("socket.socket", side_effect=AssertionError):
            permissions.main(args, home=self.home, system=self.system)
        return output.getvalue()

    def bundle(self, base, name="Stats", **extra):
        p = base / (name + ".app/Contents/Info.plist")
        p.parent.mkdir(parents=True)
        values = {"CFBundleIdentifier": "eu.exelban.Stats", "CFBundleShortVersionString": "3.0.21"}
        p.write_bytes(plistlib.dumps({**values, **extra}))
        return p

    def test_clean_host(self):
        data = json.loads(self.run_cli("--json"))
        self.assertEqual(data["schemaVersion"], 1)
        self.assertEqual(data["permissionStatus"], "unknown")
        self.assertEqual(data["readings"], "not-probed")
        self.assertEqual(set(data["apps"]), {
            "stats", "omniwm", "alttab", "thaw", "linearmouse", "raycast", "hammerspoon", "rex"})
        actions = data["apps"]["hammerspoon"]["checks"]
        self.assertTrue(any("Screen & System Audio Recording" in item["setting"] for item in actions))
        for app in data["apps"].values():
            self.assertEqual(app["copies"], [])
            self.assertTrue(app["checks"])
            self.assertTrue(all(url.startswith("https://") for url in app["sources"]))
            for check in app["checks"]:
                self.assertTrue(check["setting"] and check["feature"] and check["check"])
                self.assertIsNone(check.get("selected"))
                if "usage" in check:
                    self.assertIn(check["usage"], permissions.USAGE)

    def test_static_metadata_and_module_flags_are_independent(self):
        p = self.bundle(self.managed, NSLocationUsageDescription="sensitive fixture",
                        NSBluetoothAlwaysUsageDescription="not to be displayed")
        resource = p.parent / "Frameworks/Net.framework/Resources/config.plist"
        resource.parent.mkdir(parents=True)
        resource.write_text("fixture only")
        self.bundle(self.system, CFBundleShortVersionString="2.0")
        self.settings.write_text(json.dumps({"eu.exelban.Stats": {
            "Network_state": True, "Bluetooth_state": False, "Battery_state": "true",
            "ignored": "sensitive fixture"}}))
        original = p.read_bytes(), self.settings.read_bytes()
        result = self.run_cli("--json", "--app", "stats")
        self.assertNotIn("sensitive fixture", result)
        self.assertNotIn("not to be displayed", result)
        self.assertNotIn(str(self.root), result)
        data = json.loads(result)
        self.assertEqual(set(data["apps"]), {"stats"})
        self.assertEqual(data["permissionStatus"], "unknown")
        self.assertEqual(data["readings"], "not-probed")
        app = data["apps"]["stats"]
        managed, old = app["copies"]
        self.assertEqual(managed["declaresUsage"], {"location": True, "bluetooth": True})
        self.assertFalse(old["declaresUsage"]["location"])
        self.assertTrue(managed["moduleResources"]["Network"])
        self.assertFalse(managed["moduleResources"]["Battery"])
        self.assertFalse(old["moduleResources"]["Network"])
        self.assertTrue(managed["matchesReference"])
        self.assertFalse(old["matchesReference"])
        selected = {c["module"]: c["selected"] for c in app["checks"] if "module" in c}
        self.assertEqual(set(selected), {"CPU", "GPU", "RAM", "Sensors", "Battery", "Bluetooth", "Disk", "Network"})
        self.assertIs(selected["Network"], True)
        self.assertIs(selected["Bluetooth"], False)
        self.assertIsNone(selected["Battery"])
        output = self.run_cli("--app", "stats")
        self.assertIn("Multiple copies", output)
        self.assertIn("Location Services", output)
        self.assertIn("Bluetooth profile off", output)
        self.assertNotIn("sensitive fixture", output)
        self.assertEqual(original, (p.read_bytes(), self.settings.read_bytes()))

    def test_untrusted_or_incomplete_metadata(self):
        self.bundle(self.managed, CFBundleIdentifier="wrong", CFBundleShortVersionString="hidden")
        self.bundle(self.system).write_bytes(b'<?xml version="1.0"?><plist>broken')
        self.bundle(self.home / "Applications", CFBundleShortVersionString="hidden")
        self.settings.write_bytes(b'{}garbage')
        result = self.run_cli("--app", "stats", "--json")
        self.assertNotIn('"hidden"', result)
        item = json.loads(result)["apps"]["stats"]
        bad, broken, no_version = item["copies"]
        self.assertEqual(bad["status"], "unexpected-identifier")
        self.assertNotIn("declaresUsage", bad)
        self.assertEqual(broken["status"], "unreadable")
        self.assertIsNone(no_version["version"])
        self.assertTrue(all(c.get("selected") is None for c in item["checks"]))

    def test_disabled_or_unrelated_features(self):
        self.bundle(self.managed, "OmniWM", CFBundleIdentifier="com.barut.OmniWM",
                    CFBundleShortVersionString="0.9.5", NSLocationWhenInUseUsageDescription="example")
        app = json.loads(self.run_cli("--app", "omniwm", "--json"))["apps"]["omniwm"]
        self.assertTrue(app["copies"][0]["declaresUsage"]["location"])
        self.assertFalse(app["copies"][0]["declaresUsage"]["bluetooth"])
        self.assertIn("Display geometry", self.run_cli("--app", "omniwm"))
        with contextlib.redirect_stderr(io.StringIO()), self.assertRaises(SystemExit) as err:
            self.run_cli("--app", "../unknown")
        self.assertEqual(err.exception.code, 2)


if __name__ == "__main__":
    unittest.main()
