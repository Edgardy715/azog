pragma ComponentBehavior: Bound
import QtQuick
import "../../Singletons"

// Tonal panel of the Performance Center: no border, no shadow (Theme.tonalFill, like the rest of
// Azog). Header = label (+ optional hint revealed on hover of the info glyph) and an optional
// value line; content goes into the default slot below the header.
Rectangle {
    id: card

    property string label: ""
    property string value: ""
    property string caption: ""
    property string hint: ""
    property color tint: Theme.accent
    // Material Symbols glyph shown, tinted, in place of the dot.
    property string icon: ""
    property int valuePixelSize: Theme.fontSizeHead
    // Short status chip beside the value (e.g. a sensor-reported limit reached). Empty = none.
    property string badgeText: ""
    property color badgeColor: Theme.error
    property real headerHeight: header.height
    default property alias content: body.data

    radius: Theme.radiusLg
    color: Theme.tonalFill

    Column {
        id: header
        x: Theme.spacingLg
        y: Theme.spacingMd
        width: parent.width - 2 * Theme.spacingLg
        spacing: 2
        Row {
            spacing: Theme.spacingSm
            Rectangle { visible: !card.icon; width: 6; height: 6; radius: 3; color: card.tint; anchors.verticalCenter: parent.verticalCenter }
            Text {
                visible: !!card.icon
                text: card.icon
                font.family: "Material Symbols Rounded"
                font.pixelSize: 16
                color: card.tint
                anchors.verticalCenter: parent.verticalCenter
            }
            Text {
                text: card.label
                font.family: Theme.font
                font.pixelSize: Theme.fontSizeSmall
                font.weight: Font.Medium
                color: Qt.alpha(Theme.foreground, Theme.alphaIconSec)
            }
            Text {
                id: info
                visible: card.hint.length > 0
                text: "info"
                font.family: "Material Symbols Rounded"
                font.pixelSize: 14
                color: Qt.alpha(Theme.foreground, infoArea.containsMouse ? Theme.alphaIconSec : Theme.alphaDisabled)
                anchors.verticalCenter: parent.verticalCenter
                MouseArea { id: infoArea; anchors.fill: parent; anchors.margins: -6; hoverEnabled: true }
            }
        }
        Row {
            visible: card.value.length > 0
            spacing: Theme.spacingMd
            Text {
                id: valueText
                text: card.value
                font.family: Theme.font
                font.pixelSize: card.valuePixelSize
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
                color: Theme.foreground
            }
            Rectangle {
                visible: card.badgeText.length > 0
                anchors.verticalCenter: valueText.verticalCenter
                width: badge.implicitWidth + 2 * Theme.spacingMd
                height: badge.implicitHeight + Theme.spacingSm
                radius: height / 2
                color: Qt.alpha(card.badgeColor, Theme.alphaSubtle)
                Text {
                    id: badge
                    anchors.centerIn: parent
                    text: card.badgeText
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSizeCaption
                    font.weight: Font.DemiBold
                    color: card.badgeColor
                }
            }
        }
        Text {
            visible: card.caption.length > 0
            width: parent.width
            text: card.caption
            elide: Text.ElideRight
            font.family: Theme.font
            font.pixelSize: Theme.fontSizeCaption
            font.features: { "tnum": 1 }
            color: Qt.alpha(Theme.foreground, Theme.alphaDisabled)
        }
    }

    Item {
        id: body
        x: Theme.spacingLg
        y: header.y + header.height + Theme.spacingMd
        width: parent.width - 2 * Theme.spacingLg
        height: parent.height - y - Theme.spacingMd
    }

    // Hint: a small tonal note above the content, faded in while the info glyph is hovered.
    Rectangle {
        z: 2
        x: Theme.spacingMd
        y: header.y + 22
        width: parent.width - 2 * Theme.spacingMd
        height: hintText.implicitHeight + 2 * Theme.spacingSm
        radius: Theme.radiusSm
        color: Theme.surfaceContainerHighest
        opacity: infoArea.containsMouse ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { enabled: !Flags.reduceMotion; NumberAnimation { duration: Motion.fast } }
        Text {
            id: hintText
            x: Theme.spacingSm; y: Theme.spacingSm
            width: parent.width - 2 * Theme.spacingSm
            text: card.hint
            wrapMode: Text.WordWrap
            font.family: Theme.font
            font.pixelSize: Theme.fontSizeCaption
            color: Theme.foreground
        }
    }
}
