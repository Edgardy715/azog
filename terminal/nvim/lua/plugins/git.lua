return {
  -- gitsigns: change indicators in the gutter
  {
    "lewis6991/gitsigns.nvim",
    opts = {
      signs = {
        add = { text = "▎" },
        change = { text = "▎" },
        delete = { text = "" },
        topdelete = { text = "" },
        changedelete = { text = "▎" },
        untracked = { text = "▎" },
      },
      -- Shows the blame of the current line while you type
      current_line_blame = true,
      current_line_blame_opts = {
        delay = 500, -- appears after 500ms of not moving the cursor
      },
    },
  },

  -- lazygit: full visual git client
  {
    "kdheepak/lazygit.nvim",
    keys = {
      { "<leader>gg", "<cmd>LazyGit<cr>", desc = "LazyGit" },
    },
    dependencies = {
      "nvim-lua/plenary.nvim",
    },
  },
}
