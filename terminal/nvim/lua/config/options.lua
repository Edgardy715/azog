-- Options are automatically loaded before lazy.nvim startup
-- Default options that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/options.lua
-- Add any additional options here

-- ══════════════════════════════════════════════
--  LINE NUMBERS
-- ══════════════════════════════════════════════
vim.opt.number = true -- shows the current line number
vim.opt.relativenumber = true -- lines above/below show the distance

-- ══════════════════════════════════════════════
--  INDENTATION
-- ══════════════════════════════════════════════
vim.opt.tabstop = 2 -- one tab equals 2 spaces visually
vim.opt.shiftwidth = 2 -- when indenting with >> or <<, moves 2 spaces
vim.opt.expandtab = true -- converts tabs to spaces as you type
vim.opt.smartindent = true -- indents automatically when opening braces/blocks

-- ══════════════════════════════════════════════
--  SCROLL AND CURSOR
-- ══════════════════════════════════════════════
vim.opt.scrolloff = 8 -- keeps 8 lines of context above/below the cursor
vim.opt.sidescrolloff = 8 -- same but horizontal
vim.opt.cursorline = true -- highlights the line the cursor is on

-- ══════════════════════════════════════════════
--  SEARCH
-- ══════════════════════════════════════════════
vim.opt.ignorecase = true -- search without distinguishing case
vim.opt.smartcase = true -- but if you type an uppercase letter, it respects case

-- ══════════════════════════════════════════════
--  CLIPBOARD
-- ══════════════════════════════════════════════
vim.opt.clipboard = "unnamedplus" -- shares the clipboard with the system (Wayland/X11)

-- ══════════════════════════════════════════════
--  VISUAL
-- ══════════════════════════════════════════════
vim.opt.colorcolumn = "" -- guide line at column 100
vim.opt.signcolumn = "yes" -- always shows the sign column (errors, git, etc)
vim.opt.termguicolors = true -- 24-bit colors in the terminal
vim.opt.wrap = false -- doesn't visually wrap long lines

-- ══════════════════════════════════════════════
--  SPLITS
-- ══════════════════════════════════════════════
vim.opt.splitright = true -- new vertical splits open to the right
vim.opt.splitbelow = true -- new horizontal splits open below

-- ══════════════════════════════════════════════
--  FILES
-- ══════════════════════════════════════════════
vim.opt.undofile = true -- keeps undo history even if you close nvim
vim.opt.swapfile = false -- doesn't create .swp files

-- ══════════════════════════════════════════════
--  NETWORK FILE DETECTION (CISCO / FORTINET)
-- ══════════════════════════════════════════════
vim.filetype.add({
  extension = {
    ios = "cisco",
    fgt = "fortios",
  },
  pattern = {
    [".*fgt.*%.conf"] = "fortios",
    [".*forti.*%.conf"] = "fortios",
    [".*running%-config"] = "cisco",
  },
})
