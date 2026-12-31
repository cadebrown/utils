let
  cloudflare = {
    origin = "https://github.com/cloudflare/skills";
    revision = "632f781b4a1f889050af7dbf70e83375135ba1ad";
    hash = "sha256-++FkCxzb9u3upAcR3PGt2Ial12xvjAn5JQ7yDwUA7ho=";
    license = "Apache-2.0";
    licenseFiles = [ "LICENSE" ];
  };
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
  lean = {
    origin = "https://github.com/cameronfreer/lean4-skills";
    revision = "3f913c66251b8712bb58e6ce83a453fa96e3f94f";
    hash = "sha256-6aPUpLW61XAvZ2+yLY9RhY1/N5zlQtBE3Em/PBANuoc=";
    license = "MIT";
    licenseFiles = [ "LICENSE" ];
  };
  jj = {
    origin = "https://github.com/mtaran/jj-guide";
    revision = "be52f89b26477cc3e97ff23e058c260332c40569";
    hash = "sha256-XCgPUAyz9k15EI9LW93hIp97SphGi+/5v4cMdRMd0Fg=";
    license = "MIT";
    licenseFiles = [ "LICENSE" ];
  };
  qmd = {
    origin = "https://github.com/tobi/qmd";
    revision = "aa247d0ee2e5dc3b83e1270714c0f06ca94e2514";
    hash = "sha256-EMBy/6UJQhp0C/kTwnxc0eXnb4iDH6TEK/FaZH4fhRU=";
    license = "MIT";
    licenseFiles = [ "LICENSE" ];
  };
  nu = {
    origin = "https://github.com/nushell/nu_scripts";
    revision = "67d73381b1401f7f44ee6c78b2e4e2a04fc84de9";
    hash = "sha256-MQjxxzQawOUQrrOj15dt+uwBoDfy2qUbO6Z69mB7j7g=";
    license = "MIT";
    licenseFiles = [ "LICENSE" ];
  };
  macprof = {
    origin = "https://github.com/Mic92/dotfiles";
    revision = "ef5bfe0c639c9d025f78bc8bd4599d8598b5e565";
    hash = "sha256-Ow0ceSfmeQFL9QGvI5Fs92Xtt+ZxeEjncrFIkbfiqTM=";
    license = "MIT";
    licenseFiles = [ "LICENSE.md" ];
  };
  enzyme = {
    origin = "https://github.com/EnzymeAD/Enzyme";
    revision = "8987bf9f4a941b6992222b650a24378b2bca0246";
    hash = "sha256-jAczTIw46m98bqcix5K7IJbJCZzvopDAz6saTUb8O4c=";
    license = "Apache-2.0 WITH LLVM-exception";
    licenseFiles = [ "LICENSE" ];
    # Upstream excludes LICENSE from its archive with export-ignore.
    rawLicenseHash = "sha256-8tuU0wyWV/JVZzLz6Alz1J/E0JPu3gpU/9qIFSKW9pU=";
  };
  mojo = {
    origin = "https://github.com/modular/skills";
    revision = "07f32fbed0e3d7593cd6a93d19a90c5a90ccd11d";
    hash = "sha256-x3hbDE9A5OCHfVRdKfhNBrbhcZI4+vMQt3ZFvlAR0FY=";
    license = "Apache-2.0 WITH LLVM-exception";
    licenseFiles = [ "LICENSE" ];
  };
  nvidia = {
    origin = "https://github.com/nvidia/skills";
    revision = "8ddc5575d8af8bab9c21dd2641c02e559b1fd6a0";
    hash = "sha256-eqhVdm9k9YiCdacCM78OSI/oIsGK6K+93Wi30uE71VI=";
    license = "CC-BY-4.0 AND Apache-2.0";
    licenseFiles = [ "LICENSE-APACHE" "LICENSE-CC-BY-4.0" ];
  };
  metal = {
    origin = "https://github.com/rudybear/metal-ai-skill";
    revision = "041d2f4fbd2ba9fd12ddaebd0fa6668b896876fe";
    hash = "sha256-mhzHglO8OeRX85LXDkFoCZsWuEX9nD0gW389dT+M7/4=";
    license = "MIT";
    licenseFiles = [ "LICENSE" ];
  };
  anthropic = name: {
    origin = "https://github.com/anthropics/skills";
    revision = "719bc4d770751e89b8937629f83a2f87bcdef070";
    hash = "sha256-xpSuQcB2C81rJ4PZmTVooP7ZImtxVAbYtRzOsiNC2/I=";
    license = "Apache-2.0";
    licenseFiles = [ "skills/${name}/LICENSE.txt" ];
  };
  typst = {
    origin = "https://github.com/lucifer1004/claude-skill-typst";
    revision = "9323c4495b369acfdb7540debffd59b9339b4035";
    hash = "sha256-Jskw+Iw3X2bSbSs3biCJZT1pjR/5QuiLMjVdzAvhqgI=";
    license = "MIT";
    licenseFiles = [ "LICENSE" ];
  };
  manim = {
    origin = "https://github.com/adithya-s-k/manim_skill";
    revision = "cef045011722d285692e3381d12d4d637da56e18";
    hash = "sha256-CESWKMHvCN6Dtc8Fk8V9pP2txQ6b0Y7180GawMciTWc=";
    license = "MIT";
    licenseFiles = [ "LICENSE" ];
  };
  motion = {
    origin = "https://github.com/dylantarre/animation-principles";
    revision = "9549fb9da5a1eeb4f06cd82da6bbdfeeb703f93a";
    hash = "sha256-vDAgyXvJWopdqQT68NlCcIq4pO54rY/cLxVg7XhxZdE=";
    license = "MIT";
    licenseFiles = [ "LICENSE" ];
  };
  interview = {
    origin = "https://github.com/mattpocock/skills";
    revision = "558baad362af1352fb24c7998d758ba15ed8d581";
    hash = "sha256-pMzH5b/Cli220SwAfGRBClUT2EsShgoivC1O+0XPbrA=";
    license = "MIT";
    licenseFiles = [ "LICENSE" ];
  };
  design = {
    origin = "https://github.com/emilkowalski/skill";
    revision = "3ee2f065beba5b627beba0217d79d17b9c2a8423";
    hash = "sha256-wwI2Vj4vN7mpsE7R67dHyMjGRtdeEvBWMsO8sV3ZgVg=";
    license = "MIT";
    licenseFiles = [ "LICENSE" ];
  };
  blender = {
    origin = "https://github.com/EL4CTEO/blender-skills";
    revision = "b41afe28b202d88502666979493aaf093e3fccef";
    hash = "sha256-RgqLPl5DZOpjG++0DfznBcCXi+YFJGxT564YUtsKj1E=";
    license = "MIT";
    licenseFiles = [ "LICENSE" ];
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
  lean4 = skill lean "plugins/lean4/skills/lean4"
    "Consult Lean 4 proof patterns, tactic examples and mathlib references.";
  jj-guide = skill jj "."
    "Inspect Jujutsu revisions, bookmarks and Git interoperability.";
  qmd = skill qmd "skills/qmd"
    "Search an existing local Markdown index with QMD and retrieve matching documents.";
  nushell = skill nu "skills/nushell"
    "Write Nushell pipelines with structured tables, records and typed parameters.";
  macprof = skill macprof "pkgs/macprof"
    "Profile a local macOS program with macprof and inspect sampling results.";
  llvm-coding-standards = skill enzyme ".agents/skills/llvm-coding-standards"
    "Choose LLVM C++ conventions, containers and APIs.";
  llvm-style-review = skill enzyme ".agents/skills/llvm-style-review"
    "Review LLVM-based C++ changes for style and maintainability.";
  mlir-coding-standards = skill enzyme ".agents/skills/mlir-coding-standards"
    "Apply MLIR-specific C++ conventions in dialect and pass development.";
  mojo-syntax = skill mojo "mojo-syntax"
    "Check Mojo syntax, types and idioms against code examples.";
  mojo-gpu-fundamentals = (skill mojo "mojo-gpu-fundamentals"
    "Write and check a Mojo GPU kernel with its host invocation.") // {
      requires = [ "mojo-syntax" ];
    };
  tilegym-cutile-python = skill nvidia "skills/tilegym-cutile-python"
    "Develop and validate NVIDIA cuTile kernels in Python.";
  tilegym-cutile-autotuning = skill nvidia "skills/tilegym-cutile-autotuning"
    "Compare cuTile kernel tuning candidates on a measured workload.";
  tilegym-converting-cutile-to-triton = skill nvidia "skills/tilegym-converting-cutile-to-triton"
    "Translate a cuTile kernel to Triton and check its numerical and performance behavior.";
  cuda-python = skill nvidia "skills/cuda-python"
    "Compile and launch CUDA kernels with NVIDIA's Python libraries.";
  nccl-docs = skill nvidia "skills/nccl-docs"
    "Locate version-matched NVIDIA collective communication documentation and examples.";
  nsight-port-cpu-to-gpu = skill nvidia "skills/nsight-port-cpu-to-gpu"
    "Plan and measure an HPC application port with Nsight Systems.";
  compute-sanitizer-diagnose-cuda-bugs = skill nvidia "skills/compute-sanitizer-diagnose-cuda-bugs"
    "Diagnose CUDA kernel correctness errors with NVIDIA Compute Sanitizer.";
  metal-gpu-debug = skill metal ".claude/skills/metal-gpu-debug"
    "Measure Apple Metal GPU workloads with Instruments and xctrace.";
  docx = skill (anthropic "docx") "skills/docx"
    "Create and inspect Word documents, including their underlying OOXML.";
  pdf = skill (anthropic "pdf") "skills/pdf"
    "Read, transform and inspect PDF documents.";
  pptx = skill (anthropic "pptx") "skills/pptx"
    "Build and inspect PowerPoint decks and verify slide output.";
  xlsx = skill (anthropic "xlsx") "skills/xlsx"
    "Prepare and check spreadsheets, formulas and workbook formatting.";
  frontend-design = skill (anthropic "frontend-design") "skills/frontend-design"
    "Design and implement a distinctive, usable web interface.";
  cf-cli = skill cloudflare "skills/cf-cli"
    "Use Cloudflare's cf CLI with a project configuration and authorized account.";
  wrangler = skill cloudflare "skills/wrangler"
    "Use the existing Wrangler configuration and diagnose local Worker builds.";
  workers-best-practices = skill cloudflare "skills/workers-best-practices"
    "Review Workers bindings, runtime types, compatibility and application design.";
  workers-profiling = skill cloudflare "skills/workers-profiling"
    "Interpret Worker CPU and allocation profiles for an approved deployment.";
  durable-objects = skill cloudflare "skills/durable-objects"
    "Build Cloudflare Durable Objects for per-object coordination and persistent state.";
  web-perf = skill cloudflare "skills/web-perf"
    "Investigate web load and interaction costs with browser measurements.";
  skill-creator = skill (anthropic "skill-creator") "skills/skill-creator"
    "Develop agent skills and evaluate their triggers and results.";
  typst = skill typst "skills/typst"
    "Prepare and typeset documents with Typst.";
  manim-composer = skill manim "skills/manim-composer"
    "Plan visual sequences for mathematical animations.";
  manimce-best-practices = skill manim "skills/manimce-best-practices"
    "Build Manim Community Edition animations and check rendering choices.";
  motion-designer = skill motion "skills/03-by-role-persona/motion-designer"
    "Design motion systems and relate timing and movement to interaction goals.";
  grilling = skill interview "skills/productivity/grilling"
    "Interview a collaborator to expose untested assumptions in a proposal.";
  grill-with-docs = skill interview "skills/engineering/grill-with-docs"
    "Turn design questions into recorded decisions and definitions.";
  apple-design = skill design "skills/apple-design"
    "Apply Apple-inspired motion and interaction principles to web interfaces.";
  animation-vocabulary = skill design "skills/animation-vocabulary"
    "Find precise animation terminology from descriptions of movement.";
  choreograph = skill design "skills/choreograph"
    "Coordinate timing and order across several moving interface elements.";
  improve-animations = skill design "skills/improve-animations"
    "Review and refine existing interface animations.";
  fix-layout-shift = skill design "skills/fix-layout-shift"
    "Identify and fix unwanted changes to interface geometry.";
  emil-design-eng = skill design "skills/emil-design-eng"
    "Refine interface details, transitions and interaction feedback.";
  blender-core = skill blender "skills/blender-core"
    "Inspect a Blender scene and choose an appropriate Python or interactive workflow.";
  blender-scene-setup = skill blender "skills/blender-scene-setup"
    "Prepare a Blender scene, scale and object organization.";
  blender-hardsurface-modeling = skill blender "skills/blender-hardsurface-modeling"
    "Build hard-surface models with editable Blender geometry.";
  blender-geometry-nodes = skill blender "skills/blender-geometry-nodes"
    "Construct procedural geometry with Blender Geometry Nodes.";
  blender-lighting-lookdev = skill blender "skills/blender-lighting-lookdev"
    "Set lighting and evaluate the rendered appearance of a Blender scene.";
  blender-asset-qa = skill blender "skills/blender-asset-qa"
    "Check Blender assets for geometry, material and export problems.";
  blender-export-pipelines = skill blender "skills/blender-export-pipelines"
    "Plan export formats and verify the exported Blender asset.";
  blender-pipeline-automation = skill blender "skills/blender-pipeline-automation"
    "Automate repeatable Blender pipeline steps.";
  blender-pbr-materials = skill blender "skills/blender-pbr-materials"
    "Build physically based materials in Blender.";
  blender-rendering = skill blender "skills/blender-rendering"
    "Choose renderer settings and inspect Blender output.";
}
