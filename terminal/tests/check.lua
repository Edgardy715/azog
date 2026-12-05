local root = assert(os.getenv("AZOG_TERMINAL_ROOT"))
vim.env.KITTY_WINDOW_ID = nil -- el test comprueba el respaldo de texto
local spec = dofile(root .. "/nvim/lua/plugins/dashboard.lua")
local opts = {}
spec[1].opts(nil, opts)
local logo = assert(io.open(root .. "/fastfetch/azog.txt", "r"))
local art = logo:read("*a")
logo:close()
assert(opts.dashboard.preset.header == art, "dashboard must use the approved logo conversion")
assert(not opts.dashboard.preset.header:find("hat.txt", 1, true))
assert(#opts.dashboard.preset.keys == 8)
assert(opts.dashboard.sections[3].section == "recent_files")
local actions = {}
for _, key in ipairs(opts.dashboard.preset.keys) do
  assert(not actions[key.key], "duplicate dashboard shortcut")
  actions[key.key] = key.action
end
assert(actions.f:find("Snacks.picker.files", 1, true))
assert(actions.q == ":qa")
assert(loadfile(root .. "/nvim/lua/plugins/statusline.lua"))
print("Azog terminal: dashboard, shortcuts and Lua syntax PASS")
