{ pkgs, ... }:
{
  description = "Code quality, security scanning, and browser automation tools.";
  workflow = "Use ast-grep for structural searches and shfmt or Bats for shell changes. Run actionlint and zizmor on workflows, typos on prose, and gitleaks and OSV-Scanner on changes and dependencies. Use playwright-cli or agent-browser for browser interaction and Playwright Test for project suites. Check browser availability separately.";
  packages = with pkgs; [ ast-grep agent-browser shfmt bats actionlint zizmor typos gitleaks osv-scanner playwright-test
    (import ./playwright-cli.nix { inherit pkgs; })
  ]
    ++ lib.optionals (stdenv.hostPlatform.system == "aarch64-darwin") [ macmon ];
  external = [ "Playwright browser binaries and project test dependencies" ]
    ++ pkgs.lib.optional (pkgs.stdenv.hostPlatform.system != "aarch64-darwin") "macmon (Apple silicon macOS only)";
}
