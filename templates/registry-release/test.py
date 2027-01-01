"""Offline tests using a disposable Git repository. No publishing or live credentials."""

import importlib.util
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import yaml

HERE = Path(__file__).resolve().parent


class ReleaseChecks(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        root = Path(tmp.name).resolve()
        self.directory = root / "crate"
        self.directory.mkdir()
        self.env = {
            k: os.environ[k]
            for k in ["PATH", "RUSTUP_HOME", "SDKROOT", "DEVELOPER_DIR", "TMPDIR"]
            if k in os.environ
        }
        self.env.update(
            HOME=str(root),
            RUSTUP_HOME=os.environ.get("RUSTUP_HOME", str(Path.home() / ".rustup")),
            RUSTUP_AUTO_INSTALL="0",
            CARGO_HOME=str(root / "cargo"),
            CARGO_TARGET_DIR=str(root / "target"),
            CARGO_NET_OFFLINE="true",
            GIT_CONFIG_NOSYSTEM="1",
            GIT_CONFIG_GLOBAL=os.devnull,
            RELEASE_BRANCH="refs/heads/main",
            RELEASE_TAG="v1.2.3",
            RELEASE_CRATE="demo",
        )
        self.tool("git", "init", "-q", "-b", "main")
        self.tool("git", "config", "user.name", "Test")
        self.tool("git", "config", "user.email", "test@example.invalid")
        (self.directory / "Cargo.toml").write_text(
            '[workspace]\nmembers=["demo"]\nresolver="2"\n'
        )
        src = self.directory / "demo/src"
        src.mkdir(parents=True)
        (src / "lib.rs").write_text("pub const VALUE: u32 = 3;\n")
        self.manifest = self.directory / "demo/Cargo.toml"
        self.manifest.write_text(
            '[package]\nname="demo"\nversion="1.2.3"\nedition="2021"\npublish=["crates-io"]\n'
        )
        self.tool("cargo", "generate-lockfile", "--offline")
        self.snapshot("main")

    def tool(self, *args):
        return subprocess.check_output(
            args, text=True, cwd=self.directory, env=self.env
        ).strip()

    def snapshot(self, label):
        self.tool("git", "add", ".")
        self.tool("git", "commit", "-qm", label)
        self.env["RELEASE_COMMIT"] = self.tool("git", "rev-parse", "HEAD")
        self.tool("git", "tag", "-fa", "v1.2.3", "-m", "release")

    def verify(self, mode="check", *, success=True, **values):
        p = subprocess.run(
            [sys.executable, "-I", str(HERE / "check.py"), mode],
            env={**self.env, **values},
            capture_output=True,
            text=True,
            check=False,
            cwd=self.directory,
        )
        self.assertEqual(p.returncode == 0, success, p.stderr)
        return p.stdout.strip()

    def test_annotated_tag_and_matching_package(self):
        self.verify()
        digest = self.verify("package")
        self.assertRegex(digest, "^[0-9a-f]{64}$")
        self.assertEqual(self.verify("compare", REVIEWED_DIGEST=digest), digest)
        self.verify("compare", success=False, REVIEWED_DIGEST="0" * 64)
        self.verify("compare", success=False, REVIEWED_DIGEST="")

    def test_invalid_selection(self):
        for key, value in [
            ("RELEASE_COMMIT", "0" * 40),
            ("RELEASE_CRATE", "*"),
            ("RELEASE_CRATE", "missing"),
            ("RELEASE_TAG", "v1.2.3-rc.1"),
            ("RELEASE_TAG", "v1.2.3\n"),
            ("RELEASE_BRANCH", "--help"),
            ("RELEASE_BRANCH", "refs/heads/missing"),
        ]:
            with self.subTest(key=key, value=value):
                self.verify(success=False, **{key: value})

    def test_dirty_source_and_disallowed_registry(self):
        self.manifest.write_text(
            self.manifest.read_text().replace('["crates-io"]', "false")
        )
        self.verify(success=False)
        self.snapshot("private")
        self.verify(success=False)

    def test_tag_moved_or_version_differs(self):
        self.tool("git", "tag", "v2.0.0")
        self.verify(success=False, RELEASE_TAG="v2.0.0")
        self.tool("git", "commit", "-qm", "next", "--allow-empty")
        self.verify(success=False, RELEASE_COMMIT=self.tool("git", "rev-parse", "HEAD"))

    def test_tag_outside_default_branch(self):
        self.tool("git", "switch", "-qc", "side")
        (self.directory / "README.md").write_text("side branch")
        self.snapshot("side")
        self.verify(success=False)

    def test_untracked_lock(self):
        self.tool("git", "rm", "-q", "Cargo.lock")
        self.tool("git", "commit", "-qm", "drop lock")
        self.env["RELEASE_COMMIT"] = self.tool("git", "rev-parse", "HEAD")
        self.tool("git", "tag", "-f", "v1.2.3")
        self.verify(success=False)


class WorkflowTests(unittest.TestCase):
    def test_github(self):
        jobs = yaml.load((HERE / "github.yml").read_text(), Loader=yaml.BaseLoader)[
            "jobs"
        ]
        verify, release = jobs["test"], jobs["publish"]
        self.assertNotIn("permissions", verify)
        self.assertIn("github.event.created", verify["if"])
        self.assertIn("github.ref_protected", verify["if"])
        self.assertEqual(release["needs"], "test")
        self.assertIn("github.ref_protected", release["if"])
        self.assertIn("CRATES_IO_PUBLISH", release["if"])
        self.assertEqual(release["environment"], "crates-io")
        self.assertEqual(
            release["permissions"], {"contents": "read", "id-token": "write"}
        )
        for job in (verify, release):
            for step in job["steps"]:
                if "uses" in step:
                    self.assertRegex(step["uses"], r"@[0-9a-f]{40}$")
            checkout = job["steps"][0]["with"]
            self.assertEqual(checkout["persist-credentials"], "false")
            self.assertEqual(checkout["ref"], "${{ github.sha }}")
        self.assertIn("check.py compare", release["steps"][1]["run"])
        self.assertEqual(release["steps"][2]["id"], "auth")
        self.assertEqual(
            release["steps"][3]["env"]["CARGO_REGISTRY_TOKEN"],
            "${{ steps.auth.outputs.token }}",
        )

    def test_gitlab(self):
        jobs = yaml.load((HERE / "gitlab.yml").read_text(), Loader=yaml.BaseLoader)
        self.assertNotIn("id_tokens", jobs["check-crate"])
        for j in ("check-crate", "publish-crate"):
            self.assertIn("CI_COMMIT_REF_PROTECTED", jobs[j]["rules"][0]["if"])
            self.assertIn("CI_COMMIT_BEFORE_SHA", jobs[j]["rules"][0]["if"])
        self.assertEqual(
            jobs["check-crate"]["artifacts"]["paths"],
            ["release-$CI_PIPELINE_ID.sha256"],
        )
        release = jobs["publish-crate"]
        self.assertIn('REVIEWED_DIGEST=$(cat "$tmp/digest")', release["script"][0])
        self.assertEqual(release["needs"], ["check-crate"])
        self.assertIn("CI_COMMIT_REF_PROTECTED", release["rules"][0]["if"])
        self.assertEqual(release["id_tokens"]["CRATES_IO_ID_TOKEN"]["aud"], "crates.io")
        self.assertEqual(release["environment"], "crates-io")

    def test_gitlab_identity_only_reaches_exchange_and_always_revokes(self):
        spec = importlib.util.spec_from_file_location("job", HERE / "gitlab_publish.py")
        job = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(job)
        env = {
            "CI_SERVER_HOST": "gitlab.com",
            "CI_ENVIRONMENT_NAME": "crates-io",
            "CI_COMMIT_REF_PROTECTED": "true",
            "CI_PIPELINE_SOURCE": "push",
            "CI_COMMIT_BEFORE_SHA": "0" * 40,
            "CI_COMMIT_TAG": "v1.2.3",
            "RELEASE_TAG": "v1.2.3",
            "CI_COMMIT_SHA": "a" * 40,
            "RELEASE_COMMIT": "a" * 40,
            "CI_PROJECT_PATH": "example/demo",
            "CRATES_IO_PUBLISH": "example/demo",
            "RELEASE_CRATE": "demo",
            "APPROVED_CRATE": "demo",
            "CRATES_IO_ID_TOKEN": "fixture-only",
        }
        with (
            patch.object(job, "registry", return_value="synthetic") as registry,
            patch.object(subprocess, "run") as run,
        ):
            for field in (
                "CI_COMMIT_BEFORE_SHA",
                "CI_COMMIT_REF_PROTECTED",
                "APPROVED_CRATE",
                "CRATES_IO_PUBLISH",
                "CI_ENVIRONMENT_NAME",
            ):
                with (
                    patch.dict(os.environ, {**env, field: ""}, clear=True),
                    self.assertRaises(SystemExit),
                ):
                    job.main()
            run.assert_not_called()
            registry.assert_not_called()
            run.side_effect = [None, subprocess.CalledProcessError(1, "cargo")]
            with (
                patch.dict(os.environ, env, clear=True),
                self.assertRaises(subprocess.CalledProcessError),
            ):
                job.main()
            self.assertEqual(
                [c.args[0] for c in registry.call_args_list], ["POST", "DELETE"]
            )
            self.assertEqual(run.call_args_list[0].args[0][-1], "compare")
            self.assertNotIn("CRATES_IO_ID_TOKEN", run.call_args.kwargs["env"])
            self.assertEqual(
                run.call_args.kwargs["env"]["CARGO_REGISTRY_TOKEN"], "synthetic"
            )


if __name__ == "__main__":
    unittest.main()
