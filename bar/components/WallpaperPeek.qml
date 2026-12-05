import QtQuick
import "../Singletons"

// Full-screen look at the wallpaper under the cursor of the selector, without applying it.
// Shown while Space or the preview is held; the overlay window already covers the monitor,
// so the image is cropped exactly as awww will fill it.
Item {
    id: root
    property real s: 1
    property bool shown: false
    property url source: ""
    // The selector's decode size: the same request is already in the pixmap cache, so this
    // layer is on screen at once while the full-resolution copy decodes behind it.
    property size previewSize: Qt.size(1280, 720)
    property string name: ""
    readonly property real presence: shown ? 1 : 0
    property real reveal: presence
    Behavior on reveal {
        enabled: !Flags.reduceMotion
        NumberAnimation { duration: root.shown ? Motion.emphasized : Motion.standardSmall; easing.type: Easing.OutCubic }
    }
    visible: reveal > 0.001
    opacity: reveal
    // Keeps the last image while fading out after release.
    property url held: ""
    onSourceChanged: if (source.toString().length) held = source
    onShownChanged: if (shown && source.toString().length) held = source

    Rectangle { anchors.fill: parent; color: "black" }

    Item {
        anchors.fill: parent
        // Settles from a slight zoom, like the preview opening up to fill the screen.
        scale: 1.035 - 0.035 * root.reveal
        Image {
            anchors.fill: parent
            source: root.visible ? root.held : ""
            sourceSize: root.previewSize
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: true
        }
        Image {
            id: full
            anchors.fill: parent
            source: root.visible ? root.held : ""
            sourceSize: Qt.size(Math.ceil(root.width), Math.ceil(root.height))
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            opacity: status === Image.Ready ? 1 : 0
            Behavior on opacity { enabled: !Flags.reduceMotion; NumberAnimation { duration: Motion.standard; easing.type: Motion.easeStandard } }
        }
    }

    Rectangle {
        objectName: "wallpaperPeekHint"
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 36 * root.s + 12 * root.s * (1 - root.reveal)
        width: hintRow.implicitWidth + 32 * root.s
        height: 40 * root.s
        radius: height / 2
        color: Qt.alpha(Theme.background, 0.78)
        border.width: Theme.borderHairline
        border.color: Qt.alpha(Theme.foreground, 0.14)
        Row {
            id: hintRow
            anchors.centerIn: parent
            spacing: 10 * root.s
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: root.name
                visible: text !== ""
                color: Theme.foreground
                font.family: Theme.font
                font.pixelSize: 14 * root.s
                font.weight: Font.DemiBold
            }
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                visible: root.name !== ""
                width: 4 * root.s; height: width; radius: width / 2
                color: Qt.alpha(Theme.foreground, 0.4)
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: I18n.tr("Suelta para volver")
                color: Qt.alpha(Theme.foreground, 0.78)
                font.family: Theme.font
                font.pixelSize: 14 * root.s
            }
        }
    }
}
