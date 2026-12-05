pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import "../components"
import "../Singletons"

Item {
    id: root
    property real s: 1
    property bool open: false
    property bool closing: false
    property real morphCloseness: 1
    property real morphRadius: 0
    property string screenName: ""
    property color bgColor: "transparent"
    readonly property real slotWidth: 42 * s
    readonly property string selectedTitle: WindowSwitcher.selected
        ? WindowSwitcher.selected.title || I18n.tr("Ventana sin título") : ""

    Accessible.role: Accessible.Pane
    Accessible.name: I18n.tr("Selector de ventanas")

    ListView {
        id: strip
        objectName: "switcherStrip"
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: -(title.implicitHeight + 6 * root.s) / 2
        readonly property int visibleSlots: Math.min(count, Math.floor((root.width - 28 * root.s + spacing) / (root.slotWidth + spacing)))
        width: Math.max(0, visibleSlots * (root.slotWidth + spacing) - spacing)
        height: root.slotWidth
        orientation: Qt.Horizontal
        spacing: 5 * root.s
        interactive: false
        clip: true
        model: WindowSwitcher.windows
        currentIndex: WindowSwitcher.selectedIndex

        delegate: Rectangle {
            id: tile
            required property var modelData
            readonly property bool selected: ListView.isCurrentItem
            readonly property var entry: modelData.app ? DesktopEntries.heuristicLookup(modelData.app) : null
            width: root.slotWidth
            height: width
            radius: Theme.radiusLg * root.s
            color: selected ? Theme.stateFill : Theme.surfaceContainer
            border.width: 1
            border.color: selected ? Theme.accent : "transparent"
            scale: selected && !Flags.reduceMotion ? 1.06 : 1
            Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeStandard } }
            Behavior on border.color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeStandard } }
            Behavior on scale { NumberAnimation { duration: Motion.fast; easing.type: Motion.easeStandard } }
            Accessible.role: Accessible.ListItem
            Accessible.name: modelData.title || I18n.tr("Ventana sin título")
            Accessible.selected: selected

            Image {
                id: appIcon
                anchors.centerIn: parent
                width: 24 * root.s
                height: width
                source: tile.modelData.app
                    ? Quickshell.iconPath(tile.entry?.icon || tile.modelData.app.toLowerCase(), true) : ""
                sourceSize: Qt.size(32, 32)
                visible: status === Image.Ready
                fillMode: Image.PreserveAspectFit
                Accessible.ignored: true
            }
            MaterialIcon {
                anchors.centerIn: parent
                visible: !appIcon.visible
                iconName: /terminal|kitty|alacritty|foot|wezterm|konsole/i.test(tile.modelData.app) ? Icons.iTerminal : "apps"
                color: tile.selected ? Theme.iconPrimary : Theme.iconSecondary
                font.pixelSize: 22 * root.s
            }
        }
    }

    Text {
        id: title
        objectName: "switcherTitle"
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: strip.bottom
        anchors.topMargin: 6 * root.s
        width: Math.max(0, root.width - 30 * root.s)
        text: root.selectedTitle
        textFormat: Text.PlainText
        horizontalAlignment: Text.AlignHCenter
        elide: Text.ElideRight
        color: Theme.foreground
        font.family: Theme.font
        font.pixelSize: Theme.fontSizeBody * root.s
    }
}
