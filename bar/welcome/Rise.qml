import QtQuick

// Block that settles into place. Entering is staggered by `order`; leaving is quick and unstaggered.
Item {
    id: root
    property bool shown: false
    property int order: 0
    property real travel: 22   // px, signed by the caller for direction
    property real fromY: travel
    default property alias content: holder.data
    implicitWidth: holder.childrenRect.width
    implicitHeight: holder.childrenRect.height
    opacity: 0
    enabled: shown   // hidden pages keep their layout but take no input

    Item { id: holder; width: parent.width; height: parent.height; transform: Translate { id: tr; y: root.fromY } }

    onShownChanged: shown ? enter.restart() : leave.restart()
    Component.onCompleted: if (shown) enter.restart()
    ParallelAnimation {
        id: enter
        SequentialAnimation {
            PauseAnimation { duration: Tok.d(140 + root.order * 70) }
            ParallelAnimation {
                NumberAnimation { target: root; property: "opacity"; to: 1; duration: Tok.d(520); easing.type: Easing.OutCubic }
                NumberAnimation { target: tr; property: "y"; from: root.fromY; to: 0; duration: Tok.d(760); easing.type: Easing.BezierSpline; easing.bezierCurve: Tok.outQuint }
            }
        }
    }
    ParallelAnimation {
        id: leave
        NumberAnimation { target: root; property: "opacity"; to: 0; duration: Tok.d(150); easing.type: Easing.InCubic }
        NumberAnimation { target: tr; property: "y"; to: -root.fromY * 0.45; duration: Tok.d(190); easing.type: Easing.InCubic }
    }
}
