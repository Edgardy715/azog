import QtQuick
import QtQuick.Controls.Basic
import "../../Singletons"
import ".."

MotionButton {
    id: root
    property string iconName: ""
    property string helpText: ""
    property bool selected: false
    property bool toggle: false
    property real iconSize: 20
    // Inside a segmented capsule the capsule draws the selection (a sliding thumb), so the
    // button itself stays clear when selected.
    property bool segmented: false
    implicitWidth: text.length ? contents.implicitWidth + 24 : 36
    implicitHeight: 36
    padding: 8
    opacity: enabled ? 1 : 0.38
    Accessible.name: text.length ? text : helpText
    Accessible.checkable: toggle
    Accessible.checked: selected
    ToolTip.text: helpText
    ToolTip.visible: helpText.length > 0 && (hovered || activeFocus)
    ToolTip.delay: 650
    background: Rectangle {
        radius: height / 2
        color: root.selected && !root.segmented ? Theme.secondaryContainer
            : root.selected ? "transparent"
            : root.down ? Qt.alpha(Theme.foreground, Theme.alphaSoft)
            : root.hovered || root.activeFocus ? Theme.tonalFill : "transparent"
        border.width: root.activeFocus ? 1 : 0
        border.color: Theme.accent
        Behavior on color { enabled: !Flags.reduceMotion; ColorAnimation { duration: Motion.hover } }
    }
    contentItem: Row {
        id: contents
        spacing: Theme.spacingMd
        MaterialIcon {
            anchors.verticalCenter: parent.verticalCenter
            iconName: root.iconName
            interaction: root.interaction
            font.pixelSize: root.iconSize
            color: root.selected && !root.segmented ? Theme.secondaryContainerContent
                : root.selected || root.hovered ? Theme.foreground : Qt.alpha(Theme.foreground, 0.78)
            Accessible.ignored: true
        }
        Text {
            visible: root.text.length > 0
            anchors.verticalCenter: parent.verticalCenter
            text: root.text
            textFormat: Text.PlainText
            font.family: Theme.font
            font.pixelSize: Theme.fontSizeBody
            font.weight: Font.Medium
            color: Theme.foreground
        }
    }
}
