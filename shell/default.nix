{ pkgs, rexPackage ? null, tools ? [], offlineCompletions ? true, ... }:
let
  setup = import ../nix/cli.nix { inherit pkgs; };
  completions = import ./completions.nix { inherit pkgs tools offlineCompletions; };
  navigation = builtins.readFile ./navigation.sh;
  withRex = pkgs.lib.optionalString (rexPackage != null);
  # Generate on the target so startup needs neither a server nor network access.
  rexInit = pkgs.runCommandLocal "workstation-rex-completions" {} ''
    export HOME="$TMPDIR"
    export REX_AUTOSTART=0
    mkdir -p "$out"
    for shell in bash zsh fish nu; do
      ${rexPackage}/bin/rex completion "$shell" > "$out/rex.$shell"
      test -s "$out/rex.$shell"
    done
  '';
  # Nushell resolves source paths while parsing. Generate Setup's other
  # scripts here too, without invoking an arbitrary PATH entry on login.
  nuInit = pkgs.runCommandLocal "workstation-nushell-init" {
    nativeBuildInputs = with pkgs; [ starship atuin zoxide fzf setup ];
  } ''
    export HOME="$TMPDIR"
    export XDG_CONFIG_HOME="$TMPDIR/config"
    export XDG_DATA_HOME="$TMPDIR/data"
    mkdir -p "$out"
    starship init nu > "$out/starship.nu"
    atuin init nu --disable-up-arrow > "$out/atuin.nu"
    zoxide init nushell > "$out/zoxide.nu"
    fzf --nushell > "$out/fzf.nu"
    setup completions nushell > "$out/setup.nu"
    for shell in bash zsh fish; do
      setup completions "$shell" > "$out/setup.$shell"
      test -s "$out/setup.$shell"
    done
  '';
  nuConfig = if pkgs.stdenv.hostPlatform.isDarwin
    then "Library/Application Support/nushell/config.nu"
    else ".config/nushell/config.nu";
in {
  inherit nuInit;
  packages = with pkgs; [
    fish bashInteractive bash-completion zsh nushell starship atuin fzf zoxide eza bat ripgrep fd jq yq-go
    zsh-autosuggestions zsh-fzf-tab zsh-syntax-highlighting
    tree direnv nix-direnv yazi file less unzip zip ubuntu-classic
  ];
  files = {
    ".inputrc" = builtins.readFile ./inputrc;
    ".config/starship.toml" = builtins.readFile ./starship.toml;
    ".config/atuin/config.toml" = builtins.readFile ./atuin.toml;
    ".config/ripgrep/hidden" = builtins.readFile ./ripgrep-hidden;
    ".config/direnv/direnvrc" = ''
      source ${pkgs.nix-direnv}/share/nix-direnv/direnvrc
    '';
    ".config/fish/config.fish" = builtins.readFile ./config.fish + ''
      if status is-interactive; and test "$SETUP_SHELL_DISABLE" != 1
          # Autoload on Tab. Sourcing a Cobra script during startup can
          # trigger Fish's built-in generator for the same command.
          contains -- ${nuInit} $fish_complete_path; or set -gp fish_complete_path ${nuInit}
          ${withRex ''
            if test -r ${rexInit}/rex.fish; and not contains -- ${rexInit} $fish_complete_path
                set -gp fish_complete_path ${rexInit}
            end
          ''}
          ${completions.fish}
      end
    '';
    ".bashrc" = builtins.readFile ./bashrc + navigation + ''
      if (( BASH_VERSINFO[0] >= 4 )); then
        . ${pkgs.bash-completion}/share/bash-completion/bash_completion
      fi
      source ${nuInit}/setup.bash
      ${completions.bash}
    '' + withRex ''
      source ${rexInit}/rex.bash
    '';
    ".bash_profile" = ''
      # Bash reads this instead of .bashrc for login shells.
      case $- in *i*) [ ! -r "$HOME/.bashrc" ] || . "$HOME/.bashrc" ;; esac
    '';
    ".zshrc" = builtins.readFile ./zshrc + navigation + ''
      source ${nuInit}/setup.zsh
      ${completions.zsh}
    '' + withRex ''
      source ${rexInit}/rex.zsh
    '' + ''
      source ${pkgs.zsh-fzf-tab}/share/fzf-tab/fzf-tab.plugin.zsh
      source ${pkgs.zsh-autosuggestions}/share/zsh-autosuggestions/zsh-autosuggestions.zsh
      source ${pkgs.zsh-syntax-highlighting}/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh
    '';
    "${nuConfig}" = ''
      if not $nu.is-interactive or (($env.SETUP_SHELL_DISABLE? | default "") == "1") { return }
      let fzf_history_command = $env.FZF_CTRL_R_COMMAND?
      $env.FZF_CTRL_R_COMMAND = ""
      source ${nuInit}/fzf.nu
      if $fzf_history_command == null { hide-env FZF_CTRL_R_COMMAND } else { $env.FZF_CTRL_R_COMMAND = $fzf_history_command }
      source ${nuInit}/zoxide.nu
      source ${nuInit}/starship.nu
      source ${nuInit}/atuin.nu
      source ${nuInit}/setup.nu
    '' + withRex ''
      source ${rexInit}/rex.nu
    '' + completions.nu + builtins.readFile ./config.nu;
  };
}
