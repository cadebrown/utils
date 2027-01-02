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
  choices = builtins.concatMap (kind: map (name: { inherit name; value = kind; }) policy.${kind})
    (attrNames policy);
  defaults = listToAttrs choices;
  classify = name: row:
    if builtins.any (key: row.${key} != []) [ "files" "templates" "environment" "native" ] then "declared"
    else if row.integrations != [] then "integration"
    else if row.manual != [] then "manual"
    else overrides.${name} or (defaults.${name} or "review");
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
  counts = mapAttrs (kind: _: length (filter (value: value == kind) (attrValues packages))) explain;
}
