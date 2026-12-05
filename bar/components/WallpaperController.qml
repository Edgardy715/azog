import QtQuick
import Quickshell
import "../Singletons"

Item {
    id: root
    property bool open: false
    property bool navigating: false
    property int selectedIndex: 0
    property string pendingPath: ""
    // With several monitors, this one can have its own wallpaper: when on, what is applied goes
    // only to this screen; when turned off, it returns to the shared wallpaper.
    readonly property string monitorName: root.Screen.name || ""
    readonly property bool multiMonitor: Quickshell.screens.length > 1
    property bool ownWallpaper: false
    readonly property string targetMonitor: multiMonitor && ownWallpaper ? monitorName : ""
    function toggleOwnWallpaper() {
        if (ownWallpaper && Wallpapers.monitorWallpapers[monitorName] && !Wallpapers.clearMonitor(monitorName)) return
        ownWallpaper = !ownWallpaper
    }
    readonly property string shownPath: (targetMonitor && Wallpapers.monitorWallpapers[targetMonitor]) || Wallpapers.current
    onShownPathChanged: {
        if (!navigating) syncCurrentIndex()
        wpModel.sync()
    }
    property string feedback: ""
    property color accentFallback: "white"
    readonly property var wallpaperModel: wpModel
    readonly property bool applying: Wallpapers.applying
    readonly property bool scanning: Wallpapers.scanning
    readonly property string applyError: Wallpapers.applyError
    readonly property var sel: wpModel.count > 0 ? wpModel.get(Math.max(0, Math.min(selectedIndex, wpModel.count - 1))) : null
    readonly property color previewAccent: Themes.desired === "dynamic"
        ? Wallpapers.accentFor(sel ? sel.path : "", accentFallback) : Theme.accent
    readonly property var visibleWallpapers: {
        const mode = Themes.desired
        if (mode === "dynamic") return Wallpapers.list
        return Wallpapers.list.filter(Wallpapers.fitsMode(mode))
            .concat(ThemeWallpapers.missing(mode).map(entry => ({
                path: "catalog:/" + mode + "/" + entry.id, remoteId: entry.id,
                baseName: "wallhaven-" + entry.id, thumb: "", thumbReady: true,
                thumbSource: typeof entry.thumb === "string" && /^https:\/\//i.test(entry.thumb) ? entry.thumb : ""
            })))
    }
    onVisibleWallpapersChanged: if (wpModel) root.syncWallpapers()
    function syncWallpapers() {
        const selected = wpModel.count > selectedIndex && selectedIndex >= 0 ? wpModel.get(selectedIndex) : null
        const path = selected ? ThemeWallpapers.downloaded[selected.path.slice("catalog:/".length)]?.path || selected.path : ""
        wpModel.sync()
        if (navigating) return
        for (let i = 0; i < wpModel.count; i++) {
            if (wpModel.get(i).path === path) { selectionRequested(i); requestVisibleThumbs(); return }
        }
        syncCurrentIndex()
        requestVisibleThumbs()
    }
    signal selectionRequested(int index)
    signal applied()
    onSelectedIndexChanged: {
        const item = wpModel.count > selectedIndex && selectedIndex >= 0 ? wpModel.get(selectedIndex) : null
        if (!applying && pendingPath.length > 0 && item && item.path !== pendingPath) feedback = ""
        requestVisibleThumbs()
    }
    onOpenChanged: if (open) {
        ownWallpaper = !!Wallpapers.monitorWallpapers[monitorName]
        feedback = Wallpapers.applyError ? "error" : ""
        Wallpapers.indexLocalColors()
        syncCurrentIndex()
        Wallpapers.quietRefresh()
    } else pendingDownload = ""
    // A catalogue wallpaper downloaded from the selector is applied as soon as it lands,
    // unless the person has moved on to another one meanwhile.
    property string pendingDownload: ""
    property point pendingOrigin: Qt.point(0.5, 0)
    function downloadAndApply(theme, id, origin) {
        if (ThemeWallpapers.busy) {
            if (ThemeWallpapers.batchTheme === theme && ThemeWallpapers.currentKey === theme + "/" + id) {
                pendingDownload = ""
                ThemeWallpapers.cancel()
            }
            return
        }
        pendingOrigin = origin || Qt.point(0.5, 0)
        pendingDownload = ThemeWallpapers.download(theme, id) ? theme + "/" + id : ""
    }
    function finishDownload() {
        const key = pendingDownload
        const local = key ? ThemeWallpapers.downloaded[key]?.path || "" : ""
        if (!local) return
        pendingDownload = ""
        const item = sel
        const stillChosen = item && (item.path === "catalog:/" + key || item.path === local)
        if (stillChosen && open && !Wallpapers.applying) applyPath(local, pendingOrigin)
    }
    Connections {
        target: ThemeWallpapers
        function onDownloadedChanged() { if (root.pendingDownload) Qt.callLater(root.finishDownload) }
        function onBatchFinished(theme, success) { if (!success) root.pendingDownload = "" }
    }
    function selectIndex(index) {
        if (wpModel.count === 0 || Wallpapers.applying) return
        selectionRequested(((index % wpModel.count) + wpModel.count) % wpModel.count)
    }
    function syncCurrentIndex() {
        if (wpModel.count === 0 || navigating) return
        const target = Wallpapers.applyError && Wallpapers.lastAttemptPath ? Wallpapers.lastAttemptPath : root.shownPath
        if (target !== "") {
            for (var i = 0; i < wpModel.count; i++) if (wpModel.get(i).path === target) {
                selectionRequested(i)
                return
            }
        }
        selectionRequested(0)
    }
    function requestVisibleThumbs() {
        if (wpModel.count === 0) return
        for (var offset = -3; offset <= 3; offset++) {
            var i = ((selectedIndex + offset) % wpModel.count + wpModel.count) % wpModel.count
            var it = wpModel.get(i)
            if (it && !it.thumbReady && !it.thumbFailed) Wallpapers.requestThumbnail(it.path, it.thumb)
        }
    }
    function requestThumbnail(path, thumb) { Wallpapers.requestThumbnail(path, thumb) }
    function refresh() { Wallpapers.forceRefresh() }
    function commitIndex(index, origin) {
        if (wpModel.count === 0 || Wallpapers.applying || feedback === "done") return
        var item = wpModel.get(index)
        if (!item || item.remoteId) return
        pendingPath = item.path
        feedback = Wallpapers.setWallpaper(item.path, origin, root.targetMonitor) ? "applying" : "error"
    }
    function applyPath(path, origin) {
        if (!path) return
        for (var i = 0; i < wpModel.count; i++) if (wpModel.get(i).path === path) {
            selectIndex(i)
            commitIndex(i, origin)
            return
        }
        // A stale preview path must never apply a different selected image.
    }
    Component.onCompleted: {
        if (visibleWallpapers.length > 0) {
            wpModel.sync()
            syncCurrentIndex()
            requestVisibleThumbs()
        } else if (!Wallpapers.scanning) Wallpapers.forceRefresh()
    }
    ListModel {
        id: wpModel

        function row(w, previous) {
            return {
                "path": w.path,
                "remoteId": w.remoteId || "",
                "baseName": w.baseName,
                "thumb": w.thumb,
                "thumbReady": w.thumbReady === true,
                "thumbSource": w.thumbSource || "",
                "cacheRevision": w.cacheRevision || 0,
                "shimmer": !w.thumbReady,
                "thumbFailed": !!previous && previous.thumb === w.thumb && previous.thumbFailed,
                "applied": w.path === root.shownPath
            }
        }
        function update(i, w) {
            const fresh = row(w, wpModel.get(i))
            const current = wpModel.get(i)
            for (const key in fresh) if (current[key] !== fresh[key]) wpModel.setProperty(i, key, fresh[key])
        }
        // Edits rows in place instead of rebuilding: the strip keeps its scroll, its selection
        // and the delegates already decoded when a wallpaper is added, removed or downloaded.
        function sync() {
            const src = root.visibleWallpapers
            const wanted = new Set(src.map(w => w.path))
            for (let i = wpModel.count - 1; i >= 0; i--) if (!wanted.has(wpModel.get(i).path)) wpModel.remove(i)
            for (let i = 0; i < src.length; i++) {
                const w = src[i]
                if (i < wpModel.count && wpModel.get(i).path === w.path) { update(i, w); continue }
                let found = -1
                for (let j = i + 1; j < wpModel.count; j++) if (wpModel.get(j).path === w.path) { found = j; break }
                if (found >= 0) { wpModel.move(found, i, 1); update(i, w) }
                else wpModel.insert(i, row(w, null))
            }
        }

    }

    Connections {
        function onCurrentChanged() {
            if (!navigating)
                root.syncCurrentIndex();

            wpModel.sync();
        }

        function onApplyFinished(path, success) {
            if (path !== root.pendingPath)
                return ;

            root.feedback = success ? "done" : "error";
            if (success) {
                root.applied()
            }
        }

        function onThumbUpdated(path, thumbSource, cacheRevision) {
            for (var i = 0; i < wpModel.count; i++) {
                if (wpModel.get(i).path === path) {
                    wpModel.setProperty(i, "thumbSource", thumbSource);
                    wpModel.setProperty(i, "cacheRevision", cacheRevision);
                    wpModel.setProperty(i, "thumbReady", true);
                    wpModel.setProperty(i, "shimmer", false);
                    wpModel.setProperty(i, "thumbFailed", false);
                    break;
                }
            }
        }

        function onThumbFailed(path) {
            for (var i = 0; i < wpModel.count; i++) if (wpModel.get(i).path === path) {
                wpModel.setProperty(i, "thumbFailed", true);
                break;
            }
        }

        target: Wallpapers
    }

}
