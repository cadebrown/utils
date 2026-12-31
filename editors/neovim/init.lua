-- The wrapper supplies defaults and plugins. Leave filetype settings and
-- EditorConfig free to override the initial indentation in each buffer.
vim.g.mapleader, vim.g.maplocalleader = ' ', ' '
local opt = vim.opt
opt.number, opt.cursorline, opt.signcolumn = true, true, 'yes'
opt.expandtab, opt.tabstop, opt.shiftwidth = true, 4, 4
opt.splitright, opt.splitbelow, opt.breakindent = true, true, true
opt.ignorecase, opt.smartcase, opt.inccommand = true, true, 'split'
opt.mouse, opt.undofile, opt.confirm = 'a', true, true
opt.scrolloff, opt.updatetime = 10, 250
opt.list, opt.listchars = true, { tab = '» ', trail = '·', nbsp = '␣' }
opt.completeopt = { 'menu', 'menuone', 'noselect', 'popup' }
opt.termguicolors = true
vim.cmd.colorscheme(defaults.colorscheme)
if vim.env.SSH_TTY then vim.g.clipboard = 'osc52' end

local function map(key, action, description)
  vim.keymap.set('n', key, action, { desc = description, silent = true })
end
for direction, label in pairs({ h = 'left', j = 'down', k = 'up', l = 'right' }) do
  map('<C-' .. direction .. '>', '<C-w>' .. direction, 'Focus split ' .. label)
end
map('<Esc>', '<cmd>nohlsearch<CR>', 'Clear search highlights')
vim.keymap.set('t', '<Esc><Esc>', [[<C-\><C-n>]], { desc = 'Leave terminal input' })

local pick, extra = require('mini.pick'), require('mini.extra')
pick.setup()
extra.setup()
vim.ui.select = pick.ui_select
map('<leader>sf', pick.builtin.files, 'Search files')
map('<leader>sg', pick.builtin.grep_live, 'Search text')
map('<leader>sh', pick.builtin.help, 'Search help')
map('<leader>sr', pick.builtin.resume, 'Resume picker')
map('<leader><leader>', pick.builtin.buffers, 'Switch buffers')
map('<leader>s.', extra.pickers.oldfiles, 'Recent files')
map('<leader>sk', extra.pickers.keymaps, 'Search keymaps')
map('<leader>sd', extra.pickers.diagnostic, 'Search diagnostics')
map('<leader>/', function() extra.pickers.buf_lines({ scope = 'current' }) end, 'Search this buffer')
map('<leader>q', vim.diagnostic.setloclist, 'List buffer diagnostics')

-- Keep native gra, grn, grr, gri, grt, gO and K. Only offer completion
-- where an attached server provides it. Never apply formatting on save.
vim.api.nvim_create_autocmd('LspAttach', {
  callback = function(event)
    local client = vim.lsp.get_client_by_id(event.data.client_id)
    if not client then return end
    local function bind(mode, key, action, description)
      vim.keymap.set(mode, key, action, { buffer = event.buf, desc = description })
    end
    if client:supports_method('textDocument/completion', event.buf) then
      vim.lsp.completion.enable(true, client.id, event.buf, { autotrigger = true, commit_characters = false })
      bind('i', '<C-Space>', vim.lsp.completion.get, 'Complete with language server')
    end
    if client:supports_method('textDocument/definition', event.buf) then
      bind('n', 'grd', vim.lsp.buf.definition, 'Go to definition')
    end
    if client:supports_method('textDocument/formatting', event.buf) then
      bind('n', '<leader>f', vim.lsp.buf.format, 'Format this buffer')
    end
  end,
})

-- Use the active toolchain without invoking an installer. Keep language
-- servers that normally fetch schemas, typings or toolchains offline.
local lsp = vim.lsp
vim.filetype.add({ extension = { pdll = 'pdll' } })
lsp.config('lua_ls', { settings = { Lua = {
  telemetry = { enable = false }, workspace = { checkThirdParty = false },
} } })
lsp.config('ts_ls', { init_options = { disableAutomaticTypingAcquisition = true } })
lsp.config('yamlls', { settings = { yaml = { schemaStore = { enable = false } } } })
lsp.config('jsonls', { settings = { json = { schemaDownload = { enable = false } } } })
local function root(markers)
  return function(buf, on_dir) on_dir(vim.fs.root(buf, markers)) end
end
lsp.config('rust_analyzer', {
  root_dir = root({ 'Cargo.lock', 'Cargo.toml', 'rust-project.json', '.git' }),
  cmd_env = { RUSTUP_AUTO_INSTALL = '0', CARGO_NET_OFFLINE = 'true' },
})
lsp.config('gopls', {
  root_dir = root({ 'go.work', 'go.mod', '.git' }),
  cmd_env = { GOTOOLCHAIN = 'local', GOPROXY = 'off' },
})
-- Use PATH instead of automatically executing binaries under node_modules.
local stdio = {
  ts_ls = 'typescript-language-server', yamlls = 'yaml-language-server',
  html = 'vscode-html-language-server', cssls = 'vscode-css-language-server',
  jsonls = 'vscode-json-language-server',
}
for _, name in ipairs(defaults.servers) do
  if stdio[name] then lsp.config(name, { cmd = { stdio[name], '--stdio' } }) end
  if defaults.binaries[name] then
    -- Keep nvim-lspconfig's project-specific arguments (notably TableGen).
    local cmd = vim.deepcopy(lsp.config[name].cmd)
    cmd[1] = defaults.binaries[name]
    if name == 'clangd' then vim.list_extend(cmd, { '--background-index', '--clang-tidy' }) end
    lsp.config(name, { cmd = cmd })
  end
  local server = lsp.config[name]
  local exe = server and type(server.cmd) == 'table' and vim.fn.exepath(server.cmd[1])
  -- Apple's launcher can request a developer-tools install on a new machine.
  if exe and exe ~= '' and not (vim.fn.has('macunix') == 1 and exe == '/usr/bin/clangd') then
    lsp.enable(name)
  end
end
