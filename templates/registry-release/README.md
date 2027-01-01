# Publish a reviewed crate from a protected tag

Copy the files below into a trusted Rust project. They are inactive here. A protected tag such as `v1.2.3` selects a single crate whose version is exactly `1.2.3`. Publishing remains disabled until the repository, environment and existing crate have all been enrolled deliberately.

```mermaid
flowchart LR
    Tag[Version tag] --> Check[Tag, commit, default branch and crate]
    Check --> Test[Tests and dry run]
    Test --> Review[Protected environment]
    Review --> Compare[Fresh package matches digest]
    Compare --> Publish[Short-lived grant and publish]
```

## Choose one publisher

| Platform | Files to copy | Trust configuration |
| --- | --- | --- |
| GitHub.com | `github.yml` → `.github/workflows/registry-release.yml`, `check.py` → `ci/check.py` | Register the repository owner, repo, workflow filename `registry-release.yml` and environment `crates-io`. |
| GitLab.com (public beta) | `gitlab.yml` → `.gitlab-ci.yml`, `check.py` → `ci/check.py`, `gitlab_publish.py` → `ci/gitlab_publish.py` | Register the namespace, project, workflow path `.gitlab-ci.yml` and environment `crates-io`. Use isolated ephemeral runners tagged `crate-release` with Git, Python, Rust and CA roots. |

Do not replace an existing pipeline without reviewing its jobs and rules. Use the registered workflow path, not a second workflow that happens to include the same steps. Choose one origin if a repository mirrors to both providers.

1. **Prepare the package.** Start at the workspace root. Commit `Cargo.lock` and pin a supported Rust toolchain. Set `publish = ["crates-io"]` in the selected package manifest. Keep other members private unless separately reviewed. The template supports one package per stable tag. A first-ever release requires separate owner-controlled publication before trusted publishing can be configured.
2. **Protect the source.** Restrict creation, movement and deletion of `v*` tags and protect the default branch. Require review for the workflow, scripts, Cargo configuration, toolchain and dependency changes. Only trust release commits already reachable from the default branch. Never run these jobs on unreviewed tags or use an untrusted runner.
3. **Test without publication.** Set the repository or project variable `RELEASE_CRATE` to the exact package name. Leave `CRATES_IO_PUBLISH` unset and keep publishing disabled at the registry. Rehearse locally first. A tag push is an external action. In a trusted staging project a matching tag exercises only the check job until publishing is enabled.
4. **Enroll explicitly.** In the existing crate's settings add a [trusted publisher](https://crates.io/docs/trusted-publishing) with the exact identity above. Create and protect the `crates-io` environment and limit deployments to version tags. Use required reviewers where available. Set `APPROVED_CRATE` **only for that environment** to the matching package. As a final opt-in, set `CRATES_IO_PUBLISH` in project or repository variables to the exact `owner/repository` or `group/project` path. Restrict who can override CI variables. A matching new tag can publish automatically only if the project explicitly authorizes publication on tag creation. If the host plan cannot enforce the intended protection, leave the opt-in disabled.
5. **Verify each release.** Confirm the CI source commit, package file list, version and archive digest. After approval check the registry version and checksum independently. If a step times out, inspect the registry before rerunning. A published version cannot be replaced. Follow the project's incident process for yanking or issuing a corrected version.

The environment name alone does not configure approvers. Review [GitHub deployment protection](https://docs.github.com/en/actions/how-tos/deploy/configure-and-manage-deployments/manage-environments) or [GitLab deployment approvals](https://docs.gitlab.com/ci/environments/deployment_approvals/). On GitLab, approval still requires a manual **Run**. Use fresh disposable executors for **both** jobs. The GitLab example expects an empty `/tmp/crate-release-target` per job. Keep credentials and secrets out of tests and dry runs. Protect the release runner, workflow variables and environment independently.

## Rehearse locally

Use a trusted clean checkout with the intended version tag. Substitute the actual branch, package and version. The commands below do not create tags.

```sh
export RELEASE_CRATE=example_lib
export RELEASE_TAG=v1.2.3
export RELEASE_COMMIT="$(git rev-parse HEAD)"
export RELEASE_BRANCH=refs/remotes/origin/main
python3 -I ci/check.py check
cargo package --list --locked -p "$RELEASE_CRATE"
python3 -I ci/check.py dry-run
```

The check validates the tag's commit, ancestry, clean tree, workspace member, version, registry allowlist and lockfile. The dry run executes the package tests, runs Cargo's non-uploading publish check and builds a verified package. It can contact the crates.io index and execute build scripts. For an offline rehearsal with available dependencies use `CARGO_NET_OFFLINE=true python3 -I ci/check.py package`, which omits the registry dry run.

Only a digest crosses jobs. GitLab transfers it in a per-pipeline artifact and reads it directly to avoid CI variable precedence. Keep that artifact available until the approval job begins. A fresh checkout rebuilds the source archive without running package verification twice and compares its SHA-256 with the tested archive. Cargo repackages on publish, so a deterministic toolchain, trusted workflow and independent registry check still matter. The publisher skips the compile step to keep build scripts out of the credentialed command. Keep the publication job free of shared caches, third-party steps and unrelated secrets. OIDC authority spans the whole job. The GitHub action and GitLab helper request a temporary registry grant and attempt revocation afterward. An interrupted job may leave it valid until expiry.

## Validate and retire the template

Inside this template, run `python3 -IB test.py` with Python 3.11+, PyYAML, Git and Cargo. The tests use temporary repositories, isolated offline Cargo homes, a real dependency-free workspace and mocked GitLab exchange, upload and cleanup. Run `actionlint github.yml` and review GitLab's configuration with CI Lint in the destination project before enabling publication. No registry credential is needed for these tests. Recheck action commit pins, toolchain and CI protections when updating. To retire, disable the opt-in, cancel pending release jobs, remove the trusted publisher at crates.io and remove the copied workflow, helper files and environment variables.

[Cargo publishing](https://doc.rust-lang.org/cargo/commands/cargo-publish.html) · [Rust's GitHub action](https://github.com/rust-lang/crates-io-auth-action) · [GitHub environments](https://docs.github.com/en/actions/how-tos/deploy/configure-and-manage-deployments/manage-environments) · [GitLab ID tokens](https://docs.gitlab.com/ci/secrets/id_token_authentication/) · [GitLab protected environments](https://docs.gitlab.com/ci/environments/protected_environments/)
