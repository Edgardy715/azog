import QtQuick
import QtQuick.Shapes
import "../../Singletons"
import "FileKinds.js" as Kinds

// The explorer's own icon family, drawn on a 64-unit box and scaled: a two-plate folder lit from
// above (back plate with tab, front plate with a soft vertical gradient) and a paper sheet with a
// folded corner. Documents show ruled lines, media and code a glyph in their type colour, and from
// 52 px up a small extension badge. Special folders (`glyph`) carry an embossed symbol.
Item {
    id: root
    property string kind: "file"
    property string name: ""
    property string glyph: ""          // symbol embossed on a folder (Descargas, Música…)
    property real size: 64
    readonly property bool folder: kind === "dir"

    // Fixed type hues, chosen to sit together on light paper in both themes (macOS-like: the type
    // reads from colour before the label). Folders follow the palette accent.
    readonly property color tint: ({
        pdf: "#e5484d", archive: "#d9922e", code: "#2fa88c", image: "#2e9e6a",
        video: "#8e6cef", audio: "#e5568e", text: "#3d7be0"
    })[kind] || "#8a8f98"
    readonly property bool ruled: kind === "text" || kind === "pdf" || kind === "file"
    readonly property string ext: folder ? "" : Kinds.typeOf(name, false).ext
    readonly property bool badge: !folder && size >= 52 && ext.length > 0 && ext.length <= 4
    readonly property color folderBase: Theme.accent

    implicitWidth: size
    implicitHeight: size
    Accessible.ignored: true

    Item {
        width: 64; height: 64
        scale: root.size / 64
        transformOrigin: Item.TopLeft

        // ---- folder --------------------------------------------------------
        Shape {
            visible: root.folder
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeWidth: 0
                fillColor: Qt.darker(root.folderBase, 1.32)
                startX: 4; startY: 15
                PathQuad { x: 8; y: 10; controlX: 4; controlY: 10 }
                PathLine { x: 22; y: 10 }
                PathQuad { x: 27; y: 13; controlX: 25; controlY: 10 }
                PathLine { x: 29; y: 14.5 }
                PathLine { x: 56; y: 14.5 }
                PathQuad { x: 60; y: 18.5; controlX: 60; controlY: 14.5 }
                PathLine { x: 60; y: 50 }
                PathQuad { x: 56; y: 54; controlX: 60; controlY: 54 }
                PathLine { x: 8; y: 54 }
                PathQuad { x: 4; y: 50; controlX: 4; controlY: 54 }
                PathLine { x: 4; y: 15 }
            }
        }
        Rectangle {
            visible: root.folder
            x: 4; y: 20; width: 56; height: 34
            radius: 5
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.lighter(root.folderBase, 1.10) }
                GradientStop { position: 1; color: Qt.darker(root.folderBase, 1.06) }
            }
            // Lip of the front plate: light catching its top edge.
            Rectangle {
                x: 3; y: 0.5; width: parent.width - 6; height: 1
                radius: 0.5
                color: Qt.rgba(1, 1, 1, 0.42)
            }
            Text {
                visible: root.glyph.length > 0
                anchors.centerIn: parent
                anchors.verticalCenterOffset: 1
                text: root.glyph
                font.family: "Material Symbols Rounded"
                font.variableAxes: ({ "FILL": 1, "wght": 500 })
                renderType: Text.CurveRendering
                font.pixelSize: 17
                color: Qt.alpha(Qt.darker(root.folderBase, 1.7), 0.62)
            }
        }

        // ---- document ------------------------------------------------------
        Shape {
            visible: !root.folder
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeWidth: 1
                strokeColor: Qt.rgba(0, 0, 0, 0.14)
                fillGradient: LinearGradient {
                    x1: 0; y1: 4; x2: 0; y2: 60
                    GradientStop { position: 0; color: "#fdfdfe" }
                    GradientStop { position: 1; color: "#e9ebf0" }
                }
                startX: 17; startY: 4
                PathLine { x: 39; y: 4 }
                PathLine { x: 51; y: 16 }
                PathLine { x: 51; y: 56 }
                PathQuad { x: 47; y: 60; controlX: 51; controlY: 60 }
                PathLine { x: 17; y: 60 }
                PathQuad { x: 13; y: 56; controlX: 13; controlY: 60 }
                PathLine { x: 13; y: 8 }
                PathQuad { x: 17; y: 4; controlX: 13; controlY: 4 }
            }
            // Folded corner.
            ShapePath {
                strokeWidth: 0
                fillColor: "#d3d7df"
                startX: 39; startY: 4
                PathLine { x: 39; y: 13 }
                PathQuad { x: 42; y: 16; controlX: 39; controlY: 16 }
                PathLine { x: 51; y: 16 }
                PathLine { x: 39; y: 4 }
            }
        }
        Column {
            visible: !root.folder && root.ruled
            x: 19; y: root.badge ? 22 : 24
            spacing: 4
            Repeater {
                model: root.badge ? 4 : 5
                Rectangle {
                    required property int index
                    width: index === (root.badge ? 3 : 4) ? 15 : 26
                    height: 1.6
                    radius: 0.8
                    color: Qt.rgba(0, 0, 0, 0.16)
                }
            }
        }
        Text {
            visible: !root.folder && !root.ruled
            anchors.horizontalCenter: parent.horizontalCenter
            y: (root.badge ? 30 : 34) - height / 2
            text: ({ code: "code", archive: "inventory_2", image: "landscape", video: "play_circle", audio: "music_note" })[root.kind] || "draft"
            font.family: "Material Symbols Rounded"
            font.variableAxes: ({ "FILL": 1, "wght": 500 })
            renderType: Text.CurveRendering
            font.pixelSize: 21
            color: root.tint
        }
        Rectangle {
            visible: root.badge
            anchors.horizontalCenter: parent.horizontalCenter
            y: 45
            width: Math.max(16, badgeText.implicitWidth + 7)
            height: 10
            radius: 3
            color: root.tint
            Text {
                id: badgeText
                anchors.centerIn: parent
                text: root.ext
                font.family: Theme.font
                font.pixelSize: 7
                font.weight: Font.Bold
                font.letterSpacing: 0.3
                color: "white"
            }
        }
    }
}
