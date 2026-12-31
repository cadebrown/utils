"""Exercise the real preflight script with synthetic process and rsync data only."""

import os
from pathlib import Path
import subprocess
import tempfile
import unittest


GUARD = Path(__file__).resolve().with_name("guard.sh")
FLAGS = ("--recursive --checksum --perms --links --copy-unsafe-links --specials "
         "--delete --chmod=+w --dry-run --itemize-changes").split()


class StartupGuard(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.target = self.root / "My [local] Apps"
        self.source = self.root / "New Apps"
        self.ps = self.tool("mock ps", """
printf '%s\\n' "$@" >> ps.calls
cat processes
echo 'private diagnostic' >&2
exit "$PS_STATUS"
""")
        self.rsync = self.tool("mock comparison", """
printf '%s\\n' "$@" >> rsync.calls
echo 'private diagnostic' >&2
case "$COMPARE" in
    changed) echo 'private file name' ;;
    failed) exit 23 ;;
esac
""")

    def tool(self, name, script):
        path = self.root / name
        path.write_text("#!/bin/sh\nset -eu\n" + script)
        path.chmod(0o700)
        return path

    def bundle(self, name):
        for base in (self.source, self.target):
            (base / name).mkdir(parents=True)
        return str(self.target / name / "Contents/MacOS/Test")

    def check(self, rows, *, login=(), compared=(), inspect=True, ps_status=0, compare="", error=""):
        (self.root / "processes").write_text("\n".join(rows) + "\n")
        for log in ("ps.calls", "rsync.calls"):
            (self.root / log).write_text("")
        run = subprocess.run(
            ["bash", GUARD, self.target, self.source, self.ps, self.rsync, *login],
            cwd=self.root, text=True, capture_output=True, timeout=10,
            env={"PATH": os.environ["PATH"], "PS_STATUS": str(ps_status), "COMPARE": compare},
        )
        self.assertEqual(run.returncode, int(bool(error)), run.stderr)
        self.assertEqual(run.stdout, "")
        self.assertNotIn("private", run.stderr)
        if error:
            self.assertIn(error, run.stderr)
        else:
            self.assertEqual(run.stderr, "")
        self.assertEqual((self.root / "ps.calls").read_text().splitlines(),
                         ["-axww", "-o", "comm="] if inspect else [])
        expected = []
        for name in compared:
            expected.extend([*FLAGS, f"{self.source}/{name}/", f"{self.target}/{name}/"])
        self.assertEqual((self.root / "rsync.calls").read_text().splitlines(), expected)

    def test_once_per_outer_bundle_even_if_only_a_nested_helper_runs(self):
        first = self.bundle("A Tool.app")
        self.bundle("B.app")
        self.bundle("Idle.app")
        helper = str(self.target / "B.app/Contents/Frameworks/Helper.app/Contents/MacOS/Helper")
        self.check([first, helper] * 63, login=["A Tool.app"], compared=["A Tool.app", "B.app"])
        self.check([first], compared=["A Tool.app"])
        self.check([helper], compared=["B.app"])

    def test_outer_apps_in_subfolders_keep_their_relative_path(self):
        first = self.bundle("Utilities [1]/Demo.app")
        second = self.bundle("Vendor Suite/Tools/Demo.app")
        self.bundle("Demo.app")
        helper = second.replace("MacOS/Test", "Frameworks/Child.app/Contents/MacOS/Child")
        self.check([first, helper, second, first], compared=[
            "Utilities [1]/Demo.app", "Vendor Suite/Tools/Demo.app"])
        self.check([helper], compared=["Vendor Suite/Tools/Demo.app"],
                   compare="changed", error="Quit it")
        (self.source / "Utilities [1]/Demo.app").rmdir()
        self.check([first], error="would be removed")

    def test_reject_ambiguous_nested_process_paths(self):
        self.bundle("Example.app")
        for component in ["..", ".", ""]:
            self.check([str(self.target) + "/" + component + "/Example.app/Contents/MacOS/Test"],
                       error="Cannot inspect running")
        (self.target / "Alias").symlink_to(self.source)
        self.check([str(self.target / "Alias/Example.app/Contents/MacOS/Test")],
                   error="Cannot inspect running")

    def test_literal_whole_path_and_line_boundaries(self):
        app = self.bundle("App [1].app")
        self.check(["/backup" + app, "/bin/tool " + app, app.replace("[1]", "1"),
                    app.replace("/Contents/", "/Contents-old/")])
        self.check(["/usr/bin/other", app], compared=["App [1].app"])

    def test_changed_removed_or_unreadable(self):
        app = self.bundle("Sample.app")
        self.check([app, app], compared=["Sample.app"], compare="changed", error="Quit it")
        self.check([app], compared=["Sample.app"], compare="failed", error="Cannot compare")
        (self.source / "Sample.app").rmdir()
        self.check([app], error="would be removed")

    def test_failed_empty_and_unusable_process_snapshots(self):
        app = self.bundle("Review.app")
        self.check([app], ps_status=1, error="Cannot inspect running")
        self.check([], error="Cannot inspect running")
        self.check(["no paths"], error="Cannot inspect running")

    def test_first_install_and_guards_before_process_inspection(self):
        self.check([], inspect=False)
        self.check([], login=["Missing.app"], inspect=False, error="absent")
        self.target.symlink_to(self.source)
        self.check([], inspect=False, error="symlinked")
        self.target.unlink()
        self.target.touch()
        self.check([], inspect=False, error="Cannot inspect the copied")


if __name__ == "__main__":
    unittest.main()
