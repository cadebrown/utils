# Describe the selected profile's commands. Nothing here installs a plugin,
# starts a server, or overwrites a client's mutable settings.
{ pkgs, enable }:
let
  inherit (pkgs) lib;
  nativeTools = import ./llvm.nix { inherit pkgs; };
  mlirBin = "${nativeTools.llvm.mlir}/bin";
  server = command: args: extensionToLanguage: { inherit command args extensionToLanguage; };
  extensions = language: suffixes: lib.genAttrs suffixes (_: language);
  python = extensions "python" [ ".py" ".pyi" ];
  markdown = extensions "markdown" [ ".md" ".markdown" ];
  typescript = extensions "typescript" [ ".ts" ".mts" ".cts" ]
    // extensions "typescriptreact" [ ".tsx" ]
    // extensions "javascript" [ ".js" ".mjs" ".cjs" ]
    // extensions "javascriptreact" [ ".jsx" ];
  groups = {
    python = {
      ty = server "ty" [ "server" ] python;
      ruff = server "ruff" [ "server" ] python;
    };
    rust.rust = server "rust-analyzer" [ ] (extensions "rust" [ ".rs" ]);
    lean.lean = server "lake" [ "serve" ] (extensions "lean4" [ ".lean" ]);
    web.typescript = if lib.versionAtLeast pkgs.typescript.version "7"
      then server "tsc" [ "--lsp" "--stdio" ] typescript
      else server "typescript-language-server" [ "--stdio" ] typescript;
    native = {
      clangd = server "${nativeTools.clangTools}/bin/clangd" [ ] (
        extensions "c" [ ".c" ".h" ]
        // extensions "cpp" [ ".cc" ".cpp" ".cxx" ".c++" ".hh" ".hpp" ".hxx" ".h++" ".ipp" ".tpp" ]
        // extensions "objective-c" [ ".m" ]
        // extensions "objective-cpp" [ ".mm" ]
        // extensions "cuda-cpp" [ ".cu" ".cuh" ]
      );
      cmake = server "neocmakelsp" [ "stdio" ] (extensions "cmake" [ ".cmake" ]);
      mlir = server "${mlirBin}/mlir-lsp-server" [ ] (extensions "mlir" [ ".mlir" ]);
      pdll = server "${mlirBin}/mlir-pdll-lsp-server" [ ] (extensions "pdll" [ ".pdll" ]);
      tablegen = server "${mlirBin}/tblgen-lsp-server" [ ] (extensions "tablegen" [ ".td" ]);
      asm = server "asm-lsp" [ ] (extensions "asm" [ ".asm" ".s" ".S" ]);
    };
    go.gopls = server "gopls" [ ] (extensions "go" [ ".go" ]);
    zig.zls = server "zls" [ ] (extensions "zig" [ ".zig" ".zon" ]);
    swift.sourcekit-lsp = let swift = extensions "swift" [ ".swift" ]; in
      if pkgs.stdenv.hostPlatform.isDarwin
      then server "/usr/bin/xcrun" [ "sourcekit-lsp" ] swift
      else server "sourcekit-lsp" [ ] swift;
    java.jdtls = server "jdtls-project" [ ] (extensions "java" [ ".java" ]);
    julia.julials = server "julia-language-server" [ ] (extensions "julia" [ ".jl" ]);
    r.r = server "R" [ "--vanilla" "--slave" "-e" "languageserver::run()" ]
      (extensions "r" [ ".r" ".R" ]);
    lua.lua-ls = server "lua-language-server" [ ] (extensions "lua" [ ".lua" ]);
    ruby.ruby-lsp = server "ruby-lsp" [ ] (extensions "ruby" [ ".rb" ".rake" ".gemspec" ".ru" ]);
    systemverilog.svls = server "svls" [ ] (
      extensions "systemverilog" [ ".sv" ".svh" ] // extensions "verilog" [ ".v" ".vh" ]
    );
    languageTools = {
      nixd = server "nixd" [ ] (extensions "nix" [ ".nix" ]);
      bash = server "bash-language-server" [ "start" ] (extensions "shellscript" [ ".sh" ".bash" ]);
      yaml-ls = server "yaml-language-server" [ "--stdio" ] (extensions "yaml" [ ".yml" ".yaml" ]);
      taplo = server "taplo" [ "lsp" "stdio" ] (extensions "toml" [ ".toml" ]);
      starpls = server "starpls" [ "server" ] (extensions "starlark" [ ".bzl" ".bazel" ".star" ]);
      protols = server "protols" [ ] (extensions "proto" [ ".proto" ]);
      terraform = server "terraform-ls" [ "serve" ] (extensions "terraform" [ ".tf" ".tfvars" ]);
    };
    languageExtras = {
      marksman = server "marksman" [ "server" ] markdown;
      sqls = server "sqls" [ ] (extensions "sql" [ ".sql" ]);
      dockerfile = server "docker-langserver" [ "--stdio" ]
        (extensions "dockerfile" [ ".dockerfile" ".Dockerfile" ]);
      just = server "just-lsp" [ ] (extensions "just" [ ".just" ".justfile" ]);
      html = server "vscode-html-language-server" [ "--stdio" ] (extensions "html" [ ".html" ".htm" ]);
      css = server "vscode-css-language-server" [ "--stdio" ] {
        ".css" = "css"; ".scss" = "scss"; ".less" = "less";
      };
      json = server "vscode-json-language-server" [ "--stdio" ] {
        ".json" = "json"; ".jsonc" = "jsonc";
      };
    } // lib.optionalAttrs (!(builtins.elem "languageTools" selected)) {
      nil = server "nil" [ "--stdio" ] (extensions "nix" [ ".nix" ]);
    };
    publishing = {
      texlab = server "texlab" [ "run" ] (
        extensions "latex" [ ".tex" ".sty" ".cls" ] // extensions "bibtex" [ ".bib" ]
      );
      tinymist = server "tinymist" [ "lsp" ] (extensions "typst" [ ".typ" ]);
      # Reserve ordinary Markdown for navigation whenever Marksman is selected.
      harper = server "harper-ls" [ "--stdio" ] (
        extensions "markdown" [ ".qmd" ]
        // lib.optionalAttrs (!(builtins.elem "languageExtras" selected)) markdown
      );
    };
  };

  # Validate against the development module, including groups without a server.
  selected = (import ./. { inherit pkgs enable; }).enable;
  languages = lib.foldl' (acc: group:
    acc // builtins.mapAttrs (_: spec: spec // { inherit group; }) (groups.${group} or { })
  ) { } selected;

  # Claude Code dispatches to one server per extension. Keep navigation on ty.
  claude = builtins.mapAttrs (_: spec: removeAttrs spec [ "group" ])
    (removeAttrs languages [ "ruff" ]);
  # OpenCode 1.19.5 starts its built-ins whenever lsp is an object. Explicitly
  # disable unselected ones, including pyright when the profile uses ty.
  builtinIds = [
    "deno" "typescript" "vue" "eslint" "oxlint" "biome" "gopls" "ruby-lsp" "ty" "pyright"
    "elixir-ls" "zls" "csharp" "razor" "fsharp" "sourcekit-lsp" "rust" "clangd" "svelte"
    "astro" "jdtls" "kotlin-ls" "yaml-ls" "lua-ls" "php intelephense" "prisma" "dart"
    "ocaml-lsp" "bash" "terraform" "texlab" "dockerfile" "gleam" "clojure-lsp" "nixd"
    "tinymist" "haskell-language-server" "julials"
  ];
  opencode = lib.genAttrs builtinIds (_: { disabled = true; }) // builtins.mapAttrs (_: spec: {
    command = [ spec.command ] ++ spec.args;
    extensions = builtins.attrNames spec.extensionToLanguage;
  }) languages;
  base = ".config/agents/lsp";
  json = value: builtins.toJSON value + "\n";
in {
  inherit languages;
  files = lib.optionalAttrs (languages != { }) {
    "${base}/servers.json" = json languages;
    "${base}/claude/.claude-plugin/plugin.json" = json {
      name = "development-lsp";
      version = "1.0.0";
      author.name = "utils contributors";
      description = "Language servers selected by the development profile.";
    };
    "${base}/claude/.lsp.json" = json claude;
    "${base}/opencode-v1.json" = json { lsp = opencode; };
  };
}
