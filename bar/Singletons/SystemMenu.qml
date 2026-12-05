pragma Singleton
import QtQuick
import Quickshell

/**
 * Azog · system menu. Grouped actions that the launcher shows when typing «>»:
 * first the groups (Style, Capture, Toggle, Tools, System, Session); once
 * one is chosen, its actions. Typing after «>» searches all of them. Without «>», the launcher
 * adds the matching actions after the apps, except the session ones that close or
 * power off, so a stray Enter never shuts the machine down.
 *
 * `azog menu` (Super+Alt+Space) opens the launcher directly on the menu.
 */
Singleton {
    id: root

    readonly property string prefix: ">"
    // Left by `azog menu`; the launcher picks it up when it opens.
    property string pendingQuery: ""
    readonly property string cli: Quickshell.shellDir + "/../fish/.local/bin/azog"

    function takePendingQuery(): string {
        const query = pendingQuery
        pendingQuery = ""
        return query
    }

    // Surfaces open through the same door as the shortcuts, once the launcher has closed.
    function azog(args, delay) {
        Quickshell.execDetached(["sh", "-c", "sleep " + (delay || 0.15) + "; exec \"$0\" \"$@\"", root.cli].concat(args))
    }

    readonly property var groups: [
        { key: "style", name: I18n.tr("Estilo"), comment: I18n.tr("Tema y fondo"), symbol: "palette" },
        { key: "capture", name: I18n.tr("Captura"), comment: I18n.tr("Capturas y grabación de pantalla"), symbol: "photo_camera" },
        { key: "toggle", name: I18n.tr("Alternar"), comment: I18n.tr("No molestar, mantener despierto, luz nocturna"), symbol: "tune" },
        { key: "tools", name: I18n.tr("Herramientas"), comment: I18n.tr("Portapapeles, archivos, rendimiento, atajos"), symbol: "apps" },
        { key: "system", name: I18n.tr("Sistema"), comment: I18n.tr("Ajustes, actualizaciones, recargar Azog"), symbol: "settings" },
        { key: "session", name: I18n.tr("Sesión"), comment: I18n.tr("Bloquear, suspender, reiniciar, apagar"), symbol: "power_settings_new" }
    ]

    function onOff(on) { return on ? I18n.tr("Activado") : I18n.tr("Desactivado") }

    // `keywords` also in English: searches work the same with the interface in any language.
    readonly property var actions: [
        { key: "theme-next", group: "style", symbol: "palette", name: I18n.tr("Siguiente tema"),
          comment: Themes.name(Themes.desired), keywords: "theme next color colores",
          run: () => Themes.choose(Themes.ids[(Themes.ids.indexOf(Themes.desired) + 1) % Themes.ids.length]) },
        { key: "theme-pick", group: "style", symbol: "brush", name: I18n.tr("Elegir tema"),
          comment: I18n.tr("Abre Apariencia"), keywords: "theme pick appearance apariencia",
          run: () => root.azog(["ipc", "azog", "page", "", "appearance"]) },
        { key: "wallpaper-next", group: "style", symbol: "skip_next", name: I18n.tr("Siguiente fondo"),
          comment: I18n.tr("Entre los que encajan con el tema"), keywords: "wallpaper background next",
          run: () => Wallpapers.step(1) },
        { key: "wallpaper-random", group: "style", symbol: "shuffle", name: I18n.tr("Fondo aleatorio"),
          comment: I18n.tr("Entre los que encajan con el tema"), keywords: "wallpaper background random shuffle",
          run: () => Wallpapers.random() },
        { key: "wallpaper-pick", group: "style", symbol: "wallpaper", name: I18n.tr("Elegir fondo"),
          comment: I18n.tr("Abre el selector de fondos"), keywords: "wallpaper background picker",
          run: () => root.azog(["wallpaper"]) },
        { key: "shot-region", group: "capture", symbol: "photo_camera", name: I18n.tr("Capturar región"),
          comment: I18n.tr("Elige un área de la pantalla"), keywords: "screenshot region area",
          run: () => root.azog(["screenshot", "region"], 0.4) },
        { key: "shot-screen", group: "capture", symbol: "photo_camera", name: I18n.tr("Capturar pantalla"),
          comment: I18n.tr("Toda la pantalla enfocada"), keywords: "screenshot screen monitor",
          run: () => root.azog(["screenshot", "screen"], 0.4) },
        { key: "record", group: "capture", symbol: "fiber_manual_record", name: I18n.tr("Grabar pantalla"),
          comment: I18n.tr("Abre la grabación"), keywords: "record video screencast",
          run: () => root.azog(["ipc", "azog", "recording", ""]) },
        { key: "dnd", group: "toggle", symbol: "notifications", name: I18n.tr("No molestar"),
          comment: onOff(Notifs.dnd), keywords: "do not disturb dnd notifications silencio",
          run: () => Notifs.toggleDnd() },
        { key: "keepawake", group: "toggle", symbol: "coffee", name: I18n.tr("Mantener despierto"),
          comment: onOff(KeepAwake.enabled), keywords: "keep awake caffeine idle",
          run: () => KeepAwake.toggle() },
        { key: "nightlight", group: "toggle", symbol: "dark_mode", name: I18n.tr("Luz nocturna"),
          comment: onOff(NightLight.enabled), keywords: "night light warm hyprsunset",
          available: NightLight.available, run: () => NightLight.toggle() },
        { key: "clipboard", group: "tools", symbol: "description", name: I18n.tr("Portapapeles"),
          comment: I18n.tr("Historial de lo copiado"), keywords: "clipboard history copy",
          run: () => root.azog(["clipboard"]) },
        { key: "files", group: "tools", symbol: "folder_open", name: I18n.tr("Archivos"),
          comment: I18n.tr("Explorador de archivos"), keywords: "files explorer folder",
          run: () => root.azog(["files"]) },
        { key: "perf", group: "tools", symbol: "speed", name: I18n.tr("Rendimiento"),
          comment: I18n.tr("Procesos, memoria y procesador"), keywords: "performance processes cpu memory task manager",
          run: () => root.azog(["perf"]) },
        { key: "shortcuts", group: "tools", symbol: "keyboard", name: I18n.tr("Atajos de teclado"),
          comment: I18n.tr("Todos los atajos"), keywords: "shortcuts keybindings keys",
          run: () => root.azog(["shortcuts"]) },
        { key: "connectivity", group: "tools", symbol: "wifi", name: I18n.tr("Conexiones"),
          comment: I18n.tr("Wi-Fi y Bluetooth"), keywords: "wifi bluetooth network",
          run: () => root.azog(["connectivity"]) },
        { key: "settings", group: "system", symbol: "settings", name: I18n.tr("Ajustes"),
          comment: I18n.tr("Ajustes de Azog"), keywords: "settings preferences configuration",
          run: () => root.azog(["settings"]) },
        { key: "updates", group: "system", symbol: "system_update", name: I18n.tr("Actualizaciones"),
          comment: I18n.tr("Sistema, AUR, Flatpak y Azog"), keywords: "update upgrade packages pacman",
          run: () => root.azog(["ipc", "updates", "open"]) },
        { key: "reload", group: "system", symbol: "refresh", name: I18n.tr("Recargar Azog"),
          comment: I18n.tr("Vuelve a cargar la shell"), keywords: "reload restart shell",
          run: () => root.azog(["reload"], 0.4) },
        { key: "lock", group: "session", symbol: "lock", name: I18n.tr("Bloquear"),
          comment: I18n.tr("Bloquea la sesión"), keywords: "lock screen",
          run: () => Session.lock() },
        { key: "suspend", group: "session", symbol: "hourglass_top", name: I18n.tr("Suspender"),
          comment: I18n.tr("Suspende el equipo"), keywords: "suspend sleep",
          run: () => Session.suspend() },
        { key: "logout", group: "session", symbol: "logout", name: I18n.tr("Cerrar sesión"),
          comment: I18n.tr("Sale de Hyprland"), keywords: "logout log out exit", drastic: true,
          run: () => Session.logout() },
        { key: "reboot", group: "session", symbol: "restart_alt", name: I18n.tr("Reiniciar"),
          comment: I18n.tr("Reinicia el equipo"), keywords: "reboot restart", drastic: true,
          run: () => Session.reboot() },
        { key: "shutdown", group: "session", symbol: "power_settings_new", name: I18n.tr("Apagar"),
          comment: I18n.tr("Apaga el equipo"), keywords: "shutdown power off", drastic: true,
          run: () => Session.shutdown() }
    ]

    function fold(text) {
        return String(text || "").toLowerCase().normalize("NFD").replace(/[̀-ͯ]/g, "").trim()
    }

    function groupName(key) {
        const group = groups.find(item => item.key === key)
        return group ? group.name : ""
    }

    // Rows shaped like what AppItem paints (name, comment, symbol) and a mark for the launcher.
    function row(action) {
        return { id: "azog:" + action.key, menuAction: action.key, name: action.name, symbol: action.symbol,
                 comment: groupName(action.group) + " · " + action.comment }
    }

    function matches(action, words) {
        const haystack = fold([action.name, action.comment, action.keywords, groupName(action.group)].join(" "))
        return words.every(word => haystack.indexOf(word) >= 0)
    }

    function usable() { return actions.filter(action => action.available !== false) }

    function isMenuQuery(query): bool { return String(query || "").replace(/^\s+/, "").startsWith(prefix) }

    // «>» alone: the groups. «>Style …»: that group, filtered by what follows. «>text»: searches everything.
    function search(query): var {
        const text = fold(String(query).replace(/^\s+/, "").slice(prefix.length))
        if (!text) return groups.map(group => ({ id: "azog-group:" + group.key, menuGroup: group.key,
                                                 name: group.name, comment: group.comment, symbol: group.symbol }))
        const group = groups.find(item => text === fold(item.name) || text.startsWith(fold(item.name) + " "))
        const rest = group ? text.slice(fold(group.name).length) : text
        const words = rest.split(/\s+/).filter(Boolean)
        return usable().filter(action => (!group || action.group === group.key) && matches(action, words)).map(row)
    }

    // Next to the apps: a few, by word prefix, and never the ones that close or power off.
    function suggestions(query): var {
        const words = fold(query).split(/\s+/).filter(Boolean)
        if (!words.length) return []
        return usable().filter(action => !action.drastic && words.every(word =>
            fold(action.name + " " + action.keywords).split(/\s+/).some(token => token.startsWith(word))))
            .slice(0, 4).map(row)
    }

    // Returns the new query if the row opens a group; "" if it ran an action.
    function activate(entry): string {
        if (entry.menuGroup) return prefix + groupName(entry.menuGroup) + " "
        const action = actions.find(item => item.key === entry.menuAction)
        if (action) action.run()
        return ""
    }
}
