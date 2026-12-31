# Language servers for agents

Select both `agents` and `development` in a profile. Each development group contributes servers to `~/.config/agents/lsp/servers.json`. The profile also renders an optional local Claude Code plugin and an OpenCode 1 configuration in the same directory. Nothing starts on login. A client launched without either option keeps its own configuration.

```nix
{
  enable = [ "agents" "development" ];
  options.development.enable = [
    "python" "web" "native" "languageTools" "languageExtras" "publishing" "ruby" "systemverilog"
  ];
}
```

For direct Nix use, import [agents.nix](agents.nix) with `{ inherit pkgs; enable = [ "python" ]; }`. Its `languages` map uses one key per server. Each entry gives the selecting group, command, arguments and a map from extensions to language IDs. The `files` map contains home-relative paths and rendered text. Selecting no servers yields two empty maps. See [development prerequisites](README.md#first-use) for the package groups and external toolchains.

## Try a client in a trusted project

Launch the client from a shell with the selected tools on `PATH`. The native C++ and MLIR family uses absolute paths from the same [Nix LLVM selection](llvm.nix) as the editors. The clangd server still reads the project's compilation database. Other servers can use project toolchain managers. Check the resolved commands if another environment shadows the profile. Some servers evaluate project configuration or run build tools. Large workspaces and concurrent sessions can use significant CPU and memory.

```sh
lsp="$HOME/.config/agents/lsp"
jq 'map_values([.command] + .args)' "$lsp/servers.json"
claude plugin validate "$lsp/claude"
claude --plugin-dir "$lsp/claude"
```

Claude Code loads the [plugin’s server map](https://code.claude.com/docs/en/plugins/components#lsp-servers) from `.lsp.json`. Check the Errors tab under `/plugin` as well. Manifest validation alone does not validate the servers. Only one server can own an extension. Disable any competing plugins for that session. Python uses ty for navigation and type diagnostics. Run `ruff check` for linting.

For [OpenCode 1](https://opencode.ai/v1/docs/lsp/), check `opencode --version` first. Inspect the merged config before starting a session.

```sh
OPENCODE_CONFIG="$lsp/opencode-v1.json" OPENCODE_DISABLE_LSP_DOWNLOAD=true opencode debug config | jq '.lsp'
OPENCODE_CONFIG="$lsp/opencode-v1.json" OPENCODE_DISABLE_LSP_DOWNLOAD=true opencode
```

OpenCode 1.19.5 [enables its built-ins when given an LSP object](https://github.com/anomalyco/opencode/blob/v1.19.5/packages/opencode/src/lsp/lsp.ts#L150-L184). The preview disables unselected built-ins from that version and enables both [Ruff and ty](https://docs.astral.sh/ruff/editors/) for Python. [Project settings](https://opencode.ai/v1/docs/config/#precedence-order) can override the preview. The profile’s pinned OpenCode 2.6.7 has an [LSP schema](https://github.com/anomalyco/opencode/blob/v2.6.7/packages/schema/src/config/lsp.ts). Runtime support there is unverified. Other clients can use the registry as a reference for their own adapters.

To stop using either preview, close the session and launch normally. To change the generated files, select different groups and rebuild the profile. Language-manager installations, project data and caches remain on disk.

## Coverage and limits

| Group | Server commands and scope |
| --- | --- |
| `python` | `ty server` and `ruff server` for Python and stubs |
| `rust`, `lean` | `rust-analyzer` through rustup and [`lake serve`](https://lean-lang.org/doc/reference/latest/Build-Tools-and-Distribution/Lake/) through Elan. Install the project’s toolchain first. |
| `web` | TypeScript 7 uses `tsc --lsp --stdio` for TS, JS and JSX variants. A pre-7 Nixpkgs compiler selects `typescript-language-server --stdio`. Selection uses the profile version. For older projects on a 7.x profile, use the included legacy server in a separate client configuration. |
| `native` | `clangd` covers C, C++, Objective-C, Objective-C++ and CUDA. Supply a [compilation database](https://clangd.llvm.org/installation#compile_commandsjson) and the project’s CUDA headers and flags. Mapping `.cu` and `.cuh` does not install CUDA. |
| `native` | [LLVM’s MLIR tools](https://mlir.llvm.org/docs/Tools/MLIRLSP/) handle MLIR, PDLL and TableGen. `asm-lsp` covers assembly. There is no LLVM IR server for `.ll` in this toolchain. [`neocmakelsp stdio`](https://github.com/neocmakelsp/neocmakelsp#stdio) handles `.cmake` files. Suffix matching cannot select only `CMakeLists.txt` among `.txt` files. |
| `go`, `zig`, `lua` | `gopls`, `zls`, `lua-language-server` |
| `swift` | Apple developer tools via `/usr/bin/xcrun sourcekit-lsp` on macOS. The Swift toolchain provides `sourcekit-lsp` on Linux. |
| `java` | `jdtls-project` passes [a distinct Eclipse data directory](https://github.com/eclipse-jdtls/eclipse.jdt.ls#running-from-the-command-line) per physical working directory under `$XDG_CACHE_HOME/jdtls` or `~/.cache/jdtls`. Start the client at the project root. |
| `julia`, `r` | `julia-language-server` uses the [pinned Julia server project](julia/README.md). The profile's R wrapper includes `languageserver`. |
| `ruby` | Optional Ruby and [Ruby LSP](https://shopify.github.io/ruby-lsp/editors.html). Launch in the project’s Ruby and Bundler environment. The server can create `.ruby-lsp/` and install gems for its [composed bundle](https://shopify.github.io/ruby-lsp/composed-bundle.html). |
| `systemverilog` | Optional [svls](https://github.com/dalance/svls/tree/v0.2.14) provides lint diagnostics for `.sv`, `.svh`, `.v` and `.vh`. It does not provide elaboration or symbol navigation. Configure include paths and defines in `.svls.toml`. Omit this group if `.v` identifies a different language. |
| `languageTools` | Optional Nix, shell, YAML, TOML, Starlark, protobuf and Terraform support through nixd, bash-language-server, yaml-language-server, [Taplo](https://taplo.tamasfe.dev/cli/usage/language-server.html), [Starpls](https://github.com/withered-magic/starpls), [Protols](https://github.com/coder3101/protols) and [terraform-ls](https://github.com/hashicorp/terraform-ls/blob/main/docs/USAGE.md). Project tools such as Bazel and Terraform are separate. |
| `languageExtras` | [Marksman](https://github.com/artempyanykh/marksman) handles Markdown and [sqls](https://github.com/sqls-server/sqls) handles SQL. [nil](https://github.com/oxalica/nil) handles Nix only when `languageTools` is absent. With both groups enabled, nixd owns `.nix` regardless of group order. |
| `languageExtras` | [Dockerfile](https://github.com/rcjsuen/dockerfile-language-server) and [Just](https://github.com/terror/just-lsp) servers match suffixes such as `image.dockerfile` and `build.just`. Bare `Dockerfile` and `justfile` names have no extension. Use the project’s own checks for those files. |
| `languageExtras` | The [VS Code servers](https://github.com/NixOS/nixpkgs/blob/f4b8fa8a823ecf1d03837dc35ddc407cd65b441e/pkgs/by-name/vs/vscode-langservers-extracted/package.nix) cover HTML, CSS, SCSS, Less, JSON and JSONC. For JavaScript or TypeScript linting, run the project’s own ESLint command with its pinned plugins. |
| `publishing` | [TeXLab](https://github.com/latex-lsp/texlab) handles LaTeX and BibTeX. [Tinymist](https://github.com/Myriad-Dreamin/tinymist) handles Typst. [Harper](https://writewithharper.com/docs/integrations/language-server) checks English prose in Quarto Markdown (`.qmd`) and takes ordinary Markdown only when Marksman is absent. A prose check does not execute Quarto chunks. |

**SQL limitation.** The profile supplies no database credentials. On Apple silicon, sqls 0.2.48 formatted a query offline but reported `close of closed channel` on shutdown. The [exit notification handler](https://github.com/sqls-server/sqls/blob/v0.2.48/internal/handler/handler.go#L198-L204) and [process cleanup](https://github.com/sqls-server/sqls/blob/v0.2.48/main.go#L119-L125) both stop the worker. For a client that requires a clean exit, omit `sqls` from a separate copy of its preview.

## Verify

Run `uv run development/test-agents.py` from the repository root. The test uses Nix and the locked package set for Apple silicon and x86-64 Linux. It checks selection, an unknown group, command shapes, conflicting extensions and Java workspace isolation with a recording stub. Set `NIX` to choose a different Nix executable.

Add `--clients` with Claude Code, OpenCode 1.19.5, clangd, TypeScript 7, Ruff and ty on `PATH`. A disposable home isolates the CLI probes. The test initializes Claude’s plugin manager without a model request and checks each registered server. It then verifies the merged OpenCode configuration and requests diagnostics for deliberately invalid C++, TypeScript and Python files. This exercises four servers. Registration alone does not confirm runtime behavior for the others.

Use `--extra-clients` for those checks plus Ruby LSP and svls. This needs `ruby-lsp`, `bundle` and `svls` on `PATH`. The Ruby probe locks an empty bundle locally to avoid fetching gems.

Add `--formats` with the `languageExtras` and `publishing` commands on `PATH` to check six more OpenCode diagnostics. The samples include an unknown Docker instruction, an undefined Just variable, a trailing JSON comma, mismatched LaTeX environments, an unknown Typst variable and repeated prose in a Quarto document.
