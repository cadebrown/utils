# Harness inventory

The Nix module installs a registry and an inspector. Select additional client packages with `packageNames`. The inspector checks command availability and known configuration paths without executing clients or contacting providers. It reports bounded plugin identifiers from Claude enabledPlugins and Cursor and VS Code extension lists. Treat these as configured entries. Other clients report unsupported plugin discovery.

Use `harness-inspect` or run `python3 harnesses/harness_inspect.py --registry harnesses/registry.json` from the checkout. Point `--home` at a disposable fixture for testing. The registry describes expected ownership. It cannot confirm account access, compatibility or service availability.

The supported Nix package for xAI's CLI is `grok-build`, which provides `grok`. A compatibility alias has low priority to avoid collisions. Prefer the current Antigravity CLI for eligible accounts. Keep legacy Gemini selection explicit. Kimi and Devin require separate vendor setup for this snapshot. Review upstream licensing and client requirements before enabling additional packages.
