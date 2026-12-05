pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import QtQml.Models
import Quickshell
import Quickshell.Io
import "Settings.js" as Settings

Singleton {
    id: root

    readonly property var script: [Quickshell.shellDir + "/scripts/theme-wallpaper.sh", Config.themeWallpaperDir]
    property var catalogs: ({})
    property var downloaded: ({})
    property var transfers: ({})
    property string batchTheme: ""
    property string batchState: ""
    property string currentKey: ""
    property bool applyAfter: false
    property bool cancelling: false
    property int completed: 0
    property int failed: 0
    property int batchSize: 0
    property var queue: []
    readonly property bool busy: batchTheme !== ""
    readonly property var currentTransfer: transfers[currentKey] || ({})
    readonly property real progress: batchSize > 0 ? (completed + (currentTransfer.fraction || 0)) / batchSize : 0

    signal batchFinished(string theme, bool success)

    function entries(theme) { return catalogs[theme] || [] }
    function localPath(theme, id): string { return downloaded[theme + "/" + id]?.path || "" }
    function localThumb(theme, id): string {
        const item = downloaded[theme + "/" + id]
        return item?.thumb || item?.path || ""
    }

    function readCatalog(theme, contents): void {
        try {
            const doc = JSON.parse(contents)
            if (doc.theme !== theme || !Array.isArray(doc.wallpapers)) return
            const ids = new Set()
            const wallpapers = doc.wallpapers.filter(entry => {
                if (!entry || !/^[a-zA-Z0-9_-]{1,64}$/.test(entry.id || "") || ids.has(entry.id)
                        || typeof entry.file !== "string" || !/^https:\/\//i.test(entry.file)) return false
                ids.add(entry.id)
                return true
            })
            catalogs = Object.assign({}, catalogs, { [theme]: wallpapers })
        } catch (exception) {
            console.warn("[Fondos del tema] " + exception)
        }
    }

    function missing(theme) {
        return entries(theme).filter(entry => !localPath(theme, entry.id))
    }

    function state(theme, id) { return transfers[theme + "/" + id] || ({}) }

    function start(theme, items, apply): bool {
        if (busy || !Themes.ids.includes(theme) || !items.length) return false
        const pending = items.filter(entry => !localPath(theme, entry.id))
        if (!pending.length) return false
        queue = pending
        applyAfter = apply
        batchTheme = theme
        batchState = ""
        batchSize = pending.length
        completed = 0
        failed = 0
        cancelling = false
        next()
        return true
    }

    function download(theme, id): bool {
        return start(theme, entries(theme).filter(entry => entry.id === id), false)
    }

    function downloadAll(theme, apply): bool {
        return start(theme, entries(theme), apply)
    }

    function cancel(): void {
        if (!busy || cancelling) return
        cancelling = true
        if (worker.running) worker.signal(15)
    }

    function setTransfer(key, state): void {
        transfers = Object.assign({}, transfers, { [key]: state })
    }

    function finish(success): void {
        const theme = batchTheme
        const select = success && applyAfter
        batchState = success ? "ready" : cancelling ? "cancelled" : "error"
        currentKey = ""
        batchTheme = ""
        queue = []
        cancelling = false
        applyAfter = false
        batchFinished(theme, success)
        if (select) Themes.choose(theme)
    }

    function next(): void {
        if (!queue.length || cancelling) {
            finish(!cancelling && failed === 0)
            return
        }
        const entry = queue[0]
        currentKey = batchTheme + "/" + entry.id
        setTransfer(currentKey, { status: "downloading", received: 0, total: 0, fraction: 0 })
        worker.exec(script.concat(["--download", batchTheme, entry.id, entry.file]))
    }

    function refresh(): void {
        index.reload()
        if (!busy && !prune.running) prune.exec(script)
    }

    Instantiator {
        model: Settings.themeModes.slice(1)
        delegate: FileView {
            required property string modelData
            readonly property string catalogPath: Themes.definitions[modelData]?.wallpapers || ""
            path: /^wallpapers\/[a-z0-9-]+\.json$/.test(catalogPath) ? Quickshell.shellDir + "/themes/" + catalogPath : ""
            printErrors: false
            watchChanges: true
            onFileChanged: reload()
            onLoaded: root.readCatalog(modelData, text())
        }
    }

    FileView {
        id: index
        path: Config.themeWallpaperDir + "/index.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                const entries = JSON.parse(text())
                if (entries && typeof entries === "object" && !Array.isArray(entries)) root.downloaded = entries
            } catch (exception) { console.warn("[Fondos del tema] " + exception) }
        }
        onLoadFailed: reason => { if (reason === FileViewError.FileNotFound) root.downloaded = ({}) }
    }

    Process {
        id: prune
        onExited: index.reload()
    }

    Process {
        id: worker
        onStarted: if (root.cancelling) signal(15)
        stdout: SplitParser {
            onRead: line => {
                try {
                    const data = JSON.parse(line)
                    const fraction = data.total > 0 ? Math.min(1, data.received / data.total) : 0
                    root.setTransfer(root.currentKey, Object.assign(data, { fraction: fraction }))
                } catch (exception) {}
            }
        }
        onExited: (code, status) => {
            const ok = code === 0 && status === 0
            if (!ok) {
                root.setTransfer(root.currentKey, { status: root.cancelling ? "cancelled" : "error" })
                if (root.cancelling) {
                    root.finish(false)
                    return
                }
                // Un fondo que ya no existe en wallhaven no frena al resto del lote.
                root.failed++
            }
            if (ok) index.reload()
            root.currentKey = ""
            root.completed++
            root.queue = root.queue.slice(1)
            Qt.callLater(root.next)
        }
    }

    Component.onCompleted: refresh()
}
