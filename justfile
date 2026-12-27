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
