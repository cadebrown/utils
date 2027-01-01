"""GitLab.com protected release job. Run only in the registered CI workflow."""

import http.client
import json
import os
import subprocess
import sys


def registry(method, project, *, identity=None, token=None):
    # Do not follow redirects or echo a credential, request or response body.
    conn = http.client.HTTPSConnection("crates.io", timeout=30)
    headers = {"User-Agent": f"release-ci/1.0 (https://gitlab.com/{project})"}
    body = None
    if identity:
        body = json.dumps({"jwt": identity})
        headers["Content-Type"] = "application/json"
    if token:
        headers["Authorization"] = "Bearer " + token
    try:
        conn.request(method, "/api/v1/trusted_publishing/tokens", body, headers)
        response = conn.getresponse()
        if not 200 <= response.status < 300:
            sys.exit(f"Trusted publishing {method} failed (HTTP {response.status}).")
        if method == "POST":
            value = json.loads(response.read())["token"]
            if not isinstance(value, str) or not value or not value.isprintable():
                sys.exit("Registry returned no usable credential.")
            return value
    finally:
        conn.close()


def main():
    env = os.environ
    project = env.get("CI_PROJECT_PATH")
    crate = env.get("RELEASE_CRATE")
    if not (
        env.get("CI_SERVER_HOST") == "gitlab.com"
        and env.get("CI_ENVIRONMENT_NAME") == "crates-io"
        and env.get("CI_COMMIT_REF_PROTECTED") == "true"
        and env.get("CI_PIPELINE_SOURCE") == "push"
        and env.get("CI_COMMIT_BEFORE_SHA") == "0" * 40
        and env.get("CI_COMMIT_TAG")
        and env["CI_COMMIT_TAG"] == env.get("RELEASE_TAG")
        and env.get("CI_COMMIT_SHA") == env.get("RELEASE_COMMIT")
        and project
        and project == env.get("CRATES_IO_PUBLISH")
        and crate
        and crate == env.get("APPROVED_CRATE")
    ):
        sys.exit("Protected project, environment, tag and crate approval required.")
    identity = env.pop("CRATES_IO_ID_TOKEN", None)
    if not identity or env.get("CARGO_REGISTRY_TOKEN"):
        sys.exit("Use only the CI job's trusted publishing identity.")
    subprocess.run([sys.executable, "-I", "ci/check.py", "compare"], check=True)
    token = registry("POST", project, identity=identity)
    try:
        subprocess.run(
            [
                "cargo",
                "publish",
                "--locked",
                "--no-verify",
                "--registry",
                "crates-io",
                "--package",
                crate,
            ],
            env={**env, "CARGO_REGISTRY_TOKEN": token},
            check=True,
        )
    finally:
        registry("DELETE", project, token=token)


if __name__ == "__main__":
    try:
        main()
    except (
        OSError,
        http.client.HTTPException,
        KeyError,
        TypeError,
        ValueError,
        subprocess.CalledProcessError,
    ):
        sys.exit(
            "Release interrupted. Verify the registry version and grant before retrying."
        )
