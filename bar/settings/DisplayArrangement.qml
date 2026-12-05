pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import "../Singletons"

Rectangle {
    id: root
    required property var monitors
    required property string selectedName
    property bool editable: true
    property string primary: ""
    signal selected(string name)
    signal moved(string name, int x, int y)
    readonly property var activeMonitors: monitors.filter(m => !m.disabled)
    readonly property var bounds: {
        let left = 0, top = 0, right = 1, bottom = 1
        for (const monitor of activeMonitors) {
            const m = mirrorPlacement(monitor).source
            left = Math.min(left, m.x); top = Math.min(top, m.y)
            right = Math.max(right, m.x + logicalWidth(m)); bottom = Math.max(bottom, m.y + logicalHeight(m))
        }
        return {left: left, top: top, width: right - left, height: bottom - top}
    }
    readonly property real padding: Theme.spacingXxl
    readonly property real ratio: Math.min((width - padding * 2) / bounds.width, (height - padding * 2) / bounds.height)
    readonly property real offsetX: (width - bounds.width * ratio) / 2 - bounds.left * ratio
    readonly property real offsetY: (height - bounds.height * ratio) / 2 - bounds.top * ratio
    color: Qt.alpha(Theme.foreground, Theme.alphaFaint)
    radius: Theme.radiusLg
    clip: true
    function logicalWidth(m) { return (m.transform % 2 ? m.height : m.width) / m.scale }
    function logicalHeight(m) { return (m.transform % 2 ? m.width : m.height) / m.scale }
    function mirrorPlacement(m) {
        const visited = [m.name]
        let source = m
        while (source.mirror) {
            const next = activeMonitors.find(item => item.name === source.mirror)
            if (!next || visited.includes(next.name)) return {source: m, depth: 0}
            visited.push(next.name)
            source = next
        }
        return {source: source, depth: visited.length - 1}
    }
    function snap(name, x, y) {
        const m = monitors.find(item => item.name === name)
        const w = logicalWidth(m), h = logicalHeight(m), threshold = Theme.spacingXl / ratio
        let dx = threshold, dy = threshold, sx = x, sy = y
        for (const other of activeMonitors) {
            if (other.name === name || other.mirror) continue
            for (const edge of [other.x, other.x + logicalWidth(other)]) {
                for (const target of [edge, edge - w]) {
                    if (Math.abs(x - target) < dx) { dx = Math.abs(x - target); sx = target }
                }
            }
            for (const edge of [other.y, other.y + logicalHeight(other)]) {
                for (const target of [edge, edge - h]) {
                    if (Math.abs(y - target) < dy) { dy = Math.abs(y - target); sy = target }
                }
            }
        }
        return {x: Math.round(sx), y: Math.round(sy)}
    }
    Repeater {
        id: screens
        model: root.activeMonitors
        delegate: Rectangle {
            id: screen
            required property var modelData
            objectName: "displayRect-" + modelData.name
            readonly property bool chosen: root.selectedName === modelData.name
            readonly property bool mirrored: !!modelData.mirror
            readonly property var placement: root.mirrorPlacement(modelData)
            readonly property real stackOffset: Math.min(placement.depth, 3) * Theme.spacingSm
            readonly property real targetX: root.offsetX + placement.source.x * root.ratio + stackOffset
            readonly property real targetY: root.offsetY + placement.source.y * root.ratio + stackOffset
            property bool motionReady: false
            Component.onCompleted: motionReady = true
            x: targetX
            y: targetY
            z: placement.depth
            width: root.logicalWidth(placement.source) * root.ratio
            height: root.logicalHeight(placement.source) * root.ratio
            Behavior on x { enabled: screen.motionReady && root.visible && !Config.appearance.reduceMotion && !pointer.drag.active; SpringAnimation { spring: Motion.controlSpring; damping: Motion.controlDamping } }
            Behavior on y { enabled: screen.motionReady && root.visible && !Config.appearance.reduceMotion && !pointer.drag.active; SpringAnimation { spring: Motion.controlSpring; damping: Motion.controlDamping } }
            Behavior on width { enabled: screen.motionReady && root.visible && !Config.appearance.reduceMotion; SpringAnimation { spring: Motion.controlSpring; damping: Motion.controlDamping } }
            Behavior on height { enabled: screen.motionReady && root.visible && !Config.appearance.reduceMotion; SpringAnimation { spring: Motion.controlSpring; damping: Motion.controlDamping } }
            radius: Theme.radiusXs
            color: mirrored ? Qt.alpha(chosen ? Theme.accent : Theme.foreground, Theme.alphaWash)
                            : chosen ? Theme.accent : Qt.alpha(Theme.foreground, Theme.alphaWashStrong)
            border.width: activeFocus ? Theme.spacingXs : Theme.spacingXxs
            border.color: chosen ? Theme.accentStrong : Theme.foreground
            activeFocusOnTab: true
            Accessible.role: Accessible.Button
            Accessible.name: modelData.name
            Accessible.selected: chosen
            Accessible.description: mirrored ? I18n.tr("Duplica %1").arg(modelData.mirror)
                                              : I18n.tr("Arrastra para colocar. Usa las flechas para mover.")
            Accessible.onPressAction: root.selected(modelData.name)
            Keys.onSpacePressed: root.selected(modelData.name)
            Keys.onPressed: event => {
                const directions = { [Qt.Key_Left]: [-1, 0], [Qt.Key_Right]: [1, 0], [Qt.Key_Up]: [0, -1], [Qt.Key_Down]: [0, 1] }
                const d = directions[event.key]
                if (d && root.editable && !mirrored) {
                    root.selected(modelData.name)
                    root.moved(modelData.name, Math.round(modelData.x + d[0] * Theme.spacingXxl), Math.round(modelData.y + d[1] * Theme.spacingXxl))
                    event.accepted = true
                }
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                y: screen.mirrored ? parent.height - height - Theme.spacingSm : (parent.height - height) / 2
                width: parent.width - Theme.spacingMd
                text: screen.modelData.name + (screen.mirrored ? " → " + screen.modelData.mirror : "")
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                color: screen.chosen && !screen.mirrored ? Theme.primaryContent : Theme.foreground
                font.family: Config.appearance.fontFamily
                font.pixelSize: Theme.fontSizeBody
            }
            Text {
                objectName: "displayPrimaryMark-" + screen.modelData.name
                visible: root.primary === screen.modelData.name
                anchors.horizontalCenter: parent.horizontalCenter
                y: Theme.spacingSm
                width: parent.width - Theme.spacingMd
                text: I18n.tr("Pantalla principal")
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                color: screen.chosen && !screen.mirrored ? Theme.primaryContent : Theme.foreground
                font.family: Config.appearance.fontFamily
                font.pixelSize: Theme.fontSizeSmall
            }
            MouseArea {
                id: pointer
                anchors.fill: parent
                enabled: root.editable
                drag.target: screen.mirrored ? null : screen
                onPressed: { root.selected(screen.modelData.name); screen.forceActiveFocus() }
                onPositionChanged: {
                    if (!drag.active) return
                    const p = root.snap(screen.modelData.name, (screen.x - root.offsetX) / root.ratio, (screen.y - root.offsetY) / root.ratio)
                    screen.x = root.offsetX + p.x * root.ratio
                    screen.y = root.offsetY + p.y * root.ratio
                }
                onReleased: {
                    if (drag.active) {
                        const p = root.snap(screen.modelData.name, (screen.x - root.offsetX) / root.ratio, (screen.y - root.offsetY) / root.ratio)
                        root.moved(screen.modelData.name, p.x, p.y)
                    }
                    screen.x = Qt.binding(() => screen.targetX)
                    screen.y = Qt.binding(() => screen.targetY)
                }
                onCanceled: {
                    screen.x = Qt.binding(() => screen.targetX)
                    screen.y = Qt.binding(() => screen.targetY)
                }
            }
        }
    }
}
