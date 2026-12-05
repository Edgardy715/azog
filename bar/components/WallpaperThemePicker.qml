pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as Controls
import "../Singletons"

MotionButton {
    id: root
    property real s: 1
    property real availableBelow: 0
    property bool available: true
    readonly property alias menuOpen: menu.opened
    readonly property int selectedIndex: Themes.ids.indexOf(Themes.desired)
    readonly property string currentText: Themes.name(Themes.desired)
    readonly property real labelSize: Math.max(15, Theme.fontSizeBodyLg) * s
    readonly property real rowHeight: Math.max(36 * s, labelSize + 16 * s)

    function openMenu() {
        if (!enabled || !available || menu.visible) return
        options.currentIndex = Math.max(0, selectedIndex)
        menu.open()
    }

    function choose(index) {
        const mode = Themes.ids[index]
        if (available && mode && mode !== Themes.desired) Themes.choose(mode)
        menu.close()
    }

    Accessible.role: Accessible.ComboBox
    Accessible.name: I18n.tr("Tema de color") + " · " + currentText
    onClicked: root.openMenu()
    onAvailableChanged: if (!available) menu.close()
    onEnabledChanged: if (!enabled) menu.close()
    onVisibleChanged: if (!visible) menu.close()
    Keys.onDownPressed: root.openMenu()
    Keys.onUpPressed: root.openMenu()
    Keys.onReturnPressed: root.openMenu()
    Keys.onEnterPressed: root.openMenu()

    leftPadding: 11 * s
    rightPadding: leftPadding
    topPadding: 0
    bottomPadding: 0
    contentItem: ThemeLabel {
        mode: Themes.desired
        ink: Theme.foreground
        glyph: menu.visible ? "expand_less" : "expand_more"
    }
    background: Rectangle {
        radius: 11 * root.s
        color: Qt.tint(Theme.cardBot, Qt.alpha(Theme.foreground,
            root.down ? Theme.alphaWashStrong : root.hovered || menu.visible ? Theme.alphaWash : Theme.alphaFaint))
        border.width: root.activeFocus || menu.visible ? 2 : Theme.borderHairline
        border.color: root.activeFocus || menu.visible ? Theme.accent : Theme.border
    }

    Controls.Popup {
        id: menu
        objectName: "wallpaperThemePopover"
        x: 0
        y: root.height + 5 * root.s
        width: root.width
        height: Math.min(options.contentHeight, Math.max(root.rowHeight * 2, root.availableBelow - y - 10 * root.s - topPadding - bottomPadding)) + topPadding + bottomPadding
        padding: 6 * root.s
        focus: true
        closePolicy: Controls.Popup.CloseOnEscape | Controls.Popup.CloseOnPressOutsideParent
        transformOrigin: Item.TopLeft
        onAboutToShow: options.positionViewAtIndex(options.currentIndex, ListView.Contain)
        onOpened: options.forceActiveFocus()
        onClosed: if (root.enabled && root.visible) root.forceActiveFocus()
        background: Rectangle {
            radius: Theme.radiusLg * root.s
            color: Theme.cardBot
            border.color: Theme.outline
            border.width: Theme.borderHairline
        }
        enter: Transition {
            enabled: !Flags.reduceMotion
            NumberAnimation { property: "scale"; from: 0.96; to: 1; duration: Motion.fast; easing.type: Easing.OutCubic }
            NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Motion.fast; easing.type: Easing.OutCubic }
        }
        exit: Transition {
            enabled: !Flags.reduceMotion
            NumberAnimation { property: "scale"; from: 1; to: 0.96; duration: Motion.hover; easing.type: Easing.InCubic }
            NumberAnimation { property: "opacity"; from: 1; to: 0; duration: Motion.hover; easing.type: Easing.InCubic }
        }
        contentItem: ListView {
            id: options
            objectName: "wallpaperThemeOptions"
            clip: true
            focus: true
            keyNavigationEnabled: true
            keyNavigationWraps: true
            boundsBehavior: Flickable.StopAtBounds
            model: Themes.ids
            Controls.ScrollBar.vertical: Controls.ScrollBar { policy: Controls.ScrollBar.AsNeeded }
            Keys.onReturnPressed: root.choose(currentIndex)
            Keys.onEnterPressed: root.choose(currentIndex)
            Keys.onSpacePressed: root.choose(currentIndex)
            Keys.onEscapePressed: menu.close()
            delegate: MotionButton {
                id: option
                required property int index
                required property string modelData
                readonly property bool selected: index === root.selectedIndex
                readonly property bool highlightedByKeyboard: index === options.currentIndex
                readonly property color fill: selected ? Theme.accentContainer
                    : hovered ? Qt.tint(Theme.cardBot, Qt.alpha(Theme.foreground, Theme.alphaWash)) : Theme.cardBot
                readonly property color ink: Theme.stateInk(fill, fill, "transparent", "transparent",
                    selected ? Theme.accentContainerContent : Theme.foreground, Theme.foreground)
                width: options.width - (options.contentHeight > options.height ? 8 * root.s : 0)
                height: root.rowHeight
                focusPolicy: Qt.NoFocus
                Accessible.role: Accessible.RadioButton
                Accessible.name: Themes.name(modelData)
                Accessible.checkable: true
                Accessible.checked: selected
                onClicked: root.choose(index)
                leftPadding: 8 * root.s
                rightPadding: leftPadding
                topPadding: 0
                bottomPadding: 0
                contentItem: ThemeLabel {
                    mode: option.modelData
                    ink: option.ink
                    glyph: option.selected ? "check" : ""
                }
                background: Rectangle {
                    radius: 8 * root.s
                    color: option.fill
                    border.color: option.selected ? option.ink : Theme.accent
                    border.width: option.highlightedByKeyboard || option.hovered ? Theme.borderHairline : 0
                }
            }
        }
    }

    component ThemeLabel: Item {
        id: label
        required property string mode
        required property color ink
        required property string glyph
        readonly property var swatches: Themes.preview(Themes.definitions[mode]).swatches
        Accessible.ignored: true

        Row {
            id: dots
            anchors.verticalCenter: parent.verticalCenter
            spacing: 3 * root.s
            Repeater {
                model: label.swatches
                Rectangle {
                    required property string modelData
                    width: 9 * root.s
                    height: width
                    radius: width / 2
                    color: modelData
                    border.width: Theme.borderHairline
                    border.color: Qt.alpha(label.ink, Theme.alphaStrong)
                }
            }
        }
        Text {
            anchors.left: dots.right
            anchors.leftMargin: 9 * root.s
            anchors.right: icon.left
            anchors.rightMargin: 5 * root.s
            anchors.verticalCenter: parent.verticalCenter
            text: Themes.name(label.mode)
            color: label.ink
            font.family: Theme.font
            font.pixelSize: root.labelSize
            font.weight: Font.Medium
            elide: Text.ElideRight
        }
        MaterialIcon {
            id: icon
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: 17 * root.s
            visible: label.glyph !== ""
            iconName: label.glyph
            color: label.ink
            font.pixelSize: width
        }
    }
}
