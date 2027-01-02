# Classify declarations without reading the user's home or inspecting an app.
# Imported directly for a previous v1 manifest, or by package-settings.nix.
{ manifest, overrides ? {} }:
let
  inherit (builtins) attrNames attrValues elem filter length listToAttrs map mapAttrs;
  # Exact package labels only. A new versioned variant needs its own review.
  policy = {
    library = [
      "cuda_cudart" "flint" "ghostty.terminfo" "nerd-fonts-symbols-only"
      "noto-fonts" "noto-fonts-color-emoji" "pandoc-lua-filters" "shared-mime-info"
      "ubuntu-classic" "workstation-document-types"
    ];
    command = [
      "7zz" "agg" "bloaty" "bottom" "cairosvg" "cloc" "coreutils" "csvlens"
      "diffutils" "dos2unix" "du-dust" "duf" "dyff" "ffmpegthumbnailer" "file"
      "findutils" "flac" "gawk" "getopt" "gettext" "gifsicle" "gifski" "gnugrep"
      "gnused" "gnutar" "gron" "hexyl" "hyperfine" "jc" "jpegoptim" "jq"
      "libavif" "libheif" "libjxl" "librsvg" "libwebp" "lsof" "lz4" "markitdown"
      "miller" "moreutils" "nix-output-monitor" "nurl" "nvd" "optipng" "oxipng"
      "patch" "patchelf" "pigz" "pikchr" "playerctl" "pngquant" "poppler-utils"
      "procps" "procs" "pv" "qpdf" "resvg" "scour" "sd" "terminal-notifier"
      "time" "tree" "unzip" "xdelta" "xz" "yq-go" "zip" "zstd"
      "arxiv-latex-cleaner" "binaryen" "ffmpeg-full" "gcovr" "ghostscript"
      "ghostscript-with-X" "gnu-binary-tools" "graphviz" "iperf" "mkvtoolnix"
      "ocrmypdf" "openimageio" "pkg-config-wrapper" "scc" "spirv-cross" "spirv-tools"
      "svgbob" "tesseract" "vips" "wabt" "wasm-tools" "wl-clipboard" "xan"
    ];
    project = [
      "actionlint" "ast-grep" "autoconf" "automake" "bats" "bazel" "bazel-buildtools"
      "bazel-watcher" "bazelisk" "bear" "biome" "bison" "buf" "capnproto" "cargo-deny"
      "cargo-dist" "cargo-nextest" "cargo-release" "compiledb" "cppcheck" "devcontainer"
      "devenv" "docker-compose" "eslint" "flatbuffers" "flex" "fusesoc" "gitleaks"
      "go" "gofumpt" "golangci-lint" "hadolint" "helmfile" "iverilog" "just" "kubeconform"
      "kustomize" "lefthook" "libtool" "markdownlint-cli2" "maturin" "maven" "mdbook"
      "mdbook-mermaid" "meson" "ninja" "opentofu" "oxlint" "platformio" "playwright-test"
      "podman-compose" "pre-commit" "prek" "protobuf" "quarto" "rubocop" "sby" "shfmt"
      "slang-format" "sqlfluff" "stylua" "svgo" "tflint" "typos" "typst" "typstyle"
      "vale" "verible" "verilator" "vitejs" "wasm-pack" "yamllint" "yosys" "zig" "zizmor"
      "ShellCheck" "bun" "cargo-about" "cargo-audit" "cargo-auditable" "cargo-binutils"
      "cargo-bloat" "cargo-careful" "cargo-criterion" "cargo-edit" "cargo-expand"
      "cargo-flamegraph" "cargo-geiger" "cargo-hack" "cargo-insta" "cargo-license"
      "cargo-llvm-cov" "cargo-llvm-lines" "cargo-machete" "cargo-minimal-versions"
      "cargo-modules" "cargo-msrv" "cargo-mutants" "cargo-outdated" "cargo-pgo"
      "cargo-public-api" "cargo-semver-checks" "cargo-shear" "cargo-show-asm"
      "cargo-sort" "cargo-udeps" "cargo-wasi" "cargo-zigbuild" "cc65" "deadnix"
      "deno" "gersemi" "git-cliff" "glslang" "gnu-make" "gotestsum" "govulncheck"
      "helm" "include-what-you-use" "leanblueprint" "llvm-lit" "manim" "manim-slides"
      "mkdocs" "nil" "nixfmt" "nodejs" "ocaml-lsp-server" "osv-scanner" "pnpm"
      "rust-bindgen" "rust-cbindgen" "shaderc" "slang-server" "statix" "sv-lang"
      "tinygo" "tsgolint" "typescript-language-server" "wasm-bindgen-cli" "wrangler"
    ];
    native = [
      "1password" "1password-installer" "chatgpt" "google-chrome" "firefox-bin"
      "macmon" "nvidia-nsight-systems-image" "pavucontrol" "source-in-code" "spotify"
      "unity" "vlc-image" "wireplumber"
    ];
  };
  explain = {
    declared = "An owned file, template, environment variable or native domain is recorded. Verify adoption separately.";
    integration = "A shared feature or client uses the package. Inspect its owner before adding a second configuration.";
    manual = "An explicit enrollment or verification step remains. Its success is unknown.";
    library = "A library, font, type definition or data output. Check the consuming application.";
    command = "Use invocation flags by default. No global preset selected.";
    project = "The repository or build defines behavior. Check its lockfile, presets and CI.";
    native = "The platform or vendor owns the remaining configuration. Verify it on the target machine.";
    review = "No reviewed policy or direct settings evidence. Decide whether this package needs a preset.";
  };
  # Policies choose who should decide. They never assert that a service
  # runs, an account exists or the program reads a managed preference.
  group = kind: reason: names:
    map (name: { inherit name; value = { inherit kind reason; }; }) names;
  choices = builtins.concatLists [
    (group "command"
      "Choose inputs, outputs, metadata handling and encoding flags per conversion. Preserve originals."
      [ "Image-ExifTool" "gmic" "imagemagick" "mediainfo" "sox" ])
    (group "command"
      "Use these commands for an explicit local inspection. They require no persistent service or user profile."
      [ "cf-inventory" "check-torch-device" "macprof" "nix-tree" "studio-inspect"
        "workstation-app-origins" "workstation-mac-apps" "workstation-permissions" ])
    (group "command"
      "Choose the target process or recorded trace each time. Keep captures local and avoid a persistent collector."
      [ "bpftrace" "heaptrack" "inferno" "ltrace" "measureme-tools" "perf-linux" "perfetto"
        "perfetto.tools" "pprof" "py-spy" "rr" "samply" "strace" "tokio-console" "uftrace" "valgrind" ])
    (group "command"
      "Choose an explicit local object file or target device. These tools need no persistent workstation preset."
      [ "elfutils" "pahole" "pax-utils" "vulkan-tools" ])
    (group "command"
      "Keep the session name, host and reconnection policy explicit. Do not attach or start a new service at login."
      [ "abduco" "autossh" "dtach" "eternal-terminal" "mosh" "shpool" ])
    (group "command"
      "Choose a scoped query or a specific endpoint per invocation. Keep external requests explicit."
      [ "arxiv-search" "doggo" "grpcurl" "lean-explore" "wget" "xh" ])
    (group "command"
      "Choose paths, traversal, display and matching flags for the input. Leave standard commands available unchanged."
      [ "eza" "fd" "fx" "glow" "rich-cli" "ripgrep-all" "rtk" ])
    (group "command"
      "Choose immutable inputs and a bounded run for each benchmark or solver invocation."
      [ "bitwuzla" "cadical" "critcmp" "kissat" "minizinc" "numbat" "pari" "yices" "z3" ])
    (group "command"
      "Pass explicit input and output locations. Keep transfer, deletion and history rewrites out of startup."
      [ "age" "cargo-clean-all" "git-filter-repo" "rm-improved" "rsync" ])
    (group "command"
      "Use a deliberate session or recording scope and review the result before external sharing."
      [ "asciinema" ])
    (group "command"
      "Pass the target file or connection explicitly. Keep persistent client history and credentials separate."
      [ "duckdb" "pgformatter" "sqlite" "sqlite-utils" "usql" ])
    (group "command"
      "Select the image, registry and source or destination explicitly. Check the active identity for remote operations."
      [ "dive" "go-containerregistry" "regclient" "skopeo" ])
    (group "command"
      "Select a model, device and input per invocation. Resolve gated weights separately without automatic downloads."
      [ "llama-cpp" "mlx-lm" "whisper-cpp" "whisperx" ])
    (group "command"
      "Select the input directory and binding address explicitly. Start the server only on request."
      [ "miniserve" ])
    (group "command"
      "Pick a disposable work directory, bounded parallelism and explicit input for each run."
      [ "parallel" ])
    (group "command"
      "Use explicit recipes and a clean fixture for transformations. Keep input reduction separate from production builds."
      [ "creduce" "csmith" "cvise" ])
    (group "library"
      "The runtime or library belongs to the consuming project or system. Its companion commands do not need a global preset."
      [ "gecode" "libnotify" "workerd-from-wrangler" ])
    (group "native"
      "The compositor or session owns the layout, clip history and application permissions. Verify the active graphical session."
      [ "CopyQ" "niri-displays" "workstation-capture" "workstation-clipboard" "xwayland-satellite" ])
    (group "native"
      "The host manages per-user session services. Confirm the service and client use the intended local socket."
      [ "rex" ])
    (group "native"
      "Keep media libraries, devices, layouts, playback and project history in the application. Verify writable preferences independently."
      [ "audacity" "blender" "darktable" "fontforge" "gimp" "glaxnimate" "handbrake" "inkscape"
        "kdenlive" "krita" "mpv-with-scripts" "obs-studio" "reaper" "vlc" ])
    (group "native"
      "The selected desktop owns file handlers. Check the resolved type before changing its application."
      [ "duti" "xdg-utils" ])
    (group "native"
      "Keep the document library, sync choices and user metadata local to each research client."
      [ "papis" "zotero" ])
    (group "native"
      "These interfaces keep user preferences. Inspect the selected account, active host or data source before use."
      [ "gh-dash" "lazydocker" "lazygit" "litecli" "pgcli" "podman-tui" "visidata" ])
    (group "native"
      "Keep toolchain downloads and caches in the user profile. Review the source and storage cost before installing or removing anything."
      [ "cargo-binstall" "cargo-cache" "comma" "nix-index" "rustup-toolchain-install-master" "tealdeer" ])
    (group "native"
      "Keep the selected model library and runtime lifecycle under one host owner. Check storage and acceleration first."
      [ "ollama" ])
    (group "native"
      "Choose profiles, account consent and remote resources explicitly. Keep credentials out of the workstation profile."
      [ "awscli2" "cloudflared" "docker-credential-helpers" "jfrog-cli" "kubectl" "mas" "modal" ])
    (group "native"
      "Use the host key manager and the approved local identity. Keep private key material outside declarative files."
      [ "gnupg" ])
    (group "native"
      "Choose the remote, local or licensed backend explicitly before sharing any content."
      [ "excalidraw-cli" "ntfy-sh" "paper-qa" "wolfram-local-mcp" ])
    (group "native"
      "A signed-in client owns the connection and execution policy. Keep the server on demand."
      [ "agent-chrome" "chrome-devtools-mcp" "cratesio-mcp" "lean-lsp-mcp" "mcp-nixos" "playwright-mcp" "rust-docs-mcp" ])
    (group "native"
      "Verify host permissions and device availability. Keep monitoring interactive unless the host defines a separate service."
      [ "glances" "nvitop" ])
    (group "native"
      "Use the user's shell integration or history only within the selected terminal."
      [ "carapace" "rlwrap" ])
    (group "native"
      "The desktop application owns the open trace and visual preferences. Keep captures local."
      [ "hotspot" ])
    (group "project"
      "The build selects compiler, target, ABI and SDK. Keep alternate compiler and linker families out of the global defaults."
      [ "SPIRV-LLVM-Translator" "alive2" "bolt" "clang-extra-commands" "clang20-tools" "clang21-tools"
        "clang22-tools" "cuda_nvcc" "gcc13-tools" "gcc14-tools" "gcc15-tools" "jdk27-tools" "lld"
        "llvm-tablegen-extras" "mold-unwrapped-wrapper" "native-libs" "openjdk" "zulu-ca-jdk" ])
    (group "project"
      "Use the project's launch recipe, symbols and debugger configuration. Check the target and executable before launching."
      [ "cuda_gdb" "delve" "gdb" "lldb" "vscode-js-debug" ])
    (group "project"
      "Choose the language version and package graph from the project's manifest, lock and environment."
      [ "conan" "corepack" "dotnet-sdk-wrapped" "julia-bin" "lua" "luajit" "ocaml" "opam" "python3"
        "ruby" "rust-script" ])
    (group "project"
      "Run these tools against the selected module or build target. Respect its workspace boundaries and generated code."
      [ "bacon" "cargo-bisect-rustc" "cargo-generate" "go-tools" "gotools" "jdt-language-server"
        "ltex-ls-plus" "tree-sitter" "typos-lsp" "universal-ctags" "watchexec" ])
    (group "project"
      "Use the repository's workflow and preserve unrelated edits. Keep automatic hooks and publishing opt-in."
      [ "entire" "gh-poi" "gh-stack" "git-absorb" "jujutsu" ])
    (group "project"
      "Choose browser versions, profiles and test fixtures per project. Use an isolated browser for test runs."
      [ "agent-browser" "playwright-cli" ])
    (group "project"
      "Use the project's source, renderer settings, document assets and output directory."
      [ "d2" "gnuplot" "mermaid-cli" "mmdc" "pandoc-cli" "pandoc-include" "tectonic-wrapped" "texlive" ])
    (group "project"
      "Keep the notebook's dependencies and data scope with the experiment."
      [ "marimo" ])
    (group "project"
      "The project chooses manifests, deployment targets and build contexts. Verify cluster and namespace separately."
      [ "docker-buildx" "kind" "kubernetes-helm" "stern" ])
    (group "project"
      "Keep data directories, ports and retention per workload. No database daemon starts from this choice."
      [ "postgresql" "surrealdb" "valkey" ])
    (group "project"
      "The VM or application specifies images, mounts, runtime and resource limits. No default host service is needed."
      [ "qemu" "wasmtime" ])
    (group "project"
      "The waveform format and display grouping depend on the design being investigated."
      [ "surfer" ])
    (group "project"
      "The project owns its nonsecret policy. Verify authorized identities separately before using protected material."
      [ "sops" ])
  ] ++ builtins.concatMap (kind: group kind explain.${kind} policy.${kind}) (attrNames policy);
  defaults = listToAttrs choices;
  classify = name: row:
    if builtins.any (key: row.${key} != []) [ "files" "templates" "environment" "native" ] then "declared"
    else if row.integrations != [] then "integration"
    else if row.manual != [] then "manual"
    else overrides.${name} or (defaults.${name}.kind or "review");
  packages = mapAttrs classify manifest.packages;
in
assert manifest.schemaVersion == 1;
assert length choices == length (attrNames defaults);
assert builtins.all (name:
  builtins.hasAttr name manifest.packages && elem overrides.${name} ([ "review" ] ++ attrNames policy)
) (attrNames overrides) || throw "Unknown package or invalid ownership policy";
{
  schemaVersion = 1;
  inherit (manifest) system;
  inherit packages explain;
  # Never echo arbitrary manual steps or values from an imported manifest.
  reasons = mapAttrs (name: kind:
    if !(builtins.hasAttr name overrides) && kind == (defaults.${name}.kind or null)
    then defaults.${name}.reason
    else explain.${kind}
  ) packages;
  counts = mapAttrs (kind: _: length (filter (value: value == kind) (attrValues packages))) explain;
}
