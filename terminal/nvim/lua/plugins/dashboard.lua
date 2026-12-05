-- Brand reveal: the symbol goes from the background to `primary` in ~0.5 s.
-- Respects vim.g.azog_reduced_motion and is cancelled when leaving the dashboard.
local function fade_header()
  local ok, palette = pcall(require, "config.isla_palette")
  if not ok then return end
  local colors = palette.colors()
  local function rgb(hex)
    return tonumber(hex:sub(2, 3), 16), tonumber(hex:sub(4, 5), 16), tonumber(hex:sub(6, 7), 16)
  end
  local function mix(a, b, t)
    local ar, ag, ab = rgb(a)
    local br, bg, bb = rgb(b)
    return string.format("#%02x%02x%02x", ar + (br - ar) * t, ag + (bg - ag) * t, ab + (bb - ab) * t)
  end
  local function set(color)
    vim.api.nvim_set_hl(0, "SnacksDashboardHeader", { fg = color })
  end
  if vim.g.azog_reduced_motion then return set(colors.primary) end
  local steps, step = 14, 0
  local timer = assert(vim.uv.new_timer())
  local function stop()
    if not timer:is_closing() then timer:stop() timer:close() end
  end
  set(colors.background)
  timer:start(60, 36, vim.schedule_wrap(function()
    step = step + 1
    local t = 1 - (1 - step / steps) ^ 3 -- cubic ease-out
    set(mix(colors.background, colors.primary, t))
    if step >= steps then stop() end
  end))
  vim.api.nvim_create_autocmd("BufLeave", { buffer = 0, once = true, callback = stop })
end

-- On Kitty the symbol is drawn as a real image (Kitty graphics protocol, placed
-- under the text); otherwise, or with vim.g.azog_text_logo = true, the block
-- symbol of the fallback below is used.
local IMG_COLS, IMG_ROWS, IMG_ID = 24, 10, 4282960

local function use_image()
  return vim.env.KITTY_WINDOW_ID ~= nil and vim.env.SSH_CONNECTION == nil
    and not vim.g.azog_text_logo and vim.fn.executable("magick") == 1
    and vim.api.nvim_ui_send ~= nil
end

local function mark_png()
  local palette = require("config.isla_palette").colors()
  local cache = (vim.env.XDG_CACHE_HOME or (vim.env.HOME .. "/.cache")) .. "/azog"
  local png = cache .. "/nvim-mark-" .. palette.primary:sub(2) .. ".png"
  if vim.uv.fs_stat(png) then return png end
  -- The checkout that installed Azog: ~/.config/quickshell/azog links to <repo>/bar.
  local config = vim.env.XDG_CONFIG_HOME or (vim.env.HOME .. "/.config")
  local root = vim.env.AZOG_ROOT or vim.fn.fnamemodify(vim.fn.resolve(config .. "/quickshell/azog"), ":h")
  local svg = root .. "/assets/brand/logo/azog-mark-white.svg"
  if not vim.uv.fs_stat(svg) then return end
  vim.fn.mkdir(cache, "p")
  local done = vim.system({
    "magick", "-background", "none", "-density", "600", svg, "-trim", "+repage",
    "-fill", palette.primary, "-colorize", "100", "-resize", "400x400", png,
  }):wait()
  return done.code == 0 and png or nil
end

local function clear_mark()
  if vim.api.nvim_ui_send then vim.api.nvim_ui_send(string.format("\27_Ga=d,d=i,i=%d,q=2\27\\", IMG_ID)) end
end

local function show_mark(buf)
  local png = mark_png()
  local win = vim.fn.bufwinid(buf)
  if not png or win == -1 then return end
  local pos = vim.fn.screenpos(win, 1, 1)
  if pos.row == 0 then return end
  local col = pos.col + math.max(0, math.floor((vim.api.nvim_win_get_width(win) - IMG_COLS) / 2))
  -- Very negative z: under the text and under the backgrounds of floats (pickers, notices).
  vim.api.nvim_ui_send(string.format(
    "\0277\27[%d;%dH\27_Ga=T,f=100,t=f,i=%d,c=%d,r=%d,C=1,z=-1073741825,q=2;%s\27\\\0278",
    pos.row, col, IMG_ID, IMG_COLS, IMG_ROWS, vim.base64.encode(png)))
end

local function attach_mark(buf)
  local group = vim.api.nvim_create_augroup("AzogDashboardMark", { clear = true })
  local function refresh()
    -- Delayed: on startup the UI hasn't connected yet and would drop the image.
    vim.defer_fn(function()
      if vim.api.nvim_buf_is_valid(buf) then show_mark(buf) end
    end, 120)
  end
  refresh()
  vim.api.nvim_create_autocmd({ "VimResized", "WinResized", "FocusGained", "ColorScheme" },
    { group = group, callback = refresh })
  vim.api.nvim_create_autocmd({ "BufHidden", "BufWipeout", "VimLeavePre" },
    { group = group, buffer = buf, callback = function()
      clear_mark()
      vim.api.nvim_clear_autocmds({ group = group })
    end })
  vim.api.nvim_create_autocmd("VimLeavePre", { group = group, callback = clear_mark })
end

return {
  {
    "folke/snacks.nvim",
    opts = function(_, opts)
      opts.dashboard = opts.dashboard or {}
      opts.dashboard.preset = opts.dashboard.preset or {}

      local text_header = [[
                            ▃▅▆████▇▅▃
                          ▗████████████▖
           ▁▂▂▃▃▃▃▃▂▂▁▂▂▄▆██████████████
      ▁▃▅▆█████████████████████████████▌
    ▃▆███████████████████████████████▀▔
  ▃████████████████████████████████▀
 ▟███████████████████████████████▛
▐████████████████████████████████▉
█████████████████████████████████
████████████████████████████████▏
▝███████████████████████████████▘
 ▝█████████████████████████████▘
   ▀█████████████████████████▀
     ▀▜███████████████████▛▀
        ▔▀▀▀█████████▀▀▀▔
]]
      opts.dashboard.preset.header = use_image()
          and string.rep(string.rep(" ", IMG_COLS) .. "\n", IMG_ROWS):sub(1, -2)
        or text_header

      opts.dashboard.preset.keys = {
        { icon = " ", key = "f", desc = "Buscar archivo", action = ":lua Snacks.picker.files()" },
        { icon = " ", key = "n", desc = "Nuevo archivo", action = ":ene | startinsert" },
        { icon = " ", key = "r", desc = "Archivos recientes", action = ":lua Snacks.picker.recent()" },
        { icon = " ", key = "g", desc = "Buscar texto", action = ":lua Snacks.picker.grep()" },
        {
          icon = " ",
          key = "c",
          desc = "Configuración",
          action = ":lua Snacks.picker.files({ cwd = vim.fn.stdpath('config') })",
        },
        { icon = "󰒲 ", key = "l", desc = "Lazy", action = ":Lazy" },
        { icon = " ", key = "x", desc = "Lazy Extras", action = ":LazyExtras" },
        { icon = " ", key = "q", desc = "Salir", action = ":qa" },
      }

      opts.dashboard.formats = opts.dashboard.formats or {}

      -- Makes the action text look a bit cleaner
      opts.dashboard.formats.key = function(item)
        return { { "[", hl = "Comment" }, { item.key, hl = "Special" }, { "]", hl = "Comment" } }
      end

      opts.dashboard.formats.icon = function(item)
        return { { item.icon, hl = "Type" } }
      end

      opts.dashboard.formats.desc = function(item)
        return { { item.desc, hl = "Function" } }
      end

      vim.api.nvim_create_autocmd("User", {
        pattern = "SnacksDashboardOpened",
        group = vim.api.nvim_create_augroup("AzogDashboardFade", { clear = true }),
        callback = function(ev)
          if use_image() then attach_mark(ev.buf) else fade_header() end
        end,
      })

      opts.dashboard.sections = {
        { section = "header", padding = 2 },
        { section = "keys", gap = 1, padding = 1 },
        { section = "recent_files", title = "Recientes", limit = 3, padding = 1 },
        { section = "startup", padding = 1 },
      }
    end,
  },
}
