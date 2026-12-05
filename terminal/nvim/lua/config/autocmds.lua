-- Autocmds are automatically loaded on the VeryLazy event
-- Default autocmds that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/autocmds.lua
--
-- Add any additional autocmds here
-- with `vim.api.nvim_create_autocmd`
--
-- Or remove existing autocmds by their group name (which is prefixed with `lazyvim_` for the defaults)
-- e.g. vim.api.nvim_del_augroup_by_name("lazyvim_wrap_spell")

-- ─────────────────────────────────────────────────────────────
-- Reads semantic roles from the canonical Matugen palette.
-- ─────────────────────────────────────────────────────────────
local function get_isla_colors()
  return require("config.isla_palette").colors()
end

-- ─────────────────────────────────────────────────────────────
-- CUSTOM GENERAL HIGHLIGHTS
-- Readable neutral text + keywords/types/strings with Matugen roles
-- ─────────────────────────────────────────────────────────────
local function apply_isla_highlights()
  local colors = get_isla_colors()

  vim.api.nvim_set_hl(0, "Normal", { fg = colors.on_surface })
  vim.api.nvim_set_hl(0, "@variable", { fg = colors.on_surface })
  vim.api.nvim_set_hl(0, "@variable.builtin", { fg = colors.on_surface_variant })
  vim.api.nvim_set_hl(0, "Identifier", { fg = colors.on_surface })

  vim.api.nvim_set_hl(0, "@function", { fg = colors.primary, bold = true })
  vim.api.nvim_set_hl(0, "@function.call", { fg = colors.primary })
  vim.api.nvim_set_hl(0, "@method", { fg = colors.primary, bold = true })
  vim.api.nvim_set_hl(0, "@method.call", { fg = colors.primary })

  vim.api.nvim_set_hl(0, "Comment", { fg = colors.on_surface_variant, italic = true })
  vim.api.nvim_set_hl(0, "@comment", { fg = colors.on_surface_variant, italic = true })

  vim.api.nvim_set_hl(0, "Keyword", { fg = colors.primary, bold = true })
  vim.api.nvim_set_hl(0, "@keyword", { fg = colors.primary, bold = true })
  vim.api.nvim_set_hl(0, "@keyword.function", { fg = colors.secondary, bold = true })
  vim.api.nvim_set_hl(0, "@keyword.return", { fg = colors.primary, bold = true })

  vim.api.nvim_set_hl(0, "String", { fg = colors.secondary })
  vim.api.nvim_set_hl(0, "@string", { fg = colors.secondary })

  vim.api.nvim_set_hl(0, "Number", { fg = colors.tertiary })
  vim.api.nvim_set_hl(0, "@number", { fg = colors.tertiary })
  vim.api.nvim_set_hl(0, "@float", { fg = colors.tertiary })

  vim.api.nvim_set_hl(0, "Type", { fg = colors.tertiary })
  vim.api.nvim_set_hl(0, "@type", { fg = colors.tertiary })
  vim.api.nvim_set_hl(0, "@type.builtin", { fg = colors.primary })

  vim.api.nvim_set_hl(0, "Constant", { fg = colors.secondary })
  vim.api.nvim_set_hl(0, "@constant", { fg = colors.secondary })
  vim.api.nvim_set_hl(0, "@constant.builtin", { fg = colors.tertiary })

  vim.api.nvim_set_hl(0, "@operator", { fg = colors.on_surface_variant })
  vim.api.nvim_set_hl(0, "@punctuation", { fg = colors.outline })
end

-- ─────────────────────────────────────────────────────────────
-- HIGHLIGHTS FOR SNACKS DASHBOARD
-- More visual hierarchy:
--   - header more subdued
--   - clearer actions
--   - more discreet footer
-- ─────────────────────────────────────────────────────────────
local function apply_dashboard_highlights()
  local colors = get_isla_colors()

  local accent = colors.primary
  local accent2 = colors.secondary
  local accent3 = colors.primary
  local fg = colors.on_surface
  local muted = colors.on_surface_variant
  local faint = colors.outline

  vim.api.nvim_set_hl(0, "SnacksDashboardHeader", { fg = muted, bold = false })
  vim.api.nvim_set_hl(0, "SnacksDashboardKey", { fg = accent3, bold = true })
  vim.api.nvim_set_hl(0, "SnacksDashboardDesc", { fg = fg })
  vim.api.nvim_set_hl(0, "SnacksDashboardIcon", { fg = accent2 })
  vim.api.nvim_set_hl(0, "SnacksDashboardSpecial", { fg = accent, bold = true })
  vim.api.nvim_set_hl(0, "SnacksDashboardFooter", { fg = faint, italic = true })
  vim.api.nvim_set_hl(0, "SnacksDashboardDir", { fg = faint })
  vim.api.nvim_set_hl(0, "SnacksDashboardFile", { fg = fg })
end

-- ─────────────────────────────────────────────────────────────
-- HIGHLIGHTS FOR NVIM-NOTIFY
-- Reapplies notify colors derived from Matugen
-- ─────────────────────────────────────────────────────────────
local function apply_notify_highlights()
  local colors = get_isla_colors()

  local bg = colors.surface_variant
  local fg = colors.on_surface
  local info = colors.primary
  local warn = colors.tertiary
  local err = colors.error
  local ok = colors.secondary

  vim.api.nvim_set_hl(0, "NotifyBackground", { bg = "NONE" })

  vim.api.nvim_set_hl(0, "NotifyINFOBorder", { fg = info, bg = "NONE" })
  vim.api.nvim_set_hl(0, "NotifyWARNBorder", { fg = warn, bg = "NONE" })
  vim.api.nvim_set_hl(0, "NotifyERRORBorder", { fg = err, bg = "NONE" })
  vim.api.nvim_set_hl(0, "NotifyDEBUGBorder", { fg = ok, bg = "NONE" })
  vim.api.nvim_set_hl(0, "NotifyTRACEBorder", { fg = ok, bg = "NONE" })

  vim.api.nvim_set_hl(0, "NotifyINFOIcon", { fg = info, bg = "NONE" })
  vim.api.nvim_set_hl(0, "NotifyWARNIcon", { fg = warn, bg = "NONE" })
  vim.api.nvim_set_hl(0, "NotifyERRORIcon", { fg = err, bg = "NONE" })
  vim.api.nvim_set_hl(0, "NotifyDEBUGIcon", { fg = ok, bg = "NONE" })
  vim.api.nvim_set_hl(0, "NotifyTRACEIcon", { fg = ok, bg = "NONE" })

  vim.api.nvim_set_hl(0, "NotifyINFOTitle", { fg = info, bg = "NONE", bold = true })
  vim.api.nvim_set_hl(0, "NotifyWARNTitle", { fg = warn, bg = "NONE", bold = true })
  vim.api.nvim_set_hl(0, "NotifyERRORTitle", { fg = err, bg = "NONE", bold = true })
  vim.api.nvim_set_hl(0, "NotifyDEBUGTitle", { fg = ok, bg = "NONE", bold = true })
  vim.api.nvim_set_hl(0, "NotifyTRACETitle", { fg = ok, bg = "NONE", bold = true })

  vim.api.nvim_set_hl(0, "NotifyINFOBody", { fg = fg, bg = bg })
  vim.api.nvim_set_hl(0, "NotifyWARNBody", { fg = fg, bg = bg })
  vim.api.nvim_set_hl(0, "NotifyERRORBody", { fg = fg, bg = bg })
  vim.api.nvim_set_hl(0, "NotifyDEBUGBody", { fg = fg, bg = bg })
  vim.api.nvim_set_hl(0, "NotifyTRACEBody", { fg = fg, bg = bg })
end

-- ─────────────────────────────────────────────────────────────
-- HIGHLIGHTS FOR SATELLITE (SCROLLBAR)
-- Reapplies scrollbar colors and its markers
-- ─────────────────────────────────────────────────────────────
local function apply_satellite_highlights()
  local colors = get_isla_colors()

  local bg = colors.surface_variant
  local accent = colors.primary
  local accent2 = colors.secondary
  local accent3 = colors.primary
  local fg = colors.on_surface

  vim.api.nvim_set_hl(0, "SatelliteBar", { fg = bg, bg = "NONE" })
  vim.api.nvim_set_hl(0, "SatelliteCursor", { fg = fg, bg = "NONE" })
  vim.api.nvim_set_hl(0, "SatelliteSearch", { fg = accent, bg = "NONE" })

  vim.api.nvim_set_hl(0, "SatelliteDiagnosticError", { fg = colors.error, bg = "NONE" })
  vim.api.nvim_set_hl(0, "SatelliteDiagnosticWarn", { fg = colors.tertiary, bg = "NONE" })
  vim.api.nvim_set_hl(0, "SatelliteDiagnosticInfo", { fg = accent3, bg = "NONE" })
  vim.api.nvim_set_hl(0, "SatelliteDiagnosticHint", { fg = accent2, bg = "NONE" })

  vim.api.nvim_set_hl(0, "SatelliteGitSignsAdd", { fg = accent2, bg = "NONE" })
  vim.api.nvim_set_hl(0, "SatelliteGitSignsChange", { fg = accent3, bg = "NONE" })
  vim.api.nvim_set_hl(0, "SatelliteGitSignsDelete", { fg = colors.error, bg = "NONE" })
end

-- ─────────────────────────────────────────────────────────────
-- REFRESH PLUGINS/UI THAT NEED ACTIVE REAPPLICATION
-- ─────────────────────────────────────────────────────────────
local function refresh_dynamic_ui()
  if _G.reload_lualine then
    _G.reload_lualine()
  end

  -- satellite.nvim can get out of sync after visual changes;
  -- its recommended command to resync is :SatelliteRefresh
  pcall(vim.cmd, "SatelliteRefresh")

  -- Redraws statusline/winbar
  vim.cmd("redrawstatus")
end

-- ─────────────────────────────────────────────────────────────
-- APPLY ALL CUSTOM HIGHLIGHTS
-- Central point of visual style
-- ─────────────────────────────────────────────────────────────
local function apply_all_custom_highlights()
  apply_isla_highlights()
  apply_dashboard_highlights()
  apply_notify_highlights()
  apply_satellite_highlights()
end

-- ─────────────────────────────────────────────────────────────
-- FULL VISUAL RELOAD FROM MATUGEN
-- Reapplies the local colorscheme and the plugin/UI highlights.
-- ─────────────────────────────────────────────────────────────
local function full_isla_reload()
  vim.cmd("colorscheme isla-matugen")
  apply_all_custom_highlights()
  refresh_dynamic_ui()
end

-- ─────────────────────────────────────────────────────────────
-- On colorscheme change:
-- reapplies all custom highlights and refreshes the UI.
-- We don't call full_isla_reload here to avoid loops, because
-- full_isla_reload runs :colorscheme and that would trigger this
-- same autocmd again.
-- ─────────────────────────────────────────────────────────────
vim.api.nvim_create_autocmd("ColorScheme", {
  callback = function()
    apply_all_custom_highlights()
    refresh_dynamic_ui()
  end,
})

-- ─────────────────────────────────────────────────────────────
-- On receiving SIGUSR1 from the wallpaper picker:
-- full Matugen reload + highlights + UI
-- Example:
--   pkill -USR1 nvim
-- ─────────────────────────────────────────────────────────────
vim.api.nvim_create_autocmd("Signal", {
  pattern = "SIGUSR1",
  callback = full_isla_reload,
})
