import QtQuick
import "../../Singletons"
import "FileKinds.js" as Kinds
import "PathUtil.js" as PathUtil

// Preview and details of the selection. Leaf component: everything arrives as properties.
// `entry` is the one item shown ({name, path, isDir, size, modified}); with `count` > 1 the pane
// sums the selection instead. `details` comes from a stat call of the composition and may lag
// behind `entry`: it is only shown while its `path` matches.
Item {
    id: root

    property var entry: null
    property int count: 0
    property real totalSize: 0
    property var details: null              // {path, created, modified: Date|null, permissions, owner}
    property bool animate: true

    readonly property bool multiple: count > 1
    readonly property string name: entry ? entry.name : ""
    readonly property bool isDir: entry ? entry.isDir === true : false
    readonly property string kind: Kinds.kindOf(name, isDir)
    readonly property var type: Kinds.typeOf(name, isDir)
    readonly property bool detailsFresh: details !== null && entry !== null && details.path === entry.path

    function _date(value) {
        return value instanceof Date && !isNaN(value) ? value.toLocaleString(Regional.locale, "d MMM yyyy, HH:mm") : "—"
    }
    readonly property var rows: multiple ? [
        { label: "Elementos", value: String(count) },
        { label: "Tamaño", value: totalSize > 0 ? Kinds.formatSize(totalSize) : "—" }  // i18n: key
    ] : entry ? [
        { label: "Tipo", value: I18n.tr(type.label) + (type.ext.length ? " " + type.ext : "") },
        { label: "Tamaño", value: isDir ? "—" : Kinds.formatSize(entry.size) },  // i18n: key
        { label: "Modificado", value: _date(entry.modified instanceof Date ? entry.modified : detailsFresh ? details.modified : null) },
        { label: "Creado", value: detailsFresh ? _date(details.created) : "—" },
        { label: "Permisos", value: detailsFresh && details.permissions.length ? details.permissions : "—" },
        { label: "Propietario", value: detailsFresh && details.owner.length ? details.owner : "—" }
    ] : []

    implicitWidth: 240

    Flickable {
        anchors.fill: parent
        contentWidth: width
        contentHeight: content.height + Theme.spacingLg
        boundsBehavior: Flickable.StopAtBounds
        clip: true

        Column {
            id: content
            width: parent.width
            spacing: Theme.spacingLg

            Rectangle {
                id: previewBox
                objectName: "inspectorPreview"
                width: parent.width
                height: Math.round(width * 0.76)
                radius: Theme.radiusLg
                // Neutral well: the panel is already tinted, a second accent wash read as a dark slab.
                color: Qt.alpha(Theme.foreground, 0.035)
                clip: true
                FileIcon {
                    anchors.centerIn: parent
                    visible: !root.multiple
                    kind: root.kind
                    name: root.entry ? root.entry.name : ""
                    size: Math.min(112, Math.round(previewBox.height * 0.62))
                    opacity: 1 - preview.opacity
                }
                Text {
                    anchors.centerIn: parent
                    visible: root.multiple
                    text: "library_add_check"
                    font.family: "Material Symbols Rounded"
                    font.variableAxes: ({ "FILL": 1 })
                    renderType: Text.CurveRendering
                    font.pixelSize: 72
                    color: Theme.accent
                }
                Image {
                    id: preview
                    anchors.fill: parent
                    anchors.margins: Theme.spacingMd
                    source: root.visible && !root.multiple && root.kind === "image" && root.entry ? PathUtil.toUrl(root.entry.path) : ""
                    asynchronous: true
                    sourceSize: Qt.size(Math.round(previewBox.width * 2), Math.round(previewBox.height * 2))
                    fillMode: Image.PreserveAspectFit
                    opacity: 0
                    onStatusChanged: {
                        fade.stop()
                        if (status === Image.Ready && root.animate && !Flags.reduceMotion) fade.restart()
                        else opacity = status === Image.Ready ? 1 : 0
                    }
                    NumberAnimation { id: fade; target: preview; property: "opacity"; from: 0; to: 1; duration: Motion.fast; easing.type: Easing.OutCubic }
                }
            }

            Column {
                width: parent.width
                spacing: Theme.spacingSm
                Text {
                    id: title
                    objectName: "inspectorTitle"
                    width: parent.width
                    text: root.multiple ? I18n.tr("%1 seleccionados").replace("%1", root.count) : root.name
                    textFormat: Text.PlainText
                    wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                    maximumLineCount: 3
                    elide: Text.ElideMiddle
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSizeHeadline
                    font.weight: Font.DemiBold
                    font.letterSpacing: -0.3
                    color: Theme.foreground
                }
                Text {
                    width: parent.width
                    text: root.multiple ? "" : I18n.tr(root.type.label) + (root.type.ext.length ? " · " + root.type.ext : "")
                    visible: text.length > 0
                    wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSizeBody
                    color: Theme.iconSecondary
                }
            }

            Rectangle {
                width: parent.width
                height: 1
                color: Theme.border
            }
            Text {
                visible: root.rows.length > 0
                text: I18n.tr("Detalles")
                font.family: Theme.font
                font.pixelSize: Theme.fontSizeBody
                font.weight: Font.DemiBold
                color: Theme.iconSecondary
            }
            Column {
                width: parent.width
                spacing: Theme.spacingLg
                Repeater {
                    model: root.rows
                    delegate: Item {
                        id: row
                        required property var modelData
                        objectName: "detail_" + modelData.label
                        width: parent.width
                        height: Math.max(key.height, value.height)
                        Text {
                            id: key
                            width: parent.width * 0.43
                            text: I18n.tr(row.modelData.label)
                            textFormat: Text.PlainText
                            wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                            font.family: Theme.font
                            font.pixelSize: Theme.fontSizeSmall
                            color: Theme.iconSecondary
                        }
                        Text {
                            id: value
                            objectName: "value"
                            x: key.width + Theme.spacingSm
                            width: parent.width - x
                            horizontalAlignment: Text.AlignRight
                            text: row.modelData.value
                            textFormat: Text.PlainText
                            wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                            font.family: Theme.font
                            font.pixelSize: Theme.fontSizeBody
                            font.weight: Font.Medium
                            color: Theme.foreground
                        }
                    }
                }
            }
        }
    }
}
