import QtQuick

// Text that dissolves to its new value instead of snapping.
Text {
    id: root
    property string value: ""
    color: Tok.paper
    font.family: Tok.font
    renderType: Text.NativeRendering
    Component.onCompleted: text = value
    onValueChanged: if (text === "") text = value; else if (text !== value) swap.restart()
    SequentialAnimation {
        id: swap
        NumberAnimation { target: root; property: "opacity"; to: 0; duration: Tok.d(110); easing.type: Easing.OutCubic }
        ScriptAction { script: root.text = root.value }
        NumberAnimation { target: root; property: "opacity"; to: 1; duration: Tok.d(220); easing.type: Easing.OutCubic }
    }
}
