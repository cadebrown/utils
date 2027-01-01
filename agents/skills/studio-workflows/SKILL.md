---
name: studio-workflows
description: Inspect installed FL Studio plug-ins and resources, plan single-project audio exports, choose a matching Unity Editor, and run or diagnose Unity tests and builds. Use media-delivery for output checks.
---

# Prepare the creative workspace

Identify the target host, exact project revision, permissions for the source assets, and intended output. Keep the original project, licenses, account state and other sessions intact. An editor can load project code, plug-ins and external packages when it opens a project. Use trusted working copies and isolate unknown input. Keep signing, purchases, uploads, publication, changes to installed software and new cloud jobs explicit.

On a managed Apple Silicon Mac run `studio-inspect inventory` for a local report. Review any missing apps with `workstation-mac-apps check fl-studio`, `workstation-mac-apps check unity-hub` or `workstation-mac-apps check unity-editor`. Do not use a successful bundle check to infer license activation. On other hosts use native project tools only when a matching editor is actually available.

## FL Studio

1. Confirm the user data directory in Options → File settings. Use `studio-inspect inventory --fl-data "$root" --plugins` when precise local bundle identities are needed. Keep that inventory private. Compare project requirements with `--requirements "$resources"`. Check plug-in format, version, preset availability, sample roots and any offline licenses. A matching plug-in bundle can still fail to load. Confirm project-specific dependencies in the native plug-in manager.
2. For an authorized export, stage a trusted copy with all referenced audio. Use `studio-inspect fl-plan "$staged_flp"`. This plans one WAV export and refuses an existing output. Check that FL Studio has no open project that could receive the request. Confirm the selected render range, sample rate, bit depth, interpolation, effects and tail handling in the app. Ask before changing a persistent setting.
3. Run only a freshly generated, reviewed argument vector without a shell when the job is authorized. Wait for the output to finish writing. A successful launcher exit alone does not verify an export. Check the expected duration, channels and sample rate, decode the complete result and inspect for dropouts, clipping and missing plug-ins. Retain the source and any previous output.

## Unity

1. Check `ProjectSettings/ProjectVersion.txt`, the package manifest, lockfile, target modules and license. On a managed Mac, `unity` is the verified Hub CLI. Use `unity editors -i` for native discovery when appropriate. Honor project versions even if a newer preview is selected. Never let a review silently upgrade an older project.
2. For a closed, trusted copy with a fresh empty results folder outside the project, use `studio-inspect unity-plan "$project" --results "$results" --mode EditMode`. Check Test Framework availability, including indirect dependencies. Run the reviewed vector when authorized, then repeat with PlayMode and a different folder. Preserve graphics support for rendering tests. Check the Editor log and `studio-inspect unity-results "$results/results.xml"` for NUnit totals. Treat absent results, zero tests, import failures and timeouts as unresolved.
3. For a live Editor, check the installed CLI's `unity skill --help` and `unity command --help`. Use `unity pipeline editors` when the project already uses Unity Pipeline. Identify the correct instance and inspect its commands with `unity command --project-path="$project"`. Wait for domain reload and final status. Do not introduce a project package, bridge or parallel Editor just to inspect a project.
4. For a local player build, use the project's reviewed build method and a fresh output folder. Check the platform, architecture and log, run the built artifact, and verify a representative interaction. Report exactly which version, mode, build and smoke checks ran.
