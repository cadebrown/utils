# Contributing to utils

This repository is intended for public release. Treat every path, test fixture, commit, screenshot, generated artifact and PR description as public, even while a remote is private.

## Start from the need

Read the [handbook](docs/SUMMARY.md). Identify the behavior the user wants, who needs it, the alternatives and the trade-off that changes the choice. Work one agreed stage at a time. An earlier repo is evidence about a need, never an instruction to port its tools, settings or workarounds.

Prefer a complete working example over an empty framework. Keep shared defaults, keymaps, utilities, version information, configuration methods, original agent skills, tests and their rationale here when they can stand on their own. Give users an explicit way to override an opinionated choice.

## Respect boundaries

- Keep personal records, actual machine inventories, private access policy and local exceptions in the user's separate private project. Keep employer-specific information, code and decisions in the employer's project. Neither is a dependency of this repo.
- When a request spans repositories, confirm the Git root, branch, worktree and current changes for each. Read each repo's instructions explicitly. Use the smallest change in each project. Avoid mixing identity, history, examples, hostnames, logs or private paths into a public change.
- No implicit checkout discovery, private file imports, network fetches on login or automatic activation. No real secrets or secret-derived fixtures. Use invented data. Verify permission and license before reusing third-party material.
- If the feature is meaningful without Nix, preserve that path. Nix can package and compose useful tools. Use the [utility guide](docs/utilities.md) for language and interface decisions.

## Validate and hand off

- Test the public feature without any private checkout. Exercise the real behavior and an important failure. For settings, check preview, scope, a second application and recovery in a disposable environment. State exactly which platforms were tested.
- Update the guide alongside the behavior. For documentation, run `mdbook build`, open the affected page and check navigation and search. Check generated files and the search index for unintended disclosures.
- Review all intended outgoing changes and new files, including provenance, secrets and public wording. Prepare a focused PR locally with rationale, example, tests and limitations. **Ask before the first public push.** A trusted session may make a scoped local commit after completing and checking an authorized implementation. Offer the proposed PR. Obtain explicit approval for pushing, opening a PR, changing visibility, merging, activating or deploying. Honor authorization already given. Never use a private change as implicit approval for public release.

## Make nontrivial changes reviewable

Use [the PR skill](agents/skills/pull-request/SKILL.md) and [review guide](docs/review.md). Give a short walkthrough and show the real result with synthetic inputs where appropriate. Keep the human decision prominent. State which checks ran and what remains untested. Keep the implementation in a review branch when a PR is requested.
