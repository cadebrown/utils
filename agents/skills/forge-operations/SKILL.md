---
name: forge-operations
description: Manage authorized GitHub and GitLab projects, registry releases, container images and Hugging Face artifacts. Use for a PR or MR, pipeline, package or model handoff. Skip ordinary local editing and unrelated sign-ins.
---

# Deliver a change or artifact

Identify the requested outcome, host, account, repository, namespace, source revision, audience and permitted writes. Reuse the current client's approved account. Keep separate projects and unrelated modifications intact. A checkout, cached grant or successful build does not authorize a remote change. Follow the repository's Git and release rules. Use the git-workflow and pull-request skills for local review and publication.

## Resolve the route

- Run `setup login --plan --all` when available. For an authorized account check use `setup auth verify github`, `setup auth verify gitlab` or `setup auth verify huggingface`. Confirm that the selected project is accessible and the identity matches the task. On an unknown or expired result, check connectivity and the keyring before requesting a new login.
- Use native CLIs for the actual operation. A delegated GitHub App, an interactive user, a GitLab job and a registry publisher have different permissions. Use a connector when it provides a needed action or the requested identity. Stop on access denial. Never expose tokens, configuration dumps or private report contents.
- Match the remote project's exact base and head. For replacement releases inspect the previous version and recovery plan first. Use synthetic inputs to test release tooling. A command named dry-run may still contact a registry, execute build code or push a branch. In particular, GitHub CLI PR creation can push even during a dry run.

## GitHub and GitLab

1. Use `gh repo view OWNER/REPO --json nameWithOwner,defaultBranchRef,visibility` or `glab repo view GROUP/PROJECT --output json`. For private or nested groups specify the actual host. Check account membership, roles and repository policies only in the requested scope.
2. Review the changes, tests, CI, open issues, dependencies, project settings or release assets needed for the task. For a PR use `gh pr view NUMBER -R OWNER/REPO --json baseRefOid,headRefOid,mergeable,state` and `gh pr checks NUMBER -R OWNER/REPO`. For an MR use `glab mr view NUMBER -R GROUP/PROJECT --output json` and compare the MR's head SHA with its pipeline SHA. A successful pipeline on a different revision cannot establish readiness.
3. Prepare the precise change, show it for review as required, then carry out authorized writes only. Use native issue, PR/MR, pipeline, release and project operations. For a missing CLI capability prefer the documented provider API with the same identity. For permission changes, verify current versus intended principals, access and expiry. Check the response and independently reread state before reporting success.

## Registries

- **Rust.** Check the target crate, version, owners, license, included files, lockfile and repository release policy. Run `cargo package --list --locked -p NAME` and the project's checks. Use the [registry release template](https://github.com/cadebrown/utils/tree/main/templates/registry-release) for opt-in protected tag publishing. Treat creating a release tag as publication whenever automation is enabled. Before retrying a failed job verify the exact version on crates.io. Do not expose a personal registry credential to project build code.
- **Containers.** Use Podman for ordinary local work and Docker for Docker-specific projects. Inspect the configured engine with `podman system connection list` or `docker context show`. Confirm the endpoint, remote registry, namespace and visibility independently. An engine connection does not prove registry access. Keep engines on demand. Build and smoke-test with the intended platform and a fully qualified image name. Verify the digest and destination immediately before any approved push and record the remote digest afterward. Never switch contexts, move volumes or replace an existing tag implicitly.
- **Hugging Face.** Confirm the personal or organization namespace, repository type, license and model revision. Inspect `hf models info OWNER/MODEL --revision REVISION` or `hf datasets info OWNER/DATASET --revision REVISION`. Estimate size with `hf download OWNER/MODEL --revision REVISION --dry-run`. Pin the resolved commit for reproducibility. Review any remote code separately. Before an upload, inventory the exact files and intended visibility. Use a scoped grant and verify the resulting repository commit and files. Leave license acceptance, new billable resources and publication outside an ordinary download.

## Report

Give the target, tested revision, actions completed, resulting remote state or digest, and remaining checks. Distinguish access verification, local rehearsal and actual release. Keep a private record of non-public outcomes.

[GitHub CLI](https://cli.github.com/manual/) · [GitLab CLI](https://docs.gitlab.com/cli/) · [Docker contexts](https://docs.docker.com/engine/manage-resources/contexts/) · [Podman connections](https://docs.podman.io/en/latest/markdown/podman-system-connection-list.1.html) · [Hugging Face CLI](https://huggingface.co/docs/huggingface_hub/guides/cli)

For a configured headless GitLab host, check `setup accounts headless gitlab`.
Use `glab api projects/1234` with the intended numeric project ID. A scoped
grant can read a selected project even when the global project index is
unavailable. Use `setup auth run --machine gitlab-api -- glab …` only
for the authorized personal GitLab target in a trusted directory. Keep
other GitLab instances on their own native login.
