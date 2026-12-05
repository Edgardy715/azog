.pragma library
.import "Settings.js" as Settings

// Solo se copian campos enumerados, aunque el esquema acepte otros.
const portable = {
    theme: ["mode"],
    appearance: ["barLayout", "workspaceStyle", "workspaceFlashStyle", "glassAlpha", "reduceTransparency",
        "materialDepth", "liquidSurfaces", "stateIntensity", "ambientFps", "mediaTimelineStyle",
        "lockMediaStyle", "mediaTransitions", "notificationDrop", "personality", "waterBody",
        "waterReactsToMusic", "bodyBreath", "bodyMessenger", "menuSelectionAnchor", "topGap", "appGap",
        "uiScale", "fontScale", "spacingScale", "radiusScale", "motionScale", "fontFamily",
        "fontMonoFamily", "fontDisplayFamily", "fontMediaFamily", "reduceMotion", "time12h",
        "clockSeconds"],
    gestures: ["enabled", "pullTarget"],
    motion: ["appLaunchFlight"],
    devices: ["enabled", "bluetooth", "power", "storage", "privacyDots"],
    regional: ["language"],
    files: ["view", "showHidden", "iconSize", "sortField", "sortReversed", "dirsFirst", "inspector"],
    companion: ["sleepAfterSeconds", "reactToCode", "reactToMusic", "reactAtNight", "followPointer",
        "mischief", "remember", "reactToSystem", "followFocus"],
    modules: ["workspaceRail", "systemStatus", "apps", "audio", "network", "battery", "userAvatar",
        "animateChanges"],
    activities: ["enabled", "longCommandSeconds", "fromNotifications"],
    updates: ["enabled", "notifications"],
}

const version = 1

function select(source, ignored) {
    const settings = {}
    for (const section of Object.keys(source)) {
        if (section === "wallpaper" || section === "version") continue
        if (!Object.prototype.hasOwnProperty.call(portable, section)) {
            ignored.push(section)
            continue
        }
        if (!Settings.isObject(source[section])) {
            settings[section] = source[section]
            continue
        }
        const values = {}
        for (const key of Object.keys(source[section])) {
            if (portable[section].includes(key)) values[key] = source[section][key]
            else ignored.push(section + "." + key)
        }
        settings[section] = values
    }
    return settings
}

function validWallpaper(path) {
    return typeof path === "string" && path.startsWith("/") && !path.includes("\u0000")
}

function exportBackup(effective, wallpaper, exportedAt) {
    const settings = select(effective, [])
    if (validWallpaper(wallpaper)) settings.wallpaper = { path: wallpaper }
    return { azogSettings: version, exportedAt: exportedAt, settings: settings }
}

function parse(text, context) {
    let document
    try { document = JSON.parse(text) }
    catch (error) { return { error: "json" } }
    if (!Settings.isObject(document)) return { error: "format" }
    if (document.azogSettings !== version) return { error: "version" }
    if (!Settings.isObject(document.settings)) return { error: "format" }

    const source = document.settings
    const ignored = Object.keys(document).filter(key => !["azogSettings", "exportedAt", "settings"].includes(key))
    const selected = select(source, ignored)
    const validation = Settings.validate(selected, context)
    if (source.version !== undefined && source.version !== Settings.version) return { error: "version" }
    if (!validation.ok) return { error: "settings", errors: validation.errors }

    let wallpaper
    if (source.wallpaper !== undefined) {
        if (!Settings.isObject(source.wallpaper)) return { error: "wallpaper" }
        for (const key of Object.keys(source.wallpaper))
            if (key !== "path") ignored.push("wallpaper." + key)
        wallpaper = source.wallpaper.path
        if (wallpaper !== undefined && !validWallpaper(wallpaper)) return { error: "wallpaper" }
    }
    return { selected: selected, effective: validation.effective, wallpaper: wallpaper, ignored: ignored }
}

function diff(backup, effective, wallpaper) {
    const patch = {}
    let count = 0
    for (const section of Object.keys(backup.selected)) {
        for (const key of Object.keys(backup.selected[section])) {
            const value = backup.effective[section][key]
            if (effective[section][key] === value) continue
            if (!patch[section]) patch[section] = {}
            patch[section][key] = value
            count++
        }
    }
    const path = backup.wallpaper === wallpaper ? undefined : backup.wallpaper
    return { patch: patch, wallpaper: path, count: count + (path === undefined ? 0 : 1) }
}
