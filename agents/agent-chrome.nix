{ pkgs, chromeExecutable ? null }:
let
  chromeDevtoolsMcp = import ./chrome-devtools-mcp.nix { inherit pkgs; };
in
pkgs.writeShellApplication {
  name = "agent-chrome";
  runtimeInputs = [
    pkgs.python3
    pkgs.playwright-mcp
    chromeDevtoolsMcp
  ];
  text = ''
    export AGENT_CHROME_DEVTOOLS_MCP=${chromeDevtoolsMcp}/bin/chrome-devtools-mcp
    export AGENT_CHROME_PLAYWRIGHT_MCP=${pkgs.playwright-mcp}/bin/playwright-mcp
    export CHROME_DEVTOOLS_MCP_NO_UPDATE_CHECKS=1
    export CHROME_DEVTOOLS_MCP_NO_USAGE_STATISTICS=1
    ${
      if chromeExecutable == null then
        ""
      else
        ''
          export AGENT_CHROME_BIN=${pkgs.lib.escapeShellArg chromeExecutable}
        ''
    }
    exec ${pkgs.python3}/bin/python3 -IB ${./agent_chrome.py} "$@"
  '';
}
