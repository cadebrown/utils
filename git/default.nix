{ pkgs, ... }:
{
  packages = with pkgs; [ git gh delta difftastic ];
  files = {
    ".config/git/config" = ''
      [init]
          defaultBranch = main
      [diff]
          algorithm = histogram
          colorMoved = default
      [merge]
          conflictStyle = zdiff3
      [status]
          branch = true
          submoduleSummary = true
      [branch]
          sort = -committerdate
      [rebase]
          autoSquash = true
      [alias]
          ds = diff --stat
          dc = diff --cached
          dw = diff --word-diff
          lg = log --graph --oneline --decorate -20
          last = show --stat HEAD
    '';
  };
}
