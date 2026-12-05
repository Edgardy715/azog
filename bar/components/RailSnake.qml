import QtQuick
import "../Singletons"

// Nokia Snake on a two-lane grid, four cells per desktop. The head steps cell by cell and the
// body follows its exact path; it never leaves the glass (at an edge the tail coils into the
// other lane). Long trips slither between lanes, reversing is a U-turn, and every trip ends on
// the centre lane. Occupied desktops are food, and the snake is as long as the food it has.
Item {
    id: art
    required property Item rail
    required property Item lens
    readonly property real s: rail.s
    readonly property real cy: height / 2
    readonly property real g: rail.slot / 4
    readonly property real seg: Math.max(3, g - Math.max(1, s))
    readonly property real ox: rail.navWidth + rail.inset
    readonly property int minCol: 1
    readonly property int maxCol: 4 * rail.count - 1
    readonly property int targetCol: 4 * Math.max(1, Math.min(rail.count, lens.destination)) - 2
    readonly property int fed: {
        let n = 0
        for (let id = 1; id <= rail.count; id++) if (rail.cellState(id).occupied) n++
        return n
    }
    readonly property int length: Math.min(7, 3 + fed)
    property var body: []
    property int heading: 1
    property int steps: 0
    property real gulp: -1
    property real tongue: 0
    property real crumbs: 0
    readonly property var head: body.length ? body[0] : ({ col: targetCol, lane: 0 })

    function px(col) { return ox + col * g }
    // Lane 0 runs through the food; lane 1 sits one cell above it.
    function py(lane) { return cy - lane * g }
    function clampCol(col) { return Math.max(minCol, Math.min(maxCol, col)) }
    // Lays the body behind the head; at an edge it turns into the other lane.
    function lay() {
        const cells = [{ col: clampCol(targetCol), lane: 0 }]
        let dir = -heading
        while (cells.length < length) {
            const last = cells[cells.length - 1]
            const col = last.col + dir
            if (col < minCol || col > maxCol) {
                cells.push({ col: last.col, lane: 1 - last.lane })
                dir = -dir
            } else {
                cells.push({ col: col, lane: last.lane })
            }
        }
        body = cells
    }
    function resize() {
        if (body.length === 0) { lay(); return }
        if (body.length > length) body = body.slice(0, length)
        else if (body.length < length) {
            // Grows from the tail: the new segment appears where the tail already is.
            const grown = body.slice()
            while (grown.length < length) grown.push(grown[grown.length - 1])
            body = grown
        }
    }
    function advance() {
        const at = head
        let next
        if (at.col === targetCol) {
            if (at.lane === 0) return
            next = { col: at.col, lane: 0 }
        } else {
            const dir = Math.sign(targetCol - at.col)
            const remaining = Math.abs(targetCol - at.col)
            if (dir !== heading) {
                next = { col: at.col, lane: 1 - at.lane }
                heading = dir
            } else if (remaining > 4 && steps % 4 === 3) {
                next = { col: at.col, lane: 1 - at.lane }
            } else {
                next = { col: at.col + dir, lane: at.lane }
            }
        }
        steps++
        body = [next].concat(body.slice(0, length - 1))
        if (next.col === targetCol && next.lane === 0) arrived()
    }
    function arrived() {
        steps = 0
        if (Flags.reduceMotion) return
        tongueFlick.restart()
        if (rail.cellState(lens.destination).occupied) {
            gulpAnim.restart()
            crumbAnim.restart()
        }
    }
    Component.onCompleted: lay()
    onTargetColChanged: if (Flags.reduceMotion || rail.docking || !visible) lay()
    // Cells are grid units: a rail that grows, shrinks or rescales keeps the snake where it is and
    // it walks on (Hyprland drops an empty desktop 6 the moment you leave it).
    onLengthChanged: resize()
    // Reduced motion stops the stepping timer: put the snake where it belongs at once.
    Connections {
        target: Flags
        function onReduceMotionChanged() { if (Flags.reduceMotion) art.lay() }
    }

    Timer {
        // ~30 cells/s: one desktop in about 130 ms.
        interval: 33; repeat: true
        running: art.visible && !Flags.reduceMotion && (art.head.col !== art.targetCol || art.head.lane !== 0)
        onTriggered: art.advance()
    }
    NumberAnimation { id: gulpAnim; target: art; property: "gulp"; from: 0; to: art.length + 1; duration: 340 }
    NumberAnimation { id: crumbAnim; target: art; property: "crumbs"; from: 0; to: 1; duration: 260; easing.type: Easing.OutCubic }
    SequentialAnimation {
        id: tongueFlick
        PauseAnimation { duration: 60 }
        NumberAnimation { target: art; property: "tongue"; to: 1; duration: 70 }
        NumberAnimation { target: art; property: "tongue"; to: 0.4; duration: 60 }
        NumberAnimation { target: art; property: "tongue"; to: 1; duration: 60 }
        NumberAnimation { target: art; property: "tongue"; to: 0; duration: 90 }
    }

    readonly property bool anyUrgent: {
        for (let id = 1; id <= rail.count; id++) if (rail.cellState(id).urgent) return true
        return false
    }
    QtObject {
        id: blink
        property real on: 1
    }
    // A few blinks when a desktop turns urgent, then a steady accent: nothing redraws at rest.
    onAnyUrgentChanged: if (anyUrgent && visible && !Flags.reduceMotion) urgentBlink.restart()
    SequentialAnimation {
        id: urgentBlink
        loops: 4
        onRunningChanged: if (!running) blink.on = 1
        PropertyAction { target: blink; property: "on"; value: 1 }
        PauseAnimation { duration: 420 }
        PropertyAction { target: blink; property: "on"; value: 0.25 }
        PauseAnimation { duration: 300 }
    }

    Repeater {
        model: art.rail.count
        Item {
            id: food
            required property int index
            readonly property int wsId: index + 1
            readonly property var ws: art.rail.cellState(wsId)
            readonly property real cx: art.rail.cellCenter(wsId)
            readonly property bool eaten: art.body.some(cell => cell.lane === 0 && Math.abs(art.px(cell.col) - cx) < art.g * 0.5)
            width: art.seg; height: art.seg
            x: cx - width / 2; y: art.cy - height / 2
            opacity: art.rail.cellExposure(wsId)
            Rectangle {
                readonly property real size: food.ws.occupied ? art.seg * 0.8 : 2 * art.s
                width: size; height: size
                anchors.centerIn: parent
                color: food.ws.urgent ? Theme.accent : Theme.foreground
                opacity: food.ws.occupied ? (food.ws.urgent ? blink.on : 0.62) : 0.34
                // Food comes back with a pop once the snake has moved off it.
                scale: food.eaten ? 0 : 1
                Behavior on scale {
                    enabled: !Flags.reduceMotion
                    NumberAnimation { duration: 200; easing.type: Easing.OutBack; easing.overshoot: 2.4 }
                }
            }
        }
    }

    // Crumbs: four pixels thrown out of the bite.
    Repeater {
        model: 4
        Rectangle {
            required property int index
            readonly property real angle: (index * 90 + 45) * Math.PI / 180
            visible: art.crumbs > 0 && art.crumbs < 1
            width: Math.max(1, art.s); height: width
            x: art.px(art.head.col) + Math.cos(angle) * 7 * art.s * art.crumbs - width / 2
            y: art.py(art.head.lane) + Math.sin(angle) * 6 * art.s * art.crumbs - height / 2
            color: Theme.foreground
            opacity: 1 - art.crumbs
        }
    }

    Repeater {
        model: art.body.length
        Rectangle {
            id: segment
            required property int index
            readonly property var cell: art.body[index] ?? art.head
            readonly property real swell: Math.max(0, 1 - Math.abs(index - art.gulp))
            // While the rail shrinks under it, the tail fades at the glass end instead of hanging out.
            readonly property real inside: Math.max(0, Math.min(1, (art.rail.width - art.rail.inset - art.px(cell.col)) / art.g))
            width: art.seg * (1 + 0.4 * swell); height: width
            x: art.px(cell.col) - width / 2
            y: art.py(cell.lane) - height / 2
            color: index === 0 ? Qt.lighter(Theme.accent, 1.08) : Theme.accent
            // Scales: alternate segments a touch darker, fading to the tail.
            opacity: (1 - index * 0.09) * (index % 2 ? 0.86 : 1) * inside
            Rectangle {
                visible: segment.index === 0
                width: Math.max(1, art.s); height: width
                x: art.heading > 0 ? parent.width - 2 * width : width
                y: width
                color: Theme.background
            }
            // Forked tongue on arrival.
            Rectangle {
                visible: segment.index === 0 && art.tongue > 0.01
                width: 3 * art.s * art.tongue; height: Math.max(1, art.s)
                x: art.heading > 0 ? parent.width : -width
                y: (parent.height - height) / 2
                color: "#e5383b"
            }
        }
    }
}
