{ pkgs, ... }:
{
  description = "Additional language servers, formatters, and configuration linters.";
  workflow = "Use nixfmt, deadnix and statix to maintain Nix expressions and nil for editor support. Check Markdown with markdownlint and Marksman, SQL with sqlfluff and sqls, and Dockerfiles with hadolint and the Dockerfile language server. Use just-lsp for Just recipes and the VS Code language servers for web formats.";
  packages = with pkgs; [ nixfmt deadnix statix nil markdownlint-cli2 marksman sqlfluff sqls dockerfile-language-server hadolint just-lsp vscode-langservers-extracted ];
  external = [ "The ESLint server is installed. Use the project's ESLint configuration, parser and plugins." ];
}
