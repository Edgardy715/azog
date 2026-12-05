-- Azog session integration for Hyprland 0.55+ (Lua config).
-- Installed as $XDG_CONFIG_HOME/hypr/azog.lua. Enable it with one line in
-- hyprland.lua:  pcall(require, "azog")
-- Copy this file instead of editing the link if you want different keys.

local home = os.getenv("HOME")
local cache = os.getenv("XDG_CACHE_HOME") or (home .. "/.cache")
local config = os.getenv("XDG_CONFIG_HOME") or (home .. "/.config")
local function bin(name) return '"' .. home .. "/.local/bin/" .. name .. '"' end

-- Saved display overrides and the internal-panel fallback share the UI transport.
local function restore_monitors(focus)
    hl.exec_cmd('python3 "' .. config .. '/quickshell/azog/scripts/display-settings.py" restore' .. (focus == true and ' --focus' or ''))
end
-- Declare the saved displays while the config loads. With only the generic rule, every
-- reload moved or re-enabled an output and the restore above put it back: a visible jump.
local function declare_monitors()
    local saved, live, external = {}, {}, false
    local file = io.open(os.getenv("AZOG_MONITORS_CONFIG") or (config .. "/azog/monitors.json"), "r")
    if file then
        local block = file:read("*a"):match('"monitors":%s*(%b{})') or ""
        file:close()
        for name, body in block:sub(2, -2):gmatch('"([^"]+)":%s*(%b{})') do saved[name] = body end
    end
    local function internal(name) return name:match("^eDP") ~= nil end
    for _, monitor in ipairs(hl.get_monitors()) do
        live[monitor.name] = true
        if not internal(monitor.name) and monitor.name ~= "FALLBACK" then external = true end
    end
    -- The restore turns an unsaved built-in panel off while another display is active.
    local entries = io.popen("ls -1 /sys/class/drm 2>/dev/null")
    if entries then
        for entry in entries:lines() do
            local name = entry:match("^card%d+%-(.+)$")
            if name and internal(name) and not saved[name] then saved[name] = "" end
        end
        entries:close()
    end
    for name, body in pairs(saved) do
        local function number(key) return tonumber(body:match('"' .. key .. '":%s*(%-?[%d%.]+)')) end
        local disabled = body:match('"disabled":%s*(%a+)')
        local off = disabled == "true" or disabled == nil and internal(name)
        local mirror = body:match('"mirror":%s*"([^"]+)"')
        local x, y = number("x"), number("y")
        if off and not live[name] and external and not mirror then
            hl.monitor({ output = name, disabled = true })
        elseif body ~= "" and disabled ~= "true" then
            hl.monitor({ output = name, disabled = disabled and false or nil, mirror = mirror,
                mode = body:match('"mode":%s*"([^"]+)"'), scale = number("scale"),
                transform = number("transform"), vrr = number("vrr"),
                position = x and y and string.format("%dx%d", x, y) or nil })
        end
    end
end
declare_monitors()
hl.on("hyprland.start", function() restore_monitors(true) end)
hl.on("config.reloaded", restore_monitors)
hl.on("monitor.added", restore_monitors)
hl.on("monitor.removed", restore_monitors)

-- Show the wallpaper whose palette Azog is using, once the awww daemon answers, and on a
-- monitor that has its own wallpaper, that one.
local restore_wallpaper = 'wp=$(readlink -f "' .. cache .. '/matugen/current-wallpaper") && [ -f "$wp" ] && '
    .. 'for i in 1 2 3 4 5 6 7 8 9 10; do awww query >/dev/null 2>&1 && break; sleep 0.5; done && '
    .. '{ python3 "' .. config .. '/matugen/generate.py" --restore || awww img "$wp" --transition-type none; }'

hl.on("hyprland.start", function()
    hl.exec_cmd(bin("azog"))
    hl.exec_cmd("awww-daemon")
    hl.exec_cmd(restore_wallpaper)
    -- Clipboard history read by the Azog clipboard surface.
    hl.exec_cmd("wl-paste --type text --watch cliphist store")
    hl.exec_cmd("wl-paste --type image --watch cliphist store")
    -- Idle lock and lock-before-sleep, when a hypridle.conf exists and none is running yet.
    -- (`test`, not `[`: a leading bracket is read by exec_cmd as window rules.)
    hl.exec_cmd('test -f "' .. config .. '/hypr/hypridle.conf" && ! pgrep -u "$(id -u)" -x hypridle >/dev/null && exec hypridle')
end)

-- A monitor connected later starts black. awww registers it a moment after
-- Hyprland, so wait until it knows every monitor, then set the same wallpaper.
hl.on("monitor.added", function()
    hl.exec_cmd('n=$(hyprctl monitors -j | jq length); for i in $(seq 40); do '
        .. '[ "$(awww query 2>/dev/null | wc -l)" -ge "$n" ] && break; sleep 0.25; done; ' .. restore_wallpaper)
end)

-- Cinnabar: window borders follow the wallpaper palette. Matugen runs
-- `hyprctl reload` after each wallpaper change, which re-reads these colors.
local function palette(name, fallback)
    local file = io.open(cache .. "/matugen/outputs/colors-hyprland.conf", "r")
    if not file then return fallback end
    local value = fallback
    for line in file:lines() do
        local key, hex = line:match("^%$([%w_]+)%s*=%s*rgb%((%x%x%x%x%x%x)%)")
        if key == name then value = "rgba(" .. hex .. "ff)" break end
    end
    file:close()
    return value
end
-- Never show Hyprland's own wallpaper or logo: before awww paints (login, a display
-- turned back on) the screen is the palette surface colour.
hl.config({ misc = {
    disable_hyprland_logo = true,
    force_default_wallpaper = 0,
    background_color = palette("isla_surface", "rgba(111111ff)"),
} })
hl.config({ general = { col = {
    active_border = { colors = { palette("isla_primary", "rgba(91b0bbff)"), palette("isla_secondary", "rgba(cd715dff)") }, angle = 45 },
    inactive_border = palette("isla_outline", "rgba(3a464dff)"),
} } })

-- Popups float over the window that asked for them.
pcall(require, "azog-dialogs")

-- Frosted glass under the Bead surfaces.
hl.layer_rule({ match = { namespace = "quickshell.azog" }, blur = true, ignore_alpha = 0.15 })

-- Surfaces open on the focused monitor (empty monitor argument).
local function bind_surface(surface, key, label)
    local args = surface == "settings" and "" or ' ""'
    hl.bind("SUPER + " .. key, hl.dsp.exec_cmd("qs -c azog ipc call azog " .. surface .. args),
        { description = "Azog: " .. label })
end

bind_surface("launcher", "S", "Launcher")
bind_surface("wallpaper", "W", "Wallpapers")
bind_surface("notifs", "N", "Notifications")
bind_surface("utils", "U", "Utilities")
bind_surface("connectivity", "C", "Connectivity")
bind_surface("mixer", "A", "Mixer")
bind_surface("settings", "I", "Settings")
bind_surface("shortcuts", "K", "Shortcuts")
bind_surface("clipboard", "V", "Clipboard")
bind_surface("session", "M", "Session")
hl.bind("SUPER + ALT + space", hl.dsp.exec_cmd('qs -c azog ipc call azog menu ""'),
    { description = "Azog: System menu" })

hl.bind("SUPER + L", hl.dsp.exec_cmd(bin("azog-lock")), { description = "Azog: Lock" })
hl.bind("SUPER + E", hl.dsp.exec_cmd(bin("azog-files")), { description = "Azog: Files" })

local switcher = "azog_switcher"
local function switcher_event(action)
    hl.dispatch(hl.dsp.event("azog-switcher:" .. action))
end

local watchdog
local function finish_switcher(action)
    if hl.get_current_submap() ~= switcher then return end
    -- Socket2 preserves the order even if Quickshell is still querying the windows.
    pcall(switcher_event, action)
    hl.dispatch(hl.dsp.submap("reset"))
    if watchdog then watchdog:set_enabled(false) end
end

local function send_switcher(action)
    if not pcall(switcher_event, action) then finish_switcher("cancel") end
end

hl.on("config.reloaded", function() finish_switcher("cancel") end)

hl.bind("ALT + Tab", function()
    if watchdog then
        watchdog:set_enabled(false)
        watchdog:set_enabled(true)
    else
        watchdog = hl.timer(function() finish_switcher("cancel") end, { timeout = 8000, type = "oneshot" })
    end
    hl.dispatch(hl.dsp.submap(switcher))
    if hl.get_current_submap() ~= switcher then return end
    send_switcher("begin")
end, { description = "Azog: Window switcher" })

hl.define_submap(switcher, function()
    for _, mods in ipairs({ "", "ALT + " }) do
        hl.bind(mods .. "Tab", function() send_switcher("next") end)
        hl.bind(mods .. "SHIFT + Tab", function() send_switcher("previous") end)
    end
    hl.bind("Escape", function() finish_switcher("cancel") end, { ignore_mods = true })
    -- Releasing Alt confirms: release bind with the modifier itself (like bindrt in
    -- hyprswitch); transparent so the release still reaches the window.
    for _, key in ipairs({ "Alt_L", "Alt_R" }) do
        hl.bind("ALT + " .. key, function() finish_switcher("commit") end, { release = true, transparent = true })
        hl.bind(key, function() finish_switcher("commit") end, { release = true, transparent = true })
    end
end)

