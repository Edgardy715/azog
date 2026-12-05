import QtQuick
import "../../Singletons"

// Column titles of the list view. Leaf component: `columns` is the list's ListColumns layout and
// the sort state arrives as properties; a click leaves as sortRequested(field, reversed). Clicking
// the active column flips its direction, another column starts ascending.
Item {
    id: root

    property var columns: ({ size: null, type: null, modified: null, nameRight: width - 12 })
    property real nameX: 50                 // where the row labels start
    property string sortField: "name"
    property bool sortReversed: false
    signal sortRequested(string field, bool reversed)

    implicitHeight: 28

    readonly property var _titles: [
        { field: "name", text: "Nombre", rect: { x: nameX, width: columns.nameRight - nameX }, right: false },
        { field: "size", text: "Tamaño", rect: columns.size, right: true },  // i18n: key
        { field: "type", text: "Tipo", rect: columns.type, right: false },
        { field: "modified", text: "Modificado", rect: columns.modified, right: false }
    ]

    Repeater {
        model: root._titles
        delegate: Item {
            id: cell
            required property var modelData
            readonly property bool active: root.sortField === modelData.field
            objectName: "column_" + modelData.field
            visible: modelData.rect !== null
            x: visible ? modelData.rect.x : 0
            width: visible ? modelData.rect.width : 0
            height: root.height
            Row {
                anchors.verticalCenter: parent.verticalCenter
                anchors.right: cell.modelData.right ? parent.right : undefined
                spacing: 2
                layoutDirection: cell.modelData.right ? Qt.RightToLeft : Qt.LeftToRight
                Text {
                    text: I18n.tr(cell.modelData.text)
                    textFormat: Text.PlainText
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSizeBody
                    font.weight: cell.active ? Font.DemiBold : Font.Normal
                    color: Qt.alpha(Theme.foreground, cell.active ? Theme.alphaIconSec : Theme.alphaDisabled)
                }
                Text {
                    visible: cell.active
                    text: root.sortReversed ? "keyboard_arrow_down" : "keyboard_arrow_up"
                    font.family: "Material Symbols Rounded"
                    font.pixelSize: 16
                    color: Qt.alpha(Theme.foreground, Theme.alphaIconSec)
                }
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.sortRequested(cell.modelData.field, cell.active ? !root.sortReversed : false)
            }
        }
    }
    Rectangle {
        anchors.bottom: parent.bottom
        width: parent.width
        height: Theme.borderHairline
        color: Qt.alpha(Theme.foreground, Theme.alphaHair)
    }
}
