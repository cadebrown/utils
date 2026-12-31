-- Run only through check.nix, inside its synthetic home and project.
local function check()
  assert(vim.v.errmsg == '', vim.v.errmsg)
  assert(vim.env.EDITOR == 'hx')
  assert(vim.env.NVIM_APPNAME == 'nvim-workstation' and not vim.g.legacy_plugin_loaded)
  if vim.g.check_custom then
    assert(not vim.lsp.is_enabled('ty') and not vim.o.number)
    assert(vim.g.colors_name == 'default')
    return
  end
  assert(vim.g.colors_name == 'tokyonight-night')
  assert(vim.o.number and vim.o.undofile and vim.o.shiftwidth == 4)
  assert(vim.g.mapleader == ' ' and type(vim.ui.select) == 'function')
  assert(vim.fn.executable('fd') == 1 and vim.fn.executable('rg') == 1)
  assert(not vim.lsp.is_enabled('gopls'))
  for name, binary in pairs({
    clangd = 'clangd', mlir_lsp_server = 'mlir-lsp-server',
    mlir_pdll_lsp_server = 'mlir-pdll-lsp-server', tblgen_lsp_server = 'tblgen-lsp-server',
  }) do
    local path = vim.lsp.config[name].cmd[1]
    assert(vim.startswith(path, '/nix/store/') and vim.endswith(path, '/bin/' .. binary), name)
    assert(vim.fn.executable(path) == 1 and vim.lsp.is_enabled(name), name)
  end
  for ext, filetype in pairs({ mlir = 'mlir', pdll = 'pdll', td = 'tablegen', sv = 'systemverilog' }) do
    assert(vim.filetype.match({ filename = 'example.' .. ext }) == filetype)
  end
  vim.cmd('edit example.txt')
  assert(vim.bo.shiftwidth == 2, 'EditorConfig did not take precedence')
  local original = vim.api.nvim_get_current_win()
  vim.cmd.vsplit()
  assert(vim.api.nvim_get_current_win() ~= original)
  vim.api.nvim_feedkeys(vim.keycode('<C-h>'), 'mx', false)
  assert(vim.api.nvim_get_current_win() == original, 'Ctrl-H did not focus the other split')

  local found, attempts = false, 0
  local function inspect_picker()
    local items = MiniPick.get_picker_items() or {}
    attempts = attempts + 1
    if #items > 0 or attempts >= 100 then
      found = vim.list_contains(items, 'example.txt')
      MiniPick.stop()
    else
      vim.defer_fn(inspect_picker, 50)
    end
  end
  vim.defer_fn(inspect_picker, 50)
  vim.fn.maparg(' sf', 'n', false, true).callback()
  assert(found, 'File picker missed the fixture')

  vim.cmd('edit example.py')
  assert(vim.wait(10000, function()
    return #vim.lsp.get_clients({ bufnr = 0, name = 'ty' }) == 1
      and #vim.lsp.get_clients({ bufnr = 0, name = 'ruff' }) == 1
  end), 'Python language servers did not attach')
  assert(vim.fn.maparg('<C-Space>', 'i', false, true).buffer == 1)
  local ty = vim.lsp.get_clients({ bufnr = 0, name = 'ty' })[1]
  local reply = ty:request_sync('textDocument/completion', {
    textDocument = { uri = vim.uri_from_bufnr(0) },
    position = { line = 1, character = 7 },
  }, 5000, 0)
  assert(reply and reply.result, 'Missing completion response')
  for _, item in ipairs(reply.result.items or reply.result) do
    if item.label == 'upper' then return end
  end
  error('Expected a string completion for text.up')
end

local ok, err = pcall(check)
if not ok then
  print(err)
  vim.cmd('cquit 1')
end
print('Neovim workstation checks passed')
