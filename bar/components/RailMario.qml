import QtQuick
import "../Singletons"

// ? blocks: occupied desktops are ? blocks, empty ones are spent brown blocks. A switch runs
// under the row: every block on the way gets a small knock, staggered like footsteps, and the
// destination takes the full hit and pops a spinning coin. A block that gains or loses its
// windows flips over into its new state.
Item {
    id: art
    required property Item rail
    required property Item lens
    readonly property real s: rail.s
    readonly property real cy: height / 2
    readonly property real block: Math.min(13 * s, rail.slot - 5 * s)
    // Footstep spacing of the knock wave.
    readonly property int stride: 45
    // Set once, then only by travel(): a binding would already hold the new desktop when it runs.
    property int lastActive: 0
    Component.onCompleted: lastActive = rail.activeId
    Connections {
        target: art.rail
        // Deferred: a switch to a new desktop can land before the rail has grown its block.
        function onActiveIdChanged() { Qt.callLater(art.travel) }
    }
    function travel() {
        const from = art.lastActive, to = art.rail.activeId
        art.lastActive = to
        if (from === to || Flags.reduceMotion || !art.visible || from < 1) return
        const dir = to > from ? 1 : -1
        const steps = Math.abs(to - from)
        for (let k = 1; k < steps; k++) blocks.itemAt(from - 1 + dir * k)?.knock((k - 1) * art.stride)
        blocks.itemAt(to - 1)?.strike(Math.max(0, steps - 1) * art.stride)
    }

    Repeater {
        id: blocks
        model: art.rail.count
        Item {
            id: cell
            required property int index
            readonly property int wsId: index + 1
            readonly property var ws: art.rail.cellState(wsId)
            readonly property bool active: art.rail.activeId === wsId
            readonly property bool hovered: art.rail.hoverId === wsId
            property real bump: 0
            property real coin: 0
            property real flip: 1
            property int delay: 0
            property bool ready: false
            readonly property bool full: ws.occupied
            Component.onCompleted: ready = true
            onFullChanged: if (ready && art.visible && !Flags.reduceMotion) flipAnim.restart()
            function knock(ms) { delay = ms; knockAnim.restart() }
            function strike(ms) { delay = ms; hit.restart() }
            x: art.rail.cellCenter(wsId) - art.block / 2
            y: art.cy - art.block / 2
            width: art.block; height: art.block
            opacity: art.rail.cellExposure(wsId)

            SequentialAnimation {
                id: knockAnim
                PauseAnimation { duration: cell.delay }
                NumberAnimation { target: cell; property: "bump"; to: 0.6; duration: 55; easing.type: Easing.OutQuad }
                NumberAnimation { target: cell; property: "bump"; to: 0; duration: 110; easing.type: Easing.InQuad }
            }
            SequentialAnimation {
                id: hit
                PauseAnimation { duration: cell.delay }
                ParallelAnimation {
                    SequentialAnimation {
                        NumberAnimation { target: cell; property: "bump"; to: 1; duration: 70; easing.type: Easing.OutQuad }
                        NumberAnimation { target: cell; property: "bump"; to: 0; duration: 150; easing.type: Easing.OutBounce }
                    }
                    NumberAnimation { target: cell; property: "coin"; from: 0; to: 1; duration: 620; easing.type: Easing.Linear }
                }
            }
            NumberAnimation { id: flipAnim; target: cell; property: "flip"; from: 0; to: 1; duration: 260; easing.type: Easing.OutBack; easing.overshoot: 2 }

            // Coin first so the block covers its launch.
            Rectangle {
                readonly property real rise: 1 - Math.pow(1 - Math.min(1, cell.coin / 0.55), 3)
                readonly property real fall: Math.max(0, (cell.coin - 0.55) / 0.45)
                visible: cell.coin > 0 && cell.coin < 1
                width: 6 * art.s; height: 9 * art.s
                radius: width / 2
                x: (art.block - width) / 2
                y: -height * 0.2 - 15 * art.s * rise + 5 * art.s * fall * fall
                opacity: 1 - fall
                color: "#ffd54a"
                border.width: Math.max(1, 0.9 * art.s)
                border.color: "#b07a0a"
                transform: Scale {
                    origin.x: 3 * art.s
                    xScale: Math.max(0.15, Math.abs(Math.cos(cell.coin * Math.PI * 4)))
                }
                Rectangle {
                    anchors.centerIn: parent
                    width: Math.max(1, art.s); height: parent.height * 0.45
                    color: "#b07a0a"
                }
            }

            Rectangle {
                id: face
                width: parent.width; height: parent.height
                y: -5 * art.s * cell.bump - (cell.hovered && !cell.active ? 2 * art.s : 0)
                Behavior on y { enabled: !Flags.reduceMotion && !hit.running && !knockAnim.running; NumberAnimation { duration: Motion.hover } }
                transform: Scale { origin.y: face.height / 2; yScale: Math.max(0.05, cell.flip) }
                radius: 2 * art.s
                scale: cell.active ? 1.08 : 0.92
                Behavior on scale { enabled: !Flags.reduceMotion; NumberAnimation { duration: Motion.standardSmall; easing.type: Easing.OutBack } }
                opacity: cell.active ? 1 : cell.ws.occupied ? 0.82 : 0.5
                color: cell.ws.occupied ? (cell.ws.urgent ? Qt.tint("#f7a823", Qt.alpha(Theme.accent, 0.5)) : "#f5a623") : "#8a5a2b"
                border.width: Math.max(1, art.s)
                border.color: cell.ws.occupied ? "#7a4300" : "#4a2c10"
                // Top-left bevel, as on the sprite.
                Rectangle {
                    x: parent.border.width; y: parent.border.width
                    width: parent.width - 2 * x; height: Math.max(1, art.s)
                    color: Qt.rgba(1, 1, 1, cell.ws.occupied ? 0.45 : 0.18)
                }
                Repeater {
                    model: 4
                    Rectangle {
                        required property int index
                        width: Math.max(1, art.s); height: width
                        x: index % 2 ? face.width - 2.6 * art.s - width / 2 : 2.6 * art.s - width / 2
                        y: index < 2 ? 2.6 * art.s - height / 2 : face.height - 2.6 * art.s - height / 2
                        color: Qt.rgba(0, 0, 0, 0.45)
                    }
                }
                Text {
                    anchors.centerIn: parent
                    anchors.verticalCenterOffset: 0.5 * art.s
                    visible: cell.ws.occupied
                    text: "?"
                    color: "#fff6dc"
                    style: Text.Raised
                    styleColor: "#7a4300"
                    font.family: Theme.fontDisplay
                    font.pixelSize: art.block * 0.74
                    font.weight: Font.Black
                }
            }
            // Ground shadow under the current block.
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                y: parent.height + 2 * art.s
                width: parent.width * (cell.active ? 0.9 : 0)
                height: Math.max(1, art.s); radius: height / 2
                color: Theme.accent
                opacity: 0.8
                Behavior on width { enabled: !Flags.reduceMotion; NumberAnimation { duration: Motion.standardSmall; easing.type: Easing.OutCubic } }
            }
        }
    }
}
