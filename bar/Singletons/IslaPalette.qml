pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "Palette.js" as Palette

Singleton {
    id: root
    property var raw: ({})
    property var colors: Palette.fallback
    readonly property bool ready: true
    property bool loaded: false
    property string error: ""
    property string wallpaper: ""
    property string mode: "dark"
    readonly property color background: colors.surface
    readonly property color foreground: colors.on_surface
    readonly property color cursor: colors.on_surface
    readonly property color accent: colors.primary
    readonly property color accentSoft: colors.secondary
    readonly property color accentStrong: colors.primary
    readonly property color accentAlt: colors.tertiary
    readonly property color dim: colors.outline
    readonly property string themeMode: raw.theme || "dynamic"
    property var dynamicColors: Palette.fallback
    property string dynamicScheme: "dark"
    property bool publicationReady: false
    property string publishedTheme: "dynamic"
    property string _lastText: ""
    property var _colorPairs: []
    property var _endColors: ({})
    property real _progress: 0

    on_ProgressChanged: {
        if (_progress >= 1) {
            colors = _endColors
            return
        }
        const frame = {}
        for (const [role, start, end] of _colorPairs) {
            frame[role] = Qt.rgba(start.r + (end.r - start.r) * _progress,
                                  start.g + (end.g - start.g) * _progress,
                                  start.b + (end.b - start.b) * _progress, 1)
        }
        colors = frame
    }

    NumberAnimation on _progress {
        id: blend
        from: 0
        to: 1
        duration: 380
        easing.type: Easing.InOutCubic
        running: false
    }

    function acceptPublished(): void {
        try { publishedTheme = Palette.parse(generated.text()).theme || "dynamic" }
        catch (exception) {}
        publicationReady = true
        readSource()
    }

    function readSource(): void {
        if (publishedTheme !== "dynamic" || custom.path === "" || !custom.loaded) {
            if (generated.loaded) _apply(generated.text())
        } else if (custom.loaded) {
            _apply(custom.text())
        }
    }

    function _apply(text): bool {
        if (text === _lastText && loaded) return true
        try {
            const next = Palette.parse(text)
            const switchTheme = loaded && themeMode !== (next.theme || "dynamic")
            if (switchTheme && !Flags.reduceMotion) {
                blend.stop()
                _endColors = next.colors
                _colorPairs = Object.keys(_endColors).map(role =>
                    [role, Qt.color(colors[role] || _endColors[role]), Qt.color(_endColors[role])])
                _progress = 0
                blend.start()
            } else if (JSON.stringify(next.colors) !== JSON.stringify(raw.colors)) {
                blend.stop()
                colors = next.colors
            }
            if (!next.theme) {
                dynamicColors = next.colors
                dynamicScheme = next.mode
            }
            raw = next
            wallpaper = next.wallpaper
            mode = next.mode
            _lastText = text
            loaded = true
            error = ""
            return true
        } catch (exception) {
            error = String(exception)
            console.warn("[Isla Matugen] " + error + "; keeping the last valid palette")
            return false
        }
    }
    function forceReload(): void {
        generated.reload()
        if (custom.path !== "") custom.reload()
    }

    FileView {
        id: generated
        path: Config.generatedPaletteFile
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.acceptPublished()
        onLoadFailed: {
            root.publicationReady = true
            if (Config.paletteFile === Config.generatedPaletteFile)
                root.error = "Matugen palette unavailable; using the last valid palette"
        }
    }

    FileView {
        id: custom
        path: Config.theme.mode === "dynamic" && Config.paletteFile !== Config.generatedPaletteFile ? Config.paletteFile : ""
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.readSource()
        onLoadFailed: if (path !== "" && root.publishedTheme === "dynamic")
            root.error = "Matugen palette unavailable; using the last valid palette"
    }
}
