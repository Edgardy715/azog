pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import QtQml.Models
import Quickshell
import Quickshell.Io
import "Settings.js" as Settings

Singleton {
    id: root

    readonly property var ids: Settings.themeModes
    readonly property string desired: Config.theme.mode
    readonly property string active: IslaPalette.themeMode
    readonly property bool busy: generator.running
    readonly property bool canChoose: Config.loaded && !Config.saving && !busy
    readonly property bool switching: busy || (Config.loaded && desired !== active && error === "")
    readonly property bool standaloneChange: _saveSnapshot !== "" && error === "" && Config.draftWallpaper === ""
        && JSON.stringify(Config.snapshot().document) === _saveSnapshot
    property string error: ""
    property var definitions: ({})
    property string _request: ""
    property string _saveWhenApplied: ""
    property string _saveSnapshot: ""

    function name(mode): string {
        if (mode === "dynamic") return I18n.tr("Dinámico")
        return definitions[mode]?.name || mode
    }

    function choose(mode): bool {
        if (!canChoose || !ids.includes(mode)) return false
        if (mode !== desired) {
            const save = !Config.dirty
            if (!Config.update({ theme: { mode: mode } }).ok) return false
            _saveWhenApplied = save ? mode : ""
            _saveSnapshot = save ? JSON.stringify(Config.snapshot().document) : ""
        }
        error = ""
        retry.restart()
        return true
    }

    function preview(theme) {
        const colors = IslaPalette.dynamicColors
        const p = theme ? theme.palette : {
            foreground: colors.on_surface, primary: colors.primary, subtle: colors.on_surface_variant,
            background: colors.background, surface: colors.surface_container_high,
            secondary: colors.secondary, tertiary: colors.tertiary
        }
        const foreground = Qt.color(p.foreground)
        const accent = Qt.color(p.primary)
        return {
            dark: (theme ? theme.kind : IslaPalette.dynamicScheme) === "dark",
            background: p.background, accent: accent, foreground: foreground,
            iconSecondary: p.subtle, cardTop: p.surface,
            cardBot: theme ? p.background : colors.surface_container_low,
            swatches: [p.background, p.surface, p.primary, p.secondary, p.tertiary, p.foreground],
            sheen: Qt.alpha(foreground, Theme.alphaFaint),
            glassChromaLift: accent.hsvSaturation * 0.10
        }
    }

    function reconcile(): void {
        if (!Config.loaded || !IslaPalette.publicationReady || busy
                || desired === IslaPalette.publishedTheme || error !== "" || Wallpapers.applying) return
        _request = desired
        generator.exec(["python3", Quickshell.shellDir + "/../matugen/.config/matugen/generate.py",
                        "--theme", _request, "--fallback-wallpaper",
                        Quickshell.shellDir + "/../assets/wallpapers/azog-mercury.jpg"])
    }

    onDesiredChanged: {
        error = ""
        retry.restart()
    }

    Instantiator {
        model: root.ids.slice(1)
        delegate: FileView {
            required property string modelData
            path: Quickshell.shellDir + "/themes/" + modelData + ".json"
            printErrors: false
            onLoaded: {
                try {
                    const theme = JSON.parse(text())
                    if (theme.id === modelData) root.definitions = Object.assign({}, root.definitions, { [theme.id]: theme })
                } catch (exception) {
                    console.warn("[Temas] " + exception)
                }
            }
        }
    }

    Connections {
        target: Config
        function onLoadedChanged() { retry.restart() }
        function onSavingChanged() {
            if (!Config.saving && root._saveWhenApplied === "") root._saveSnapshot = ""
        }
    }
    Connections {
        target: IslaPalette
        function onPublicationReadyChanged() { retry.restart() }
        function onPublishedThemeChanged() {
            retry.restart()
            if (root._saveWhenApplied === IslaPalette.publishedTheme && root.desired === root._saveWhenApplied) {
                root._saveWhenApplied = ""
                if (!root.standaloneChange || !Config.save() || !Config.saving) root._saveSnapshot = ""
            }
        }
    }
    Timer {
        id: retry
        interval: 80
        onTriggered: root.reconcile()
    }
    Process {
        id: generator
        onExited: (code, status) => {
            if ((code === 0 || code === 3) && status === 0) {
                IslaPalette.forceReload()
                Wallpapers.syncLogin()
            } else if (root.desired === root._request) {
                root.error = I18n.tr("No se pudo aplicar el tema.")
            }
            if (root.desired !== root._request) retry.restart()
        }
    }

    // azog theme set <id>|next|current|list
    IpcHandler {
        target: "theme"
        function set(mode: string): bool { return root.choose(mode) }
        function next(): bool { return root.choose(root.ids[(root.ids.indexOf(root.desired) + 1) % root.ids.length]) }
        function current(): string { return root.desired }
        function list(): string { return root.ids.map(mode => mode + "\t" + root.name(mode)).join("\n") }
    }

    Component.onCompleted: retry.start()
}
