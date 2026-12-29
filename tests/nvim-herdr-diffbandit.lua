-- With DiffBandit installed: nvim --headless -u NONE -i NONE -l tests/nvim-herdr-diffbandit.lua
local repo = vim.fn.fnamemodify(debug.getinfo(1, 'S').source:sub(2), ':p:h:h')
vim.opt.rtp:prepend(vim.fn.stdpath 'data' .. '/lazy/diffbandit.nvim')
local db = require 'diffbandit'
vim.o.columns, vim.o.lines, vim.o.swapfile = 160, 50, false
local root = assert(vim.uv.fs_mkdtemp '/tmp/herdr-diff-XXXXXX')
local socket = root .. '/app/sp0123456789_tb0123456789.sock'
local request = { space = 'sp0123456789abcdef', tab = 'tb0123456789abcdef', root = root, path = "[x] ' |.txt" }
vim.env.HERDR_TAB_ID = request.space .. ':' .. request.tab

local function git(...)
  local result = vim.system({ 'git', ... }, { cwd = root, env = { GIT_CONFIG_GLOBAL = '/dev/null', GIT_CONFIG_NOSYSTEM = '1' } }):wait()
  assert(result.code == 0, result.stderr)
end

local function open(section)
  request.section = section
  local result
  vim.system({ vim.v.progpath, '-l', repo .. '/bootstrap/herdr-diffbandit/open.lua', vim.json.encode(request) },
    { env = { HERDR_NVIM_RUNTIME_DIR = root } }, function(r) result = r end)
  assert(vim.wait(8000, function() return result ~= nil end), 'RPC timed out')
  return result
end

local ok, err = xpcall(function()
  -- DiffBandit exports the active colorscheme for the standalone CLI on setup.
  vim.env.XDG_CACHE_HOME = root .. '/cache'
  db.setup {}
  git('init', '-q')
  for _, path in ipairs { request.path, "x ' |.txt" } do
    vim.fn.writefile({ 'original' }, root .. '/' .. path)
  end
  git('add', '.')
  git('-c', 'user.name=Test', '-c', 'user.email=test@example.invalid', 'commit', '-qm', 'initial')
  vim.fn.writefile({ 'staged' }, root .. '/' .. request.path)
  git('add', '.')
  vim.fn.writefile({ 'working' }, root .. '/' .. request.path)
  vim.fn.writefile({ 'other' }, root .. "/x ' |.txt")
  vim.fn.mkdir(root .. '/app')
  vim.fn.serverstart(socket)
  for _, case in ipairs { { 'changes', 'staged', 'working' }, { 'staged', 'original', 'staged' } } do
    local result = open(case[1])
    assert(result.code == 0, result.stderr)
    local s = assert(db.get_session())
    assert(s.file_count == 1 and s.right_relpath == request.path)
    assert(vim.api.nvim_buf_get_lines(s.left_buf, 0, 1, false)[1] == case[2])
    assert(vim.api.nvim_buf_get_lines(s.right_buf, 0, 1, false)[1] == case[3])
    assert(db.close())
  end
  -- A different tab with the same shortened socket name must not receive the request.
  request.tab = 'tb0123456789other'
  assert(open('changes').stderr:find('Wrong Herdr Neovim tab', 1, true))
  assert(not db.has_any_session())
end, debug.traceback)
pcall(vim.fn.serverstop, socket)
vim.fn.delete(root, 'rf')
assert(ok, err)
print('Herdr DiffBandit file selection, staged/unstaged comparisons and tab isolation passed.')
