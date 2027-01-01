# FL Studio and Unity on a managed Mac

`studio-inspect` uses the [managed application verifier](../../desktop/macos/managed-apps/README.md) and local files. It cannot install, sign in, load plug-ins, open projects or start a render. An inventory checks what is present. A plan prints an argument vector for a separate authorized operation. The [studio workflow skill](../../agents/skills/studio-workflows/SKILL.md) covers the handoff.

Use the media profile with editors on Apple Silicon. Select the same [Unity channel](../../desktop/macos/managed-apps/unity.md) for the media and desktop modules so that the verifier and installer expect the same Editor. From a trusted checkout with `workstation-mac-apps` on PATH, direct use is also possible with `python3 -IB media/studio/inspect_studio.py inventory` (Python 3.11+). Run `python3 -IB media/studio/test.py` for synthetic checks. These tests never run vendor applications.

## Restore a project environment

```sh
studio-inspect inventory
studio-inspect inventory --plugins | jq '.bundles[] | select(.version == null or .id == null)'
studio-inspect inventory --fl-data "$fl_data" --requirements "$requirements"
```

The summary contains bundle counts in the system and user Audio/Plug-Ins folders, duplicate IDs within a format, metadata warnings, signed app versions and the existence of FL Studio data folders. The scanner descends up to six levels of vendor directories. Symlinks are skipped and reported. Only `--plugins` includes plug-in names, IDs and versions. Keep its output private. Other search paths, Audio Unit extensions embedded in apps, architecture, license status, presets and successful native load are outside the scan.

Start with [example.toml](example.toml). Replace the invented IDs with the bundle IDs actually used by the project. The format matters even if the product names match. Pin the exact marketing `version` or bundle `build` independently. For a plug-in marked `buildOnly`, only the latter can be compared. A missing folder, missing plug-in, duplicate within the same format or version mismatch produces an issue. Plug-in indexes start at zero. A positive result verifies only the listed requirements.

For a new workspace, start with a per-project folder, a separate recording directory and a dedicated export folder. In [FL Studio File settings](https://www.image-line.com/fl-studio-learning/fl-studio-online-manual/html/envsettings_files.htm) verify the actual user data folder. Use frequent autosave before risky operations, check the backup path and test recovery with a scratch project. Track sample search roots and the selected format of each plug-in privately. Preserve custom templates, controller scripts and presets. Keep purchase and activation data in the vendor's normal storage. A plug-in rescan loads third-party code and changes the database.

## Plan one FL Studio render

On a trusted, staged copy whose samples are available, choose a new project filename and verify its render settings. Close or save other sessions yourself before an authorized batch job.

```sh
studio-inspect fl-plan "$staged_flp"
```

The [macOS command-line export](https://www.image-line.com/fl-studio-learning/fl-studio-online-manual/html/fformats_save_export.htm) uses the verified app, a single file and WAV output. The expected destination is beside the staged file. The planner refuses an existing same-stem WAV and does not inspect project contents. Always recheck the actual output location and render settings. Review the printed `argv` and execute it directly as an argument array if authorized. Avoid shell evaluation or replaying a saved plan. Test the result once writing has finished.

```sh
ffprobe -v error -show_entries stream=codec_name,sample_rate,channels:format=duration -of json "$wav"
ffmpeg -v error -xerror -i "$wav" -map 0:a:0 -f null -
```

## Plan Unity tests

Use the Editor matching the project. Check the [release archive](https://unity.com/releases/editor/archive) for exact versions and the [Unity 7 preview status](https://unity.com/releases/unity-7) before considering a migration. Rehearse upgrades on a project copy. Preserve the original settings, packages, lockfile, assets and matching Editor for recovery.

```sh
studio-inspect unity-plan "$project" --results "$edit_results" --mode EditMode
studio-inspect unity-plan "$project" --results "$play_results" --mode PlayMode
```

Select an existing, empty output directory outside the project for each job. The planner refuses version mismatches, ambiguous versions and a project lock. Review the actual session instead of deleting a lock. A missing direct Test Framework dependency may be satisfied by an indirect or built-in dependency. Verify that before running the plan. Native tests can update the project cache. Check `results.xml` and `editor.log` using the [Test Framework command-line reference](https://docs.unity.com/en-us/engine/6000.6/manual/programming-environment/test-framework-introduction/reference-command-line). Do not add an early quit or disable graphics unconditionally.

The [Unity CLI](https://docs.unity.com/en-us/unity-cli/reference/editor-project-commands) also supports Editor discovery, testing, builds and agent skills. The installed release determines the available commands. For an existing live connection follow the [Unity Pipeline guide](https://docs.unity.com/en-us/unity-cli/unity-pipeline/unity-pipeline-package). Installing Pipeline changes the project's dependencies. Verify the intended project and keep its control interface local.

For an authorized run, check the process status and the actual log. Use `studio-inspect unity-results "$edit_results/results.xml"` to check [NUnit 3 totals](https://docs.nunit.org/articles/nunit/technical-notes/usage/Test-Result-XML-Format.html) without printing project logs. It requires a nonempty run with passing status, consistent totals and no failures, skipped or inconclusive tests. Use a fresh directory per run so a prior success cannot satisfy the check.

## Return values

The JSON schema is version 1. An inventory returns 0 after the requested checks pass. Inspect `scanNotes` even on success for skipped links or incomplete metadata. Return 1 means a required app failed verification, required resources differed, a scan encountered an unreadable directory or depth limit, or a test report needs review. Return 2 indicates invalid input or a failed planning prerequisite. A successful plan confirms only the preflight.
