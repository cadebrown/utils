# Additional VS Code extensions

`extra-extensions.nix` exposes fixed Marketplace packages by lowercase extension ID. Import it with `{ inherit pkgs; }`. Each package installs the upstream VSIX under `share/vscode/extensions/` and carries the VS Code extension metadata expected by nixpkgs. Update a pin only after checking its publisher, platform, engine requirement, license and VSIX hash.

| ID | Version | VS Code engine | License | Release |
| --- | --- | --- | --- | --- |
| 1Password.op-vscode | 1.0.5 | ^1.66.0 | [MIT](https://github.com/1Password/op-vscode/blob/v1.0.5/LICENSE) | [Official release](https://github.com/1Password/op-vscode/releases/tag/v1.0.5) |
| tintinweb.graphviz-interactive-preview | 0.3.5 | ^1.20.2 | GPL-3.0 | [Marketplace](https://marketplace.visualstudio.com/items?itemName=tintinweb.graphviz-interactive-preview) |
| github.vscode-pull-request-github | 0.188.0 | ^1.151.0 | MIT | [Marketplace](https://marketplace.visualstudio.com/items?itemName=GitHub.vscode-pull-request-github) |
| sumneko.lua | 3.19.4 | ^1.86.0 | MIT | [Marketplace](https://marketplace.visualstudio.com/items?itemName=sumneko.lua) |
| llvm-vs-code-extensions.vscode-mlir | 0.0.15 | ^1.75.0 | Apache-2.0 with LLVM exception | [Marketplace](https://marketplace.visualstudio.com/items?itemName=llvm-vs-code-extensions.vscode-mlir) |
| revng.llvm-ir | 1.0.5 | ^1.63.0 | MIT | [Marketplace](https://marketplace.visualstudio.com/items?itemName=revng.llvm-ir) |
| ms-playwright.playwright | 1.1.19 | ^1.93.0 | Apache-2.0 | [Marketplace](https://marketplace.visualstudio.com/items?itemName=ms-playwright.playwright) |
| polymeilex.wgsl | 0.1.17 | ^1.52.0 | MIT | [Marketplace](https://marketplace.visualstudio.com/items?itemName=PolyMeilex.wgsl) |
| nvidia.nsight-vscode-edition | 2026.2.39292080 | ^1.101.0 | EPL-2.0 with MIT exceptions | [Marketplace](https://marketplace.visualstudio.com/items?itemName=NVIDIA.nsight-vscode-edition) |

GitHub Pull Requests, MLIR, LLVM IR, Playwright and WGSL are universal VSIX releases. Lua is pinned for aarch64 Darwin and x86_64 Linux and uses the nixpkgs Lua language server, following nixpkgs packaging. Nsight is exposed only on x86_64 Linux and uses the upstream linux-x64 release; its debugging tools have their own system requirements. These engine ranges include VS Code 1.151.1 but do not establish runtime compatibility. Installing a package does not install external tools required by an extension.

PlatformIO uses the pinned nixpkgs extension under its Marketplace ID and its required Microsoft C/C++ extension. Its bundled Core is disabled and the Nix PlatformIO executable is added to the extension's search path. Platform packages and project dependencies remain PlatformIO-managed. C/C++ IntelliSense is disabled in favor of clangd. Claude Code is a proprietary extension and requires its own service access; the extension includes its own CLI.

[SQLite3 Editor](https://github.com/yy0931/sqlite3-editor) comes directly from the pinned Nixpkgs set. Keep a separate backup before editing a database.
