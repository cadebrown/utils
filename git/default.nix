{ pkgs, ... }:
{
  packages = with pkgs; [ git git-lfs gh glab delta difftastic ];
  files = {
    ".config/git/config" = builtins.readFile ./config;
    ".config/git/ignore" = builtins.readFile ./ignore;
  };
}
