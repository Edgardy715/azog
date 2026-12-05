pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import "../components"
import "../Singletons"

// A Personalization style setting: title, an optional stage with the
// large preview and one card per option. Hovering an option tries it
// on the stage without picking it; clicking applies it as a preview until Save.
ColumnLayout {
    id: root
    required property string key
    property string section: "appearance"
    property string title: ""
    property string description: ""
    property Component stage: null
    property real stageHeight: 150
    property Component tile: null
    property real tileHeight: 64
    property real tileMinWidth: 150
    property bool interactiveTiles: false
    property bool liveTiles: false
    property bool live: true
    readonly property var field: Config.schema.sections[section][key]
    readonly property var options: field.options || []
    readonly property string value: Config[section][key]
    property string probing: ""
    readonly property string shown: probing || value
    function labelOf(option) {
        const i = options.indexOf(option)
        return i < 0 ? option : I18n.tr((field.optionLabels || [])[i] || option)
    }
    signal failed(string message)
    signal edited()
    function choose(option) {
        if (!Config.loaded || Config.saving) return
        if (option === value) return
        const patch = {}
        patch[section] = {}
        patch[section][key] = option
        const result = Config.update(patch)
        if (!result.ok) failed(result.errors.join(" · "))
        else edited()
    }

    spacing: 14

    RowLayout {
        Layout.fillWidth: true
        spacing: 12
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4
            Text {
                Layout.fillWidth: true
                text: root.title
                elide: Text.ElideRight
                color: Theme.foreground
                font.family: Config.appearance.fontDisplayFamily
                font.pixelSize: 17 * Math.min(1.35, Config.appearance.fontScale)
                font.weight: Font.DemiBold
            }
            Text {
                Layout.fillWidth: true
                text: root.description
                wrapMode: Text.WordWrap
                color: Qt.alpha(Theme.foreground, Theme.alphaIconSec)
                font.family: Config.appearance.fontFamily
                font.pixelSize: Math.max(12, Theme.fontSizeBody)
            }
        }
    }

    Loader {
        id: stageLoader
        Layout.fillWidth: true
        Layout.preferredHeight: root.stageHeight
        active: root.stage !== null
        visible: active
        sourceComponent: root.stage
        onLoaded: {
            item.option = Qt.binding(() => root.shown)
            item.live = Qt.binding(() => root.live)
        }
        // What is shown: the option in use or the one being tried.
        Rectangle {
            id: caption
            anchors.left: parent.left; anchors.bottom: parent.bottom
            anchors.margins: 10
            height: 24
            width: captionText.implicitWidth + 22
            radius: height / 2
            color: Qt.rgba(0.03, 0.04, 0.05, 0.5)
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.08)
            Behavior on width { enabled: !Flags.reduceMotion; NumberAnimation { duration: Motion.standardSmall; easing.type: Motion.easeStandard } }
            Rectangle {
                id: dot
                x: 10; anchors.verticalCenter: parent.verticalCenter
                width: 6; height: 6; radius: 3
                color: root.probing && root.probing !== root.value ? Theme.accent : Qt.rgba(1, 1, 1, 0.75)
            }
            Text {
                id: captionText
                x: 22; anchors.verticalCenter: parent.verticalCenter
                text: (root.probing && root.probing !== root.value ? I18n.tr("Probando") : I18n.tr("En uso")) + " · " + root.labelOf(root.shown)
                color: Qt.rgba(1, 1, 1, 0.92)
                font.family: Config.appearance.fontFamily
                font.pixelSize: 12
                font.weight: Font.Medium
            }
        }
    }

    GridLayout {
        id: grid
        Layout.fillWidth: true
        // Full rows: among the columns that fit (±1), the one that distributes without gaps wins.
        readonly property int fit: Math.max(1, Math.min(root.options.length, Math.floor((width + columnSpacing) / (root.tileMinWidth + columnSpacing))))
        columns: {
            const n = root.options.length
            for (const c of [grid.fit, grid.fit + 1, grid.fit - 1])
                if (c >= 2 && c <= n && n % c === 0) return c
            return grid.fit
        }
        columnSpacing: 10
        rowSpacing: 10
        Repeater {
            model: root.options
            OptionTile {
                required property string modelData
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                option: modelData
                label: root.labelOf(modelData)
                selected: root.value === modelData
                preview: root.tile
                previewHeight: root.tileHeight
                interactive: root.interactiveTiles
                alwaysLive: root.liveTiles
                pageLive: root.live
                onEngagedChanged: {
                    if (engaged) root.probing = option
                    else if (root.probing === option) root.probing = ""
                }
                onChosen: option => root.choose(option)
            }
        }
    }
}
