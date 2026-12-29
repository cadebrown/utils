default:
    @just --list

check:
    cargo fmt --all -- --check
    cargo clippy --locked --all-targets -- -D warnings
    cargo test --locked
    cargo test --locked --manifest-path templates/rust/Cargo.toml
    sh development/test-lean-pad.sh
    python3 remote/test.py
    python3 desktop/test.py
    python3 templates/setup/test_export.py
    mdbook build

evaluate:
    nix flake check --all-systems --no-build --no-update-lock-file

build:
    cargo build --locked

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
    nix eval --json --file ./desktop/check.nix
    python3 desktop/test_darwin.py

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
