import QtQuick
import "../../Singletons"
import ".."
import "PathUtil.js" as PathUtil

// Places and drives: one quiet column, no headings, no usage bars. Places come first; mounted
// drives follow under a hairline. The current row is marked by a single accent pill that springs
// between rows (Motion.filesHighlightSpring, like the selection in the listing) and by its filled
// symbol; hover is a tonal wash. Leaf component: `places` and `drives` arrive as properties
// (see PlacesData) and a click leaves as navigateTo(path). Unmounted drives are dimmed and inert.
Item {
    id: root

    property var places: []        // [{name, path, icon}]
    property var drives: []        // [{name, path, mounted, size}]
    property string currentPath: ""
    // False while the window is hidden: the pill jumps instead of sliding.
    property bool animate: true
    signal navigateTo(string path)

    implicitWidth: 196

    readonly property real rowHeight: 34
    function hueOf(icon) {
        return ({ home: "#3b82f6", desktop_windows: "#14b8a6", description: "#f59e0b", download: "#22b35e",
                  music_note: "#ec4899", image: "#a855f7", movie: "#ef4444", usb: "#f97316" })[icon] || "#7b8190"
    }
    property Item activeRow: null
    // The old row may release before the new one claims (same navigation, either order). The
    // release is deferred so the pill sees one move, not off-then-on (which would place it at once).
    function _claim(row) {
        if (row.current) activeRow = row
        else if (activeRow === row) Qt.callLater(_recheck)
    }
    // Places arrive asynchronously and rows are laid out a moment after they claim: while the
    // list is settling the pill is placed at once, so it never sweeps down from the first row.
    property bool settling: true
    onPlacesChanged: { settling = true; settleTimer.restart() }
    onDrivesChanged: { settling = true; settleTimer.restart() }
    Timer { id: settleTimer; interval: 80; running: true; onTriggered: root.settling = false }
    function _recheck() { if (activeRow && !activeRow.current) activeRow = null }

    Flickable {
        id: flick
        anchors.fill: parent
        contentHeight: column.height
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        // The single "you are here" pill. It slides only between two visible rows; appearing,
        // disappearing or a hidden window place it at once.
        Rectangle {
            id: pill
            objectName: "sidebarHighlight"
            readonly property bool on: root.activeRow !== null
            property bool _was: false
            x: 0
            y: py.value
            width: column.width
            height: root.rowHeight
            radius: Theme.radiusLg
            color: Qt.alpha(Theme.accent, 0.16)
            opacity: on ? 1 : 0
            Behavior on opacity { enabled: root.animate && !Flags.reduceMotion; NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic } }
            function place() {
                if (!on) { _was = false; return }
                const goal = root.activeRow.y
                py.target = goal
                if (!_was || !root.animate || root.settling) py.snap(goal)
                _was = true
            }
            onOnChanged: place()
            Connections {
                target: root.activeRow
                ignoreUnknownSignals: true
                function onYChanged() { pill.place() }
            }
            SpringValue { id: py; spring: Motion.filesHighlightSpring; active: root.animate; settleDistance: 0.05; settleSpeed: 0.5 }
        }
        Connections {
            target: root
            function onActiveRowChanged() { pill.place() }
        }

        Column {
            id: column
            width: parent.width
            spacing: 2
            Repeater {
                model: root.places
                delegate: Row_ {
                    required property var modelData
                    label: I18n.tr(modelData.name)
                    icon: modelData.icon
                    enabledRow: true
                    current: PathUtil.normalize(root.currentPath) === PathUtil.normalize(modelData.path)
                    onActivated: root.navigateTo(modelData.path)
                }
            }
            Item {
                visible: root.drives.length > 0 && root.places.length > 0
                width: parent.width
                height: 17
                Rectangle {
                    x: Theme.spacingLg
                    width: parent.width - 2 * Theme.spacingLg
                    anchors.verticalCenter: parent.verticalCenter
                    height: 1
                    color: Qt.alpha(Theme.foreground, Theme.alphaHair)
                }
            }
            Repeater {
                model: root.drives
                delegate: Row_ {
                    required property var modelData
                    label: modelData.name
                    icon: /^\/(run\/)?media\//.test(modelData.path || "") ? "usb" : "hard_drive"
                    detail: modelData.mounted ? modelData.size : I18n.tr("No montada")
                    enabledRow: modelData.mounted
                    current: modelData.mounted && PathUtil.normalize(root.currentPath) === PathUtil.normalize(modelData.path)
                    onActivated: root.navigateTo(modelData.path)
                }
            }
        }
    }

    component Row_: Item {
        id: item
        property string label: ""
        property string icon: ""
        property string detail: ""
        property bool enabledRow: true
        property bool current: false
        signal activated()
        width: parent ? parent.width : 0
        height: root.rowHeight
        activeFocusOnTab: enabledRow
        Accessible.role: Accessible.Button
        Accessible.name: label + (detail.length ? ", " + detail : "")
        Accessible.onPressAction: if (enabledRow) activated()
        Keys.onReturnPressed: if (enabledRow) activated()
        Keys.onEnterPressed: if (enabledRow) activated()
        Keys.onSpacePressed: if (enabledRow) activated()
        opacity: enabledRow ? 1 : 0.45
        onCurrentChanged: root._claim(item)
        Component.onCompleted: root._claim(item)
        Component.onDestruction: if (root.activeRow === item) root.activeRow = null

        Rectangle {
            anchors.fill: parent
            radius: Theme.radiusLg
            color: Qt.alpha(Theme.foreground, area.containsMouse && item.enabledRow && !item.current ? Theme.alphaFaint : 0)
            border.width: item.activeFocus ? 1 : 0
            border.color: Qt.alpha(Theme.accent, Theme.alphaIconSec)
            Behavior on color { enabled: !Flags.reduceMotion; ColorAnimation { duration: Motion.hover } }
        }
        // Each place is a small colour tile with a filled white symbol, so the list reads by colour
        // first (the same idea as the file-type tints) instead of a column of grey outlines.
        Rectangle {
            id: tile
            x: Theme.spacingLg - 2
            anchors.verticalCenter: parent.verticalCenter
            width: 24; height: 24
            radius: 7
            readonly property color hue: root.hueOf(item.icon)
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.lighter(tile.hue, 1.18) }
                GradientStop { position: 1; color: Qt.darker(tile.hue, 1.12) }
            }
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.16)
            Text {
                anchors.centerIn: parent
                text: item.icon
                font.family: "Material Symbols Rounded"
                font.pixelSize: 15
                font.variableAxes: ({ "FILL": 1, "wght": 500 })
                renderType: Text.CurveRendering
                color: "white"
            }
        }
        Text {
            id: name
            x: 42
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(0, (detailText.visible ? detailText.x - Theme.spacingMd : parent.width - Theme.spacingLg) - x)
            text: item.label
            textFormat: Text.PlainText
            elide: Text.ElideRight
            font.family: Theme.font
            font.pixelSize: Theme.fontSizeBody
            font.weight: item.current ? Font.DemiBold : Font.Normal
            color: item.current ? Theme.foreground : Qt.alpha(Theme.foreground, 0.86)
        }
        Text {
            id: detailText
            visible: item.detail.length > 0
            anchors.right: parent.right
            anchors.rightMargin: Theme.spacingLg
            anchors.verticalCenter: parent.verticalCenter
            text: item.detail
            textFormat: Text.PlainText
            font.family: Theme.font
            font.pixelSize: Theme.fontSizeSmall
            color: Theme.iconSecondary
        }
        MouseArea {
            id: area
            anchors.fill: parent
            hoverEnabled: true
            enabled: item.enabledRow
            cursorShape: Qt.PointingHandCursor
            onClicked: item.activated()
        }
    }
}
