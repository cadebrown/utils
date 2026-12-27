# Sum pad

Copy this directory to start a standalone Rust project. The empty workspace declaration keeps the copy independent even inside a larger repository. Rename the package and update the binary name in `tests/cli.rs` together. Keep the lock file for the executable.

```sh
cargo run --locked -- '19 + 23'
cargo run --locked -- '19 + λ'
cargo run --locked -- --tui
cargo nextest run --locked
cargo clippy --all-targets --locked -- -D warnings
```

The first command prints `42`. The second demonstrates an annotated error on stderr and exits with code 2. In the terminal UI, type a sum, use Backspace to revise it and press Esc or Ctrl+C to leave. The TUI requires real input and output terminals.

[Chumsky](https://docs.rs/chumsky/0.14.2/chumsky/) parses one or more unsigned 32-bit decimal integers separated by plus signs. [Ariadne](https://docs.rs/ariadne/0.6.0/ariadne/) renders the parser's byte spans. [Ratatui](https://docs.rs/ratatui/0.30.2/ratatui/fn.run.html) handles the terminal lifecycle. Extend the grammar in `evaluate` and keep both front ends on that same path.
