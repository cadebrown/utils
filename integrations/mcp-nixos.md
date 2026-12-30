# Local Nix MCP server

The service directory packages the official mcp-nixos 3.2.2 wheel in an isolated Python environment. The wheelhouse pins the runtime and test dependencies to PyPI files and hashes for Apple Silicon macOS and x86-64 Linux. Installation and `uv pip check` run offline. The executable does not use the user's Python environment.

The install check runs the upstream 3.2.2 source tests against the installed wheel. It retains the Nixpkgs exclusion of `tests/test_integration.py`, which requires network access. This checks the server package. FastMCP is a prebuilt dependency and its own test suite is outside this package check. Online searches performed by the server need network access when used.

To refresh, run `python3 integrations/mcp-nixos/lock-wheels.py` with Nix-provided `uv` on `PATH`, then review `wheels.json`, update the source hash if the server version changes, and rebuild and test both targets. The lock includes test tools as well as runtime dependencies. The test environment is removed after the install check. Do not treat a successful evaluation as a platform build.
