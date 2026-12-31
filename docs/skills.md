# Share agent skills people can inspect

A useful skill teaches a repeatable workflow. It names its inputs, when to use it, what to do, what to verify and when to stop. A one-line personal preference is usually a poor reason to create a skill.

## Find the workflow you need

Start with `setup agents list skills --find tracing`. Then run `setup agents skills` to check which directories the current client can see. Use `setup tools --commands llvm-readobj` and `command -v llvm-readobj` to distinguish a catalog entry from an executable available to this process. The [environment guide](environment.md) explains package references, documentation and command discovery.

- **Crashes and stalls.** Use `native-debug`, `binary-inspection` and `concurrency-debug` to compare symbols, thread states and the failing build. Use `performance-tracing` for resource growth.
- **Compiler output.** Locate the first changed representation with `language-tooling`, `compiler-development` or `mlir`. Check the output independently.
- **GPU performance.** Start with `gpu-kernels` and a reference answer before consulting the NVIDIA or Metal guides.
- **Mathematical claims.** Use `mathematical-workbench`, `lean` and `scientific-review` to separate numerical evidence, formal verification and review of the original claim.
- **Models and games.** Use `scientific-simulation`, `property-testing` and `interactive-systems` to check a predictable case and a control that should fail.
- **Editable visuals.** Use `blender-live`, `blender-batch`, `media-delivery` or `diagrams-and-data`. Keep the sources and independently open the result.
- **Web releases.** Test the production build with `web-delivery` and `browser-workflow`. Check bindings separately with `cloudflare-dev`.

## Choose a source

Use the publisher's skill for product mechanics when its source, terms and version fit the project. Keep reusable choices and acceptance checks in local workflows. For example, `web-delivery` identifies the locked package manager and the preview to test. Cloudflare's [CLI guide](https://github.com/cloudflare/skills/tree/632f781b4a1f889050af7dbf70e83375135ba1ad/skills/cf-cli) covers its product commands. Neither step grants permission to deploy.

The full workstation preset selects the pinned catalog. A smaller profile can set `options.agents.upstreamSkills` explicitly, such as `[ "uv" "cf-cli" "web-perf" ]`. Keep a single provider when a client already bundles a skill. Use `excludedSkills` on the agent module to omit an authored workflow. After changing a selection, build and inspect the resulting profile before activation. A rollback should restore the previous pin and leave unrelated directories untouched.

From the utilities checkout, `nix eval --offline --json --file agents/upstream/test.nix` checks sources and selection without downloads. The separate `python3 agents/upstream/verify.py` fetches any missing archives, verifies content hashes and checks license markers, references and directory boundaries. Review the source before using a supplied script. The repository's `agents/skill-coverage.md` contains synthetic exercises for ordinary behavior, wrong answers and missing prerequisites.

## Publication checklist

1. Establish origin. Identify the author and any upstream project, license and attribution obligations. Permission to install something locally does not by itself settle redistribution. Keep unresolved material out of public releases.
2. Write a clear trigger and an equally clear case where the skill should stay out of the way. Describe prerequisites, supported tools and visible side effects.
3. Replace hostnames, transcripts, account paths, project details and credentials with synthetic cases. Separate a portable method from the private policy that selects its inputs.
4. Follow the [Agent Skills specification](https://agentskills.io/specification). A skill has a `SKILL.md` entry point. Keep optional scripts, references and assets close to it. Check how the intended client [discovers and invokes skills](https://learn.chatgpt.com/docs/build-skills).
5. Test a successful invocation, a near miss and a missing dependency. A dry run should describe possible writes without doing them. Verify behavior in the intended client before claiming compatibility.
6. Document installation, updates, removal, tested versions and limitations. Give each installed skill one owner. A reference to an upstream package can be the right public artifact when its source is maintained elsewhere.

## Example review

Imagine a skill that explains how to verify a backup. A synthetic archive and expected filenames let another user exercise the method. An example should restore only inside an isolated directory, compare known results, describe missing files and avoid claiming success from a zero exit code alone. The consumer supplies the actual backup location, recovery policy and authorization.

A prompt embedded in a skill does not grant permission to modify a system or publish content. Keep the requested scope and the user's approvals explicit.
