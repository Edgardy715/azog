import QtQuick
import Quickshell
import Quickshell.Services.Notifications

/** Per-notification model, based on caelestia NotifData.qml. Expiry hides the toast; restored ones are read-only.
 * close() waits for visible delegates to release their locks before removing the entry.
 */
QtObject {
    id: notif

    // ---- state / public API read by the delegates ----
    property bool popup
    property bool closed
    property var locks: new Set()
    property date time: new Date()
    property string timeStr: I18n.tr("ahora")

    // the live NotificationServer object, or null if restored from disk
    property var notification: null
    property string notificationId: ""
    property string summary: ""
    property string body: ""
    property string appName: ""
    property string appIcon: ""
    property string image: ""
    property int urgency: NotificationUrgency.Normal
    property bool resident: false
property bool ephemeral: false  // ephemeral notices (e.g. keyboard change): toast yes, history no
    property bool hasActionIcons: false
    property var actions: []        // [{identifier, text, invoke}]
    property var hints: ({})
    property real expireTimeout: -1

    readonly property bool isCritical: urgency === NotificationUrgency.Critical
    readonly property bool plainSummary: notificationId.startsWith("agenda:")
    /** Does the body carry <markup>? NotifCard decides; we expose it here once. */
    readonly property bool bodyIsRich: /[<&]/.test(body)

    // re-filter popups/notClosed in Notifs when popup/closed toggle
    // (QML doesn't re-evaluate bindings on changes to items in the list — we have to signal it).
    onPopupChanged: Notifs._bump()

    // ---- TOAST expiry (only hides, doesn't delete the history) ----
    readonly property int expireInterval: {
        if (notif.expireTimeout > 0) return notif.expireTimeout
        if (notif.isCritical)        return 0          // sticky
        return notif.urgency === NotificationUrgency.Low ? 4000 : 6000
    }
    readonly property Timer expireTimer: Timer {
        running: notif.popup && notif.expireInterval > 0 && !notif.isCritical
        interval: notif.expireInterval
        repeat: false
        onTriggered: notif.popup = false
    }

    // ---- relative clock ----
    readonly property Timer timeStrTimer: Timer {
        running: !notif.closed
        repeat: true
        interval: 5000
        onTriggered: notif.updateTimeStr()
    }
    function updateTimeStr() {
        var diff = Date.now() - notif.time.getTime()
        var m = Math.floor(diff / 60000)
        if (m < 1) { notif.timeStr = I18n.tr("ahora"); notif.timeStrTimer.interval = 5000; return }
        var h = Math.floor(m / 60), d = Math.floor(h / 24)
        if (d > 0)      { notif.timeStr = d + "d"; notif.timeStrTimer.interval = 3600000 }
        else if (h > 0) { notif.timeStr = h + "h"; notif.timeStrTimer.interval = 300000 }
        else            { notif.timeStr = m + "m"; notif.timeStrTimer.interval = m < 10 ? 30000 : 60000 }
    }

    // ---- live propagation of the real object (not restored ones) ----
    // QtObject has NO default property → each child is assigned to a named
    // prop (same pattern as expireTimer/timeStrTimer). Mirrors caelestia.
    readonly property Connections conn: Connections {
        enabled: notif.notification !== null
        target: notif.notification
        ignoreUnknownSignals: true
        function onSummaryChanged()        { notif.summary     = notif.notification.summary }
        function onBodyChanged()           { notif.body        = notif.notification.body }
        function onAppIconChanged()        { notif.appIcon     = notif.notification.appIcon }
        function onAppNameChanged()        { notif.appName     = notif.notification.appName }
        function onImageChanged()          { notif.image       = notif.notification.image }
        function onUrgencyChanged()        { notif.urgency     = notif.notification.urgency }
        function onResidentChanged()       { notif.resident    = notif.notification.resident }
        function onHasActionIconsChanged() { notif.hasActionIcons = notif.notification.hasActionIcons }
        function onExpireTimeoutChanged()  { notif.expireTimeout  = notif.notification.expireTimeout }
        function onActionsChanged()        { notif._mirrorActions() }
        function onClosed(reason)          { notif.close() }
    }

    function _mirrorActions() {
        if (!notif.notification) return
        notif.actions = notif.notification.actions.map(function(a) {
            return { identifier: a.identifier, text: a.text, invoke: function() { a.invoke() } }
        })
    }

    // ---- locks (keep it alive while a delegate is looking at it) ----
    function lock(item)   { notif.locks.add(item) }
    function unlock(item) {
        notif.locks.delete(item)
        if (notif.closed) notif.close()
    }

    /** Removes the notif from the list and releases. Respects locks: if a delegate still
     *  looks at it (toast + center share the notif), defers _remove/destroy to unlock.
     *  Reentry-safe: `dismiss()` can re-emit `closed` → Connections.onClosed →
     *  close() again. We decouple: we drop the live ref BEFORE dismiss, so
     *  the re-trigger arrives with notification=null and Connections.target=null ignores it. */
    property bool _done: false
    function close() {
        if (notif._done) return
        notif.closed = true
        Notifs._bump()
        if (notif.locks.size > 0) return    // defer: the last delegate's unlock() re-triggers
        notif._done = true
        var n = notif.notification
        if (n) notif.notification = null    // disconnects Connections (target=null) pre-dismiss
        Notifs._remove(notif)
        if (n) { try { n.dismiss() } catch (e) {} }
        notif.destroy()
    }

    /** persistable snapshot (no closures — invoke is dropped). */
    function _serialize() {
        return {
            notificationId: notif.notificationId,
            summary: notif.summary,
            body: notif.body,
            appIcon: notif.appIcon,
            appName: notif.appName,
            image: notif.image,
            urgency: notif.urgency,
            resident: notif.resident,
            hasActionIcons: notif.hasActionIcons,
            expireTimeout: notif.expireTimeout,
            time: notif.time.getTime(),
            actions: notif.actions.map(function(a) { return { identifier: a.identifier, text: a.text } })
        }
    }

    Component.onCompleted: {
        notif.updateTimeStr()
        if (!notif.notification) return     // restored from disk: everything already comes from props
        notif.notificationId  = notif.notification.id
        notif.summary         = notif.notification.summary
        notif.body            = notif.notification.body
        notif.appIcon         = notif.notification.appIcon
        notif.appName         = notif.notification.appName
        notif.image           = notif.notification.image
        notif.urgency         = notif.notification.urgency
        notif.resident        = notif.notification.resident
        notif.hasActionIcons  = notif.notification.hasActionIcons
        notif.expireTimeout   = notif.notification.expireTimeout
        notif.hints           = notif.notification.hints
        notif._mirrorActions()
    }
}
