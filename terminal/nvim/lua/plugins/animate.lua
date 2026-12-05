-- Movimiento corto; vim.g.azog_reduced_motion = true lo desactiva (cursor: lo anima Kitty).
return {
  {
    "nvim-mini/mini.animate",
    event = "VeryLazy",
    config = function()
      local animate = require("mini.animate")
      local calm = vim.g.azog_reduced_motion
      local function timing(ms)
        return animate.gen_timing.cubic({ duration = ms, unit = "total" })
      end
      animate.setup({
        cursor = { enable = false },
        scroll = { enable = not calm, timing = timing(110) },
        resize = { enable = not calm, timing = timing(90) },
        open = { enable = not calm, timing = timing(70) },
        close = { enable = not calm, timing = timing(70) },
      })
    end,
  },
}
