import QtQuick
import QtQuick.Effects
import "../Singletons"

// Background of the Personalization previews: the current wallpaper,
// sharp as on the desktop and with a soft veil so the glass reads well.
// Without a wallpaper it is a surface tinted with the accent.
// Corners are rounded with a mask: inside a ClippingRectangle,
// a layered image was drawn as a narrow strip in the center.
Item {
    id: root
    property var previewPalette: Theme
    property real radius: 16
    property real veil: 0.18
    readonly property string path: IslaPalette.wallpaper || ""
    readonly property string url: !path ? "" : path.indexOf("file:") === 0 ? path
        : "file://" + path.split("/").map(encodeURIComponent).join("/")
    readonly property bool ready: image.status === Image.Ready
    layer.enabled: radius > 0
    layer.effect: MultiEffect { maskEnabled: true; maskSource: mask; maskThresholdMin: 0.5; maskSpreadAtMin: 1 }

    Rectangle {
        anchors.fill: parent
        visible: !root.ready
        gradient: Gradient {
            GradientStop { position: 0; color: Qt.tint(root.previewPalette.cardTop, Qt.alpha(root.previewPalette.accent, 0.16)) }
            GradientStop { position: 1; color: root.previewPalette.cardBot }
        }
    }
    Image {
        id: image
        objectName: "previewBackdropImage"
        anchors.fill: parent
        source: root.url
        sourceSize.width: 1280
        fillMode: Image.PreserveAspectCrop
        clip: true
        asynchronous: true
    }
    Rectangle {
        anchors.fill: parent
        color: root.previewPalette.dark ? Qt.rgba(0, 0, 0, root.veil) : Qt.rgba(1, 1, 1, root.veil * 0.6)
    }
    Item {
        id: mask
        anchors.fill: parent
        layer.enabled: root.radius > 0
        visible: false
        Rectangle { anchors.fill: parent; radius: root.radius }
    }
}
