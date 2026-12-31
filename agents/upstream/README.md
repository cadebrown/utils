# Optional upstream skills

Choose the skills you need by their frontmatter names. The default selection is empty. Each source is a complete, read-only skill directory, including its references. Install any required CLI separately. A skill grants no permissions.

```nix
let
  upstream = import ./agents/upstream { inherit pkgs; enable = [ "uv" "llvm" ]; };
in {
  home.file.".agents/skills/uv".source = upstream.sources.uv;
  home.file.".agents/skills/llvm".source = upstream.sources.llvm;
}
```

Use one owner per destination. If a plugin already supplies a skill, omit that name. Remove a selection and its link together to stop managing it. Reverting a pin restores the previous version on the next build and activation.

## Select a workflow

In a workstation profile, supply the skill names in `options.agents.upstreamSkills`.
For example, this selection adds theorem proving, document preparation, local
search and GPU guides. Keep only the entries that suit the host.

```nix
options.agents.upstreamSkills = [
  "lean4" "qmd" "jj-guide" "nushell"
  "docx" "pdf" "pptx" "xlsx" "typst"
  "llvm-coding-standards" "llvm-style-review" "mlir-coding-standards"
  "mojo-syntax" "mojo-gpu-fundamentals"
];
```

| Area | What to check before use |
| --- | --- |
| Lean and QMD | `lean4` adds external references alongside the local `lean` workflow. Plugin commands require a separate plugin. Use the project's Lean toolchain. The QMD skill matches 2.9.0 and assumes an existing index. |
| Cloudflare | Use `cf-cli` or `wrangler` to match the project. Choose `workers-best-practices` for a review and `durable-objects` for object state. `web-perf` measures the browser. `workers-profiling` targets a deployed service and needs authorization for that environment. |
| NVIDIA | `cuda-python` covers Python launches, `tilegym-converting-cutile-to-triton` covers conversion and `nccl-docs` covers version-specific collectives. Use `nsight-port-cpu-to-gpu` for an application port. The guides can be read on a machine without CUDA. Record separately where the workload ran. |
| Compiler and GPU development | Select `mojo-syntax` with `mojo-gpu-fundamentals` because the latter links to its sibling. Use `macprof` or `metal-gpu-debug` on macOS. Check for a suitable NVIDIA GPU, toolkit and driver before following the cuTile or Compute Sanitizer guides. |
| Blender and animation | Start with `blender-core`, then select specific scene, modeling, rendering, QA or export skills from the catalog. Resolve example script paths from the installed skill root. The renderer, Python dependencies, Manim and any MCP connection are separate choices. |
| Documents and design | The Office and PDF guides include helper scripts. Check for a duplicate client plugin and verify the tools the task needs. For UI work, `frontend-design`, `fix-layout-shift` and `improve-animations` cover different stages of a change. |

Review each existing destination before activation. Back up unrelated files
and locally edited references before adopting a new owner. A matching name
does not establish matching content. To check a real selection without
launching a client, inspect `setup agents skills` and confirm the chosen
`SKILL.md` and its referenced files are readable in the intended skill root.

## Check the catalog

Run from the repository root with Nix's `nix-command` feature enabled.

```sh
nix eval --offline --json --file ./agents/upstream/test.nix
nix eval --offline --json --file ./agents/upstream/catalog.nix
```

The first command tests selection, errors and paths with a stand-in fetcher. The second lists descriptions, origins, commits, unpacked SHA-256 hashes, license evidence and skill directories. Evaluation makes no downloads. A build fetches one source archive per selected project when missing from the store.

To inspect the Nix store paths using the project's locked package set, run
this from the repository root. Use the intended platform when cross-checking
a profile.

```sh
nix eval --offline --impure --json --expr '
  let pkgs = import (import ./nix/test-nixpkgs.nix) { system = builtins.currentSystem; };
  in (import ./agents/upstream { inherit pkgs; enable = [ "qmd" "lean4" ]; }).sources'
```

To check the actual archives, run `python3 agents/upstream/verify.py` with Python 3.10 or newer. This explicitly fetches missing pins into the Nix store. It checks the declared hashes, entry points, license markers, local Markdown references and symlink boundaries. It lists helper scripts for review without invoking them. Inspect the license files and changed instructions yourself when updating a pin.

## Review an update

Open the origin at the proposed commit. Compare the selected directories and license files with the previous commit. A repository can supply several skills. Check each affected skill, including executable helpers and bundled references. Use the full commit ID and the hash returned by `nix store prefetch-file --json --unpack --name source "https://github.com/OWNER/REPO/archive/COMMIT.tar.gz"`. Update the matching entry in [catalog.nix](catalog.nix), rerun both checks and inspect the selected paths in your consumer before activation.

The Rust skill lives at the project root, so its source includes upstream's maintenance checks and an internal `CLAUDE.md` link to `AGENTS.md`. Docker's build helper builds and tags a local image. Its Compose helper validates the current project. These operations are separate from installation. The LLVM development guide assumes a build tree. Some compiler guides mention sibling skills that are outside this selection.

The selectors point at unmodified upstream files. Keep each project's notices
with any redistributed copy. Check the per-directory licenses in the
[Anthropic archive](https://github.com/anthropics/skills/tree/719bc4d770751e89b8937629f83a2f87bcdef070/skills).
[Enzyme](https://github.com/EnzymeAD/Enzyme/blob/8987bf9f4a941b6992222b650a24378b2bca0246/LICENSE)
excludes its license from the archive, so the verifier checks the separately
pinned license at the same revision. The [Cloudflare skill collection](https://github.com/cloudflare/skills/tree/632f781b4a1f889050af7dbf70e83375135ba1ad/skills)
uses the [Apache 2.0 license](https://github.com/cloudflare/skills/blob/632f781b4a1f889050af7dbf70e83375135ba1ad/LICENSE).
NVIDIA's [CUDA Python, NCCL, Nsight, TileGym and Compute Sanitizer
skills](https://github.com/NVIDIA/skills/tree/8ddc5575d8af8bab9c21dd2641c02e559b1fd6a0/skills)
credit NVIDIA and the upstream contributors. Their documentation uses
[CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) and their code uses
[Apache 2.0](https://github.com/NVIDIA/skills/blob/8ddc5575d8af8bab9c21dd2641c02e559b1fd6a0/LICENSE-APACHE).
