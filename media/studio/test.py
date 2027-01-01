"""Run with python3 -IB media/studio/test.py. All paths are disposable."""

import contextlib
import io
import json
import os
import plistlib
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parent))
import inspect_studio as studio


class Studio(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name).resolve()
        self.project = self.root / "New Game"
        self.output = self.root / "Test Results"
        self.ver = self.project / "ProjectSettings/ProjectVersion.txt"
        self.deps = self.project / "Packages/manifest.json"
        self.editor = self.root / "Unity Editor.app"
        self.exe = self.editor / "Contents/MacOS/Unity"
        for folder in [
            self.project / "Assets",
            self.output,
            self.ver.parent,
            self.deps.parent,
            self.exe.parent,
        ]:
            folder.mkdir(parents=True)
        self.exe.write_text("#!/bin/sh\nexit 52\n")
        self.exe.chmod(0o700)
        self.info = {"version": "7000.0.0b2", "bundle": str(self.editor)}
        self.ver.write_text("m_EditorVersion: 7000.0.0b2\n")
        self.deps.write_text('{"dependencies":{"com.unity.test-framework":"1.5.0"}}')

    def plan(self, mode="EditMode"):
        return studio.unity_plan(self.project, self.output, mode, self.info)

    def test_beta_modes_and_argument_boundaries(self):
        for mode in ("EditMode", "PlayMode"):
            row = self.plan(mode)
            self.assertTrue(row["testFrameworkDirectDependency"])
            self.assertEqual(
                row["argv"],
                [
                    str(self.exe),
                    "-batchmode",
                    "-projectPath",
                    str(self.project),
                    "-runTests",
                    "-testPlatform",
                    mode,
                    "-testResults",
                    str(self.output / "results.xml"),
                    "-logFile",
                    str(self.output / "editor.log"),
                ],
            )
        self.assertEqual(list(self.output.iterdir()), [])

    def test_version_mismatch_ambiguous_or_unsupported(self):
        for version in (
            "6000.7.1f1",
            "7000.0.0b2\nm_EditorVersion: 7000.0.0b1",
            "7000.0.0b2\nm_EditorVersion: invalid",
            "latest",
        ):
            self.ver.write_text("m_EditorVersion: " + version)
            with self.assertRaisesRegex(ValueError, "version"):
                self.plan()

    def test_stable_project_without_direct_test_dependency(self):
        self.ver.write_text("m_EditorVersion: 6000.7.1f1\n")
        self.info["version"] = "6000.7.1f1"
        self.deps.write_text('{"dependencies":{}}')
        self.assertFalse(self.plan()["testFrameworkDirectDependency"])
        self.deps.write_text("private-reference")
        with self.assertRaises(ValueError):
            self.plan()

    def test_existing_results_inside_project_and_lock_refused(self):
        f = self.output / "results.xml"
        f.write_text("preserve")
        with self.assertRaisesRegex(ValueError, "empty"):
            self.plan()
        self.assertEqual(f.read_text(), "preserve")
        self.output = self.project / "Assets"
        with self.assertRaisesRegex(ValueError, "outside"):
            self.plan()
        lock = self.project / "Temp/UnityLockfile"
        lock.parent.mkdir()
        lock.touch()
        with self.assertRaisesRegex(ValueError, "lock"):
            self.plan()

    def test_no_symlinked_metadata(self):
        original = self.root / "old.txt"
        self.ver.rename(original)
        self.ver.symlink_to(original)
        with self.assertRaisesRegex(ValueError, "metadata"):
            self.plan()

    def test_result_summary_and_exit_codes(self):
        file = self.root / "results.xml"
        for count, passed, skipped, expected in [
            (2, 2, 0, 0),
            (2, 1, 1, 1),
            (0, 0, 0, 1),
            (5, 4, 0, 2),
        ]:
            file.write_text(
                f'<test-run total="{count}" passed="{passed}" skipped="{skipped}" '
                'failed="0" inconclusive="0" result="Passed"><output>private log</output></test-run>'
            )
            out = io.StringIO()
            with (
                patch.object(
                    sys, "argv", ["studio-inspect", "unity-results", str(file)]
                ),
                contextlib.redirect_stdout(out),
                contextlib.redirect_stderr(io.StringIO()),
            ):
                self.assertEqual(studio.main(), expected)
            self.assertNotIn("private log", out.getvalue())
        file.write_text("<!DOCTYPE test-run><test-run />")
        with self.assertRaisesRegex(ValueError, "declaration"):
            studio.test_report(file)

    def test_single_wav_export(self):
        project = self.root / "Example ' $x.FLP"
        project.write_bytes(b"fixture")
        cmd = studio.fl_plan(project, self.info)
        self.assertEqual(
            cmd["argv"],
            [
                "/usr/bin/open",
                str(self.editor),
                "--args",
                "-R",
                "-Ewav",
                "-F" + str(project),
            ],
        )
        self.assertFalse(Path(cmd["expectedOutput"]).exists())
        project.with_suffix(".WAV").symlink_to(self.root / "missing")
        with self.assertRaisesRegex(ValueError, "WAV"):
            studio.fl_plan(project, self.info)
        for unsafe in (self.root, self.deps, self.root / "Absent.flp"):
            with self.assertRaises(ValueError):
                studio.fl_plan(unsafe, self.info)

    def test_build_only_metadata(self):
        bundle = (
            self.root / "Library/Audio/Plug-Ins/Components/Fixture.component/Contents"
        )
        bundle.mkdir(parents=True)
        (bundle / "Info.plist").write_bytes(
            plistlib.dumps(
                {"CFBundleIdentifier": "org.example.build", "CFBundleVersion": "20"}
            )
        )
        items, issues = studio.plugins(self.root, self.root / "System")
        self.assertEqual(issues, {"buildOnly": 1})
        self.assertNotIn("version", items[0])
        req = self.root / "build.toml"
        body = '[[plugins]]\nid="org.example.build"\nformat="AU"\nbuild="20"'
        req.write_text(body)
        self.assertEqual(studio.check_requirements(req, items, {}), [])
        req.write_text(body.replace("build=", "version="))
        self.assertEqual(
            studio.check_requirements(req, items, {}),
            [{"pluginIndex": 0, "issue": "version mismatch"}],
        )

    def test_plugins(self):
        system = self.root / "System"
        for lib in (system, self.root / "Library"):
            p = lib / "Audio/Plug-Ins/VST3/Company/Example.vst3/Contents"
            p.mkdir(parents=True)
            (p / "Info.plist").write_bytes(
                plistlib.dumps(
                    {
                        "CFBundleIdentifier": "org.example.synth",
                        "CFBundleShortVersionString": "1.2.3",
                    }
                )
            )
        p.parents[1].joinpath("Broken.vst3").mkdir()
        p.parents[1].joinpath("Link.vst3").symlink_to(p.parent)
        items, issues = studio.plugins(self.root, system)
        self.assertEqual(len(items), 3)
        self.assertEqual(issues, {"incompleteMetadata": 1, "linkedEntries": 1})
        with patch.object(studio, "plugins", return_value=(items, issues)):
            report = studio.inventory(self.root, None, False, None)
            self.assertEqual(report["duplicatePluginIdsWithinFormat"], 1)
            self.assertEqual(report["plugins"]["VST3"], 3)
            self.assertNotIn("Example", json.dumps(report))
            self.assertNotIn(str(self.root), json.dumps(report))

    def test_toml_reports_missing_versions_and_duplicates(self):
        req = Path(__file__).resolve().with_name("example.toml")
        folders = dict.fromkeys(studio.RESOURCES, True)
        vst = {"id": "org.example.synth", "format": "VST3", "version": "1.2.3"}
        au = {"id": "org.example.delay", "format": "AU", "version": "1"}
        self.assertEqual(studio.check_requirements(req, [vst, au], folders), [])
        bad = {**vst, "version": "2"}
        self.assertEqual(
            studio.check_requirements(req, [bad], folders),
            [
                {"pluginIndex": 0, "issue": "version mismatch"},
                {"pluginIndex": 1, "issue": "missing"},
            ],
        )
        self.assertEqual(
            studio.check_requirements(req, [vst, vst, au], folders),
            [{"pluginIndex": 0, "issue": "ambiguous"}],
        )
        incorrect = self.root / "wrong.toml"
        incorrect.write_text('[[plugins]]\npath = "unused"')
        with self.assertRaises(ValueError):
            studio.check_requirements(incorrect, [], folders)

    def test_malformed_or_failed_verifier_never_produces_plan(self):
        key = "unity-editor"
        row = f"{key}\t{self.editor}\tUnity version 7000.0.0b2\tverified\n"
        with (
            patch.dict(os.environ, STUDIO_VERIFIER="/fixture/verify"),
            patch.object(studio.subprocess, "run") as run,
        ):
            run.return_value = subprocess.CompletedProcess([], 0, row, "")
            self.assertEqual(studio.app(key), self.info)
            for status, text in (
                (1, row),
                (0, row + row),
                (0, ""),
                (0, row.replace("verified", "unknown")),
            ):
                run.return_value = subprocess.CompletedProcess([], status, text, "")
                out = io.StringIO()
                with (
                    patch.object(
                        sys,
                        "argv",
                        [
                            "studio-inspect",
                            "unity-plan",
                            str(self.project),
                            "--results",
                            str(self.output),
                        ],
                    ),
                    contextlib.redirect_stdout(out),
                    contextlib.redirect_stderr(io.StringIO()),
                ):
                    self.assertEqual(studio.main(), 2)
                self.assertEqual(out.getvalue(), "")
                self.assertEqual(
                    run.call_args.args[0], ["/fixture/verify", "check", key]
                )


if __name__ == "__main__":
    unittest.main()
