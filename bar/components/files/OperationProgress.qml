import QtQuick
import "../../Singletons"
import ".."

// Progress of the running file operation, in the status bar. Leaf component: the composition
// binds `busy`, `progress` (0..1) and `operation` (FileOps), and calls finish() from
// FileOps.finished. It appears only after `revealDelay` (a rename never flashes it). The fill
// follows the helper on a critical spring, so coarse progress events never jump; a soft sheen
// sweeps the fill while it works, and before the first measurement a short segment slides
// along the track instead (indeterminate). A finished copy or move fills the track, swaps the
// cancel button for a check that pops in, holds `holdMs` and fades. Nothing loops while hidden
// or idle; reduceMotion keeps the states and drops the motion (no sheen, no slide, no pop).
Item {
    id: root

    property bool busy: false
    property real progress: 0
    property string operation: ""
    // False while the window is hidden: every change lands at once and no loop runs.
    property bool active: true
    property int revealDelay: 150
    property int holdMs: 1200
    signal cancelRequested()

    // "idle" | "working" | "done"
    property string phase: "idle"
    readonly property bool shown: phase !== "idle"
    readonly property bool indeterminate: phase === "working" && progress <= 0
    readonly property bool cancelling: _cancelling
    readonly property real fill: fillSpring.value
    property bool _cancelling: false
    property string _op: ""
    readonly property bool _motion: active && !Flags.reduceMotion

    function _verb(op) {
        return ({ copy: I18n.tr("Copiando"), move: I18n.tr("Moviendo"), trash: I18n.tr("Moviendo a la papelera"),
                  undo: I18n.tr("Deshaciendo") })[op] || I18n.tr("Procesando")
    }
    function _past(op) {
        return ({ copy: I18n.tr("Copiado"), move: I18n.tr("Movido"), trash: I18n.tr("En la papelera"),
                  undo: I18n.tr("Deshecho") })[op] || I18n.tr("Hecho")
    }

    // Called by the composition for every finished job.
    function finish(op, ok) {
        _cancelling = false                    // a cancel belongs to the job that just ended
        if (busy) return                       // more work queued: keep the bar
        reveal.stop()
        const visibleOp = op === "copy" || op === "move"
        if (ok && (phase === "working" || visibleOp)) {
            _op = op
            if (phase === "idle") fillSpring.snap(0)
            phase = "done"
            _aim()
            if (_motion) pop.restart()
            hold.restart()
        } else {
            phase = "idle"
        }
        _cancelling = false
    }
    function requestCancel() {
        if (_cancelling || phase !== "working") return
        _cancelling = true
        cancelRequested()
    }

    function _aim() {
        const goal = phase === "done" ? 1 : Math.max(0, Math.min(1, progress))
        fillSpring.target = goal
        if (goal < fillSpring.value || !_motion) fillSpring.snap(goal)   // a new job starts empty
    }
    onProgressChanged: if (phase === "working") _aim()
    onBusyChanged: {
        if (busy) {
            hold.stop()
            if (phase === "done") { _start(); return }
            if (phase === "idle") reveal.restart()
        } else if (phase === "working" && !hold.running) {
            Qt.callLater(() => { if (!root.busy && root.phase === "working") root.phase = "idle" })
        }
    }
    onActiveChanged: if (!active && phase === "done") { hold.stop(); phase = "idle" }
    function _start() {
        _op = operation
        _cancelling = false
        phase = "working"
        fillSpring.target = Math.max(0, progress)
        fillSpring.snap(Math.max(0, progress))
    }
    onOperationChanged: if (phase === "working" && operation.length) _op = operation

    Timer { id: reveal; interval: root.revealDelay; onTriggered: if (root.busy) root._start() }
    Timer { id: hold; interval: root.holdMs; onTriggered: root.phase = "idle" }
    SpringValue { id: fillSpring; spring: Motion.filesProgressSpring; active: root._motion; settleDistance: 0.0005 }

    visible: opacity > 0.001
    opacity: shown ? 1 : 0
    Behavior on opacity { enabled: root._motion; NumberAnimation { duration: root.shown ? Motion.fast : 220; easing.type: Easing.OutCubic } }
    // Rises 3 px into place on entry; settles back without motion when leaving.
    transform: Translate { y: root.shown ? 0 : 3; Behavior on y { enabled: root._motion; NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic } } }

    Accessible.role: Accessible.ProgressBar
    Accessible.name: label.text

    TextMetrics { id: widest; font.family: Theme.font; font.pixelSize: Theme.fontSizeSmall; font.features: ({ "tnum": 1 }); text: root._verb("copy") + " · 100%" }
    Text {
        id: label
        objectName: "progressLabel"
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        // Never narrower than the widest usual text, so the track does not resize while it fills.
        width: Math.min(Math.max(implicitWidth, widest.width), parent.width * 0.45)
        elide: Text.ElideRight
        text: root.phase === "done" ? root._past(root._op)
            : root._cancelling ? I18n.tr("Cancelando…")
            : root.indeterminate ? root._verb(root._op) + "…"
            : root._verb(root._op) + " · " + Math.round(root.fill * 100) + "%"
        font.family: Theme.font
        font.pixelSize: Theme.fontSizeSmall
        font.features: ({ "tnum": 1 })
        color: root.phase === "done" ? Theme.foreground : Theme.iconSecondary
    }

    Rectangle {
        id: track
        objectName: "progressTrack"
        anchors.left: label.right
        anchors.leftMargin: Theme.spacingMd
        anchors.right: endSlot.left
        anchors.rightMargin: Theme.spacingMd
        anchors.verticalCenter: parent.verticalCenter
        height: 6
        radius: 3
        color: Qt.alpha(Theme.foreground, Theme.alphaSubtle)
        clip: true

        // Determinate fill (spring-driven) with a sheen sweeping it while the job runs.
        Rectangle {
            id: bar
            objectName: "progressFill"
            width: Math.max(root.fill > 0 ? height : 0, parent.width * root.fill)
            height: parent.height
            radius: height / 2
            color: Theme.accent
            clip: true
            opacity: root.indeterminate ? 0 : 1
            Behavior on opacity { enabled: root._motion; NumberAnimation { duration: Motion.fast } }
            Rectangle {
                id: sheen
                width: 48
                height: parent.height
                x: -width
                visible: sheenRun.running
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: Qt.rgba(1, 1, 1, 0) }
                    GradientStop { position: 0.5; color: Qt.rgba(1, 1, 1, 0.38) }
                    GradientStop { position: 1; color: Qt.rgba(1, 1, 1, 0) }
                }
                NumberAnimation on x {
                    id: sheenRun
                    running: root._motion && root.visible && root.phase === "working" && !root.indeterminate && !root._cancelling
                    from: -sheen.width
                    to: track.width
                    duration: 1400
                    loops: Animation.Infinite
                    easing.type: Easing.InOutSine
                }
            }
        }

        // Indeterminate: a short segment slides along the track until the first measurement.
        Rectangle {
            id: seg
            objectName: "progressIndeterminate"
            width: track.width * 0.3
            height: parent.height
            radius: height / 2
            color: Theme.accent
            x: root._motion ? -width : (track.width - width) / 2
            opacity: root.indeterminate ? (root._motion ? 1 : 0.55) : 0
            visible: opacity > 0.001
            Behavior on opacity { enabled: root._motion; NumberAnimation { duration: Motion.fast } }
            NumberAnimation on x {
                running: root._motion && root.visible && root.indeterminate
                from: -seg.width
                to: track.width
                duration: 1100
                loops: Animation.Infinite
                easing.type: Easing.InOutCubic
            }
        }
    }

    // Right end: a round cancel button while working, a check that pops in when done.
    Item {
        id: endSlot
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        width: 20
        height: 20

        Rectangle {
            id: cancelButton
            objectName: "progressCancel"
            anchors.fill: parent
            radius: width / 2
            visible: opacity > 0.001
            opacity: root.phase === "working" ? (root._cancelling ? 0.4 : 1) : 0
            Behavior on opacity { enabled: root._motion; NumberAnimation { duration: Motion.fast } }
            color: Qt.alpha(Theme.foreground, cancelArea.pressed ? Theme.alphaSoft : cancelArea.containsMouse ? Theme.alphaSubtle : Theme.alphaFaint)
            Behavior on color { enabled: root._motion; ColorAnimation { duration: Motion.hover } }
            scale: cancelArea.pressed ? Motion.pressScaleSmall : 1
            Behavior on scale { enabled: root._motion; NumberAnimation { duration: Motion.press; easing.type: Easing.OutCubic } }
            activeFocusOnTab: root.phase === "working"
            Accessible.role: Accessible.Button
            Accessible.name: I18n.tr("Cancelar")
            Accessible.onPressAction: root.requestCancel()
            Keys.onReturnPressed: root.requestCancel()
            Keys.onSpacePressed: root.requestCancel()
            border.width: activeFocus ? 1 : 0
            border.color: Qt.alpha(Theme.accent, Theme.alphaIconSec)
            Text {
                anchors.centerIn: parent
                text: "close"
                font.family: "Material Symbols Rounded"
                font.pixelSize: 13
                font.variableAxes: ({ "wght": 600 })
                renderType: Text.CurveRendering
                color: cancelArea.containsMouse ? Theme.foreground : Theme.iconSecondary
            }
            MouseArea {
                id: cancelArea
                anchors.fill: parent
                anchors.margins: -4
                hoverEnabled: true
                enabled: root.phase === "working" && !root._cancelling
                cursorShape: Qt.PointingHandCursor
                onClicked: root.requestCancel()
            }
        }

        Text {
            id: check
            objectName: "progressDone"
            anchors.centerIn: parent
            text: "check_circle"
            font.family: "Material Symbols Rounded"
            font.pixelSize: 19
            font.variableAxes: ({ "FILL": 1, "wght": 500 })
            renderType: Text.CurveRendering
            color: Theme.accent
            visible: root.phase === "done"
            ParallelAnimation {
                id: pop
                NumberAnimation { target: check; property: "scale"; from: 0.6; to: 1; duration: 360; easing.type: Easing.OutBack; easing.overshoot: 2.4 }
                NumberAnimation { target: check; property: "opacity"; from: 0; to: 1; duration: 140; easing.type: Easing.OutCubic }
                NumberAnimation { target: check; property: "rotation"; from: -25; to: 0; duration: 360; easing.type: Easing.OutCubic }
            }
            onVisibleChanged: if (!visible) { pop.stop(); scale = 1; opacity = 1; rotation = 0 }
        }
    }
}
