require 'utils'

vim.pack.add { { src = gh 'stevearc/oil.nvim' } }
vim.pack.add { { src = gh 'benomahony/oil-git.nvim' } }

local oil = require 'oil'

oil.setup {
  view_options = {
    show_hidden = true,

    sort = {
      { 'type', 'asc' },
      { 'name', 'desc' },
    },
  },
}

vim.keymap.set('n', '-', '<CMD>Oil<CR>', { desc = 'Open parent directory' })
vim.keymap.set('n', 'ß', '<CMD>Oil<CR>', { desc = 'Open parent directory' })
