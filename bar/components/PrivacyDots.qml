import QtQuick
import "../Singletons"

/**
 * Isla · PrivacyDots. Privacy indicators inside the pill's rest state,
 * with their own gap after the time: a round badge with the glyph of the
 * microphone (orange) or the camera (green). They enter and leave with a short spring
 * and the gap opens with them, so they never stick to the clock (SpringValue's
 * FrameAnimation only runs while it integrates; at rest there's no work). It receives data
 * through properties; the app name shows on hover and a click asks to
 * open Sound.
 */
Item {
    id: root
    property real s: 1
    property bool micActive: false
    property bool camActive: false
    property string micApp: ""
    property string camApp: ""
    readonly property real badge: (plain ? 19 : 16) * s
    // plain: only the glyph, sized to match the neighboring status icons.
    property bool plain: false
    property real gap: 7 * s
    readonly property bool hovered: mic.hovered || cam.hovered
    readonly property string hoverText: mic.hovered && micActive ? I18n.tr("Micrófono: %1").arg(micApp)
        : cam.hovered && camActive ? I18n.tr("Cámara: %1").arg(camApp) : ""
    readonly property alias micDot: mic
    readonly property alias camDot: cam
    signal activated(string kind)

    implicitWidth: row.width
    implicitHeight: plain ? 26 * s : badge
    visible: mic.amount > 0.02 || cam.amount > 0.02 || micActive || camActive

    component Dot: Item {
        id: slot
        property string kind: "mic"
        property color tint: "#ff9f0a"
        property string glyph: Icons.iMic
        property bool on: false
        readonly property real amount: pop.value
        readonly property bool hovered: area.containsMouse
        // The gap follows the spring without overshooting: the pill grows and doesn't jitter.
        width: Math.max(0, Math.min(1, amount)) * (root.badge + root.gap)
        height: root.badge
        Rectangle {
            objectName: slot.kind === "mic" ? "privacyMicShape" : "privacyCameraShape"
            x: root.gap
            anchors.verticalCenter: parent.verticalCenter
            width: root.badge
            height: root.badge
            radius: width / 2
            color: root.plain ? "transparent" : Qt.rgba(slot.tint.r, slot.tint.g, slot.tint.b, area.containsMouse ? 0.26 : 0.16)
            border.width: 0
            scale: slot.amount
            opacity: Math.min(1, slot.amount * 1.4)
            transformOrigin: Item.Center
            MaterialIcon {
                anchors.centerIn: parent
                iconName: slot.glyph
                color: slot.tint
                font.pixelSize: root.plain ? Theme.fontSizeBodyLg * root.s : 11 * root.s
            }
        }
        // Short spring with a slight bounce on entry.
        SpringValue {
            id: pop
            target: slot.on ? 1 : 0
            active: root.visible && (!Window.window || Window.window.visible)
            spring: Motion.strokeSpring.morph
            Component.onCompleted: snap()
        }
        MouseArea {
            id: area
            objectName: slot.kind === "mic" ? "privacyMicArea" : "privacyCameraArea"
            x: root.gap
            width: root.badge
            height: parent.height
            hoverEnabled: true
            enabled: slot.on
            cursorShape: Qt.PointingHandCursor
            onClicked: root.activated(slot.kind)
        }
    }

    Row {
        id: row
        anchors.verticalCenter: parent.verticalCenter
        Dot { id: mic; kind: "mic"; tint: "#ff9f0a"; glyph: Icons.iMic; on: root.micActive }
        Dot { id: cam; kind: "camera"; tint: "#30d158"; glyph: Icons.iCamera; on: root.camActive }
    }
}
