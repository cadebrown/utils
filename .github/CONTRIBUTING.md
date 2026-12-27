# Contributing

Choose one capability and its user-facing behavior. Keep the implementation, instructions and checks together. Read the [profile guide](../docs/profile.md) and the [repository conventions](../AGENTS.md).

Use a recent stable Rust toolchain, Python 3.11+, Git, OpenSSH, tmux, just and mdBook, or run `nix develop`. Run `just check` and `just evaluate` before proposing a change. Report untested platforms. Run `python3 agents/test.py` with flake-enabled Nix to check the instruction renderers.

Do not attach raw system reports to an issue. Supply a minimal invented example with the same behavior. Report the platform, selected capability, expected result and actual result.

For a pull request, follow [the review guide](../docs/review.md). Put one short outcome first and show the effect of a visible change using a synthetic example. Read the actual diff and report what remains uncertain.
