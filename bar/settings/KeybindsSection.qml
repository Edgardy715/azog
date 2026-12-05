import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import "../Singletons"
import "KeyCapture.js" as KeyCapture

ColumnLayout {
    id: root
    objectName: "hyprlandKeybinds"
    property var binds: null
    property bool reducedMotion: false
    property string capturingId: ""
    property var expanded: ({})
    readonly property bool ready: !!binds && binds.binds.length > 0
    readonly property var groupList: ready ? KeyCapture.groups(binds.binds) : []
    visible: ready || (!!binds && binds.error.length > 0)
    spacing: 8

    function toggle(name) {
        const next = Object.assign({}, expanded)
        next[name] = !next[name]
        expanded = next
    }
    function startCapture(id) {
        capturingId = id
        capture.forceActiveFocus()
    }
    function stopCapture() {
        const id = capturingId
        capturingId = ""
        const button = id ? findButton(id) : null
        if (button) button.forceActiveFocus()
    }
    function findButton(id) {
        const queue = [root]
        while (queue.length) {
            const item = queue.shift()
            if (item.objectName === "hyprlandBindChange-" + id) return item
            for (const child of item.children) queue.push(child)
        }
        return null
    }

    // Invisible key sink: while a row is capturing, every key goes here.
    Item {
        id: capture
        objectName: "hyprlandKeyCapture"
        focus: root.capturingId !== ""
        Keys.onPressed: event => {
            event.accepted = true
            if (event.key === Qt.Key_Escape) { root.stopCapture(); return }
            const keys = KeyCapture.fromEvent(event.key, event.modifiers, event.nativeScanCode)
            if (keys === "") return
            const id = root.capturingId
            root.stopCapture()
            root.binds.setKey(id, keys)
        }
        onActiveFocusChanged: if (!activeFocus && root.capturingId !== "") root.capturingId = ""
    }

    RowLayout {
        Layout.fillWidth: true
        Text {
            Layout.fillWidth: true
            text: I18n.tr("Atajos de teclado")
            color: Theme.foreground; font.family: Config.appearance.fontFamily
            font.pixelSize: Theme.fontSizeBodyLg; font.weight: Font.DemiBold
            Accessible.role: Accessible.Heading; Accessible.name: text
        }
        EdotsButton {
            objectName: "hyprlandBindsResetAll"
            text: I18n.tr("Restaurar todos"); symbol: "restart_alt"
            enabled: !!root.binds && !root.binds.busy
            onClicked: root.binds.resetAll()
        }
    }
    Text {
        objectName: "hyprlandBindsConflicts"
        Layout.fillWidth: true
        visible: !!root.binds && root.binds.conflictCount > 0
        text: I18n.tr("Hay atajos repetidos: solo funcionará uno de cada pareja. Revisa los marcados.")
        color: Theme.error; font.family: Config.appearance.fontFamily; font.pixelSize: Theme.fontSizeBody
        wrapMode: Text.WordWrap
    }
    Text {
        objectName: "hyprlandBindsStatus"
        Layout.fillWidth: true
        visible: !!root.binds && root.binds.error.length > 0
        text: root.binds ? root.binds.error : ""
        color: Theme.error; font.family: Config.appearance.fontFamily; font.pixelSize: Theme.fontSizeBody
        wrapMode: Text.WordWrap
        Accessible.role: Accessible.StaticText; Accessible.name: text
    }
    Repeater {
        model: root.groupList
        ColumnLayout {
            id: group
            required property var modelData
            readonly property bool open: !!root.expanded[modelData.name]
            Layout.fillWidth: true
            spacing: 2
            AbstractButton {
                id: header
                objectName: "hyprlandBindGroup-" + group.modelData.name
                Layout.fillWidth: true
                implicitHeight: Math.max(44, Theme.fontSizeBodyLg * 1.5 + 18)
                activeFocusOnTab: true
                Accessible.role: Accessible.Button
                Accessible.name: group.modelData.name + " · " + I18n.tr("%1 atajos").arg(group.modelData.binds.length)
                Accessible.description: group.open ? I18n.tr("Contraer") : I18n.tr("Expandir")
                onClicked: root.toggle(group.modelData.name)
                contentItem: RowLayout {
                    spacing: 8
                    Text {
                        text: group.open ? "▾" : "▸"
                        color: Theme.foreground; font.pixelSize: Theme.fontSizeBodyLg
                        rotation: 0
                    }
                    Text {
                        Layout.fillWidth: true
                        text: group.modelData.name + "  ·  " + group.modelData.binds.length
                        color: Theme.foreground; font.family: Config.appearance.fontFamily
                        font.pixelSize: Theme.fontSizeBody; font.weight: Font.DemiBold
                    }
                }
                background: Rectangle {
                    radius: 10
                    color: header.visualFocus ? Qt.alpha(Theme.accent, Theme.alphaSubtle)
                        : header.hovered ? Qt.alpha(Theme.foreground, Theme.alphaHair) : "transparent"
                    border.width: header.visualFocus ? 2 : 0; border.color: Theme.accent
                    Behavior on color { enabled: !root.reducedMotion; ColorAnimation { duration: Motion.standardSmall } }
                }
            }
            Repeater {
                model: group.open ? group.modelData.binds : []
                RowLayout {
                    id: row
                    required property var modelData
                    readonly property bool capturing: root.capturingId === modelData.id
                    readonly property bool canEdit: KeyCapture.editable(modelData) && !!root.binds && !root.binds.busy
                    objectName: "hyprlandBind-" + modelData.id
                    Layout.fillWidth: true
                    Layout.leftMargin: 20
                    spacing: 10
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2
                        Text {
                            Layout.fillWidth: true
                            text: row.modelData.label
                            color: row.modelData.enabled ? Theme.foreground : Qt.alpha(Theme.foreground, 0.5)
                            font.family: Config.appearance.fontFamily; font.pixelSize: Theme.fontSizeBody
                            elide: Text.ElideRight
                        }
                        Text {
                            Layout.fillWidth: true
                            visible: row.modelData.conflicts.length > 0
                            text: I18n.tr("Choca con: %1").arg(row.modelData.conflicts.join(", "))
                            color: Theme.error; font.family: Config.appearance.fontFamily
                            font.pixelSize: Theme.fontSizeBody; wrapMode: Text.WordWrap
                        }
                    }
                    Row {
                        spacing: 4
                        visible: !row.capturing && row.modelData.enabled
                        Repeater {
                            model: KeyCapture.parts(row.modelData.key)
                            Rectangle {
                                required property string modelData
                                width: chip.implicitWidth + 14; height: chip.implicitHeight + 8
                                radius: 7
                                color: Qt.alpha(Theme.foreground, 0.1)
                                border.width: 1; border.color: Theme.border
                                Text {
                                    id: chip; anchors.centerIn: parent
                                    text: parent.modelData
                                    color: Theme.foreground; font.family: Config.appearance.fontFamily
                                    font.pixelSize: Theme.fontSizeBody
                                }
                            }
                        }
                    }
                    Text {
                        visible: !row.capturing && !row.modelData.enabled
                        text: I18n.tr("Desactivado")
                        color: Qt.alpha(Theme.foreground, 0.6)
                        font.family: Config.appearance.fontFamily; font.pixelSize: Theme.fontSizeBody
                    }
                    Text {
                        id: prompt
                        objectName: "hyprlandBindCapturePrompt"
                        visible: row.capturing
                        text: I18n.tr("Pulsa la combinación · Esc cancela")
                        color: Theme.accent; font.family: Config.appearance.fontFamily
                        font.pixelSize: Theme.fontSizeBody
                        SequentialAnimation on opacity {
                            running: row.capturing && !root.reducedMotion
                            loops: Animation.Infinite
                            NumberAnimation { to: 0.5; duration: 700; easing.type: Motion.easeStandard }
                            NumberAnimation { to: 1; duration: 700; easing.type: Motion.easeStandard }
                            onRunningChanged: if (!running) prompt.opacity = 1
                        }
                    }
                    EdotsButton {
                        objectName: "hyprlandBindChange-" + row.modelData.id
                        focusPolicy: Qt.TabFocus
                        text: row.capturing ? I18n.tr("Cancelar") : I18n.tr("Cambiar")
                        visible: KeyCapture.editable(row.modelData)
                        enabled: row.canEdit
                        Accessible.name: I18n.tr("Cambiar atajo de %1").arg(row.modelData.label)
                        onClicked: row.capturing ? root.stopCapture() : root.startCapture(row.modelData.id)
                    }
                    EdotsButton {
                        objectName: "hyprlandBindToggle-" + row.modelData.id
                        text: row.modelData.enabled ? I18n.tr("Desactivar") : I18n.tr("Activar")
                        enabled: !!root.binds && !root.binds.busy
                        Accessible.name: (row.modelData.enabled ? I18n.tr("Desactivar atajo de %1") : I18n.tr("Activar atajo de %1")).arg(row.modelData.label)
                        onClicked: row.modelData.enabled ? root.binds.disable(row.modelData.id) : root.binds.reset(row.modelData.id)
                    }
                    EdotsButton {
                        objectName: "hyprlandBindReset-" + row.modelData.id
                        visible: row.modelData.overridden && row.modelData.enabled
                        text: I18n.tr("Restaurar")
                        enabled: !!root.binds && !root.binds.busy
                        Accessible.name: I18n.tr("Restaurar atajo de %1").arg(row.modelData.label)
                        onClicked: root.binds.reset(row.modelData.id)
                    }
                }
            }
        }
    }
}
