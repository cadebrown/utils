{ pkgs, ... }:
{
  packages = [ pkgs.helix ] ++ pkgs.lib.optional pkgs.stdenv.hostPlatform.isDarwin pkgs.duti;
  files = {
    ".config/setup/templates/helix/config.toml" = ''
      theme = "catppuccin_mocha"

      [editor]
      line-number = "relative"
      cursorline = true
      bufferline = "multiple"

      [editor.statusline]
      right = ["diagnostics", "selections", "position", "file-encoding"]
    '';
    ".config/setup/templates/vscode/settings.json" = ''
      {
        "editor.fontFamily": "Ubuntu Mono, monospace",
        "editor.fontSize": 14,
        "editor.wordWrap": "on",
        "editor.inlineSuggest.enabled": true,
        "explorer.compactFolders": false,
        "workbench.tree.indent": 16,
        "workbench.editor.revealIfOpen": true,
        "files.autoSave": "afterDelay"
      }
    '';
    ".config/setup/templates/vscode.duti" = ''
      com.microsoft.VSCode public.plain-text all
      com.microsoft.VSCode public.source-code all
      com.microsoft.VSCode public.json all
      com.microsoft.VSCode public.yaml all
      com.microsoft.VSCode net.daringfireball.markdown all
      com.microsoft.VSCode public.shell-script all
    '';
    ".config/setup/templates/mimeapps.list" = ''
      [Default Applications]
      text/plain=code.desktop;
      application/json=code.desktop;
      text/markdown=code.desktop;
      text/x-python=code.desktop;
      text/x-rust=code.desktop;
      text/x-c++src=code.desktop;
      text/x-script=code.desktop;
      application/toml=code.desktop;
      application/x-yaml=code.desktop;
    '';
  };
}
