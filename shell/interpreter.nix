# Share executable selection across terminal emulators and multiplexers.
{ pkgs, name }:
let
  executables = {
    zsh = { package = pkgs.zsh; binary = "zsh"; };
    fish = { package = pkgs.fish; binary = "fish"; };
    bash = { package = pkgs.bashInteractive; binary = "bash"; };
    nushell = { package = pkgs.nushell; binary = "nu"; };
  };
  chosen = executables.${name} or (throw "Unknown interactive shell: ${name}");
in chosen // {
  path = "${chosen.package}/bin/${chosen.binary}";
  integration = if name == "nushell" then "detect" else name;
}
