pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls

// Hover/focus explanation for a value (units, how it is measured). Fills its parent and only
// listens to hover, so clicks keep reaching the parent.
MouseArea {
    id: area
    property string text: ""
    anchors.fill: parent
    hoverEnabled: true
    acceptedButtons: Qt.NoButton
    ToolTip.text: text
    ToolTip.visible: text.length > 0 && containsMouse
    ToolTip.delay: 450
}
