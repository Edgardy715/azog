-- Popup windows (dialogs, file choosers, confirmations, password prompts) open
-- floating, small and centred over the window that asked for them.
-- On by default; Settings > Hyprland turns it off by creating this marker file.

local config = os.getenv("XDG_CONFIG_HOME") or (os.getenv("HOME") .. "/.config")
local off = io.open(config .. "/azog/no-floating-popups")
if off then off:close() return end

local function dialog(name, match, effects)
    effects.name = "azog-dialog-" .. name
    effects.match = match
    effects.float = true
    -- GTK's portal picker asks for more than a small screen has; cap every popup.
    effects.max_size = { "monitor_w*0.6", "monitor_h*0.7" }
    effects.tag = "+azog-dialog"
    effects.animation = "popin 80%"
    hl.window_rule(effects)
end

local file_size = { "monitor_w*0.45", "monitor_h*0.6" }

dialog("modal", { modal = true }, {})
dialog("portal", { class = "^(xdg-desktop-portal-gtk|org\\.freedesktop\\.impl\\.portal\\.desktop\\.kde|hyprland-share-picker)$" }, {})
dialog("files", { title = "^(Azog · File chooser|(Open|Save|Select|Choose) (File|Files|Folder|Directory)(…|\\.\\.\\.)?|Open|Save As(…|\\.\\.\\.)?|Abrir( archivos?| carpeta)?|Guardar( como| archivo)?(…|\\.\\.\\.)?|Seleccionar (archivos?|carpeta))$" },
    { size = file_size })
dialog("auth", { class = "^(pinentry-.*|polkit-gnome-authentication-agent-1|org\\.kde\\.polkit-kde-authentication-agent-1|(org\\.hyprland\\.)?hyprpolkitagent|lxqt-policykit-agent)$" },
    { stay_focused = true })

local function is_dialog(window)
    for _, tag in pairs(window.tags or {}) do
        if tag:match("^azog%-dialog%*?$") then return true end
    end
    return false
end

-- Hyprland centres on the monitor when a dialog has no parent (portals), and keeps the
-- old corner when a rule resizes it. Move it over the last focused window instead.
local function centre_over_requester(window)
    local owner
    for _, other in ipairs(hl.get_windows()) do
        if other.address ~= window.address and other.mapped and not other.hidden
            and other.workspace and window.workspace and other.workspace.id == window.workspace.id
            and (not owner or other.focus_history_id < owner.focus_history_id) then
            owner = other
        end
    end
    local monitor = window.monitor
    if not owner or not monitor then return end
    local function place(axis, key, length)
        local start = monitor[key]
        local span = monitor[length] / monitor.scale
        local wanted = owner.at[axis] + (owner.size[axis] - window.size[axis]) / 2
        return math.floor(math.max(start, math.min(wanted, start + span - window.size[axis])))
    end
    hl.dispatch(hl.dsp.window.move({ x = place("x", "x", "width"), y = place("y", "y", "height"), window = window }))
end

hl.on("window.open", function(window)
    if window and window.floating and is_dialog(window) then centre_over_requester(window) end
end)
