{ pkgs, rexPackage ? null, ... }:
let
  setup = import ../nix/cli.nix { inherit pkgs; };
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
  # Nushell resolves `source` while parsing, so generate these at build time.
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
    ".config/starship.toml" = builtins.readFile ./starship.toml;
    ".config/atuin/config.toml" = builtins.readFile ./atuin.toml;
    ".config/direnv/direnvrc" = ''
      source ${pkgs.nix-direnv}/share/nix-direnv/direnvrc
    '';
    ".config/fish/config.fish" = builtins.readFile ./config.fish + withRex ''
      if status is-interactive; and test "$SETUP_SHELL_DISABLE" != 1
          source ${rexInit}/rex.fish
      end
    '';
    ".bashrc" = builtins.readFile ./bashrc + ''
      if (( BASH_VERSINFO[0] >= 4 )); then
        . ${pkgs.bash-completion}/share/bash-completion/bash_completion
      fi
    '' + withRex ''
      source ${rexInit}/rex.bash
    '';
    ".bash_profile" = ''
      # Bash reads this instead of .bashrc for login shells.
      case $- in *i*) [ ! -r "$HOME/.bashrc" ] || . "$HOME/.bashrc" ;; esac
    '';
    ".zshrc" = builtins.readFile ./zshrc + withRex ''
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
    '' + builtins.readFile ./config.nu;
  };
}
