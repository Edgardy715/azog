-- Hyprland starter configuration written by `./install.sh --session` (Azog).
-- It is yours now: edit freely. Reference: https://wiki.hypr.land/
-- Azog's autostart, shortcuts and palette live in azog.lua, loaded at the end.

hl.monitor({ output = "", mode = "preferred", position = "auto", scale = "auto" })

hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_SIZE", "24")

hl.config({
    general = {
        gaps_in = 6,
        gaps_out = 14,
        border_size = 2,
        resize_on_border = true,
        layout = "dwindle",
    },
    decoration = {
        rounding = 14,
        rounding_power = 3,
        shadow = { enabled = true, range = 22, render_power = 3, color = 0x66000000 },
        blur = { enabled = true, size = 6, passes = 2, vibrancy = 0.17 },
    },
    animations = { enabled = true },
    dwindle = { preserve_split = true },
    -- No "what's new" / donation screens on a fresh install.
    ecosystem = { no_update_news = true, no_donation_nag = true },
    misc = { force_default_wallpaper = 0, disable_hyprland_logo = true, disable_splash_rendering = true },
    input = {
        kb_layout = "@KB_LAYOUT@",
        kb_variant = "@KB_VARIANT@",
        follow_mouse = 1,
        touchpad = { natural_scroll = true },
    },
})

hl.curve("easeOutQuint", { type = "bezier", points = { {0.23, 1}, {0.32, 1} } })
hl.curve("almostLinear", { type = "bezier", points = { {0.5, 0.5}, {0.75, 1} } })
hl.curve("easy", { type = "spring", mass = 1, stiffness = 238.1191, damping = 24.21279333 })
hl.animation({ leaf = "windows", enabled = true, speed = 4.79, spring = "easy" })
hl.animation({ leaf = "windowsIn", enabled = true, speed = 4.1, spring = "easy", style = "popin 87%" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 1.49, bezier = "almostLinear", style = "popin 87%" })
hl.animation({ leaf = "border", enabled = true, speed = 5.39, bezier = "easeOutQuint" })
hl.animation({ leaf = "fade", enabled = true, speed = 3.03, bezier = "almostLinear" })
hl.animation({ leaf = "layers", enabled = true, speed = 3.81, bezier = "easeOutQuint" })
hl.animation({ leaf = "workspaces", enabled = true, speed = 1.94, bezier = "almostLinear", style = "slide" })

hl.gesture({ fingers = 3, direction = "horizontal", action = "workspace" })

hl.window_rule({ name = "suppress-maximize-events", match = { class = ".*" }, suppress_event = "maximize" })

-- Windows. Azog's own shortcuts (Super+S launcher, Super+K all shortcuts, ...) are in azog.lua.
local mod = "SUPER"
local function bind(keys, dispatcher, description)
    hl.bind(mod .. " + " .. keys, dispatcher, { description = description })
end
bind("Return", hl.dsp.exec_cmd("kitty"), "Terminal")
bind("B", hl.dsp.exec_cmd("firefox"), "Web browser")
bind("Q", hl.dsp.window.close(), "Close window")
bind("F", hl.dsp.window.fullscreen({ mode = "fullscreen", action = "toggle" }), "Fullscreen")
bind("T", hl.dsp.window.float({ action = "toggle" }), "Float window")
bind("J", hl.dsp.layout("togglesplit"), "Toggle split")
bind("SHIFT + Escape", hl.dsp.exit(), "Leave Hyprland")
for _, direction in ipairs({ "left", "right", "up", "down" }) do
    bind(direction, hl.dsp.focus({ direction = direction }), "Focus " .. direction)
    bind("SHIFT + " .. direction, hl.dsp.window.swap({ direction = direction }), "Move window " .. direction)
end
for i = 1, 10 do
    local key = i % 10
    bind(tostring(key), hl.dsp.focus({ workspace = i }), "Workspace " .. i)
    bind("SHIFT + " .. key, hl.dsp.window.move({ workspace = i }), "Move to workspace " .. i)
end
hl.bind(mod .. " + mouse_down", hl.dsp.focus({ workspace = "e+1" }))
hl.bind(mod .. " + mouse_up", hl.dsp.focus({ workspace = "e-1" }))
hl.bind(mod .. " + mouse:272", hl.dsp.window.drag(), { mouse = true })
hl.bind(mod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true })

-- Hardware keys and screenshots.
local held = { locked = true, repeating = true }
hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd("wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+"), held)
hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"), held)
hl.bind("XF86AudioMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"), { locked = true })
hl.bind("XF86AudioMicMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"), { locked = true })
@BRIGHTNESS@hl.bind("XF86AudioNext", hl.dsp.exec_cmd("playerctl next"), { locked = true })
hl.bind("XF86AudioPrev", hl.dsp.exec_cmd("playerctl previous"), { locked = true })
hl.bind("XF86AudioPlay", hl.dsp.exec_cmd("playerctl play-pause"), { locked = true })
hl.bind("XF86AudioPause", hl.dsp.exec_cmd("playerctl play-pause"), { locked = true })
hl.bind("Print", hl.dsp.exec_cmd("qs -c azog ipc call azog screenshot region"), { description = "Screenshot region" })
hl.bind("SHIFT + Print", hl.dsp.exec_cmd("qs -c azog ipc call azog screenshot screen"), { description = "Screenshot screen" })

@LID@pcall(require, "azog")
