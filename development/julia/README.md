# Julia language server

Point a stdio LSP client at `julia-language-server`. Start it in the Julia
workspace or pass an absolute project directory as its first argument.
The `julia` development group supplies both the interpreter and this command.
No editor, package registry or prior `Pkg.add` is required to initialize it.

The [server](https://github.com/julia-vscode/LanguageServer.jl) loads from
the versioned project and Julia package sources in the
[Julia extension release](https://github.com/julia-vscode/julia-vscode/releases/tag/v1.250.2).
Nix uses the release hash in the selected Nixpkgs input and fetches the
publisher's matching archive. The command version tracks that bundle.
Release 1.250.2 includes LanguageServer.jl 6.0.2-DEV. The archive is a build
dependency. Selecting the command leaves the editor's extension list alone.

Nix precompiles the modules once per interpreter and bundle. The command
appends those images to [Julia's depot search path](https://docs.julialang.org/en/v1/manual/environment-variables/#JULIA_DEPOT_PATH).
The writable depot can still hold local symbols and workspace dependencies.
The server skips user startup scripts and history, limits its load path to
the bundled project and standard libraries, and runs Julia's package manager
in [offline mode](https://pkgdocs.julialang.org/v1/managing-packages/#Offline-Mode).
An existing `@language-server` environment can stay in place.
Interactive Julia settings remain unchanged.

The client can still request remote symbol caches and launch local indexing.
For offline source inspection set `julia.symbolCacheDownload` to false.
Disable `julia.enableDynamicIndexing` to avoid background dependency indexing,
especially outside trusted projects. These choices trade dependency-aware
navigation for predictable startup. Install the workspace's own dependencies
separately before requesting full indexing.

## Check an update

From the repository root on either supported workstation run

```sh
nix build --no-link --impure --expr '
  let pkgs = (import ./nix/test-nixpkgs.nix).legacyPackages.${builtins.currentSystem};
  in import ./development/julia/test.nix { inherit pkgs; }
'
```

The check starts the server in a disposable home with a failing startup
script, opens an unsaved function, requests its symbol and shuts down. It
checks that the server left the project manifest, package store, registries
and compiled images absent. The example disables dynamic indexing and symbol
downloads. Large projects and editor-specific behavior need separate checks.

If a newer Julia minor release lacks a corresponding bundled manifest, keep
the prior pair or select a supported Julia version for both the runtime and
the server. Restoring the previous Nix generation restores its code and
compiled images. Restart the client after switching.
