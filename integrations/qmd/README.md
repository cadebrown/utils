# Serve one existing QMD index

Use `qmd search` directly for an occasional lookup. When several clients need
the same local HTTP endpoint, let the user service own one foreground
`qmd mcp --http` process. It uses the same [pinned QMD package](../../development/groups/scholar/qmd.nix)
as the research group. It starts on login or service activation. The module is
disabled by default.

## Select a host

Add the module to Home Manager on a host with the research group selected.
Keep these settings in the consumer. The standard QMD index name is `index`.

```nix
imports = [
  (import ./utils/integrations/qmd {
    inherit pkgs;
    enable = true;
    index = "example";
    address = "127.0.0.1";
    port = 8181;
    # On macOS, set legacyLabel to the label of a launch agent being replaced.
  })
];
```

Choose `127.0.0.1` or `::1` to match the client. Use
`http://127.0.0.1:8181/mcp` or `http://[::1]:8181/mcp` respectively. Other
local processes may also reach this endpoint. Keep it off on a shared
machine unless that access is appropriate. The module never registers
clients, adds credentials or grants permissions.

QMD opens `~/.cache/qmd/example.sqlite` with an explicit index name.
A missing or empty database leaves the service stopped. The [MCP entry
point](https://github.com/tobi/qmd/blob/v2.9.0/src/mcp/server.ts#L1622-L1662)
uses the [existing SQLite collection metadata](https://github.com/tobi/qmd/blob/v2.9.0/src/index.ts#L673-L715).
An empty config directory and a clean process environment prevent inherited
provider keys, custom model endpoints and project-local YAML settings from
changing the service. The ordinary CLI retains its own configuration.
QMD can migrate the database on open. No collection, update, embedding or
model download job runs on a schedule. Semantic queries can still fetch
default local model weights. Check the model choice before requesting them.

## Hand off an existing server

1. Check the existing label, endpoint, CLI version and index location.
   A login shell can resolve a different package from an interactive terminal.
   Confirm that the index exists and the matching CLI can use it.
2. Arrange a maintenance window. With approval, stop the old owner and its
   automatic restart path, then make a consistent SQLite backup and preserve
   the old launcher and CLI configuration outside the build. Confirm the
   previous process has exited before enabling the service.
3. On macOS, `legacyLabel = "example.old-qmd";` checks for a matching user
   LaunchAgent plist and a loaded job in the GUI or user domain before Home
   Manager writes. The check only covers that label. Verify other launchers
   manually. Never run a second `--daemon` instance.
4. After approved activation check the service and `/health`. For example,
   use `launchctl print "gui/$UID/org.nix-community.home.setup-qmd"` on macOS
   or `systemctl --user status setup-qmd.service` on Linux. Keep diagnostic
   output private. Check MCP tool discovery through one existing approved
   client. After restoring a missing database, restart the selected service.
5. To revert, disable this module and confirm the process has stopped.
   Restore the backup if the former CLI needs its previous schema, then
   restore just the original launcher. Keep subsequent changes recoverable.

## Test in isolation

Run from the public checkout. The first test uses only synthetic arguments,
a fake previous owner and disposable paths. The second checks both platforms.

```sh
python3 -B integrations/qmd/test.py
nix eval --offline --impure --json --expr '
  let pkgs = (import ./nix/test-nixpkgs.nix).legacyPackages;
  in map (s: import ./integrations/qmd/test.nix { pkgs = pkgs.${s}; })
    [ "aarch64-darwin" "x86_64-linux" ]'
```

For a real transport check, pass `--qmd /path/to/the/pinned/bin/qmd` to
`test.py`. It uses an empty fixture database and temporary ports for both
loopback families. Pass the Home Manager source path as `hm` to `test.nix`
to check the actual service options in an isolated user configuration.
