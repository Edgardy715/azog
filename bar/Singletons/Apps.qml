pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../services/fzf.js" as Fzf
import "../services/fuzzysort.js" as Fuzzy
import "../components/LaunchFlight.js" as Flight

/**
 * Isla · Apps service. Replaces caelestia's AppDb (C++) with plain JS:
 *
 *  - list: DesktopEntries.applications.values ( ApplicationsNoDisplay), filtered by
 *    a hidden list (regexps) editable in ~/.config/quickshell/azog/launcher.json
 *  - Frequency persisted in ~/.local/state/quickshell/launcher.json (id→count).
 *    Apps are sorted: favourites > by frequency desc > alpha (if 0 freq)
 *  - search(text): fuzzy search (fuzzysort) over name+genericName+comment.
 *    Same shape as caelestia: keys+weights + fuzzyPrepped.
 *  - launch(entry): entry.execute() + bumpFrequency(id).
 *
 * Doesn't use sqlite: a small JSON with low frequency is negligible.
 * Reloaded from disk on hot-restart (FileView with watchChanges:true).
 */
Singleton {
    id: root

    // ---- base list (filtered DesktopEntries) ----
    // favouriteApps and hiddenApps are arrays of regexps (strings). If the app .id
    // matches any favouriteApps regex → draws a star + always on top.
    // If it matches hiddenApps → it doesn't appear in the list (e.g. "yad-" bots).
    property var favouriteApps: []
    property var hiddenApps: []
    property bool useFuzzy: false   // fuzzy (fuzzysort) vs plain fzf; default fzf

    // ---- persistent frequency ----
    // A single serializable property; bump is debounced via Timer (1s) so we don't
    // rewrite the disk on every Enter spam.
    property var freqMap: ({})

    // DesktopEntries loading is async (reads /usr/share/applications/* in the
    // QML engine's thread). The model delivers the apps ONE BY ONE via the signal
    // valuesChanged of the underlying ObjectModel. Without this _appsRev counter as
    // an explicit dependency of the `list` binding, QML NEVER recomputes the array
    // (it doesn't follow .values.length — the access is a cached constant, not bound).
    property int _appsRev: 0
    Connections {
        target: DesktopEntries.applications
        function onValuesChanged() { root._appsRev++ }
    }

    readonly property var list: {
        var _ = root._appsRev   // force a reactive dependency
        var raw = DesktopEntries.applications ? DesktopEntries.applications.values : []
        var hide = root.hiddenApps || []
        var out = []
        for (var i = 0; i < raw.length; i++) {
            var e = raw[i]
            if (root._matchesAny(e.id, hide)) continue
            out.push(e)
        }
        return out
    }

    // prepped for fuzzysort { _item, name, genericName, comment }
    readonly property var fuzzyPrepped: root.list.map(function(e) {
        return {
            _item: e,
            name: Fuzzy.prepare(e.name || ""),
            genericName: Fuzzy.prepare(e.genericName || ""),
            comment: Fuzzy.prepare(e.comment || "")
        }
    })

    // fzf Finder built over the list (selector = name) — rebuilt
    // when `list` changes (it's reactive to _appsRev: every valuesChanged of the
    // DesktopEntries.ObjectModel). Cost: 56 small builds; Fzf hashes the
    // whole list each time (~0.5ms), irrelevant for the launcher's throughput.
    property var fzf: null
    function _rebuildFzf() {
        if (root.useFuzzy) { root.fzf = null; return }
        try {
            root.fzf = new Fzf.Finder(root.list, {
                selector: function(item) { return (item.name || "") + " " + (item.genericName || "") + " " + (item.comment || "") }
            })
        } catch (e) { root.fzf = null }
    }
    onListChanged: root._rebuildFzf()
    onUseFuzzyChanged: root._rebuildFzf()

    // ---- search: same shape as caelestia ----
    function search(text) {
        var s = (text || "").trim().replace(/\s+/g, " ")
        if (!s) return root.sorted()
        if (root.useFuzzy) {
            var keys = ["name", "genericName", "comment"]
            var weights = [0.6, 0.2, 0.2]
            var results = Fuzzy.go(s, root.fuzzyPrepped, {
                all: true,
                keys: keys,
                scoreFn: function(r) {
                    var v = 0
                    for (var i = 0; i < weights.length; i++) v += r[i].score * weights[i]
                    return v
                }
            }).map(function(r) { return r.obj._item })
            return results
        }
        return root.fzf.find(s).sort(function(a, b) {
            if (a.score === b.score) {
                var la = (a.item ? a.item.name : "").trim().length
                var lb = (b.item ? b.item.name : "").trim().length
                return la - lb
            }
            return b.score - a.score
        }).map(function(r) { return r.item })
    }

    /** Sorts results by freq + puts favourites first. */
    function sorted(items) {
        var arr = (items || root.list).slice()
        arr.sort(function(a, b) {
            var fa = root._isFav(a.id) ? Number.MAX_SAFE_INTEGER : (root.freqMap[a.id] || 0)
            var fb = root._isFav(b.id) ? Number.MAX_SAFE_INTEGER : (root.freqMap[b.id] || 0)
            if (fa !== fb) return fb - fa
            return (a.name || "").localeCompare(b.name || "")
        })
        return arr
    }

    function _isFav(id) {
        return root._matchesAny(id, root.favouriteApps || [])
    }

    function _matchesAny(str, regexList) {
        if (!str || !regexList || !regexList.length) return false
        for (var i = 0; i < regexList.length; i++) {
            try {
                var re = new RegExp(regexList[i])
                if (re.test(str)) return true
            } catch (e) {}
        }
        return false
    }

    function launch(entry) {
        if (!entry) return
        root._bumpFreq(entry.id)
        // Run after the launcher releases its layer keyboard focus, even if it unloads.
        Qt.callLater(root.executeEntry, entry)
    }

    /**
     * A visible launch (doesn't change the command or its moment). `hint` carries the
     * icon's origin in island-window coordinates: {x, y, size}.
     * BeadOverlay listens to this signal; only the monitor with the launcher open
     * reacts. `candidates` is the window-matching rule (LaunchFlight.js).
     */
    signal launchAnnounced(var info)
    function announceLaunch(entry, hint) {
        if (!entry || !hint) return
        root.launchAnnounced({
            id: entry.id || "",
            name: entry.name || "",
            icon: Quickshell.iconPath(entry.icon || "", "app-no-icon"),
            candidates: Flight.candidates(entry),
            originX: hint.x, originY: hint.y, size: hint.size,
            pid: 0
        })
    }

    function executeEntry(entry) {
        try { entry.execute() } catch (e) { console.warn("[Apps] launch failed:", e) }
    }

    function _bumpFreq(id) {
        if (!id || !id.length) return
        var freq = root.freqMap[id] || 0
        root.freqMap[id] = freq + 1
        root.freqMapChanged()   // trigger save
    }

    // ---- state persistence ----
    readonly property string stateBase: {
        var x = Quickshell.env("XDG_STATE_HOME")
        return (x && x.length > 0) ? x : (Quickshell.env("HOME") + "/.local/state")
    }
    readonly property string stateDir: stateBase + "/quickshell"
    readonly property string stateFile: stateDir + "/launcher.json"

    onFreqMapChanged: saveTimer.restart()

    Timer {
        id: saveTimer
        interval: 1000; repeat: false
        onTriggered: {
            root._ensureStateDir()
            try {
                storage.setText(JSON.stringify({
                    freq: root.freqMap,
                    favouriteApps: root.favouriteApps,
                    hiddenApps: root.hiddenApps,
                    useFuzzy: root.useFuzzy
                }))
            } catch (e) {}
        }
    }

    FileView {
        id: storage
        watchChanges: false
        // silence the warning "Read of launcher.json failed: File does not
        // exist" — onLoadFailed handles it by creating the file on the first
        // run.
        printErrors: false
        path: root.stateFile
        onLoaded: {
            try {
                var data = JSON.parse(storage.text() || "{}")
                if (data && data.freq) root.freqMap = data.freq
                if (data && data.favouriteApps) root.favouriteApps = data.favouriteApps
                if (data && data.hiddenApps) root.hiddenApps = data.hiddenApps
                if (data && typeof data.useFuzzy !== "undefined") root.useFuzzy = data.useFuzzy
            } catch (e) {}
        }
        onLoadFailed: function(err) {
            // first run: create the empty file and save the init defaults
            if (err === FileViewError.FileNotFound) {
                root._ensureStateDir()
                // Use Quickshell.execDetached to write the file instead of
                // storage.setText — that would invoke a concurrent save op
                // with the dropped read op, producing the warning
                // "got operation finished from dropped operation".
                var json = JSON.stringify({
                    freq: {}, favouriteApps: [], hiddenApps: [], useFuzzy: false
                })
                Quickshell.execDetached({
                    command: ["sh", "-c", "echo '" + json.replace(/'/g, "'\\''") + "' > \"" + root.stateFile + "\""]
                })
            }
        }
    }

    // creates the state dir if it doesn't exist (lazy: when saveTimer fires; avoids
    // a process killer if the dir exists but isn't writable, so the shell doesn't break)
    function _ensureStateDir() {
        try {
            var df = Quickshell.env("HOME") + "/.local/state"
            // mkdir via execDetached: if the dir doesn't exist, it creates it; idempotent.
            Quickshell.execDetached({ command: ["mkdir", "-p", root.stateDir] })
        } catch (e) {}
    }
    Component.onCompleted: {
        root._ensureStateDir()
        root._rebuildFzf()
    }
}
