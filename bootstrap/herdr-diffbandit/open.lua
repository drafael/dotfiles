-- Run with nvim -l. Match herdr-nvim's app socket naming (state.rs:tab_key),
-- then verify the full tab ID in the daemon before opening anything.
local request = vim.json.decode(arg[1], { luanil = { object = true } })
local function segment(id)
  assert(id:match '^[%w_-]+$', 'Invalid Herdr ID')
  return #id > 16 and id:sub(1, 12) or id
end
local runtime = vim.env.HERDR_NVIM_RUNTIME_DIR or vim.fs.joinpath(vim.env.XDG_RUNTIME_DIR or vim.env.TMPDIR or '/tmp', 'herdr-nvim')
local socket = vim.fs.joinpath(runtime, 'app', segment(request.space) .. '_' .. segment(request.tab) .. '.sock')

-- A newly opened sidebar starts its daemon asynchronously.
local channel
assert(vim.wait(5000, function()
  if not vim.uv.fs_stat(socket) then return false end
  local ok, id = pcall(vim.fn.sockconnect, 'pipe', socket, { rpc = true })
  if ok and id > 0 then channel = id end
  return channel ~= nil
end, 50), 'Herdr Neovim did not start for this tab')

-- Pass file names and revisions as RPC data, never as editor commands.
vim.rpcrequest(channel, 'nvim_exec_lua', [[
  local r = ...
  assert(vim.env.HERDR_TAB_ID == r.space .. ':' .. r.tab, 'Wrong Herdr Neovim tab')
  local db = require 'diffbandit'
  local opts = { root = r.root, pathspecs = { ':(literal)' .. r.path } }
  local session, err
  if r.commit then
    session, err = db.git_commit(r.commit, opts)
  elseif r.section == 'conflicts' then
    session, err = db.merge(vim.fs.joinpath(r.root, r.path), { root = r.root })
  else
    if r.section == 'branch' then
      opts.mode, opts.base = 'all', assert(r.base, 'Missing GitView merge base')
    elseif r.section == 'staged' then
      opts.mode = 'staged'
    else
      assert(r.section == 'changes', 'Unknown GitView section')
      opts.mode = 'unstaged'
    end
    session, err = db.git(opts)
  end
  assert(session, err)
]], { request })
