default:
    @just --list

check:
    cargo fmt --all -- --check
    cargo clippy --locked --all-targets -- -D warnings
    cargo test --locked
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
