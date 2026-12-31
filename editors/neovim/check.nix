{ pkgs }:
let
  editor = import ./. { inherit pkgs; };
  custom = import ./. {
    inherit pkgs;
    servers = [];
    colorscheme = "default";
    extraLua = "vim.opt.number = false";
  };
in
assert editor.pname == "neovim" && editor.meta.mainProgram == "nvim";
pkgs.runCommand "check-workstation-neovim" {
  nativeBuildInputs = [ pkgs.ty pkgs.ruff pkgs.python3 ];
} ''
  export HOME="$TMPDIR/home" EDITOR=hx
  unset NVIM_APPNAME VIMINIT EXINIT SSH_TTY XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME
  mkdir -p "$HOME/.config/nvim/plugin" "$HOME/.local/share/nvim/site/pack/fixture/start/old/plugin"
  for path in "$HOME"/{.config/nvim/init.lua,.config/nvim/plugin/old.lua,.local/share/nvim/site/pack/fixture/start/old/plugin/bootstrap.lua}; do
    echo 'vim.g.legacy_plugin_loaded = true' > "$path"
  done
  mkdir bin project
  for program in git curl wget npm npx; do
    ln -s ${pkgs.writeShellScript "unexpected-fetch" ''
      touch "$TMPDIR/attempted-fetch"
      exit 1
    ''} "bin/$program"
  done
  export PATH="$PWD/bin:$PATH"
  cd project
  printf 'root = true\n[*]\nindent_style = space\nindent_size = 2\n' > .editorconfig
  touch pyproject.toml example.txt
  printf 'text = "abc"\ntext.up\n' > example.py
  ${editor}/bin/nvim --headless -i NONE -n -c "luafile ${./test.lua}" -c 'qa!'
  ${custom}/bin/nvim --headless -i NONE -n -c "lua vim.g.check_custom = true" -c "luafile ${./test.lua}" -c 'qa!'
  test ! -e "$TMPDIR/attempted-fetch"
  test ! -e "$HOME/.local/share/nvim-workstation/lazy"
  grep -Fq legacy_plugin_loaded "$HOME/.config/nvim/init.lua"
  touch "$out"
''
