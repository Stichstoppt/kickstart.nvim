require 'utils'

vim.pack.add { { src = gh 'dlyongemallo/diffview-plus.nvim' } }
local diffview = require 'diffview'

-- Review actions. They always act on the working-tree side of the diff,
-- even when the cursor is in the "old" window (diff windows are cursorbound).
local review_ns = vim.api.nvim_create_namespace 'custom-review'

local function work_win()
  local view = require('diffview.lib').get_current_view()
  local win = view and view.cur_layout and view.cur_layout:get_main_win()
  if win and win:is_valid() then return win.id end
  return vim.api.nvim_get_current_win()
end

local function hunk_at(bufnr, lnum)
  for _, h in ipairs(require('gitsigns').get_hunks(bufnr) or {}) do
    local first = h.added.start
    local last = first + math.max(h.added.count, 1) - 1
    if lnum >= first and lnum <= last then return h end
  end
end

local function notes_path()
  local git_dir = vim.trim(vim.fn.system { 'git', 'rev-parse', '--absolute-git-dir' })
  return git_dir .. '/review-notes.md'
end

local function approve_hunk()
  local win = work_win()
  local bufnr = vim.api.nvim_win_get_buf(win)
  local hunk = hunk_at(bufnr, vim.api.nvim_win_get_cursor(win)[1])
  if not hunk then return vim.notify('No change under cursor', vim.log.levels.WARN) end
  -- stage_hunk is async and reads the current window, so focus it first
  vim.api.nvim_set_current_win(win)
  require('gitsigns').stage_hunk()
  vim.notify(('Approved %s'):format(hunk.head))
end

local function approve_file()
  local win = work_win()
  local bufnr = vim.api.nvim_win_get_buf(win)
  local count = #(require('gitsigns').get_hunks(bufnr) or {})
  if count == 0 then return vim.notify('No changes in this file', vim.log.levels.WARN) end
  -- stage_buffer is async and reads the current window, so focus it first
  vim.api.nvim_set_current_win(win)
  require('gitsigns').stage_buffer()
  vim.notify(('Approved all %d change(s) in %s'):format(count, vim.fn.fnamemodify(vim.api.nvim_buf_get_name(bufnr), ':t')))
end

-- Jump to the next/previous change within the current file
local function jump_change(dir)
  local win = work_win()
  vim.api.nvim_set_current_win(win)
  local before = vim.api.nvim_win_get_cursor(win)[1]
  pcall(vim.cmd, 'normal! ' .. (dir > 0 and ']c' or '[c'))
  if vim.api.nvim_win_get_cursor(win)[1] ~= before then return vim.cmd 'normal! zz' end
  vim.api.nvim_echo({ { dir > 0 and 'Last change in this file' or 'First change in this file', 'WarningMsg' } }, false, {})
end

local function discuss_hunk()
  local win = work_win()
  local bufnr = vim.api.nvim_win_get_buf(win)
  local lnum = vim.api.nvim_win_get_cursor(win)[1]
  local hunk = hunk_at(bufnr, lnum)
  if not hunk then return vim.notify('No change under cursor', vim.log.levels.WARN) end

  vim.ui.input({ prompt = 'Discuss (optional note): ' }, function(note)
    if note == nil then return end -- <Esc> cancels
    local root = vim.trim(vim.fn.system { 'git', 'rev-parse', '--show-toplevel' })
    local file = vim.fs.relpath(root, vim.api.nvim_buf_get_name(bufnr)) or vim.api.nvim_buf_get_name(bufnr)
    local first = hunk.added.start
    local last = first + math.max(hunk.added.count, 1) - 1

    local out = { ('## %s:%d-%d'):format(file, first, last) }
    if note ~= '' then table.insert(out, note) end
    vim.list_extend(out, { '', '```diff', hunk.head })
    for _, l in ipairs(hunk.removed.lines) do table.insert(out, '-' .. l) end
    for _, l in ipairs(hunk.added.lines) do table.insert(out, '+' .. l) end
    vim.list_extend(out, { '```', '' })

    local path = notes_path()
    vim.fn.writefile(out, path, 'a')
    vim.api.nvim_buf_set_extmark(bufnr, review_ns, first - 1, 0, {
      sign_text = '?',
      sign_hl_group = 'DiagnosticWarn',
      virt_text = { { ' discuss' .. (note ~= '' and (': ' .. note) or ''), 'DiagnosticVirtualTextWarn' } },
    })
    vim.notify('Marked for discussion → ' .. path)
  end)
end

local function clear_notes()
  vim.fn.delete(notes_path())
  for _, b in ipairs(vim.api.nvim_list_bufs()) do
    vim.api.nvim_buf_clear_namespace(b, review_ns, 0, -1)
  end
  vim.notify 'Review notes cleared'
end

diffview.setup {
  enhanced_diff_hl = true,
  view = {
    default = { layout = 'diff2_horizontal' },
  },
  file_panel = {
    listing_style = 'tree',
    win_config = { position = 'top', height = 6 },
  },
  keymaps = {
    view = {
      { 'n', '<leader>A', approve_hunk, { desc = '[A]pprove (stage) change' } },
      { 'n', '<leader>F', approve_file, { desc = 'Approve all changes in [F]ile' } },
      { 'n', '<leader>T', discuss_hunk, { desc = 'Mark change [T]o discuss' } },
      { 'n', '+', function() jump_change(1) end, { desc = 'Next change' } },
      { 'n', 'ü', function() jump_change(-1) end, { desc = 'Previous change' } },
      { 'n', 'q', '<cmd>DiffviewClose<cr>', { desc = 'Close review' } },
    },
    file_panel = {
      { 'n', '<leader>A', approve_hunk, { desc = '[A]pprove (stage) change' } },
      { 'n', '<leader>F', approve_file, { desc = 'Approve all changes in [F]ile' } },
      { 'n', '<leader>T', discuss_hunk, { desc = 'Mark change [T]o discuss' } },
      { 'n', '+', function() jump_change(1) end, { desc = 'Next change' } },
      { 'n', 'ü', function() jump_change(-1) end, { desc = 'Previous change' } },
      { 'n', 'q', '<cmd>DiffviewClose<cr>', { desc = 'Close review' } },
    },
    file_history_panel = {
      { 'n', 'q', '<cmd>DiffviewClose<cr>', { desc = 'Close review' } },
    },
  },
}

-- Review workflow for changes made by external tools (e.g. Claude Code):
--   <leader>gd  open/close a review of all uncommitted changes
--   <Tab>/<S-Tab> next/prev file, +/ü next/prev change in the file
--   <leader>A   approve: stage the change (it leaves the unstaged diff)
--   <leader>F   approve all changes in the current file
--   <leader>T   discuss: append the change + optional note to .git/review-notes.md
--   <leader>hr  reject: reset the change
--   -           stage/unstage whole file in the file panel
local function toggle_review()
  if require('diffview.lib').get_current_view() then
    vim.cmd 'DiffviewClose'
  else
    vim.cmd 'DiffviewOpen'
  end
end

vim.keymap.set('n', '<leader>gd', toggle_review, { desc = '[G]it [D]iff review (toggle)' })
vim.keymap.set('n', '<leader>gD', '<cmd>DiffviewOpen HEAD~1<cr>', { desc = '[G]it [D]iff against previous commit' })
vim.keymap.set('n', '<leader>gh', '<cmd>DiffviewFileHistory %<cr>', { desc = '[G]it file [H]istory' })
vim.keymap.set('n', '<leader>gH', '<cmd>DiffviewFileHistory<cr>', { desc = '[G]it repo [H]istory' })
vim.keymap.set('n', '<leader>gr', '<cmd>DiffviewRefresh<cr>', { desc = '[G]it diff [R]efresh' })
vim.keymap.set('n', '<leader>gn', function() vim.cmd.split(notes_path()) end, { desc = '[G]it review [N]otes' })
vim.keymap.set('n', '<leader>gN', clear_notes, { desc = '[G]it review [N]otes clear' })

-- Reload buffers when files change on disk (edits made outside nvim)
vim.o.autoread = true
vim.api.nvim_create_autocmd({ 'FocusGained', 'BufEnter', 'CursorHold', 'TermLeave' }, {
  group = vim.api.nvim_create_augroup('custom-autoread', { clear = true }),
  callback = function()
    if vim.fn.getcmdwintype() == '' then vim.cmd 'checktime' end
  end,
})
