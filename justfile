default:
    @just --list

check:
    cargo fmt --all -- --check
    cargo clippy --locked --all-targets -- -D warnings
    cargo test --locked
    cargo test --locked --manifest-path templates/rust/Cargo.toml
    sh development/test-lean-pad.sh
    nix eval --offline --json --file ./development/test-rust-toolchain.nix
    sh monitoring/test-ipmi.sh
    sh development/groups/services/test-wolfram.sh
    python3 git/tests/smoke.py
    python3 nix/test_environment.py
    python3 development/groups/services/test_arxiv_search.py
    python3 remote/test.py
    python3 desktop/test.py
    python3 -B desktop/macos/permissions/test.py
    python3 -B desktop/macos/permissions/test_computer_use.py
    python3 -B agents/test_agent_chrome.py
    python3 templates/setup/test_export.py
    mdbook build

evaluate:
    nix flake check --all-systems --no-build --no-update-lock-file

# Full public example, evaluated on both platforms without building the closure.
profile-check:
    nix eval --impure --json --expr 'import ./nix/test-full-profile.nix { system = "aarch64-darwin"; }'
    nix eval --impure --json --expr 'import ./nix/test-full-profile.nix { system = "x86_64-linux"; }'

build:
    cargo build --locked

# Search a local environment catalog or pass --from FILE for a separate build
[positional-arguments]
tools *args:
    @cargo run --quiet --locked -- tools "$@"

# Compare this shell to its active home, then check the Mac portfolio in this checkout.
installs:
    #!/usr/bin/env bash
    set -euo pipefail
    result=0
    # Launch directly. A Cargo runner can change PATH and hide the user's actual selection.
    cli=$(cargo build --quiet --locked --offline --bin setup --message-format=json-render-diagnostics |
      jq -ers '[.[] | select(.reason == "compiler-artifact" and .target.name == "setup" and .executable != null) | .executable] | if length == 1 then first else error("expected one setup binary") end')
    "$cli" tools --check || { result=$?; [[ $result == 1 ]] || exit "$result"; }
    if [[ $(uname -sm) == "Darwin arm64" ]]; then
      for check in mac-apps app-origins; do
        out=$(nix build --offline --no-update-lock-file --no-link --print-out-paths ".#checks.aarch64-darwin.$check")
        case "$check" in
          mac-apps)
            "$out/bin/workstation-mac-apps" check-all | jq -er '
              if type != "array" or length == 0 then error("no installer selections") else
                (.[] | select(.exists or (.ok | not)) |
                  [.key, .role, (.version // "-"), (if .ok then "verified" else .error end)] | @tsv),
                "\(map(.key)|unique|length) products, \(map(select(.verified))|length) verified copies"
              end' || result=1
            ;;
          app-origins) "$out/bin/workstation-app-origins" || result=1 ;;
        esac
      done
    fi
    exit "$result"

status:
    cargo run --locked --quiet -- status

motd:
    cargo run --locked --quiet -- motd

docs:
    mdbook build

# Print the affected areas and what to inspect
review base="origin/main":
    cargo run --quiet --locked --manifest-path Cargo.toml -- review --base "{{base}}"

# Draft a Markdown description on stdout
pr-draft base="origin/main":
    cargo run --quiet --locked --manifest-path Cargo.toml -- review --base "{{base}}" --draft

# Check a completed PR body without contacting GitHub
pr-check file base="origin/main":
    cargo run --quiet --locked --manifest-path Cargo.toml -- review --base "{{base}}" --body "{{file}}"

# Inspect supplied shortcuts without reading live desktop settings
[positional-arguments]
keys *args:
    cargo run --quiet --locked -- keys "$@"

# Verify the native examples and macOS settings without activation
desktop-check:
    nix eval --impure --json --expr 'import ./nix/test-full-profile.nix {}'
    python3 -B desktop/macos/permissions/test.py
    python3 -B desktop/macos/startup/test.py
    nix eval --offline --json --file ./development/groups/studio/test-mlx.nix
    nix eval --offline --json --file ./desktop/macos/power/test.nix
    nix eval --impure --json --expr 'let pkgs = (import ./nix/test-nixpkgs.nix).legacyPackages; in builtins.map (system: import ./nix/test-package-settings.nix { pkgs = pkgs.${system}; }) ["aarch64-darwin" "x86_64-linux"]'
    nix eval --impure --json --expr 'let pkgs = (import ./nix/test-nixpkgs.nix).legacyPackages; in builtins.map (system: import ./nix/test-workstation-defaults.nix { pkgs = pkgs.${system}; }) ["aarch64-darwin" "x86_64-linux"]'
    nix eval --offline --json --file ./desktop/macos/test-updates.nix
    nix eval --offline --json --file ./desktop/macos/test-rex-preferences.nix
    nix eval --impure --json --expr 'let nixpkgs = (import ./nix/test-nixpkgs.nix); in builtins.map (system: import ./editors/test-extras.nix { pkgs = import nixpkgs { inherit system; config.allowUnfree = true; }; }) ["aarch64-darwin" "x86_64-linux"]'
    nix eval --json --file ./desktop/check.nix
    python3 desktop/macos/test-omni-policy.py
    python3 desktop/macos/sidebar/test.py
    python3 desktop/test_darwin.py
    python3 desktop/test_workstation.py
    python3 -m unittest discover -s desktop/displays
    node desktop/clipboard/linux/test.cjs
    if command -v lua >/dev/null; then lua desktop/macos/test-fold.lua && lua desktop/macos/automation/test.lua; else luajit desktop/macos/test-fold.lua && luajit desktop/macos/automation/test.lua; fi

# Recreate the checked-in native examples from the shortcut catalog
desktop-render:
    #!/usr/bin/env bash
    set -euo pipefail
    temp=$(mktemp -d)
    trap 'rm -r -- "$temp"' EXIT
    nix eval --impure --raw --expr '(import ./desktop/render.nix {}).niri' > "$temp/niri.kdl"
    nix eval --impure --raw --expr '(import ./desktop/render.nix {}).omniwm' > "$temp/settings.luau"
    cp "$temp/niri.kdl" desktop/niri.kdl
    cp "$temp/settings.luau" desktop/settings.luau

# Inspect installed clients or query a rendered agent catalog
[positional-arguments]
agents *args:
    @cargo run --quiet --locked -- agents "$@"

# Check the selected SSH policy and Rex opt-in without needing an account
sessions-check:
    python3 remote/ssh/test.py
    nix eval --offline --json --file ./remote/rex/test.nix

# Render settings and validate client adapters without using a real account
agents-check:
    python3 -IB integrations/test-machine-client.py
    python3 agents/test-power-clients.py
    python3 agents/test.py
    python3 agents/test_adapters.py
    python3 integrations/test_history.py
    python3 -B integrations/qmd/test.py
    nix eval --impure --json --expr 'let pkgs = (import ./nix/test-nixpkgs.nix).legacyPackages; in builtins.map (system: import ./integrations/qmd/test.nix { pkgs = pkgs.${system}; }) ["aarch64-darwin" "x86_64-linux"]'
    python3 development/test-agents.py
    nix eval --offline --json --file ./agents/upstream/test.nix
    nix eval --impure --json --expr 'let pkgs = (import ./nix/test-nixpkgs.nix).legacyPackages; in builtins.map (system: import ./nix/test-agents.nix { pkgs = pkgs.${system}; }) ["aarch64-darwin" "x86_64-linux"]'
