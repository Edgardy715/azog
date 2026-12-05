pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications

/** NotificationServer adapter for notifications, popup queue, persistence and the "notifctl" IPC.
 * Inspired by caelestia services/Notifs.qml.
 */
Singleton {
    id: root

    property var list: []
    readonly property var notClosed: { void root.listVersion; return root.list.filter(function(n) { return !n.closed }) }
    readonly property var popups:   { void root.listVersion; return root.list.filter(function(n) { return n.popup }) }
    readonly property int count: notClosed.length

    /**
     * activePopup: the notif the pill is showing NOW (Bead morph).
     * One at a time. The queue is logical: when the pill finishes its cycle (collapse→
     * return), pill.qml calls advancePopup() and removes the one that Finished from the queue.
     * If there are more in popups, the next one is assigned and the pill starts another cycle.
     * null when nothing is active (pill at rest).
     */
    property var activePopup: null
    property var activityTrackers: ({})
    function activityNotification(notif) {
        if (!Activities.notification(notif)) return false
        if (!activityTrackers[notif.id])
            activityTrackers[notif.id] = activityTracker.createObject(root, {notification: notif, finish: root.activityClosed})
        return true
    }

    function activityClosed(id) {
        Activities.dispatch({op: "end", id: "notification:" + id, state: "done"})
        delete activityTrackers[id]
    }

    /**
     * Advances the queue: the pill calls this when it finishes the morph cycle of the
     * active notif. Removes the popup from activePopup (popup=false) and if there are more in the queue,
     * assigns the next one to activePopup (the pill detects the change and starts the
     * new one's cycle). If there are no more, activePopup=null → pill goes back to rest.
     */
    function advancePopup(shown) {
        const completed = shown
        if (completed) {
            completed.popup = false
            if (completed.ephemeral) Qt.callLater(function() { completed.close() })
        }
        if (root.activePopup && root.activePopup !== completed && root.activePopup.popup) return
        root.activePopup = root._nextPopup()
    }

    /** Next toast in arrival order (list keeps the newest first); a critical one jumps ahead. */
    function _nextPopup() {
        const queue = root.popups
        let next = null
        for (let i = queue.length - 1; i >= 0; --i) {
            if (queue[i].isCritical) return queue[i]
            if (!next) next = queue[i]
        }
        return next
    }

    /**
     * When a new notif arrives (popup=true) and there's no activePopup, it assigns it
     * immediately. If one is already active, it waits in the queue (popups) and gets
     * assigned when advancePopup() promotes it.
     */
    function _maybePromote() {
        const critical = root.popups.find(n => n.isCritical)
        if (critical && root.activePopup && !root.activePopup.isCritical) {
            root.activePopup = root._nextPopup()
        } else if ((!root.activePopup || !root.activePopup.popup || root.activePopup.closed) && root.popups.length > 0) {
            root.activePopup = root._nextPopup()
        } else if (root.activePopup && root.popups.length === 0) {
            // the active one already expired/closed and there are no more → null
            root.activePopup = null
        }
    }

    /** Persisted DND. Silences toasts (entries still go into the center). */
    property bool dnd: false
    /** True while the center (surface "notifs") is open — shell.qml sets it. */
    property bool centerOpen: false
    /** "ready" flag after load/restore, so we don't persist before reading the disk. */
    property bool loaded: false
    property bool stateReady: false
    property bool pendingSave: false

    /** Forces a re-filter: QML doesn't observe property changes inside the objects of a list. */
    property int listVersion: 0
    function _bump() {
        root.listVersion++
        // _maybePromote is deferred to get out of any binding evaluation
        // in progress (avoids "Binding loop for property notClosed/popups").
        Qt.callLater(root._maybePromote)
    }

    /** removes a NotifData from the list (called by NotifData.close after releasing locks). */
    function _remove(item) {
        root.list = root.list.filter(function(n) { return n !== item })
        root._bump()
    }

    /** Nestable toast pause: keeps the remaining time of the current timer. */
    function pauseExpiration(notif) {
        if (!notif || !notif.expireTimer || notif.expireInterval <= 0 || notif.isCritical) return
        if (notif._expirationPauseDepth === undefined) {
            notif._expirationPauseDepth = 0
            notif._expirationRemaining = 0
        }
        if (notif._expirationPauseDepth++ > 0) return
        const timer = notif.expireTimer
        notif._expirationRemaining = timer.running
                ? Math.max(0, notif._expirationInterval - (Date.now() - notif._expirationStartedAt)) : 0
        notif._expirationPaused = true
        timer.stop()
    }

    function resumeExpiration(notif) {
        if (!notif || !notif._expirationPauseDepth) return
        if (--notif._expirationPauseDepth > 0) return
        const remaining = notif._expirationRemaining
        notif._expirationPaused = false
        if (notif.popup && !notif.closed && remaining >= 0) {
            notif.expireTimer.interval = Math.max(1, remaining)
            notif.expireTimer.restart()
        }
    }

    /** Brings the notification to the top of the center's visible order. */
    function promote(notif) {
        if (!notif || notif.closed) return
        const index = root.list.indexOf(notif)
        if (index < 0) return
        if (index > 0) root.list = [notif].concat(root.list.filter(function(n) { return n !== notif }))
        root._bump()
    }

    function dismissGesture(notif) {
        if (notif && !notif.closed) notif.close()
    }

    // ---- state path (XDG) ----
    readonly property string stateBase: {
        var x = Quickshell.env("XDG_STATE_HOME")
        return (x && x.length > 0) ? x : (Quickshell.env("HOME") + "/.local/state")
    }
    readonly property string stateDir: stateBase + "/quickshell"
    readonly property string stateFile: stateDir + "/notifs.json"

    function shouldShowPopup() {
        return !root.dnd && !root.centerOpen
    }

    function toggleDnd() { root.dnd = !root.dnd; root._persistSoon() }

    function postLocal(summary, body, actions, localId, appIcon) {
        const item = notifComp.createObject(root, {
            popup: root.shouldShowPopup(), summary: summary, body: body,
            appName: "Azog", appIcon: appIcon || "system-software-update", notificationId: localId || "",
            actions: actions || []
        })
        root.list = [item].concat(root.list)
        root._bump()
    }

    /** Removes the whole visible history in a single operation. */
    function clearAll() {
        var ns = root.notClosed.slice()
        for (var i = 0; i < ns.length; i++) ns[i].close()
    }

    /** when opening the center: hides on-screen toasts (doesn't close them from the history). */
    function clearToasts() {
        for (var i = 0; i < root.list.length; i++) root.list[i].popup = false
    }

    onListChanged: if (root.loaded) _persistSoon()
    onDndChanged: if (root.loaded) _persistSoon()

    // ---- persistence ----
    function _persistSoon() {
        root.pendingSave = true
        if (root.stateReady) saveTimer.restart()
    }
    Timer {
        id: saveTimer
        interval: 1000
        repeat: false
        onTriggered: {
            if (!root.loaded || !root.stateReady || !root.pendingSave) return
            storage.setText(JSON.stringify({
                dnd: root.dnd,
                notifs: root.notClosed.map(function(n) { return n._serialize() })
            }))
            root.pendingSave = false
        }
    }

    // ---- D-Bus server ----
    NotificationServer {
        id: server
        keepOnReload: false
        actionsSupported: true
        bodySupported: true
        bodyMarkupSupported: true
        bodyHyperlinksSupported: true
        bodyImagesSupported: true
        imageSupported: true
        persistenceSupported: true
        onNotification: function(notif) {
            notif.tracked = true
            if (root.activityNotification(notif)) return
            var d = notifComp.createObject(root, {
                popup: root.shouldShowPopup(),
                notification: notif,
                notificationId: notif.id,
                summary: notif.summary,
                body: notif.body,
                appIcon: notif.appIcon,
                appName: notif.appName,
                image: notif.image,
                urgency: notif.urgency,
                resident: notif.resident,
                ephemeral: notif.transient,
                hasActionIcons: notif.hasActionIcons,
                expireTimeout: notif.expireTimeout,
                hints: notif.hints
            })
            // Without a toast (DND / center open) an ephemeral notice leaves no trace.
            if (d.ephemeral && !d.popup) { d.close(); return }
            root.list = [d].concat(root.list)
            root._bump()   // promote to activePopup if there isn't one active
        }
    }

    Component {
        id: activityTracker
        QtObject {
            id: tracker
            required property var notification
            required property var finish
            property Connections changes: Connections {
                target: tracker.notification
                function onHintsChanged() { Activities.notification(tracker.notification) }
                function onSummaryChanged() { Activities.notification(tracker.notification) }
                function onBodyChanged() { Activities.notification(tracker.notification) }
                function onClosed(reason) {
                    tracker.finish(tracker.notification.id)
                    tracker.destroy()
                }
            }
        }
    }

    FileView {
        id: storage
        printErrors: false
        watchChanges: false
        // full path; the dir is created by the Process below
        path: root.stateFile
        onLoaded: {
            try {
                var data = JSON.parse(storage.text())
                if (data && data.dnd) root.dnd = true
                var arr = (data && data.notifs) ? data.notifs : []
                var rebuilt = []
                for (var i = 0; i < arr.length; i++) {
                    var s = arr[i]
                    var props = {
                        popup: false,                 // don't re-toast after reload
                        notification: null,           // display-only
                        notificationId: s.notificationId || s.id || "",
                        summary: s.summary || "",
                        body: s.body || "",
                        appIcon: s.appIcon || "",
                        appName: s.appName || "",
                        image: s.image || "",
                        urgency: s.urgency !== undefined ? s.urgency : NotificationUrgency.Normal,
                        resident: !!s.resident,
                        hasActionIcons: !!s.hasActionIcons,
                        expireTimeout: s.expireTimeout !== undefined ? s.expireTimeout : -1,
                        time: new Date(s.time || Date.now()),
                        actions: _restoreActionsText(s.actions, s.notificationId || s.id, s.appName)
                    }
                    rebuilt.push(notifComp.createObject(root, props))
                }
                rebuilt.sort(function(a, b) { return b.time.getTime() - a.time.getTime() })
                const live = root.list.filter(n => n.notification !== null)
                root.list = live.concat(rebuilt)
                if (live.length) root._persistSoon()
            } catch (e) { /* corrupt file→ start empty */ }
            root.loaded = true
        }
        onLoadFailed: function(err) {
            if (err === FileViewError.FileNotFound) {
                root.loaded = true
                root._persistSoon()
            }
        }
        function _restoreActionsText(a, notificationId, appName) {
            if (!a) return []
            return a.map(function(x) {
                const localUpdate = appName === "Azog" && notificationId === "isla:updates" && x.identifier === "updates"
                return { identifier: x.identifier || "", text: x.text || "",
                    invoke: function() { if (localUpdate) SystemUpdates.open() } }
            })
        }
    }

    // creates the state dir if it doesn't exist (one-shot)
    Process {
        running: true
        command: ["mkdir", "-p", root.stateDir]
        onExited: code => {
            root.stateReady = code === 0
            if (root.stateReady && root.pendingSave) saveTimer.restart()
        }
    }

    // ---- IPC for scripting (replaces swaync-client) ----
    // count()/popupCount() are also the E2E probe: a notify-send that makes them
    // go up = the NotificationServer→NotifData→Notifs.list chain is alive.
    IpcHandler {
        target: "notifctl"
        function clear(): void { root.clearAll() }
        function dismissAll(): void { root.clearAll() }
        function dnd(): bool { return root.dnd }
        function toggleDnd(): void { root.toggleDnd() }
        function enableDnd(): void { root.dnd = true; root._persistSoon() }
        function disableDnd(): void { root.dnd = false; root._persistSoon() }
        function count(): int { void root.listVersion; return root.notClosed.length }
        function popupCount(): int { void root.listVersion; return root.popups.length }
    }

    Component {
        id: notifComp
        NotifData {
            id: notifData
            property int _expirationPauseDepth: 0
            property int _expirationRemaining: 0
            property bool _expirationPaused: false
            property double _expirationStartedAt: Date.now()
            property int _expirationInterval: expireInterval
            readonly property Connections expirationTimerState: Connections {
                target: notifData.expireTimer
                function onRunningChanged() {
                    if (notifData.expireTimer.running && !notifData._expirationPaused) {
                        notifData._expirationStartedAt = Date.now()
                        notifData._expirationInterval = notifData.expireTimer.interval
                        notifData._expirationRemaining = notifData._expirationInterval
                    } else if (!notifData.expireTimer.running && !notifData._expirationPaused) {
                        notifData.expireTimer.interval = notifData.expireInterval
                    }
                }
                function onTriggered() { notifData.expireTimer.interval = notifData.expireInterval }
            }
        }
    }
}
