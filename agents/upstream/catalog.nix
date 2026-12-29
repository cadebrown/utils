let
  astral = {
    origin = "https://github.com/astral-sh/agent-plugins";
    revision = "5909ea5a409ca1c5cd089c5129fcd0c3467cf67f";
    hash = "sha256-6DrPN0L7g5E60q+A4jjnIC20LR3UR/FDytINUuPpH1U=";
    license = "Apache-2.0 OR MIT";
    licenseFiles = [ "LICENSE-APACHE" "LICENSE-MIT" ];
  };
  docker = {
    origin = "https://github.com/docker/skills";
    revision = "80c327c9d2303393b0604aa04a61bfe84bb0e739";
    hash = "sha256-5BboLUml7iCFlo4WAeRE+jSlDXIhWF8sjiHv275IOIA=";
    license = "Apache-2.0";
    licenseFiles = [ "LICENSE" ];
  };
  lowLevel = {
    origin = "https://github.com/mohitmishra786/low-level-dev-skills";
    revision = "92ded2dd7e5bd291ad798571dfca5b226b229a2c";
    hash = "sha256-4C7jpJEg3VLfkSLVjq0YXE37aZLqWxrrJw/myubSZCI=";
    license = "MIT";
    licenseFiles = [ "LICENSE" ];
  };
  vercel = {
    origin = "https://github.com/vercel-labs/agent-skills";
    revision = "18e8440f8e9eebe072fe1617bf19af957e942a97";
    hash = "sha256-Rb5i3wzD1HGmRdugEaF2CumdKrvGhL836EwHmWmFawQ=";
    license = "MIT";
    licenseFiles = [ "README.md" ];
  };
  skill = source: directory: description: source // { inherit directory description; };
in
{
  ast-grep = {
    origin = "https://github.com/ast-grep/agent-skill";
    revision = "eeaf83b410a230308f611dccdb8c701c1c667e20";
    hash = "sha256-ShhAUE04pn/Rj1L2B0z31fg6cO7V3vAzrYV8ub90QU4=";
    license = "MIT";
    licenseFiles = [ "README.md" "ast-grep/.claude-plugin/plugin.json" ];
    directory = "ast-grep/skills/ast-grep";
    description = "Search syntax trees with ast-grep patterns and YAML rules.";
  };
  uv = skill astral "plugins/astral/skills/uv" "Manage Python projects, tools and scripts with uv.";
  ruff = skill astral "plugins/astral/skills/ruff" "Lint and format Python with Ruff.";
  ty = skill astral "plugins/astral/skills/ty" "Check Python types with ty.";
  docker-build-strategies = skill docker "skills/docker-build-strategies"
    "Review Dockerfiles, image size, cache use and multi-stage builds.";
  docker-compose-patterns = skill docker "skills/docker-compose-patterns"
    "Define and validate multi-service Docker Compose projects.";
  llvm = skill lowLevel "skills/compilers/llvm" "Inspect LLVM IR, run passes and diagnose optimizations.";
  dwarf-debug-format = skill lowLevel "skills/debuggers/dwarf-debug-format"
    "Read DWARF sections and diagnose missing debug information.";
  linkers-lto = skill lowLevel "skills/binaries/linkers-lto" "Diagnose link order, symbols and LTO.";
  simd-intrinsics = skill lowLevel "skills/low-level-programming/simd-intrinsics"
    "Review vectorization and SIMD intrinsics on x86 and Arm.";
  triton-lang = skill lowLevel "skills/gpu/triton-lang" "Write and benchmark Python GPU kernels with Triton.";
  llvm-howto = {
    origin = "https://github.com/dtcxzyw/llvm-harness";
    revision = "3fd0b882b454c04dbb0cea20cd8ba086f875f7cd";
    hash = "sha256-JR7P7DV3v7X18cVHfMbZIZo83FwM7RavTJ+XiBJnevk=";
    license = "Apache-2.0";
    licenseFiles = [ "LICENSE" ];
    directory = "harness/skills/llvm-howto";
    description = "Run LLVM development tools and regression tests from a build tree.";
  };
  playwright-cli = {
    origin = "https://github.com/microsoft/playwright-cli";
    revision = "030f1f2d2e9462631507ec8a4957d79d5f9ae5c5";
    hash = "sha256-pHalz0TivRazcjVLBsjfznCng9X+YaPLpRqiE82z2+I=";
    license = "Apache-2.0";
    licenseFiles = [ "LICENSE" ];
    directory = "skills/playwright-cli";
    description = "Drive browser interactions and test pages with the Playwright CLI.";
  };
  rust-skills = {
    origin = "https://github.com/leonardomso/rust-skills";
    revision = "0e94a9e517cb2539bfd30694f5d785f610c27374";
    hash = "sha256-9AFwv5+UG3fAd/ER846XdBJG1e2/LhPQXQLotlyEmok=";
    license = "MIT";
    licenseFiles = [ "LICENSE" ];
    directory = ".";
    description = "Look up Rust rules for ownership, APIs, concurrency and performance.";
  };
  terraform-skill = {
    origin = "https://github.com/antonbabenko/terraform-skill";
    revision = "f5a195992d84c8fb075b0176d666967cd07d2081";
    hash = "sha256-Y3IvVKo9aVxKyFyZHif+Z96dOgGIXQ8YJIjkUTuTxgM=";
    license = "Apache-2.0";
    licenseFiles = [ "LICENSE" ];
    directory = "skills/terraform-skill";
    description = "Review Terraform and OpenTofu modules, state changes and tests.";
  };
  vercel-react-best-practices = skill vercel "skills/react-best-practices"
    "Review React and Next.js performance using Vercel's rules.";
  vercel-composition-patterns = skill vercel "skills/composition-patterns"
    "Design React components with explicit composition and state boundaries.";
  web-design-guidelines = skill vercel "skills/web-design-guidelines"
    "Check interface code against a bundled snapshot of Vercel's guidelines.";
}
