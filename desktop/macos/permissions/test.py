"""Hermetic command tests. Only synthetic application bundles and settings are inspected."""

import contextlib
import io
import json
import plistlib
import subprocess
import tempfile
import unittest
from pathlib import Path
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
        values = {"CFBundleIdentifier": "eu.exelban.Stats", "CFBundleShortVersionString": "3.1.6"}
        p.write_bytes(plistlib.dumps({**values, **extra}))
        return p

    def test_clean_host(self):
        data = json.loads(self.run_cli("--json"))
        self.assertEqual(data["schemaVersion"], 1)
        self.assertEqual(data["permissionStatus"], "unknown")
        self.assertEqual(data["readings"], "not-probed")
        required = {
            "stats", "omniwm", "alttab", "thaw", "linearmouse", "raycast", "hammerspoon", "rex",
            "chrome", "firefox", "1password", "chatgpt", "codex-computer-use", "skydive", "claude",
            "code", "cursor", "antigravity", "zed", "unity", "unity-hub", "steam", "fl-studio",
            "touchdesigner", "balenaetcher", "ollama", "google-drive", "vlc", "instantview",
            "automounter", "the-unarchiver", "cinema4d", "tailscale", "obs", "peekaboo",
        }
        self.assertTrue(required <= set(data["apps"]))
        self.assertEqual(len({a["bundleId"] for a in data["apps"].values()}), len(data["apps"]))
        actions = data["apps"]["hammerspoon"]["checks"]
        self.assertTrue(any("Screen & System Audio Recording" in item["setting"] for item in actions))
        for app in data["apps"].values():
            self.assertEqual(app["copies"], [])
            self.assertEqual(app["availability"], "unavailable")
            self.assertRegex(app["bundleId"], r"^[A-Za-z0-9.-]+$")
            for team in app.get("teams", [app["team"]] if "team" in app else []):
                self.assertRegex(team, r"^[A-Z0-9]{10}$")
            for component in [app["name"], app.get("relativeParent", ""), app.get("versionedFolders", ""),
                              *app.get("alternateNames", [])]:
                self.assertFalse(Path(component).is_absolute())
                self.assertNotIn("..", Path(component).parts)
            self.assertTrue(app["updateMode"] and app["updateCheck"])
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


    def test_named_variants_and_embedded_helpers(self):
        variants = [
            ("fl-studio", "FL Studio 2026", "com.image-line.flstudio", "26.2.3.5744"),
            ("cinema4d", "Maxon Cinema 4D 2025/Cinema 4D", "net.maxon.cinema4d", "2025.3"),
            ("unity", "Unity/Hub/Editor/6000.0.1f1/Unity", "com.unity3d.UnityEditor5.x", "Unity version 6000.0.1f1"),
            ("balenaetcher", "balenaEtcher", "io.balena.etcher", "2.1.9"),
            ("codex-computer-use", "ChatGPT.app/Contents/Resources/cua_node/lib/node_modules/@oai/sky/Codex Computer Use",
             "com.openai.sky.CUAService", "1.2.3"),
        ]
        for key, name, bundle, version in variants:
            with self.subTest(app=key):
                self.bundle(self.system, name, CFBundleIdentifier=bundle, CFBundleShortVersionString=version)
                item = json.loads(self.run_cli("--json", "--app", key))["apps"][key]
                self.assertEqual(item["availability"], "unverified")
                self.assertEqual(item["copies"][0]["version"], version.removeprefix("Unity version "))
        self.bundle(self.system, "FL Studio 2025", CFBundleIdentifier="com.image-line.flstudio")
        self.bundle(self.system, "FL Studio private", CFBundleIdentifier="com.image-line.flstudio")
        result = json.loads(self.run_cli("--json", "--app", "fl-studio"))["apps"]["fl-studio"]
        self.assertEqual(len(result["copies"]), 2)
        self.assertEqual(result["availability"], "review-identity")

    def test_unmapped_selections_do_not_leak_unreviewed_names(self):
        inventory = {
            "sensitive": {"expected": {"path": "sensitive"}},
            "unrelated": {"copies": []},
            "eu.exelban.Stats": {"expected": {"path": "expected"}},
        }
        with patch.object(permissions, "origins", return_value=inventory):
            text = self.run_cli("--app", "raycast", "--verify", "--json")
        self.assertEqual(json.loads(text)["selectedWithoutChecklist"], 1)
        self.assertNotIn("sensitive", text)

    def test_signature_and_running_copy_are_separate_from_consent(self):
        self.bundle(self.managed)
        def fake(args, timeout):
            self.assertEqual(args[0], "/usr/bin/codesign")
            self.assertIn('--strict', args)
            self.assertIn('identifier "eu.exelban.Stats"', args[-2])
            self.assertIn('subject.OU] = "RP2S87B72W"', args[-2])
            return subprocess.CompletedProcess(args, 0, b"", b"private details")

        path = "~/Applications/Home Manager Apps/Stats.app"
        origin = {"eu.exelban.Stats": {"copies": [{"path": path, "running": True}],
                  "expected": {"path": path, "info": {"version": "3.1.5"}},
                  "issues": ["version-mismatch", "private details"]}}
        with patch.object(permissions, "origins", return_value=origin), \
                patch.object(permissions, "execute", side_effect=fake), \
                patch.object(permissions, "preference", return_value="matches"):
            text = self.run_cli("--app", "stats", "--verify", "--json")
        self.assertNotIn("private details", text)
        data = json.loads(text)
        app = data["apps"]["stats"]
        copy = app["copies"][0]
        self.assertTrue(copy["running"] and copy["expectedLocation"])
        self.assertFalse(copy["matchesPin"])
        self.assertEqual(copy["signature"], "team-matches")
        self.assertEqual(app["originIssues"], ["version-mismatch"])
        self.assertEqual(app["availability"], "review-identity")
        self.assertEqual(data["permissionStatus"], "unknown")
        self.assertEqual(app["updateChecks"], {"update-interval": "matches"})

    def test_link_or_wrong_identity_never_runs_codesign(self):
        target = self.bundle(self.root / "untrusted")
        self.system.mkdir()
        (self.system / "Stats.app").symlink_to(target.parents[1])
        self.bundle(self.managed, CFBundleIdentifier="other")
        with patch.object(permissions, "origins", return_value=None), \
                patch.object(permissions, "signing", side_effect=AssertionError), \
                patch.object(permissions, "preference", return_value="unknown"):
            data = json.loads(self.run_cli("--app", "stats", "--verify", "--json"))
        self.assertEqual(data["originStatus"], "unavailable")
        self.assertEqual([c["status"] for c in data["apps"]["stats"]["copies"]],
                         ["unexpected-identifier", "unexpected-link"])

    def test_bad_signature_is_not_a_permission_result(self):
        self.bundle(self.system, "Firefox", CFBundleIdentifier="org.mozilla.firefox")
        failed = subprocess.CompletedProcess([], 1, b"", b"private diagnostic")
        with patch.object(permissions, "origins", return_value={}), \
                patch.object(permissions, "execute", return_value=failed):
            text = self.run_cli("--app", "firefox", "--verify", "--json")
        self.assertNotIn("private diagnostic", text)
        app = json.loads(text)["apps"]["firefox"]
        self.assertEqual(app["copies"][0]["signature"], "verification-failed")
        self.assertEqual(app["availability"], "review-identity")

    def test_preference_type_and_unavailable_verifier(self):
        def result(text):
            return subprocess.CompletedProcess([], 0, text, b"")
        for kind, value, expected in [(b"boolean", b"0", "matches"),
                                      (b"string", b"0", "different-type"),
                                      (b"boolean", b"1", "different")]:
            with patch.object(permissions, "execute", side_effect=[result(b"Type is "+kind), result(value)]):
                self.assertEqual(permissions.preference("org.example.app", "test", False), expected)
        with patch.object(permissions, "execute", return_value=None):
            self.assertEqual(permissions.preference("org.example.app", "test", False), "unknown")
            self.assertEqual(permissions.signing(Path("/example"), {}), "unavailable")

    def test_origin_findings_are_valid_json_even_with_nonzero_exit(self):
        sample = {"schemaVersion": 1, "apps": [{"id": "org.example.app", "issues": ["duplicate"]}]}
        with patch.object(permissions, "ORIGINS", "/example/bin/origins"), \
                patch.object(permissions, "execute", side_effect=[
                    subprocess.CompletedProcess([], 1, json.dumps(sample).encode(), b""),
                    subprocess.CompletedProcess([], 2, b'{}', b''),
                    subprocess.CompletedProcess([], 0, b'invalid', b''),
                ]):
            self.assertEqual(permissions.origins()["org.example.app"]["issues"], ["duplicate"])
            self.assertIsNone(permissions.origins())
            self.assertIsNone(permissions.origins())

    def test_maxon_installer_does_not_count_as_installed_manager(self):
        self.bundle(self.system, "Maxon", CFBundleIdentifier="net.maxon.maxonapp.installer",
                    CFBundleShortVersionString="2027.1.1")
        self.bundle(self.managed, "Maxon", CFBundleIdentifier="net.maxon.app-manager",
                    CFBundleShortVersionString="2027.1.1")
        app = json.loads(self.run_cli("--app", "maxon-app", "--json"))["apps"]["maxon-app"]
        self.assertEqual(app["team"], "4ZY22YGXQG")
        self.assertEqual(app["updateMode"], "vendor")
        self.assertTrue(app["copies"][0]["matchesReference"])
        self.assertEqual(app["copies"][1]["status"], "unexpected-identifier")
        self.assertEqual(app["availability"], "review-identity")

    def test_source_handler_is_document_metadata_only(self):
        document = {"LSItemContentTypes": ["org.workstation.source.example"],
                    "CFBundleTypeRole": "Viewer", "LSHandlerRank": "Alternate"}
        for role, expected in [("Viewer", True), ("Editor", False)]:
            self.bundle(self.managed if expected else self.system, "Source in Code",
                        CFBundleIdentifier="org.workstation.source",
                        CFBundleDocumentTypes=[{**document, "CFBundleTypeRole": role}])
        app = json.loads(self.run_cli("--app", "source-in-code", "--json"))["apps"]["source-in-code"]
        self.assertEqual([copy["declaresDocumentHandler"] for copy in app["copies"]], [True, False])
        self.assertIn("Open with", app["checks"][0]["setting"])
        self.assertNotIn("Quick Look", self.run_cli("--app", "source-in-code"))

    @unittest.skipIf(permissions.tomllib is None, "requires Python 3.11+ TOML reader")
    def test_requirements_and_updater_are_independent(self):
        self.bundle(self.managed, "ChatGPT", CFBundleIdentifier="com.openai.codex")
        config = self.root / "requirements.toml"
        config.write_text('[features]\nin_app_updates = false\nsecret = "private fixture"')
        with patch.object(permissions, "REQUIREMENTS", config), \
                patch.object(permissions, "origins", return_value=None), \
                patch.object(permissions, "signing", return_value="team-matches"):
            with patch.object(permissions, "preference", side_effect=AssertionError):
                preview = json.loads(self.run_cli("--app", "chatgpt", "--json"))["apps"]["chatgpt"]
            self.assertIsNone(preview["updateConflict"])
            self.assertEqual(set(preview["updateChecks"].values()), {"not-probed"})
            for first, second, expected in [
                ("different", "unknown", True), ("different", "different", True),
                ("matches", "matches", False), ("matches", "unknown", None),
            ]:
                with patch.object(permissions, "preference", side_effect=[first, second]):
                    text = self.run_cli("--app", "chatgpt", "--verify", "--json")
                self.assertNotIn("private fixture", text)
                item = json.loads(text)["apps"]["chatgpt"]
                self.assertEqual(item["updateChecks"]["features.in_app_updates"], "matches")
                self.assertIs(item["updateConflict"], expected)
            for value, expected in [('true', 'different'), ('"false"', 'different-type'),
                                    ('invalid', 'unknown')]:
                config.write_text('[features]\nin_app_updates = ' + value)
                self.assertEqual(permissions.codex_requirement(), expected)
            config.write_text('[other]\nin_app_updates = false')
            with patch.object(permissions, "preference", side_effect=["matches", "different"]):
                uncertain = json.loads(self.run_cli("--app", "chatgpt", "--verify", "--json"))
            self.assertIsNone(uncertain["apps"]["chatgpt"]["updateConflict"])

    def test_declared_verified_support_copy_is_not_a_second_install(self):
        self.bundle(self.system, "Google Drive", CFBundleIdentifier="com.google.drivefs")
        allowed = "~/Library/Application Support/Example/Private Label.app"
        target = "/Applications/Google Drive.app"
        origin = {"com.google.drivefs": {
            "expected": {"path": target, "secondaryPaths": [allowed]},
            "copies": [{"path": target, "running": False},
                       {"path": allowed, "running": True, "approvedSecondary": True},
                       {"path": "other", "running": True, "approvedSecondary": True}],
            "issues": [],
        }}
        with patch.object(permissions, "origins", return_value=origin), \
                patch.object(permissions, "signing", return_value="team-matches"):
            text = self.run_cli("--app", "google-drive", "--verify", "--json")
            self.assertNotIn("Private Label", text)
            app = json.loads(text)["apps"]["google-drive"]
            self.assertEqual(app["supportCopies"], {"approved": 1, "running": 1})
            self.assertIs(app["copies"][0]["running"], False)
            self.assertEqual(app["availability"], "unverified")
            origin["com.google.drivefs"]["issues"] = ["secondary-unverified"]
            origin["com.google.drivefs"]["copies"][1]["approvedSecondary"] = False
            app = json.loads(self.run_cli("--app", "google-drive", "--verify", "--json"))["apps"]["google-drive"]
            self.assertEqual(app["supportCopies"], {"approved": 0, "running": 0})
            self.assertEqual(app["availability"], "review-identity")

    def test_inaccessible_app_is_reported_separately(self):
        with patch.object(Path, "stat", side_effect=PermissionError):
            row = permissions.inspect_copy(self.root, "standard", self.root / "Demo.app", {}, False, {})
        self.assertEqual(row["status"], "unreadable")


if __name__ == "__main__":
    unittest.main()
