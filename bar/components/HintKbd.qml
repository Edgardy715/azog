import QtQuick
import QtQuick.Layouts
import "../Singletons"

/**
 * Isla · HintKbd. Mini keycap shown in the launcher footer: a
 * rounded rectangle with the glyph (↑↓ ↵ esc etc.) and a dim label ("abrir",
 * "navegar"). Same tone as the macOS Spotlight / PowerToys footer.
 * Color: dim (dark foreground) for the keycap, dim+0.7 for the label, so it
 * doesn't compete with the searchBox/listView.
 */
Item {
    id: root
    property string glyph: ""
    property string label: ""
    property real s: 1
    implicitHeight: Math.max(keycap.height, labelTxt.height)
    implicitWidth: keycap.width + (label.length ? labelTxt.anchors.leftMargin + labelTxt.implicitWidth : 0)

    Rectangle {
        id: keycap
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        width: Math.max(20 * root.s, glyphTxt.implicitWidth + 10 * root.s)
        height: 18 * root.s
        radius: Theme.radiusXs * root.s
        color: Qt.alpha(Theme.foreground, Theme.alphaFaint)
        border.color: Qt.alpha(Theme.foreground, Theme.alphaGlow)
        border.width: Theme.borderHairline

        Text {
            id: glyphTxt
            anchors.centerIn: parent
            text: root.glyph
            color: Theme.iconSecondary
            font.family: Theme.fontMono
            font.pixelSize: Theme.fontSizeSmall * root.s
            font.capitalization: Font.AllUppercase
        }
    }

    Text {
        id: labelTxt
        anchors.left: keycap.right
        anchors.leftMargin: 4 * root.s
        anchors.verticalCenter: parent.verticalCenter
        text: root.label
        color: Theme.iconSecondary
        font.family: Theme.font
        font.pixelSize: Theme.fontSizeSmall * root.s
    }
}
