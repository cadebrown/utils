# Build a static command index from the locked package set. Command-specific
# completion scripts supplied by the shell or profile take precedence.
{ pkgs, tools, offlineCompletions ? true }:
let
  inherit (pkgs) lib;
  selected = name: builtins.elem name tools;
  enabled = offlineCompletions && tools != [];
  packages = pkgs.writeText "completion-packages.json" (builtins.toJSON tools);
  python = pkgs.python3.withPackages (p: [ p.pyyaml ]);
  index = pkgs.runCommandCC "workstation-completions" {
    nativeBuildInputs = [ pkgs.rustc python ];
  } ''
    export HOME="$TMPDIR" ROUTES="$out/routes"
    mkdir -p "$out"
    python3 -IB ${./completion/generate.py} "$out" ${packages} ${pkgs.carapace}/bin/carapace ${./completion/routes.json}
    rustc --edition=2021 --test ${./completion/choices.rs} -o test-choices
    ./test-choices
    rustc --edition=2021 -C opt-level=2 ${./completion/choices.rs} -o "$out/choices"
  '';
  # Nu resolves source paths while parsing. Only name installed providers.
  vendor = [ "atuin" "starship" "zoxide" "yazi" "ya" ] ++
    builtins.filter selected [ "just" "ruff" "ty" "uv" "tinymist" "tree-sitter" "zizmor" ];
in {
  inherit index;
  zsh = lib.optionalString enabled ''
    _setup_offline_choices() {
      local -a matches
      matches=("''${(@f)$(printf '%s\0' "''${words[@]:0:$CURRENT}" | ${index}/choices)}")
      if [[ -n $matches[1] ]]; then compadd -- "''${matches[@]}"; else _default; fi
    }
    while IFS= read -r _setup_cmd; do
      [[ -z $_setup_cmd ]] || compdef -n _setup_offline_choices "$_setup_cmd"
    done < ${index}/commands
    unset _setup_cmd
  '';
  bash = lib.optionalString enabled ''
    _setup_offline_choices() {
      local candidate
      COMPREPLY=()
      while IFS= read -r candidate; do COMPREPLY+=("$candidate"); done < <(
        printf '%s\0' "''${COMP_WORDS[@]:0:COMP_CWORD+1}" | ${index}/choices
      )
    }
    if (( BASH_VERSINFO[0] >= 4 )); then
      BASH_COMPLETION_USER_DIR="''${BASH_COMPLETION_USER_DIR:-''${XDG_DATA_HOME:-$HOME/.local/share}/bash-completion}:${index}/bash"
    else
      while IFS= read -r _setup_cmd; do
        [[ -z $_setup_cmd ]] || complete -p "$_setup_cmd" >/dev/null 2>&1 ||
          complete -o default -F _setup_offline_choices "$_setup_cmd"
      done < ${index}/commands
      unset _setup_cmd
    fi
  '';
  fish = lib.optionalString enabled ''
    function __setup_offline_choices
        printf '%s\0' (commandline -opc) (commandline -ct | string collect --allow-empty) | ${index}/choices
    end
    contains -- ${index}/fish $fish_complete_path; or set -ga fish_complete_path ${index}/fish
    # Fish's set preserves the previous status. Check the final path so the
    # first load reports success and a failed registration is observable.
    contains -- ${index}/fish $fish_complete_path
  '';
  nu = lib.concatMapStrings (name:
    let package = if name == "ya" then pkgs.yazi else pkgs.${name};
    in "source ${package}/share/nushell/vendor/autoload/${name}.nu\n"
  ) vendor + lib.optionalString enabled ''
    # Preserve Rex and external completions outside of the selected index.
    let original = $env.config.completions.external.completer?
    let commands = (open --raw ${index}/commands | lines)
    $env.config.completions.external.enable = true
    $env.config.completions.external.completer = {|place|
      let words = $place.command
      let matches = if (($words | length) > 1) and ($words.0 in $commands) {
        $words | append "" | str join (char nul) | encode utf-8 | ^${index}/choices | lines
      } else { [] }
      if ($matches | is-not-empty) {
        $matches
      } else if $original != null {
        do $original $place
      } else {
        null
      }
    }
  '';
}
