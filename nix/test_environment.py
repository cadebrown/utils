"""Offline behavioral checks for the Nix package-to-guide build step."""

import json
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory

from environment import render


class EnvironmentTest(unittest.TestCase):
    def setUp(self):
        temp = TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.out = self.root / "out"
        self.base = self.root / "pkg"
        folder = self.base / "bin"
        folder.mkdir(parents=True)
        exe = folder / "real-command"
        exe.write_text("#!/bin/sh\ntouch " + str(self.root / "ran") + "\n")
        exe.chmod(0o755)
        (folder / "alias").symlink_to(exe)
        (folder / "readme").write_text("not executable")
        (folder / ".wrapped").symlink_to(exe)
        (folder / "missing").symlink_to(folder / "gone")
        self.manifest = {
            "groups": {
                "example": {
                    "skill": "profile-example",
                    "description": "Inspect files.",
                    "workflow": "Check the file format before conversion.",
                    "packages": ["utilities"],
                    "external": ["A local input"],
                }
            },
            "packages": [
                {
                    "name": "utilities",
                    "version": "1",
                    "homepage": None,
                    "description": "A description\nwith whitespace",
                    "bins": [str(self.base)],
                    "docs": [str(self.base)],
                }
            ],
        }

    def test_catalog(self):
        man = self.base / "share/man/man1"
        man.mkdir(parents=True)
        (man / "example.1").write_text("example")
        render(self.manifest, self.out)
        catalog = json.loads((self.out / "catalog.json").read_text())
        pkg = catalog["packages"]["utilities"]
        self.assertEqual(pkg["commands"], ["alias", "real-command"])
        self.assertFalse((self.root / "ran").exists())
        self.assertEqual(pkg["docs"], [str(man.parent)])
        self.assertTrue(Path(pkg["skill"]).is_file())
        heading = self.out / "groups/profile-example"
        self.assertIn("real-command", (heading / "commands.md").read_text())
        self.assertIn("A local input", (heading / "SKILL.md").read_text())
        self.assertEqual(pkg["description"], "A description with whitespace")

    def test_unversioned_library(self):
        self.manifest["packages"][0].update(bins=[], version="")
        render(self.manifest, self.out)
        data = json.loads((self.out / "catalog.json").read_text())["packages"][
            "utilities"
        ]
        self.assertEqual((data["commands"], data["docs"]), ([], []))
        self.assertIn("No executable", Path(data["skill"]).read_text())

    def test_binary_release_is_not_promised_as_source(self):
        self.manifest["packages"][0].update(hasInput=True, hasBinary=True)
        render(self.manifest, self.out)
        catalog = json.loads((self.out / "catalog.json").read_text())
        item = catalog["packages"]["utilities"]
        guide = Path(item["skill"]).read_text()
        self.assertTrue(item["hasInput"])
        self.assertIn("prebuilt components", guide)
        self.assertIn("packageInputs", guide)

    def test_ambiguous_versions(self):
        for version in ["1", "2"]:
            with self.subTest(version=version):
                first = self.manifest["packages"][0]
                self.manifest["packages"] = [first, dict(first, version=version)]
                with self.assertRaisesRegex(ValueError, "distinct"):
                    render(self.manifest, self.out)

    def test_reject_unsafe_names(self):
        self.manifest["packages"][0]["name"] = "../../outside"
        with self.assertRaises(ValueError):
            render(self.manifest, self.out)
        self.assertFalse((self.root / "outside").exists())


if __name__ == "__main__":
    unittest.main()
