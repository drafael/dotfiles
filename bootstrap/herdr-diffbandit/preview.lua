-- nvim -l preview.lua <columns> <path> <theme> <gitview command...>
-- Render GitView's exact snapshot, not a second Git read that could race it.
local width, path, theme = tonumber(arg[1]), arg[2], arg[3]
vim.o.tabstop = 4 -- diffbandit pager's tab width
local result = vim.system(vim.list_slice(arg, 4)):wait()
if result.code ~= 0 then
  io.stderr:write(result.stderr)
  io.stdout:write(result.stdout)
  os.exit(result.code)
end

-- GitView draws [text, foreground, background] spans, not a terminal.
local function spans(line)
  local out, fg, bg = {}, vim.NIL, vim.NIL
  local pos, underline = 1, nil
  for start, codes, next_pos in (line .. '\27[0m'):gmatch('()\27%[([%d;]*)m()') do
    if start > pos then out[#out + 1] = { line:sub(pos, start - 1), fg, bg, underline } end
    underline = codes:match('^0;4;') and true or nil
    if codes:match('^0') then fg, bg = vim.NIL, vim.NIL end
    for kind, r, g, b in codes:gmatch('([34]8);2;(%d+);(%d+);(%d+)') do
      local color = string.format('#%02x%02x%02x', r, g, b)
      if kind == '38' then fg = color else bg = color end
    end
    pos = next_pos
  end
  return out
end

-- The pager paints each line number and its outer separator as separate spans.
-- Locate those spans, not box-drawing characters that could occur in the code.
local function gutter(row, old_digits, new_digits)
  local left = (' %-' .. old_digits .. 's'):format(row.o or '')
  local right = ('%' .. new_digits .. 's '):format(row.n or '')
  local first, size
  for i, span in ipairs(row.s) do
    local text = span[1]
    if first then
      size = size + vim.fn.strdisplaywidth(text)
      if text == right and span[2] ~= vim.NIL then
        row.gutter = { first - 2, i + 1 } -- zero-based, exclusive end for JS slice
        return size
      end
    elseif text == left and span[2] ~= vim.NIL and i > 1 then
      first, size = i, #left + 2 -- both separators
    end
  end
  error('Missing DiffBandit line numbers')
end

local function render(diff)
  -- Only the extension is needed for syntax. Never put the path in patch syntax.
  local file = 'preview.' .. (path:match('%.([%w_]+)$') or 'txt')
  local patch = { 'diff --git a/' .. file .. ' b/' .. file, '--- a/' .. file, '+++ b/' .. file }
  local rows, left, right, body = {}, {}, {}, {}
  local longest, old_digits, new_digits = 0, 3, 3
  local function flush()
    if #body == 0 then return end
    local old = left[1] and left[1].o or 0
    local new = right[1] and right[1].n or 0
    patch[#patch + 1] = ('@@ -%d,%d +%d,%d @@ preview'):format(old, #left, new, #right)
    vim.list_extend(patch, body)
    -- The cells pager lays out each side independently from the top of the hunk.
    -- Keep real line numbers and note snippets, even when the text is clipped.
    for i = 1, math.max(#left, #right) do
      local a, b = left[i], right[i]
      local deleted, added = a and a.k == 'del', b and b.k == 'add'
      local snippet = (b or a).m
      if deleted then snippet = a.m .. (added and '\n' .. b.m or '') end
      rows[#rows + 1] = {
        o = a and a.o, n = b and b.n, m = snippet,
        k = added and 'add' or deleted and 'del' or 'ctx',
      }
    end
    left, right, body = {}, {}, {}
  end
  for _, row in ipairs(diff.rows) do
    if row.k == 'fold' then
      flush()
      rows[#rows + 1] = row
    else
      assert(row.m:match('^[ +%-]') and not row.m:find('[\n\r\27]'))
      body[#body + 1] = row.m
      longest = math.max(longest, vim.fn.strdisplaywidth(row.m:sub(2)))
      if row.o then
        old_digits = math.max(old_digits, #tostring(row.o))
        left[#left + 1] = row
      end
      if row.n then
        new_digits = math.max(new_digits, #tostring(row.n))
        right[#right + 1] = row
      end
    end
  end
  flush()
  -- Render before clipping: ellipses in pager output cannot be scrolled away.
  -- v0.3: two separators, two spaces, up to 11 rails and two wedges.
  local full = math.max(60, width, 2 * longest + old_digits + new_digits + 17)
  if full * #rows > 8 * 1024 * 1024 then return end -- Herdr exec output limit
  local pager = vim.system({ 'diffbandit', 'pager', '--cells', '--color=always', '--' .. theme, '--width', tostring(full) },
    { stdin = table.concat(patch, '\n') .. '\n' }):wait()
  assert(pager.code == 0)
  local lines = vim.split(pager.stdout, '\n', { trimempty = true })
  local widest = 0
  local index, heading = 2, true -- GitView already draws the file header and fold controls.
  for _, row in ipairs(rows) do
    if row.k == 'fold' then
      heading = true
    else
      if heading then
        index = index + 1
        assert(lines[index]:find('@@ ', 1, true))
        heading = false
      end
      index = index + 1
      row.s = spans(lines[index])
      widest = math.max(widest, gutter(row, old_digits, new_digits))
    end
  end
  assert(index == #lines)
  diff.rows = rows
  -- Both sides share one scroll offset: only one column's overflow counts.
  diff.scrollCols = longest + math.ceil((width + widest) / 2)
  diff.diffbandit = true
  return vim.json.encode(diff)
end

local diff = vim.json.decode(result.stdout, { luanil = { object = true } })
if diff.rows and #diff.rows > 0 and not diff.binary and not diff.truncated then
  local ok, output = pcall(render, diff)
  if ok and output then result.stdout = output end
end
-- Missing pager, unsupported output, binary and truncated files keep GitView's rows.
io.stdout:write(result.stdout)
