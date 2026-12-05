return {
  {
    "akinsho/toggleterm.nvim",
    version = "*",
    keys = { "<C-t>" },
    opts = {
      size = 15,
      open_mapping = [[<C-t>]], -- Ctrl+t opens/closes the terminal
      direction = "horizontal", -- appears below the code
      shade_terminals = false, -- no shade, respects your transparency
      persist_size = true, -- remembers the size between uses
      close_on_exit = true, -- closes by itself when the process ends
    },
  },
}
