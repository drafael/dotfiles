return {
  {
    'CoreyKaylor/diffbandit.nvim',
    cmd = { 'DiffBandit', 'DiffBanditLaunch' },
    keys = {
      {
        '<leader>gd',
        function()
          local panel, err = require('diffbandit').git_panel()
          if not panel then
            vim.notify(err, vim.log.levels.WARN)
          end
        end,
        desc = 'DiffBandit: open diff',
      },
      {
        '<leader>gh',
        function()
          local path = vim.api.nvim_buf_get_name(0)
          if path == '' or vim.bo.buftype ~= '' then
            vim.notify('Open a file to view its history', vim.log.levels.WARN)
            return
          end
          local log, err = require('diffbandit').git_log { pathspecs = { ':(literal)' .. path } }
          if not log then
            vim.notify(err, vim.log.levels.WARN)
          end
        end,
        desc = 'DiffBandit: file history',
      },
      { '<leader>gH', '<cmd>DiffBandit log<cr>', desc = 'DiffBandit: repo history' },
      {
        '<leader>gc',
        function()
          local diffview = package.loaded['diffview.lib']
          if diffview and diffview.get_current_view() then
            vim.cmd 'DiffviewClose'
          else
            vim.cmd 'DiffBandit close'
          end
        end,
        desc = 'Close Git diff',
      },
    },
    opts = {
      -- Keep Space available as the leader in diff and commit buffers.
      actions = { keys = { toggle_stage = 's' } },
      git = {
        panel = { view = 'tree', keys = { toggle_stage = 's', toggle_amend = 'A' } },
        -- Standalone logs use their own close action, not :DiffBandit close.
        log = { keys = { close = '<leader>gc' } },
      },
    },
  },

  -- Neogit still needs Diffview for conflict staging.
  {
    'sindrets/diffview.nvim',
    dependencies = { 'nvim-tree/nvim-web-devicons' },
    cmd = { 'DiffviewOpen', 'DiffviewFileHistory' },
    opts = {},
  },

  {
    'NeogitOrg/neogit',
    dependencies = {
      'CoreyKaylor/diffbandit.nvim',
      'sindrets/diffview.nvim',
      'nvim-telescope/telescope.nvim',
    },
    cmd = 'Neogit',
    keys = {
      { '<leader>gg', '<cmd>Neogit<cr>', desc = 'Neogit: open status' },
    },
    opts = {
      diff_viewer = 'diffbandit',
      integrations = {
        diffbandit = true,
        diffview = true,
        telescope = true,
      },
    },
  },
}
