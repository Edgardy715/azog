import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import "../Singletons"
import "../components/files/PathUtil.js" as PathUtil

// Region picker over the monitor's frozen image. Drag to choose,
// release to capture; Esc or right click cancel.
PanelWindow {
    id: window
    color: "transparent"
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "azog-region-picker"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

    property point origin: Qt.point(0, 0)
    property point current: Qt.point(0, 0)
    property bool dragging: false
    readonly property rect selection: Qt.rect(Math.min(origin.x, current.x), Math.min(origin.y, current.y),
        Math.abs(current.x - origin.x), Math.abs(current.y - origin.y))
    readonly property bool hasSelection: selection.width >= 2 && selection.height >= 2
    // The image is in physical pixels; the window, in logical ones.
    readonly property real ratio: frozen.implicitWidth > 0 && width > 0 ? frozen.implicitWidth / width : 1
    readonly property color shade: Qt.rgba(0, 0, 0, 0.42 * backdrop)

    // Flight of the thumbnail towards the island after release.
    property real flight: 0
    property rect flyFrom: Qt.rect(0, 0, 0, 0)
    // The travel starts fast (it looks like it comes out of the selection) and the size
    // shrinks smoothly down to the island's size.
    readonly property real flyTravel: 1 - Math.pow(1 - flight, 3)
    readonly property real flyEase: flight < 0.5 ? 4 * flight * flight * flight : 1 - Math.pow(-2 * flight + 2, 3) / 2
    readonly property real backdrop: 1 - Math.min(1, flight / 0.55)
    onFlightChanged: if (flight >= 0.15 && !Screenshot.landed) Screenshot.land()

    function finish(): void {
        if (!hasSelection || Screenshot.flying) return
        flyFrom = selection
        Screenshot.finishSelection(selection.x * ratio, selection.y * ratio,
            selection.width * ratio, selection.height * ratio)
        if (Flags.reduceMotion) Screenshot.releasePicker()
        else flyAnimation.start()
    }

    NumberAnimation {
        id: flyAnimation
        target: window; property: "flight"; from: 0; to: 1
        duration: Motion.emphasizedLarge
        onFinished: Screenshot.releasePicker()
    }

    Item {
        id: stage
        anchors.fill: parent
        focus: true
        opacity: frozen.status === Image.Ready ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Motion.fast; easing.type: Motion.easeStandard } }
        Keys.onEscapePressed: Screenshot.cancelSelection()
        Keys.onReturnPressed: window.finish()

        Image {
            id: frozen
            anchors.fill: parent
            opacity: window.backdrop
            source: Screenshot.frozenPath ? PathUtil.toUrl(Screenshot.frozenPath) : ""
            cache: false
            smooth: true
            fillMode: Image.Stretch
        }

        // Shadow around the selection; the chosen area stays clean.
        Rectangle { color: window.shade; x: 0; y: 0; width: parent.width; height: window.hasSelection ? window.selection.y : parent.height }
        Rectangle {
            visible: window.hasSelection
            color: window.shade
            x: 0; y: window.selection.y + window.selection.height
            width: parent.width; height: parent.height - y
        }
        Rectangle {
            visible: window.hasSelection
            color: window.shade
            x: 0; y: window.selection.y
            width: window.selection.x; height: window.selection.height
        }
        Rectangle {
            visible: window.hasSelection
            color: window.shade
            x: window.selection.x + window.selection.width; y: window.selection.y
            width: parent.width - x; height: window.selection.height
        }

        Rectangle {
            objectName: "regionSelection"
            visible: window.hasSelection && !Screenshot.flying
            x: window.selection.x - border.width; y: window.selection.y - border.width
            width: window.selection.width + 2 * border.width
            height: window.selection.height + 2 * border.width
            color: "transparent"
            radius: 2
            border.width: 2
            border.color: Theme.accent
        }

        // Size in real pixels next to the selection.
        Rectangle {
            visible: window.hasSelection && !Screenshot.flying
            readonly property real below: window.selection.y + window.selection.height + 8
            x: Math.max(8, Math.min(parent.width - width - 8, window.selection.x))
            y: below + height + 8 < parent.height ? below : window.selection.y - height - 8
            width: sizeText.implicitWidth + 2 * Theme.spacingMd
            height: sizeText.implicitHeight + 2 * Theme.spacingSm
            radius: height / 2
            color: Theme.cardTop
            border.width: 1
            border.color: Theme.border
            Text {
                id: sizeText
                anchors.centerIn: parent
                text: Math.round(window.selection.width * window.ratio) + " × " + Math.round(window.selection.height * window.ratio)
                color: Theme.foreground
                font.family: Theme.font
                font.pixelSize: Theme.fontSizeLabel
                font.weight: Font.Medium
                font.features: { "tnum": 1 }
            }
        }

        // Hint while there is no selection.
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 48
            width: hint.implicitWidth + 2 * Theme.spacingLg
            height: hint.implicitHeight + 2 * Theme.spacingMd
            radius: height / 2
            color: Theme.cardTop
            border.width: 1
            border.color: Theme.border
            opacity: window.dragging || Screenshot.flying ? 0 : 1
            Behavior on opacity { NumberAnimation { duration: Motion.fast; easing.type: Motion.easeStandard } }
            Text {
                id: hint
                anchors.centerIn: parent
                text: I18n.tr("Arrastra para capturar · Esc para cancelar")
                color: Theme.foreground
                font.family: Theme.font
                font.pixelSize: Theme.fontSizeBody
            }
        }

        // The thumbnail travels from the selection to the centre of the island and fades
        // while the island opens underneath with the capture.
        // Shadow of the thumbnail so it reads over any background.
        Rectangle {
            visible: flightThumb.visible
            x: flightThumb.x; y: flightThumb.y + 6
            width: flightThumb.width; height: flightThumb.height
            radius: flightThumb.radius
            color: Qt.rgba(0, 0, 0, 0.35 * flightThumb.opacity * window.flyTravel)
        }
        ClippingRectangle {
            id: flightThumb
            objectName: "regionFlight"
            readonly property real landW: 72
            readonly property real landH: Math.max(24, landW * window.flyFrom.height / Math.max(1, window.flyFrom.width))
            visible: Screenshot.flying && window.flyFrom.width > 0
            x: window.flyFrom.x + window.flyFrom.width / 2 - width / 2
               + ((parent.width - window.flyFrom.width) / 2 - window.flyFrom.x) * window.flyTravel
            y: window.flyFrom.y + (8 - window.flyFrom.y) * window.flyTravel
            width: window.flyFrom.width + (landW - window.flyFrom.width) * window.flyTravel
            height: window.flyFrom.height + (landH - window.flyFrom.height) * window.flyTravel
            radius: 2 + 10 * window.flyTravel
            opacity: 1 - Math.max(0, (window.flight - 0.85) / 0.15)
            color: "transparent"
            border.width: 1
            border.color: Qt.alpha(Theme.foreground, 0.45)
            Image {
                anchors.fill: parent
                source: frozen.source
                cache: false
                smooth: true
                sourceClipRect: Qt.rect(window.flyFrom.x * window.ratio, window.flyFrom.y * window.ratio,
                    window.flyFrom.width * window.ratio, window.flyFrom.height * window.ratio)
            }
        }

        MouseArea {
            enabled: !Screenshot.flying
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.CrossCursor
            onPressed: mouse => {
                if (mouse.button === Qt.RightButton) { Screenshot.cancelSelection(); return }
                window.origin = Qt.point(mouse.x, mouse.y)
                window.current = window.origin
                window.dragging = true
            }
            onPositionChanged: mouse => { if (window.dragging) window.current = Qt.point(mouse.x, mouse.y) }
            onReleased: mouse => {
                if (mouse.button !== Qt.LeftButton || !window.dragging) return
                window.dragging = false
                window.current = Qt.point(mouse.x, mouse.y)
                window.finish()
            }
        }
    }
}
