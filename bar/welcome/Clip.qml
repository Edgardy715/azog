import QtQuick
import QtQuick.Effects

// Clips its children to a rounded rectangle.
Item {
    id: r
    property real radius: 16
    default property alias content: src.data
    Item { id: src; anchors.fill: parent; layer.enabled: true; visible: false }
    Item { id: msk; anchors.fill: parent; layer.enabled: true; visible: false
        Rectangle { anchors.fill: parent; radius: r.radius } }
    MultiEffect { anchors.fill: parent; source: src; maskEnabled: true; maskSource: msk }
}
