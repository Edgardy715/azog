import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets
import "../"
import "../Singletons"
import "files/PathUtil.js" as PathUtil

// The island opened after a capture: thumbnail, confirmation and actions.
// Presentation only; whoever hosts it decides what to do with each signal.
Item {
    id: root
    property real s: 1
    property bool contentReady: false
    property string path: ""
    property size pixelSize: Qt.size(0, 0)
    readonly property bool hovered: hover.hovered
    signal openRequested()
    signal editRequested()
    signal deleteRequested()

    HoverHandler { id: hover }

    RowLayout {
        anchors.fill: parent
        spacing: 12 * root.s

        ClippingRectangle {
            id: thumb
            objectName: "captureThumbnail"
            Layout.alignment: Qt.AlignVCenter
            Layout.preferredHeight: 48 * root.s
            Layout.preferredWidth: Math.min(96 * root.s, Math.max(36 * root.s,
                height * (root.pixelSize.height > 0 ? root.pixelSize.width / root.pixelSize.height : 16 / 9)))
            radius: 10 * root.s
            color: Theme.surfaceContainer
            border.width: 1
            border.color: Qt.alpha(Theme.foreground, thumbArea.containsMouse ? 0.4 : 0.14)
            // The thumbnail "lands": it grows a little and settles when the island opens.
            scale: root.contentReady ? (thumbArea.pressed ? 0.96 : 1) : 0.82
            Behavior on scale { NumberAnimation { duration: Motion.standard; easing.type: Easing.OutBack } }
            Behavior on border.color { ColorAnimation { duration: Motion.fast } }
            Image {
                anchors.fill: parent
                source: root.path ? PathUtil.toUrl(root.path) : ""
                sourceSize: Qt.size(192, 192)
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: false
            }
            MouseArea {
                id: thumbArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                Accessible.role: Accessible.Button
                Accessible.name: I18n.tr("Abrir captura")
                onClicked: root.openRequested()
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: 2 * root.s
            Text {
                objectName: "captureTitle"
                Layout.fillWidth: true
                text: I18n.tr("Captura copiada")
                elide: Text.ElideRight
                color: Theme.foreground
                font.family: Theme.font
                font.pixelSize: Theme.fontSizeBody * root.s
                font.weight: Font.DemiBold
            }
            Text {
                Layout.fillWidth: true
                text: (root.pixelSize.width > 0 ? root.pixelSize.width + " × " + root.pixelSize.height + " · " : "")
                    + I18n.tr("Capturas")
                elide: Text.ElideRight
                color: Theme.iconSecondary
                font.family: Theme.font
                font.pixelSize: Theme.fontSizeLabel * root.s
                font.features: { "tnum": 1 }
            }
        }

        Row {
            Layout.alignment: Qt.AlignVCenter
            spacing: 2 * root.s
            CtrlBtn {
                objectName: "captureEdit"
                s: root.s; size: 34; iconName: "edit"
                accessibleName: I18n.tr("Editar captura")
                onClicked: root.editRequested()
            }
            CtrlBtn {
                objectName: "captureOpen"
                s: root.s; size: 34; iconName: "open_in_new"
                accessibleName: I18n.tr("Abrir captura")
                onClicked: root.openRequested()
            }
            CtrlBtn {
                objectName: "captureDelete"
                s: root.s; size: 34; iconName: "delete"
                accessibleName: I18n.tr("Borrar captura")
                onClicked: root.deleteRequested()
            }
        }
    }
}
