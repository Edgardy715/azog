import QtQuick
import "../Singletons"

// Portals: a blue and an orange portal open on either side. On a switch the old number falls
// into the portal ahead of it while the new one comes out of the other, so it travels through.
Item {
    id: root
    required property Item art
    readonly property real s: art.s
    readonly property real t: art.travel
    readonly property bool rolling: t > 0
    readonly property real outgoing: Math.pow(Math.min(1, t / 0.6), 2)
    readonly property real arriving: rolling ? 1 - Math.pow(1 - Math.max(0, (t - 0.3) / 0.7), 3) : art.reveal
    readonly property int dir: rolling ? art.direction : 1

    component Portal: Item {
        id: portal
        property color tone
        property real flare: 0
        width: 6 * root.s; height: 22 * root.s
        anchors.verticalCenter: parent.verticalCenter
        transform: Scale {
            origin.x: 3 * root.s; origin.y: 11 * root.s
            yScale: art.reveal
            xScale: 1 + 0.5 * portal.flare
        }
        Rectangle {
            anchors.centerIn: parent
            width: parent.width + 4 * root.s; height: parent.height + 4 * root.s
            radius: width / 2
            color: "transparent"
            border.width: root.s
            border.color: Qt.alpha(portal.tone, 0.28 + 0.4 * portal.flare)
        }
        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: Qt.alpha(portal.tone, 0.2 + 0.25 * portal.flare)
            border.width: 1.6 * root.s
            border.color: portal.tone
        }
    }
    Portal {
        id: blue
        x: 2 * root.s
        tone: "#2f8fff"
        flare: art.beat * (root.dir > 0 ? 0.6 : 1)
    }
    Portal {
        id: orange
        // Clear of the clock that follows the slot.
        x: root.width - width - 8 * root.s
        tone: "#ff7a1a"
        flare: art.beat * (root.dir > 0 ? 1 : 0.6)
    }
    Item {
        id: lane
        x: blue.x + blue.width / 2
        width: orange.x + orange.width / 2 - x
        height: parent.height
        clip: true
        readonly property real span: width / 2 + 8 * root.s
        Text {
            visible: root.rolling
            anchors.verticalCenter: parent.verticalCenter
            x: (lane.width - width) / 2 + root.dir * root.outgoing * lane.span
            text: art.fromText
            color: Theme.accent
            font.family: Theme.fontDisplay
            font.pixelSize: 13 * root.s
            font.weight: Font.DemiBold
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            x: (lane.width - width) / 2 - root.dir * (1 - root.arriving) * lane.span
            text: root.rolling ? art.toText : art.fromText
            color: Theme.accent
            font.family: Theme.fontDisplay
            font.pixelSize: 13 * root.s
            font.weight: Font.DemiBold
        }
    }
}
