# Routing advice is authored once. Package and executable lists come from Nix.
let
  guide = description: workflow: { inherit description workflow; };
in {
  core = guide "Find the workstation CLI, task runner and output helpers."
    "Use setup status for the current machine. Inspect just --list before choosing a recipe. Look up a manual by section with setup tools --docs 'rg(1)' and use --json for the complete list. Check the recipe and pinned input kind before assuming the source is available. Keep the original output when diagnosing a failure.";
  extras = guide "Check host additions, backup clients and local inspection tools."
    "Check the selected commands and the active account separately. Verify the source and intended destination before moving personal data.";
  shell = guide "Choose a shell, inspect completion, or find history and navigation commands."
    "Use Zsh for interactive work and an explicit interpreter for scripts. Check the actual login and non-login environments separately. Keep history databases local.";
  git = guide "Inspect version control, large files, review tools and configured diff viewers."
    "Check the repository root, worktree and changes first. Use gst for the full status. Compare git diff and git diff --cached independently before publishing.";
  desktop = guide "Find the platform's display, capture and desktop applications."
    "Use setup keys --workstation to identify the owner of a shortcut. Check whether an app is installed, running and permitted before changing a binding.";
  editors = guide "Choose graphical or terminal editors, extension checks and file viewers."
    "Use setup settings diff, setup extensions diff and setup openers diff separately. Reconcile manual edits before applying an editor template.";
  monitoring = guide "Inspect resource use, local disk and GPU visibility."
    "Check btop and setup status for a live sample. The full workstation includes local glances, plus nvitop on CUDA Linux. Find performance-tracing with setup agents list skills before collecting a trace. Keep web and export services off unless requested. A missing sensor can reflect a driver, permission or platform limit.";
  remote = guide "Select a remote terminal, transport or persistent session."
    "Use plain SSH for commands and editor connections. For a persistent session check its server, account and identity before attaching. A connection timeout does not stop the remote job.";
  agents = guide "Find installed assistants, role guides and agent workflow commands."
    "Use setup agents doctor to inspect local availability and setup agents list for the declared selection. A configured route can require a separate login.";
  harnesses = guide "Find alternate coding clients and their local configuration conventions."
    "Check the exact client and its version before editing a configuration. Confirm which plugin or agent adapter is active. Avoid duplicate registrations.";
  media = guide "Choose document converters, multimedia codecs and creative applications."
    "Inspect input metadata first. Keep originals untouched and render into a new location. Verify output with a second reader and test playback where relevant. Look up media-delivery for exports and blender-live for interactive changes in the skill catalog.";
  data = guide "Choose an embedded database, relational database or file-query tool."
    "Use SQLite for a local transactional file, DuckDB for scans and PostgreSQL for shared state. Start services only for the task. Check database identity before writes.";
  containers = guide "Choose a container engine, registry inspector or local virtual machine."
    "Prefer rootless Podman for new local work. Use podman-compose for a Podman project. Use the real docker client and its selected context for Docker projects. On a supported Mac, container is Apple's separate runtime. Inspect the engine, socket, architecture and volumes before changes. Start services only when needed.";
  integrations = guide "Discover Google Workspace, Google Cloud, Cloudflare and local conversation-search tools."
    "Prefer an installed CLI for supported requests. Use an approved connector for missing features or an account available only there. Check account and permissions first. Service discovery can use the network even without a login.";
  python = guide "Find scientific Python, acceleration, notebook and type-checking tools."
    "Use the provided interpreter for a scratch calculation, or uv with a project's own lock. Run check-torch-device to verify the selected hardware. Use Ruff and ty for the default Python checks.";
  rust = guide "Build, test, profile and inspect Rust crates."
    "Follow rust-toolchain.toml when present. For an approved fresh install run rustup toolchain install --no-self-update in ~/.config/setup/toolchains/rust. Prefer Cargo with the existing lock, nextest for ordinary tests and cargo test --doc for library doctests.";
  lean = guide "Choose a Lean toolchain and open a math scratchpad."
    "Read lean-toolchain and lake-manifest.json before building. Use lake env in a project. Check lean-workstation status for the Nix compiler. Use lean-pad for an independent scratch file. Look up mathematical-workbench for experiments. Preserve the project's proof acceptance checks.";
  web = guide "Build TypeScript sites, workers and browser applications."
    "Honor the lockfile and packageManager field. Prefer pnpm for new TypeScript projects. Test the production build and use Wrangler in local mode before any approved deployment. Check setup agents list skills for web-delivery, diagrams-and-data and workers-best-practices.";
  native = guide "Build native code with LLVM, Clang, MLIR, CMake and platform debuggers."
    "Read the project's compiler settings. For a scratch CMake build use Ninja with --toolchain ~/.config/setup/toolchains/llvm.cmake or apple.cmake for an Apple SDK. Use native-libs --check to verify scientific and graphics SDKs. Use separate build directories and verify the target architecture. Check setup agents list skills for compiler-development, native-debug and gpu-kernels.";
  go = guide "Inspect Go modules and run Go testing or profiling."
    "Use the project's go.mod and workspace. Check go env GOMOD before testing a package. Match build tags when reproducing a failure.";
  zig = guide "Identify the matching Zig compiler and language server."
    "Inspect build.zig and the required Zig version. Use zig build --help for project-specific steps and verify the zls version against the compiler.";
  swift = guide "Build Swift and inspect the active Apple or Linux toolchain."
    "On macOS use xcrun to check Swift and SourceKit-LSP. Confirm the deployment target and toolchain before interpreting diagnostics.";
  java = guide "Select a JDK, Gradle or Maven build and a Java language server."
    "Prefer a checked-in build wrapper. Check java -version and JAVA_HOME separately. Use jdtls-project for isolated language-server workspaces.";
  julia = guide "Choose Julia environments and language tooling."
    "Respect Project.toml and Manifest.toml. Use julia --project=. for project work. The julia-language-server command uses its own Nix environment.";
  r = guide "Inspect R data, plots and statistics with the selected R environment."
    "Test library availability using Rscript --vanilla. Check for a project lock and report the session information alongside a reproducible analysis.";
  lua = guide "Develop, format or inspect Lua configuration."
    "Check the runtime embedded in the application. Use StyLua and lua-language-server with the corresponding Lua dialect.";
  languageTools = guide "Inspect configuration-language and shell diagnostics."
    "Choose a server by file type with setup agents list languages. Confirm its external dependencies before enabling additional client plugins.";
  ruby = guide "Build or analyze Ruby projects with the selected language tools."
    "Check .ruby-version and the lockfile. Use bundle exec for project-specific commands and keep the language server on a compatible runtime.";
  systemverilog = guide "Use SystemVerilog editor diagnostics."
    "Supply include paths, defines and a representative top module. An editor diagnostic pass alone cannot validate simulation or synthesis.";
  webExtras = guide "Select alternate TypeScript runtimes."
    "Use Bun or Deno when requested by a project. Preserve its lockfile and runtime permissions. Keep the default Node environment available.";
  rustExtras = guide "Check Rust API changes, mutation tests and alternate targets."
    "Choose the comparison revision and crate features explicitly. Use a bounded package for mutation tests. Test target compatibility separately.";
}
