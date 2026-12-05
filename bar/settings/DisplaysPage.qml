pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import "../Singletons"

ColumnLayout {
    id: root
    required property var controller
    property string selectedName: ""
    readonly property var monitors: controller.monitors
    readonly property var selectedMonitor: monitors.find(m => m.name === selectedName) || null
    readonly property bool editable: controller.available && !controller.busy
    readonly property string searchTerms: I18n.tr("Pantallas monitores resolución frecuencia Hz escala rotación VRR posición activa apagar duplicar espejo principal")
    readonly property var mirrorTargets: monitors.filter(m => !m.disabled && m.name !== selectedName).map(m => m.name)
    readonly property var modes: {
        const groups = {}
        for (const raw of selectedMonitor?.availableModes || []) {
            const match = /^(\d+x\d+)@([0-9.]+)(?:Hz)?$/.exec(raw)
            if (!match) continue
            if (!groups[match[1]]) groups[match[1]] = []
            if (!groups[match[1]].some(m => m.raw === raw)) groups[match[1]].push({raw: raw, hz: Number(match[2])})
        }
        for (const resolution of Object.keys(groups)) groups[resolution].sort((a, b) => b.hz - a.hz)
        return groups
    }
    readonly property string resolution: selectedMonitor ? selectedMonitor.width + "x" + selectedMonitor.height : ""
    readonly property var frequencies: modes[resolution] || []
    spacing: Theme.spacingXl
    function selectFirst() {
        if (!monitors.some(m => m.name === selectedName)) selectedName = monitors.length ? monitors[0].name : ""
    }
    onMonitorsChanged: selectFirst()
    Component.onCompleted: { selectFirst(); if (visible) controller.initialize() }
    onVisibleChanged: if (visible) controller.initialize()
    function field(type, label, value, extra) { return Object.assign({type: type, label: label, default: value}, extra || {}) }
    function change(key, value) { if (selectedMonitor) controller.update(selectedName, {[key]: value}) }
    function saveChanges() { controller.save() }

    RowLayout {
        Layout.fillWidth: true
        Text {
            Layout.fillWidth: true
            text: controller.available ? I18n.tr("Selecciona una pantalla para ajustarla") : I18n.tr("Pantallas no disponibles")
            font.family: Config.appearance.fontFamily; font.pixelSize: Theme.fontSizeBody
            color: Theme.foreground; wrapMode: Text.WordWrap
        }
        EdotsButton {
            objectName: "displaysRefresh"
            text: I18n.tr("Actualizar"); symbol: "refresh"
            enabled: !controller.busy
            onClicked: controller.refresh()
        }
    }
    ScrollView {
        id: scroll
        objectName: "displaysScroll"
        Layout.fillWidth: true; Layout.fillHeight: true
        clip: true
        contentWidth: availableWidth
        ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
        ColumnLayout {
            width: scroll.availableWidth
            spacing: Theme.spacingXl
            DisplayArrangement {
                objectName: "displayArrangement"
                Layout.fillWidth: true
                Layout.preferredHeight: Math.min(Theme.fontSizeCover * 5, scroll.availableHeight / 2)
                visible: root.monitors.length > 0
                monitors: root.monitors; selectedName: root.selectedName
                primary: root.controller.primary
                editable: root.editable
                onSelected: name => root.selectedName = name
                onMoved: (name, x, y) => root.controller.update(name, {x: x, y: y})
            }
            Text {
                Layout.fillWidth: true
                visible: root.controller.available && !root.monitors.length
                text: I18n.tr("No hay pantallas conectadas")
                color: Theme.foreground
                font.family: Config.appearance.fontFamily; font.pixelSize: Theme.fontSizeBody
            }
            Flow {
                objectName: "displaysList"
                Layout.fillWidth: true
                spacing: Theme.spacingMd
                Repeater {
                    model: root.monitors
                    Column {
                        id: card
                        required property var modelData
                        spacing: Theme.spacingSm
                        EdotsButton {
                            objectName: "displaySelect-" + card.modelData.name
                            text: card.modelData.name + " · " + (card.modelData.model || card.modelData.description || card.modelData.name)
                            accent: root.selectedName === card.modelData.name
                            Accessible.description: card.modelData.disabled ? I18n.tr("Apagada") : I18n.tr("Activa")
                            onClicked: root.selectedName = card.modelData.name
                        }
                        EdotsButton {
                            objectName: "displayPrimary-" + card.modelData.name
                            text: I18n.tr("Pantalla principal")
                            readonly property bool primaryDisplay: root.controller.primary === card.modelData.name
                            symbol: primaryDisplay ? "check" : ""
                            enabled: root.editable && !card.modelData.disabled && !primaryDisplay
                            flat: true
                            onClicked: root.controller.setPrimary(card.modelData.name)
                        }
                    }
                }
            }
            Repeater {
                model: root.selectedMonitor ? [
                    {key: "disabled", label: I18n.tr("Activa"), type: "boolean", value: !root.selectedMonitor.disabled},
                    {key: "resolution", label: I18n.tr("Resolución"), type: "string", value: root.resolution, options: Object.keys(root.modes)},
                    {key: "mode", label: I18n.tr("Frecuencia"), type: "string", value: root.selectedMonitor.mode, options: root.frequencies.map(m => m.raw), labels: root.frequencies.map(m => m.hz.toFixed(2) + " Hz")},
                    {key: "mirror", label: I18n.tr("Duplicar de"), type: "string", value: root.selectedMonitor.mirror || "", options: [""].concat(root.mirrorTargets), labels: [I18n.tr("Ninguna")].concat(root.mirrorTargets)},
                    {key: "scale", label: I18n.tr("Escala"), type: "number", value: root.selectedMonitor.scale, options: [1, 1.25, 1.5, 1.75, 2], labels: ["100 %", "125 %", "150 %", "175 %", "200 %"]},
                    {key: "transform", label: I18n.tr("Rotación"), type: "number", value: root.selectedMonitor.transform, options: [0, 1, 2, 3], labels: ["0°", "90°", "180°", "270°"]},
                    {key: "vrr", label: I18n.tr("Frecuencia variable (VRR)"), type: "boolean", value: root.selectedMonitor.vrrMode > 0}
                ] : []
                SettingRow {
                    required property var modelData
                    objectName: "displayField-" + modelData.key
                    Layout.fillWidth: true
                    fieldKey: modelData.key
                    value: modelData.value
                    field: root.field(modelData.type, modelData.label, value, {
                        control: modelData.options ? "choice" : "toggle",
                        options: modelData.options || [], optionLabels: modelData.labels || modelData.options || []})
                    editorEnabled: root.editable && (modelData.key === "disabled"
                        ? root.selectedMonitor.disabled || root.monitors.filter(m => !m.disabled).length > 1
                        : !root.selectedMonitor.disabled && (!modelData.options || modelData.options.length > 0))
                    reducedMotion: Config.appearance.reduceMotion
                    onChangeRequested: value => {
                        if (modelData.key === "resolution") root.change("mode", root.modes[value][0].raw)
                        else if (modelData.key === "disabled") root.change("disabled", !value)
                        else if (modelData.key === "vrr") root.change("vrr", value ? 1 : 0)
                        else root.change(modelData.key, value)
                    }
                }
            }
        }
    }
    Text {
        objectName: "displaysError"
        Layout.fillWidth: true
        visible: !!controller.error
        text: I18n.tr("No se pudo ajustar la pantalla: %1").arg(controller.error)
        color: Theme.error
        font.family: Config.appearance.fontFamily; font.pixelSize: Theme.fontSizeBody
        wrapMode: Text.WordWrap
        Accessible.role: Accessible.AlertMessage
    }
    ColumnLayout {
        objectName: "displaysConfirmation"
        visible: root.controller.dirty
        Layout.fillWidth: true
        spacing: Theme.spacingMd
        Text {
            Layout.fillWidth: true
            text: I18n.tr("¿Conservar cambios? Se revierte en %1 s").arg(root.controller.remaining)
            color: Theme.foreground
            font.family: Config.appearance.fontFamily; font.pixelSize: Theme.fontSizeBody
            wrapMode: Text.WordWrap
            Accessible.role: Accessible.AlertMessage
        }
        RowLayout {
            Layout.fillWidth: true
            Item { Layout.fillWidth: true }
            EdotsButton {
                objectName: "displaysDiscard"
                text: I18n.tr("Revertir"); enabled: !root.controller.busy
                onClicked: root.controller.discard()
            }
            EdotsButton {
                objectName: "displaysKeep"
                text: I18n.tr("Conservar"); symbol: "check"; accent: true
                enabled: root.editable
                onClicked: root.saveChanges()
            }
        }
    }
}
