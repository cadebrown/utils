# Neovim for a workstation

Run `nvim` to open the configured editor. The portable group ships Neovim,
Tokyo Night, [mini.pick](https://nvim-mini.org/mini.nvim/doc/mini-pick.html),
mini.extra and [nvim-lspconfig](https://github.com/neovim/nvim-lspconfig)
from the locked Nix package set. Helix stays the default terminal editor and
VS Code keeps its desktop file associations.

## Daily use

| Keys | Action |
| --- | --- |
| Ctrl-H, J, K or L with Ctrl held | Focus the split to the left, below, above or right |
| Space then Space | Switch buffers |
| Space then `sf`, `sg` or `/` | Find files, search the project or search the current buffer |
| Space then `sh`, `sk`, `s.` or `sr` | Find help, key bindings, recent files or resume the last search |
| Space then `sd` or `q` | Browse diagnostics or list the current buffer's diagnostics |
| Ctrl-Space, Ctrl-N or Ctrl-P, Ctrl-Y | Request completion, choose an item, accept it |
| `grd`, `grr`, `grn`, `gra` | Definition, references, rename, code action |
| Space then `f` | Ask a supporting server to format the buffer |
| `"+y` on a selection | Copy explicitly with the local clipboard provider or OSC 52 over an SSH terminal |

Completion also opens on server-defined trigger characters. Formatting
requires an explicit command. Standard filetype rules and `.editorconfig`
can override four-space indentation. An SSH clipboard requires support in
the terminal and any multiplexer.

## What gets loaded

The Nix wrapper provides `VIMINIT` and defaults
[`NVIM_APPNAME`](https://github.com/neovim/neovim/blob/v0.13.0/runtime/doc/starting.txt)
to `nvim-workstation`. A fresh account needs no checkout, plugin bootstrap
or personal init file. The normal `~/.config/nvim` files and old plugin
tree stay in place. Undo and recent-file history start in the new data
directories. An explicitly exported `NVIM_APPNAME`, `VIMINIT` or a command-line
`-u` can override startup. Inspect those if an old configuration still runs.

The [server list](default.nix) uses Neovim’s
[native LSP client](https://github.com/neovim/neovim/blob/v0.13.0/runtime/doc/lsp.txt).
Existing toolchain groups supply language servers. Start Neovim inside the
project environment to select them. Missing tools stay disabled. Run
`:checkhealth vim.lsp` to inspect the current clients. The wrapper supplies
`fd` and `rg` as search fallbacks.

The selected clangd, MLIR, PDLL and TableGen servers use absolute Nix paths.
TableGen keeps its project database arguments. clangd uses background
indexing and clang-tidy. Verify the effective command with
`:lua print(vim.inspect(vim.lsp.config.clangd.cmd))`.

The editor does not install plugins or language servers on launch. Rust and
Go server processes use local toolchains and offline dependency settings.
Install a missing toolchain or dependency separately before reopening the
project. Language servers can still run project tools. Use `nvim -u NONE`
for plain editing without the workstation configuration.

## Override and test

For a narrower profile replace the import with a customized package.

```nix
import ./editors/neovim {
  inherit pkgs;
  colorscheme = "tokyonight-storm";
  servers = [ "ty" "ruff" "clangd" ];
  extraPlugins = [ pkgs.vimPlugins.mini-pairs ];
  extraLua = "require('mini.pairs').setup()";
}
```

Use `servers = [];` to disable automatic LSP attachment. Keep overrides
public-safe because the generated config lives in the Nix store. To revert,
restore the previous package selection. A stock Neovim may load the old
init file again. Review any installers there before launching it.

From the repository root, test both the default and custom packages in
disposable homes with the following command.

```sh
nix build --impure --no-link --expr '
  import ./editors/neovim/check.nix {
    pkgs = import (import ./nix/test-nixpkgs.nix) { system = builtins.currentSystem; };
  }'
```
