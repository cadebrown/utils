{
  pkgs,
  colorscheme ? "tokyonight-night",
  servers ? [
    "asm_lsp" "bashls" "clangd" "cssls" "dockerls" "gopls" "html" "jsonls"
    "just" "lua_ls" "marksman" "mlir_lsp_server" "mlir_pdll_lsp_server"
    "neocmake" "nixd" "protols" "ruff" "rust_analyzer" "svls" "taplo"
    "tblgen_lsp_server" "texlab" "ts_ls" "ty" "yamlls" "zls"
  ],
  extraPlugins ? [],
  extraLua ? "",
}:
let
  name = value: builtins.isString value && builtins.match "[A-Za-z0-9_.-]+" value != null;
  native = import ../../development/llvm.nix { inherit pkgs; };
  binaries = pkgs.lib.filterAttrs (key: _: builtins.elem key servers) {
    clangd = "${native.clangTools}/bin/clangd";
    mlir_lsp_server = "${native.llvm.mlir}/bin/mlir-lsp-server";
    mlir_pdll_lsp_server = "${native.llvm.mlir}/bin/mlir-pdll-lsp-server";
    tblgen_lsp_server = "${native.llvm.mlir}/bin/tblgen-lsp-server";
  };
in
assert name colorscheme && builtins.isList servers && builtins.all name servers;
pkgs.wrapNeovim pkgs.neovim-unwrapped {
  # Isolate the old init file, plugin search paths, ShaDa and undo history.
  # A project environment can still provide its own search tools and servers.
  wrapperArgs = [
    "--set-default" "NVIM_APPNAME" "nvim-workstation"
    "--suffix" "PATH" ":" (pkgs.lib.makeBinPath [ pkgs.fd pkgs.ripgrep ])
  ];
  configure = {
    packages.workstation.start = (with pkgs.vimPlugins; [
      tokyonight-nvim mini-pick mini-extra nvim-lspconfig
    ]) ++ extraPlugins;
    customLuaRC = ''
      local defaults = vim.json.decode([=[${builtins.toJSON { inherit colorscheme servers binaries; }}]=])
      ${builtins.readFile ./init.lua}
      ${extraLua}
    '';
  };
}
