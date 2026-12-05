import QtQuick
import QtQuick.Effects

// Clips its content with rounded corners using a mask. For
// previews with layers (blurs, shadows): inside a ClippingRectangle
// those layers were drawn wrongly.
Item {
    id: root
    property real radius: 12
    property color color: "transparent"
    layer.enabled: true
    layer.effect: MultiEffect { maskEnabled: true; maskSource: mask; maskThresholdMin: 0.5; maskSpreadAtMin: 1 }
    Rectangle { anchors.fill: parent; color: root.color; z: -1 }
    Item {
        id: mask
        anchors.fill: parent
        layer.enabled: true
        visible: false
        Rectangle { anchors.fill: parent; radius: root.radius }
    }
}
