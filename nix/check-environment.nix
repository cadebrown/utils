# Exercise the same index and CLI that a full Home Manager profile installs.
{ pkgs, setup }:
let
  fixture = version: command: pkgs.runCommand "fixture-${version}" {
    pname = "fixture";
    inherit version;
  } ''
    mkdir -p "$out/bin"
    ln -s ${pkgs.hello}/bin/hello "$out/bin/${command}"
  '';
  v1 = fixture "1" "first";
  v2 = fixture "2" "second";
  other = fixture "2" "alternative";
  demo = import ./environment.nix {
    inherit pkgs;
    roots = [ ".agents" ];
    groups = {
      search = {
        description = "Find text matches and query JSON.";
        workflow = "Use rg for matching paths. Use jq to select a JSON field.";
        packages = [ pkgs.ripgrep pkgs.jq ];
      };
      dataTools = {
        description = "Work with JSON records.";
        workflow = "Keep the input and write the transformed output separately.";
        packages = [ pkgs.jq ];
        external = [ "An input file" ];
      };
      variants = {
        description = "Identify multiple builds of one tool.";
        workflow = "Compare the command owners.";
        packages = [ v1 v2 other ];
      };
      separate = {
        description = "Keep another build separate.";
        workflow = "Check the isolated selection.";
        packages = [ other ];
      };
    };
  };
in
assert demo.sources ? ".agents/skills/profile-data-tools";
assert !(demo.sources ? ".claude/skills/profile-data-tools");
assert demo.packageKey v1 == "fixture-1" && demo.packageKey v2 != demo.packageKey other;
assert demo.packageInputs ? ripgrep && !(demo.packageInputs ? fixture-1);
pkgs.runCommandLocal "environment-check" {
  nativeBuildInputs = [ setup pkgs.jq ];
} ''
  export HOME="$TMPDIR/fixture"
  export XDG_CONFIG_HOME="$HOME/.config"
  mkdir -p "$XDG_CONFIG_HOME/setup"
  ln -s ${demo.library} "$XDG_CONFIG_HOME/setup/environment"
  setup tools --commands --group search rg --json |
    jq -e '.commands | any(.name == "rg" and .packages == ["ripgrep"])'
  setup tools --docs rg --json | jq -e '.docs[0].name == "ripgrep" and .docs[0].hasInput'
  setup tools --docs 'rg(1)' --json | jq -e '
    .docs[0] | .name == "ripgrep" and .inputKind == "repository"
      and (.manualPages | index("rg(1)") != null) and (.examples | length > 0)'
  setup tools --groups --json | jq -e '.groups | any(.name == "search" and (.workflow | contains("Use rg")))'
  setup tools --groups --json > groups.json
  setup tools --docs jq --group dataTools --json > docs.json
  jq -e '.docs | length == 1 and .[0].name == "jq" and (.[0].docs | length > 0)' docs.json
  test -s "$(jq -r '.docs[0].skill' docs.json)"
  setup tools --group variants --json | jq -e '
    (.packages | length == 3) and
    ([.packages[].commands[]] | sort == ["alternative","first","second"]) and
    (.packages | all(.commands | length == 1))'
  setup tools --group separate --commands --json | jq -e '
    (.commands | length == 1) and .commands[0].name == "alternative"'
  grep -F '`rg`' ${demo.sources.".agents/skills/profile-search"}/commands.md
  if setup tools --group missing; then
    echo "An unknown group was accepted" >&2
    exit 1
  fi
  touch "$out"
''
