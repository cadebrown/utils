"""Exercise the command boundary without contacting a provider or a vault."""

import os
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).parent
LAUNCH = (ROOT / "machine-client.sh").read_text()


def test():
    with tempfile.TemporaryDirectory() as td:
        here = Path(td)
        for name in ("native", "setup"):
            f = here / name
            f.write_text('#!/bin/sh\nprintf "%s\\n" "${0##*/}" "$@"\nexit 17\n')
            f.chmod(0o700)

        def call(client, args, **env):
            program = (
                """set -eu
client=$1; native=$2; setup=$3; route=$4; shift 4
"""
                + LAUNCH
            )
            route = "gitlab-api" if client == "glab" else "cloudflare-api"
            return subprocess.run(
                [
                    "bash",
                    "-c",
                    program,
                    "fixture",
                    client,
                    str(here / "native"),
                    str(here / "setup"),
                    route,
                    *args,
                ],
                text=True,
                capture_output=True,
                cwd=here,
                env={"PATH": os.environ["PATH"], "HOME": td, **env},
                check=False,
            )

        for name, args in (
            ("cf", ["auth", "whoami"]),
            ("cf", ["d1", "list"]),
            ("wrangler", ["whoami"]),
            ("wrangler", ["d1", "list", "--json"]),
            ("glab", ["auth", "status"]),
            ("glab", ["api", "user"]),
            ("glab", ["api", "projects/123"]),
        ):
            result = call(name, args)
            lines = result.stdout.splitlines()
            assert result.returncode == 17 and lines[:3] == ["setup", "auth", "run"]
            assert lines[3:6] == [
                "--machine",
                "gitlab-api" if name == "glab" else "cloudflare-api",
                "--",
            ]
            assert lines[6] == str(here / "native")
            assert lines[7:] == args + (
                ["--hostname", "gitlab.com"] if name == "glab" else []
            )
            secret = "GITLAB_TOKEN" if name == "glab" else "CLOUDFLARE_API_TOKEN"
            for override in ({"SETUP_NATIVE_AUTH": "1"}, {secret: "fixture-only"}):
                assert call(name, args, **override).stdout.splitlines() == [
                    "native",
                    *args,
                ]
        for name, args in (
            ("wrangler", ["--config", "project.toml", "dev"]),
            ("wrangler", ["deploy"]),
            ("cf", ["--format", "json", "auth", "login"]),
            ("cf", ["auth", "token"]),
            ("cf", ["d1", "list", "--profile", "other"]),
            ("glab", ["api", "user", "--hostname", "example.org"]),
            ("glab", ["api", "https://example.org"]),
            ("glab", ["api", "projects/1", "--method", "DELETE"]),
            ("glab", ["mr", "list"]),
            ("glab", ["alias", "run"]),
        ):
            assert call(name, args).stdout.splitlines() == ["native", *args]
        for name in ["cf", "glab", "wrangler"]:
            for args in (
                [],
                ["--version"],
                ["--help"],
                ["completion", "bash"],
                ["auth", "login"],
            ):
                assert call(name, args).stdout.splitlines() == ["native", *args]
        assert call("cf", ["d1", "list"], CLOUDFLARE_ACCOUNT_ID="bad").returncode == 2
        assert (
            "CLOUDFLARE_ACCOUNT_ID=" + "a" * 32
            in call("cf", ["d1", "list"], CLOUDFLARE_ACCOUNT_ID="a" * 32).stdout
        )
        assert call(
            "glab", ["api", "user"], GITLAB_HOST="example.org"
        ).stdout.startswith("native")
        print("Machine client checks passed. No provider or credential access.")


if __name__ == "__main__":
    test()
