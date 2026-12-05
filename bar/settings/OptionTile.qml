pragma ComponentBehavior: Bound
import QtQuick
import "../components"
import "../Singletons"

// A style option as a card with its own miniature. Hovering or
// focusing it with the keyboard animates the miniature; clicking picks it.
// `interactive` leaves the pointer to the miniature (e.g. a draggable bar)
// and the card is picked from its footer.
Item {
    id: root
    required property string option
    required property string label
    property bool selected: false
    property Component preview: null
    property real previewHeight: 64
    property bool interactive: false
    // The miniature moves on its own even if nobody hovers it (the two-option ones).
    property bool alwaysLive: false
    property bool pageLive: true
    readonly property bool engaged: hit.containsMouse || hit.activeFocus || previewHover.hovered
    readonly property bool live: pageLive && (alwaysLive || engaged)
    signal chosen(string option)

    implicitHeight: previewHeight + 12 + footer.height

    Item {
        id: body
        anchors.fill: parent
        scale: hit.motion.visualScale
        Rectangle {
            anchors.fill: parent
            radius: 18
            color: root.selected ? Qt.alpha(Theme.accent, root.engaged ? 0.14 : 0.10)
                : Qt.alpha(Theme.foreground, root.engaged ? 0.065 : 0.035)
            border.width: root.selected ? 1.5 : 1
            border.color: root.selected ? Qt.alpha(Theme.accent, 0.78) : Qt.alpha(Theme.foreground, root.engaged ? 0.12 : 0.06)
            Behavior on color { ColorAnimation { duration: Motion.hover; easing.type: Motion.easeStandard } }
            Behavior on border.color { ColorAnimation { duration: Motion.standardSmall; easing.type: Motion.easeStandard } }
        }
        RoundedClip {
            id: well
            x: 6; y: 6
            width: parent.width - 12
            height: root.previewHeight
            radius: 13
            color: Theme.dark ? Qt.rgba(0, 0, 0, 0.18) : Qt.rgba(1, 1, 1, 0.45)
            Loader {
                id: previewLoader
                anchors.fill: parent
                sourceComponent: root.preview
                onLoaded: {
                    item.option = Qt.binding(() => root.option)
                    item.live = Qt.binding(() => root.live)
                }
            }
            HoverHandler { id: previewHover; enabled: root.interactive }
        }
        Item {
            id: footer
            y: well.y + well.height
            width: parent.width
            height: 38
            Text {
                anchors.left: parent.left; anchors.leftMargin: 14
                anchors.right: check.left; anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                text: root.label
                elide: Text.ElideRight
                color: root.selected ? Theme.foreground : Qt.alpha(Theme.foreground, 0.78)
                font.family: Config.appearance.fontFamily
                font.pixelSize: Math.max(12, Theme.fontSizeBody)
                font.weight: root.selected ? Font.DemiBold : Font.Normal
            }
            // Mark of the option in use: enters with a small bounce.
            Rectangle {
                id: check
                anchors.right: parent.right; anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                width: 18; height: 18; radius: 9
                color: root.selected ? Theme.accent : "transparent"
                border.width: root.selected ? 0 : 1.5
                border.color: Qt.alpha(Theme.foreground, root.engaged ? 0.4 : 0.22)
                MaterialIcon {
                    anchors.centerIn: parent
                    iconName: "check"
                    font.pixelSize: 13
                    color: Theme.primaryContent
                    scale: root.selected ? 1 : 0.3
                    opacity: root.selected ? 1 : 0
                    Behavior on scale { enabled: !Flags.reduceMotion; NumberAnimation { duration: Motion.standard; easing.type: Easing.OutBack } }
                    Behavior on opacity { NumberAnimation { duration: Motion.fast } }
                    Accessible.ignored: true
                }
            }
        }
    }
    MotionArea {
        id: hit
        objectName: "styleOption-" + root.option
        // With an interactive miniature only the footer picks; the rest of the pointer belongs to it.
        anchors.fill: parent
        anchors.topMargin: root.interactive ? footer.y : 0
        z: 10
        feedbackEnabled: false
        accessibleName: root.label
        Accessible.role: Accessible.RadioButton
        Accessible.checkable: true
        Accessible.checked: root.selected
        onClicked: root.chosen(root.option)
    }
}
