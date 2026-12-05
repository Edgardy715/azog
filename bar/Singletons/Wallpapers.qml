pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Wpscan

Singleton {
    id: root

    readonly property string wallDir: Config.wallpaperDir
    readonly property string cacheDir: Config.wallpaperCacheDir

    property var localList: []
    // Theme wallpapers arrive with their own thumbnail; without it (old
    // download) the original is used, which the picker downsizes when decoding.
    property var list: localList.concat(Object.values(ThemeWallpapers.downloaded).map(item => ({
        path: item.path, baseName: item.path.split("/").pop(), thumb: item.thumb || item.path,
        thumbReady: true, thumbSource: fileSource(item.thumb || item.path), cacheRevision: 0, theme: item.theme
    })))
    property string current: ""
    // Monitor → own wallpaper (generate.py --output). The rest show `current`.
    property var monitorWallpapers: ({})
    property string applyingMonitor: ""
    readonly property int count: list.length
    property bool scanning: false
    property bool applying: false
    property string applyPhase: ""
    property string applyingPath: ""
    property string lastAttemptPath: ""
    property string applyError: ""
    property var pendingThumbs: ({})
    property var localColorIndex: ({})
    property var scannedColors: ({})
    property var colorIndex: {
        const entries = Object.assign({}, scannedColors, localColorIndex)
        for (const item of Object.values(ThemeWallpapers.downloaded)) entries[item.path] = item.color
        return entries
    }
    property bool appliedInSession: false
    property point transitionOrigin: Qt.point(0.5, 0)

    readonly property string applyScript: Config.wallpaperApplyScript

    readonly property int thumbW: 320
    readonly property int thumbH: 180
    readonly property int thumbQ: 78

    signal thumbUpdated(string path, string thumbSource, int cacheRevision)
    signal thumbFailed(string path)
    signal applyFinished(string path, bool success)
    signal transitionHandoff()

    function fileSource(path, revision) {
        const source = "file://" + String(path).split("/").map(encodeURIComponent).join("/")
        return revision ? source + "?v=" + revision : source
    }

    function accentFor(path, fallback) {
        const name = String(path).split("/").pop()
        const item = colorIndex[path] || colorIndex[name]
        if (!item || item.sat < 0.17 || item.val < 0.05) return fallback
        return Qt.hsva((item.hue || 0) / 360,
                       Math.max(0.48, item.sat || 0),
                       Math.max(0.70, item.val || 0), 1)
    }

    // Converts the palette once: the picker's filter compares it against every wallpaper.
    function themeMatcher(palette) {
        if (!palette) return () => false
        const tone = color => ({ h: color.hsvHue, s: color.hsvSaturation, v: color.hsvValue })
        const prepared = {
            accents: Object.values(palette).map(hex => tone(Qt.color(hex))),
            bases: ["background", "surface", "low", "high", "muted"].map(role => tone(Qt.color(palette[role])))
        }
        return path => root._matches(scannedColors[path]?.swatches, prepared)
    }

    function matchesTheme(path, palette): bool {
        return themeMatcher(palette)(path)
    }

    function _matches(swatches, prepared): bool {
        if (!swatches) return false
        const accents = prepared.accents
        const bases = prepared.bases
        let covered = 0, chromatic = 0, coveredChromatic = 0
        // About four fifths of the image, including its chromatic part,
        // must fit. For muted colors the value weighs and only background tones
        // count. For vivid colors hue (up to 32°), saturation and value count.
        for (const [hue, sat, val, weight] of swatches) {
            const colorful = sat >= 0.16 && sat * val >= 0.055
            if (colorful) chromatic += weight
            const nearby = (colorful ? accents : bases).some(color => {
                const s = color.s, v = color.v
                if (!colorful) return Math.hypot((sat * val - s * v) / 0.085, (val - v) / 0.115) <= 1
                if (s < 0.14 || s * v < 0.05) return false
                const delta = Math.abs(hue - color.h)
                return Math.hypot(Math.min(delta, 1 - delta) / 0.09, (sat - s) / 0.31, (val - v) / 0.23) <= 1
            })
            if (nearby) {
                covered += weight
                if (colorful) coveredChromatic += weight
            }
        }
        return covered >= 0.78 && (chromatic < 0.045 || coveredChromatic >= 0.77 * chromatic)
    }

    function currentFitsTheme(mode): bool {
        return Object.values(ThemeWallpapers.downloaded).some(item => item.path === current && item.theme === mode)
            || matchesTheme(current, Themes.definitions[mode]?.palette)
    }

    // Wallpapers that fit a theme: all of them in Dynamic; in a fixed theme, its own and those that match its palette.
    function fitsMode(mode) {
        if (mode === "dynamic") return () => true
        const matches = themeMatcher(Themes.definitions[mode]?.palette)
        return item => item.theme === mode || (!item.theme && matches(item.path))
    }

    // Local wallpapers that next/previous/random can pick with the current theme.
    function choices(): var {
        return list.filter(fitsMode(Themes.desired)).map(item => item.path)
    }

    function step(delta): bool {
        const pool = choices()
        if (!pool.length) return false
        const at = pool.indexOf(current)
        const index = at < 0 ? (delta > 0 ? 0 : pool.length - 1)
            : ((at + delta) % pool.length + pool.length) % pool.length
        return pool[index] !== current && setWallpaper(pool[index])
    }

    // One different from the visible one, at random.
    function random(): bool {
        const pool = choices().filter(path => path !== current)
        return pool.length > 0 && setWallpaper(pool[Math.floor(Math.random() * pool.length)])
    }

    // azog wallpaper next|prev|random|set <path> [monitor]|follow <monitor>|current|list
    IpcHandler {
        target: "wallpaper"
        function next(): bool { return root.step(1) }
        function previous(): bool { return root.step(-1) }
        function random(): bool { return root.random() }
        function set(path: string): bool { return path.startsWith("/") && root.setWallpaper(path) }
        function setOn(path: string, monitor: string): bool {
            return path.startsWith("/") && root.knownMonitor(monitor) && root.setWallpaper(path, undefined, monitor)
        }
        function follow(monitor: string): bool { return root.clearMonitor(monitor) }
        function current(): string { return root.current }
        function monitors(): string { return JSON.stringify(root.monitorWallpapers) }
        function list(): string { return root.choices().join("\n") }
    }

    function knownMonitor(name): bool { return Quickshell.screens.some(screen => screen.name === name) }

    // Automatic change: every `rotateMinutes`, random or in order, among those that fit the theme.
    Timer {
        interval: Math.max(1, Config.wallpaper.rotateMinutes || 30) * 60000
        repeat: true
        running: Config.loaded && Config.wallpaper.rotate === true && !root.applying && root.count > 1
        onTriggered: Config.wallpaper.rotateOrder === "sequence" ? root.step(1) : root.random()
    }

    // Returns the monitor to the shared wallpaper.
    function clearMonitor(monitor): bool {
        if (!monitor || !(monitor in monitorWallpapers) || applying || followProc.running) return false
        followProc.exec(["bash", applyScript, "--clear-output", monitor])
        return true
    }
    Process {
        id: followProc
        onExited: monitorFile.reload()
    }
    FileView {
        id: monitorFile
        path: Config.cacheHome + "/matugen/monitor-wallpapers.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                const data = JSON.parse(text())
                root.monitorWallpapers = data && typeof data === "object" && !Array.isArray(data) ? data : ({})
            } catch (exception) {
                root.monitorWallpapers = ({})
            }
        }
        onLoadFailed: root.monitorWallpapers = ({})
    }

    // Empty `monitor`: the shared wallpaper, which also provides the colors. With a monitor: only that screen.
    function setWallpaper(path, origin, monitor): bool {
        if (!path || applying || Themes.busy) return false
        transitionOrigin = origin && Number.isFinite(origin.x) && Number.isFinite(origin.y)
            ? Qt.point(Math.max(0, Math.min(1, origin.x)), Math.max(0, Math.min(1, origin.y))) : Qt.point(0.5, 0)
        applyingPath = String(path)
        applyingMonitor = monitor ? String(monitor) : ""
        lastAttemptPath = applyingPath
        applyError = ""
        feedbackHold.stop()
        applyPhase = "preparing"
        applying = true
        // Environment preserves the argv contract of custom applicators.
        const command = ["env", "ISLA_WALLPAPER_ORIGIN=" + +transitionOrigin.x.toFixed(4) + "," + +transitionOrigin.y.toFixed(4),
                         "ISLA_THEME_MODE=" + Config.theme.mode,
                         "bash", applyScript, applyingPath, "--isla-feedback"]
        if (applyingMonitor) command.push("--output", applyingMonitor)
        if (Flags.reduceMotion) command.push("--reduce-motion")
        applyProc.exec(command)
        return true
    }

    Connections {
        target: Config
        function onWallpaperSaved(path) {
            savedWallpaperCheck.pending = path
            savedWallpaperCheck.check()
        }
    }
    Connections {
        target: Themes
        function onBusyChanged() { if (!Themes.busy) Qt.callLater(savedWallpaperCheck.check) }
        function onDesiredChanged() { root.indexLocalColors() }
    }
    onApplyingChanged: if (!applying) Qt.callLater(savedWallpaperCheck.check)
    onCurrentChanged: indexLocalColors()

    Process {
        id: savedWallpaperCheck
        property string pending: ""
        property string path: ""
        function check() {
            if (pending === "" || running || Themes.busy || root.applying) return
            path = pending
            exec(["test", "-f", path])
        }
        onExited: function(exitCode, exitStatus) {
            if (path !== pending) {
                Qt.callLater(check)
            } else if (exitCode !== 0 || exitStatus !== 0) {
                pending = ""
                root.applyError = I18n.tr("El archivo del fondo no está disponible en este equipo.")
                root.applyFinished(path, false)
            } else if (root.setWallpaper(path)) {
                pending = ""
            }
        }
    }

    function forceRefresh(): void {
        scanning = true
        ThemeWallpapers.refresh()
        scanner.startScan(wallDir, cacheDir, thumbW, thumbH, thumbQ)
    }

    // On opening the picker: picks up whatever was added or deleted without showing the indicator.
    // Cached thumbnails are reused, so with an unchanged folder nothing changes.
    function quietRefresh(): void {
        if (scanning) return
        if (localList.length === 0) { forceRefresh(); return }
        scanner.startScan(wallDir, cacheDir, thumbW, thumbH, thumbQ)
    }

    // Path → entry, so we don't walk the list for every thumbnail.
    readonly property var byPath: {
        const map = ({})
        for (const item of list) map[item.path] = item
        return map
    }

    // Colors per wallpaper: they tint the card while loading, the apply button and the theme filter.
    // The index stores a stamp per file, so only what's new gets analyzed.
    function indexLocalColors(refresh = false): void {
        const paths = [...new Set([current, ...localList.map(item => item.path)].filter(Boolean))]
        if (!paths.length || (!refresh && paths.every(path => path in scannedColors))) return
        const request = JSON.stringify(paths)
        if (!refresh && request === localColors.activePaths) return
        localColors.pending = request
        if (!localColors.running) localColors.running = true
    }

    Process {
        id: localColors
        property string pending: ""
        property string activePaths: ""
        command: [Quickshell.shellDir + "/scripts/theme-wallpaper.sh", root.cacheDir, "--local-index"]
        stdinEnabled: true
        onStarted: {
            activePaths = pending
            write(pending + "\n")
            pending = ""
        }
        stdout: StdioCollector {
            id: localColorsOutput
            onStreamFinished: if (text !== "") {
                try { root.scannedColors = JSON.parse(text) }
                catch (exception) { console.warn("[Fondos] " + exception) }
            }
        }
        onExited: {
            activePaths = ""
            if (pending !== "") Qt.callLater(() => localColors.running = true)
        }
    }

    function requestThumbnail(path, thumbPath): void {
        const item = byPath[path]
        if (!item || item.thumbReady || item.thumb !== thumbPath || pendingThumbs[path] === thumbPath) return
        pendingThumbs[path] = thumbPath
        scanner.generateThumb(path, thumbPath, thumbW, thumbH, thumbQ)
    }

    Process {
        id: applyProc
        onExited: (exitCode, exitStatus) => {
            const path = root.applyingPath
            const monitor = root.applyingMonitor
            const success = exitCode === 0
            root.applying = false
            root.applyingPath = ""
            root.applyingMonitor = ""
            if (monitor) {
                // Only one screen changed: the colors and the shared wallpaper stay the same.
                monitorFile.reload()
                if (!success) root.applyError = I18n.tr("No se pudo aplicar el fondo. Comprueba Matugen y awww.")
            } else if (success || exitCode === 3) {
                root.appliedInSession = true
                root.current = path
                IslaPalette.forceReload()
                root.syncLogin()
            }
            if (exitCode === 3) root.applyError = I18n.tr("El fondo cambió, pero no se actualizaron los colores.")
            else if (!success) root.applyError = I18n.tr("No se pudo aplicar el fondo. Comprueba Matugen y awww.")
            root.applyPhase = success ? "done" : "error"
            feedbackHold.restart()
            root.applyFinished(path, success)
            Themes.reconcile()
        }
        stdout: SplitParser {
            onRead: line => {
                if (line.trim() === "ISLA_WALLPAPER_HANDOFF" && root.applying) {
                    root.applyPhase = "transition"
                    root.transitionHandoff()
                }
            }
        }
        stderr: StdioCollector {
            id: applyStderr
            onStreamFinished: if (applyStderr.text.length > 0)
                console.warn("[Wallpapers] " + applyStderr.text.trim())
        }
    }

    Timer {
        id: feedbackHold
        interval: root.applyPhase === "error" ? 3500 : 2000
        onTriggered: root.applyPhase = ""
    }

    FileView {
        id: colorIndexFile
        path: Quickshell.env("HOME") + "/.cache/wall-picker/index.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                root.localColorIndex = JSON.parse(colorIndexFile.text()).entries || ({})
            } catch (e) {
                root.localColorIndex = ({})
            }
        }
    }

    WallpaperScanner {
        id: scanner

        onScanDone: function(items) {
            var parsed = []
            var previousByPath = ({})
            for (var j = 0; j < list.length; j++) previousByPath[list[j].path] = list[j]
            for (var i = 0; i < items.length; i++) {
                var w = items[i]
                var previous = previousByPath[w.path]
                if (previous && previous.thumb !== w.thumb) previous = null
                var revision = previous ? previous.cacheRevision : 0
                parsed.push({
                    path: w.path,
                    name: w.name,
                    baseName: w.baseName,
                    thumb: w.thumb,
                    thumbReady: w.thumbReady === true,
                    thumbSource: w.thumbReady ? root.fileSource(w.thumb, revision) : "",
                    cacheRevision: revision
                })
            }
            root.localList = parsed
            root.indexLocalColors(true)
        }

        onScanFinished: {
            scanning = false
        }

        onThumbReady: function(sourcePath, cachePath, cacheAvailable, updated, errorString) {
            if (root.pendingThumbs[sourcePath] !== cachePath) return
            delete root.pendingThumbs[sourcePath]
            const candidate = root.byPath[sourcePath]
            const item = candidate && candidate.thumb === cachePath ? candidate : null
            if (!item) return
            if (!cacheAvailable) {
                root.thumbFailed(sourcePath)
                return
            }
            var rev = item.cacheRevision + 1
            item.thumbReady = true
            item.thumbSource = root.fileSource(cachePath, rev)
            item.cacheRevision = rev
            root.thumbUpdated(sourcePath, item.thumbSource, rev)
        }

        Component.onCompleted: {
            forceRefresh()
        }
    }

    function syncLogin(): void { sddmSync.running = true }

    // Keeps the Isla login screen's wallpaper and colours in step; a no-op
    // unless sddm/install.sh set up its user-owned copy.
    Process {
        id: sddmSync
        command: ["bash", Quickshell.shellDir + "/../sddm/sync.sh"]
    }

    Process {
        id: currentProc
        command: ["readlink", "-e", Config.cacheHome + "/matugen/current-wallpaper"]
        running: true
        stdout: StdioCollector {
            id: currentCollector
            onStreamFinished: {
                var v = (currentCollector.text || "").trim()
                if (v.length > 0 && !root.applying && !root.appliedInSession) current = v
            }
        }
    }
}
