pragma ComponentBehavior: Bound
import QtQuick
import "../components"
import "../Singletons"

// A miniature top bar made of the real pieces: the workspace
// rail, the island with its clock and desktop notice, and the
// status on the right. Cycles through desktops on its own while `live`; the rail
// also responds to the pointer. Only shows styles: it never switches desktop.
Item {
    id: root
    property var previewPalette: Theme
    property real s: 1
    property string workspaceStyle: Config.appearance.workspaceStyle
    property string flashStyle: Config.appearance.workspaceFlashStyle
    property bool compact: false
    property bool miniature: false
    property bool live: true
    property bool liveClock: true
    property bool showAvatar: true
    // Motion puts its own island on top, which opens and closes.
    property bool showIsland: true
    readonly property alias islandY: island.y
    // What is being picked stays in front; the rest steps aside a little.
    property string emphasis: "all"
    property int count: 6
    property int activeId: 2
    readonly property var occupied: ({ 1: { occupied: true }, 2: { occupied: true }, 4: { occupied: true }, 5: { occupied: true } })
    readonly property real topGap: 8 * s
    readonly property real coreH: 38 * s
    readonly property real padH: 18 * s
    readonly property real dim: 0.6

    function go(id) {
        if (id === activeId) return
        activeId = id
        bead.flashWorkspace(id)
    }
    // A long jump, a short one and one backwards: that shows how each style travels.
    readonly property var route: [2, 3, 5, 4, 1, 2, 6, 4]
    property int step: 0
    function advance() {
        step = (step + 1) % route.length
        go(route[step])
    }
    onWorkspaceStyleChanged: if (live) Qt.callLater(advance)
    onFlashStyleChanged: if (live) Qt.callLater(advance)
    Timer {
        interval: 1900
        repeat: true
        running: root.live && root.visible && !hold.running
        onTriggered: root.advance()
    }
    Timer { id: hold; interval: 6000 }
    Timer {
        interval: 20000
        repeat: true
        running: root.visible && root.liveClock
        triggeredOnStart: true
        onTriggered: bead.now = Regional.now()
    }

    implicitHeight: 48 * s + 2 * topGap

    // Detached: the rail on the left, the island in the center and the status on the right.
    TopWorkspaceRail {
        id: rail
        objectName: "previewWorkspaceRail"
        previewPalette: root.previewPalette
        visible: fits && !root.compact
        x: 26 * root.s
        y: root.topGap - 5 * root.s
        s: root.s
        miniature: root.miniature
        animateChanges: !root.miniature
        style: root.workspaceStyle
        count: root.count
        activeId: root.activeId
        occupied: root.occupied
        // Never under the island: the rail narrows before stepping on the clock.
        availableWidth: root.showIsland ? Math.max(0, Math.min(root.width * 0.42, island.x - x - (root.miniature ? 8 : 14) * root.s))
            : root.width * 0.42
        opacity: root.emphasis === "bead" ? root.dim : 1
        onWorkspaceRequested: id => { hold.restart(); root.go(id) }
    }

    Item {
        id: island
        objectName: "previewClockIsland"
        visible: root.showIsland
        readonly property real contentWidth: bead.implicitWidth + (root.compact
            ? inlineRail.width + statusRow.width + 36 * root.s : 0)
        width: contentWidth + root.padH * 2
        height: root.compact ? 48 * root.s : root.coreH
        x: (root.width - width) / 2
        y: root.topGap
        PillMaterial { previewPalette: root.previewPalette; s: root.s; morphRadius: island.height / 2 }
        TopWorkspaceRail {
            id: inlineRail
            previewPalette: root.previewPalette
            visible: root.compact
            x: root.padH - 8 * root.s
            anchors.verticalCenter: parent.verticalCenter
            s: root.s
            integration: 1
            style: root.workspaceStyle
            count: root.count
            activeId: root.activeId
            occupied: root.occupied
            availableWidth: root.width * 0.5
            onWorkspaceRequested: id => { hold.restart(); root.go(id) }
        }
        BeadRestStatus {
            id: bead
            previewPalette: root.previewPalette
            x: root.compact ? inlineRail.x + inlineRail.width + 18 * root.s : root.padH
            anchors.verticalCenter: parent.verticalCenter
            s: root.s
            coreH: root.coreH
            flashStyle: root.flashStyle
            opacity: root.emphasis === "rail" ? root.dim : 1
        }
        StatusIcons {
            id: statusRow
            visible: root.compact
            x: bead.x + bead.width + 18 * root.s
            anchors.verticalCenter: parent.verticalCenter
        }
    }

    Item {
        id: status
        visible: !root.compact
        width: statusGlass.width + (root.showAvatar ? 50 * root.s : 0)
        height: root.coreH
        x: root.width - width - 26 * root.s
        y: root.topGap
        opacity: root.emphasis === "all" ? 1 : root.dim
        Item {
            id: statusGlass
            width: icons.width + 24 * root.s
            height: parent.height
            PillMaterial { previewPalette: root.previewPalette; s: root.s; morphRadius: height / 2; mode: "lateral" }
            StatusIcons { id: icons; anchors.centerIn: parent; avatar: false }
        }
        Loader {
            active: root.showAvatar && !root.compact
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            sourceComponent: Avatar {}
        }
    }

    component Avatar: UserAvatar {
        width: 36 * root.s; height: width
        source: Config.userAvatarUrl
        name: Config.profile.displayName || Config.home.split("/").pop()
        fontFamily: Config.appearance.fontFamily
    }
    component StatusIcons: Row {
        id: statusIcons
        property bool avatar: true
        spacing: 10 * root.s
        Repeater {
            model: ["wifi", "volume_up", "battery_full"]
            MaterialIcon {
                required property string modelData
                anchors.verticalCenter: statusIcons.verticalCenter
                iconName: modelData
                font.pixelSize: 17 * root.s
                width: 17 * root.s; height: width
                color: root.previewPalette.foreground
                Accessible.ignored: true
            }
        }
        Loader {
            active: statusIcons.avatar && root.showAvatar && root.compact
            width: active ? 28 * root.s : 0
            height: width
            anchors.verticalCenter: statusIcons.verticalCenter
            sourceComponent: Avatar {}
        }
    }
}
