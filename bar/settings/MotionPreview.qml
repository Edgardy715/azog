pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import "../components"
import "../kit"
import "../Singletons"

// Settings → Motion: a miniature desktop where the real island (its spring and
// its glass) opens into Music and Panel and returns to the clock. It cycles through
// the scenes on its own while in view; hovering a speed tries it here without
// picking it, and clicking it applies it to the whole desktop as a preview.
ColumnLayout {
    id: root
    property bool live: true
    // 0 rest, 1 music, 2 panel. Integer for compatibility with the test IPC.
    property int scene: 0
    property real stageHeight: 240
    property real tileHeight: 42
    signal failed(string message)
    signal edited()

    readonly property var sceneNames: ["rest", "media", "panel"]
    readonly property var speeds: [
        { option: "0.7", scale: 0.7, label: I18n.tr("Ágil") },
        { option: "1", scale: 1, label: I18n.tr("Natural") },
        { option: "1.4", scale: 1.4, label: I18n.tr("Pausado") }
    ]
    readonly property real current: Config.appearance.motionScale
    readonly property string currentOption: {
        for (const speed of speeds) if (Math.abs(current - speed.scale) < 0.01) return speed.option
        return ""
    }
    property string probing: ""
    readonly property real probeScale: {
        for (const speed of speeds) if (speed.option === probing) return speed.scale
        return current
    }
    readonly property bool reduced: Flags.reduceMotion
    function labelFor(option) {
        for (const speed of speeds) if (speed.option === option) return speed.label
        return I18n.tr("Personalizada") + " · ×" + current.toFixed(2).replace(/0$/, "")
    }
    function choose(option) {
        if (!Config.loaded || Config.saving || option === currentOption) return
        const speed = speeds.find(entry => entry.option === option)
        const result = Config.update({ appearance: { motionScale: speed.scale } })
        if (!result.ok) failed(result.errors.join(" · "))
        else edited()
    }

    // What the island shows: switches mid-crossfade so contents don't blend.
    property int displayed: 0
    property real exposure: 1
    onSceneChanged: {
        if (reduced || !live) { swap.stop(); displayed = scene; exposure = 1 }
        else swap.restart()
    }
    onLiveChanged: if (!live) { swap.stop(); displayed = scene; exposure = 1 }
    onReducedChanged: if (reduced) { swap.stop(); displayed = scene; exposure = 1 }
    SequentialAnimation {
        id: swap
        NumberAnimation { target: root; property: "exposure"; to: 0; duration: Math.round(90 * root.probeScale); easing.type: Easing.InQuad }
        ScriptAction { script: root.displayed = root.scene }
        NumberAnimation { target: root; property: "exposure"; to: 1; duration: Math.round(200 * root.probeScale); easing.type: Motion.easeStandard }
    }

    // Automatic tour: opens Music, moves to Panel and returns to the clock. Picking a
    // scene by hand pauses it for a while so it can be looked at.
    readonly property var route: [1, 2, 0]
    property int step: -1
    function advance() { step = (step + 1) % route.length; scene = route[step] }
    Timer {
        id: tour
        interval: Math.round(2300 * Math.max(0.7, root.probeScale))
        repeat: true
        running: root.live && !hold.running
        onTriggered: root.advance()
    }
    Timer { id: hold; interval: 7000 }
    function show(index) {
        hold.restart()
        step = route.indexOf(index)
        scene = index
    }
    // When trying a speed, the island repeats the gesture at that pace.
    onProbingChanged: if (probing && live) {
        hold.stop()
        advance()
        tour.restart()
    }

    spacing: 12

    Item {
        id: stage
        objectName: "motionStage"
        Layout.fillWidth: true
        Layout.preferredHeight: Math.round(root.stageHeight * bar.k)
        PreviewBackdrop { anchors.fill: parent; radius: 18; veil: 0.34 }

        // The real bar, scaled, with the rail and status slightly dimmed.
        Item {
            id: desk
            readonly property real k: bar.k
            width: stage.width / k
            height: stage.height / k
            scale: k
            transformOrigin: Item.TopLeft
            PreviewTopBar {
                id: bar
                // Proportions of a real screen: on a narrow stage everything shrinks
                // instead of the open island stepping on the rail and status.
                readonly property real k: Math.min(1, stage.width / 900)
                width: parent.width
                height: implicitHeight
                y: 6
                live: false
                showIsland: false
                emphasis: "bead"
                // The open island draws attention: the rest of the bar steps aside.
                opacity: root.scene === 0 ? 1 : 0.45
                Behavior on opacity { enabled: !root.reduced; NumberAnimation { duration: Motion.standard; easing.type: Motion.easeStandard } }
            }

            PillMorphMotion {
                id: morph
                objectName: "motionMorph"
                readonly property string name: root.sceneNames[root.scene]
                readonly property var size: ({
                    rest: [restContent.implicitWidth + 36, 38, 19],
                    media: [348, 112, 28],
                    panel: [304, 132, 30]
                })[name]
                x: Math.round((desk.width - width) / 2)
                y: bar.y + bar.topGap
                targetW: size[0]
                targetH: size[1]
                targetRadius: size[2]
                restW: restContent.implicitWidth + 36
                coreH: 38
                surfaceOpen: root.scene !== 0
                surfaceName: root.scene === 0 ? "" : name
                // Only Reduce motion: toggling it when showing the page re-evaluated the spring
                // inside its own change (loop warning in springOn).
                reduceMotion: root.reduced
                timeScale: Math.max(0.05, root.probeScale)
                morphDuration: Math.round(420 * root.probeScale * (root.reduced ? 0.28 : 1))

                PillMaterial { morphRadius: morph.radius; materialAccent: Theme.accent }

                BeadRestStatus {
                    id: restContent
                    anchors.centerIn: parent
                    coreH: 38
                    opacity: root.scene === 0 ? morph.restReturn : 0
                    visible: opacity > 0.01
                    Timer {
                        interval: 20000; repeat: true; triggeredOnStart: true
                        running: root.live
                        onTriggered: restContent.now = Regional.now()
                    }
                }

                // The content already has its final size and the island uncovers it as it grows,
                // as in the bar: so nothing gets squashed or cut off midway.
                Item {
                    anchors.fill: parent
                    clip: true
                    opacity: root.scene !== 0 ? morph.contentProgress * root.exposure : 0
                    visible: opacity > 0.01
                    MediaScene {
                        x: Math.round((parent.width - width) / 2); y: 16
                        width: 348 - 32; height: 112 - 32
                        visible: root.displayed === 1
                    }
                    PanelScene {
                        x: Math.round((parent.width - width) / 2); y: Math.round((132 - implicitHeight) / 2)
                        visible: root.displayed === 2
                    }
                }
            }
        }

        // Which pace is shown: the one in use or the one being tried.
        Rectangle {
            id: caption
            anchors.left: parent.left; anchors.bottom: parent.bottom
            anchors.margins: 12
            height: 28
            width: captionText.implicitWidth + 26
            radius: height / 2
            color: Qt.rgba(0.03, 0.04, 0.05, 0.5)
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.08)
            Behavior on width { enabled: !Flags.reduceMotion; NumberAnimation { duration: Motion.standardSmall; easing.type: Motion.easeStandard } }
            Rectangle {
                x: 11; anchors.verticalCenter: parent.verticalCenter
                width: 6; height: 6; radius: 3
                color: root.probing && root.probing !== root.currentOption ? Theme.accent : Qt.rgba(1, 1, 1, 0.75)
            }
            Text {
                id: captionText
                objectName: "motionCaption"
                x: 24; anchors.verticalCenter: parent.verticalCenter
                text: root.reduced ? I18n.tr("Movimiento reducido")
                    : (root.probing && root.probing !== root.currentOption ? I18n.tr("Probando") : I18n.tr("En uso"))
                      + " · " + root.labelFor(root.probing || root.currentOption)
                color: Qt.rgba(1, 1, 1, 0.92)
                font.family: Config.appearance.fontFamily
                font.pixelSize: 12
                font.weight: Font.Medium
            }
        }

        // Scenes: the same segmented control as the rest of Settings, over dark glass.
        Rectangle {
            anchors.right: parent.right; anchors.bottom: parent.bottom
            anchors.margins: 10
            width: scenes.implicitWidth + 4
            height: scenes.implicitHeight + 4
            radius: 17
            color: Qt.alpha(Theme.background, 0.72)
            border.width: 1
            border.color: Qt.alpha(Theme.foreground, 0.08)
            visible: stage.width >= caption.width + width + 34
            IslaSegmented {
                id: scenes
                objectName: "motionScenes"
                anchors.centerIn: parent
                inline: true
                options: root.sceneNames
                optionLabels: [I18n.tr("Reposo"), I18n.tr("Música"), I18n.tr("Panel")]
                current: root.sceneNames[root.scene]
                label: I18n.tr("Escena de la vista previa")
                onChosen: value => root.show(root.sceneNames.indexOf(value))
            }
        }
    }

    // Speed: three paces, each with its own miniature, like the Personalization options.
    GridLayout {
        Layout.fillWidth: true
        columns: 3
        columnSpacing: 10
        Repeater {
            model: root.speeds
            OptionTile {
                id: tile
                required property var modelData
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                option: modelData.option
                label: modelData.label
                selected: root.currentOption === modelData.option
                previewHeight: root.tileHeight
                pageLive: root.live
                preview: Component { SpeedSample { scaleFactor: tile.modelData.scale } }
                onEngagedChanged: {
                    if (engaged) root.probing = option
                    else if (root.probing === option) root.probing = ""
                }
                onChosen: option => root.choose(option)
            }
        }
    }

    // A tiny island that opens and closes at its option's pace.
    component SpeedSample: Item {
        id: sample
        property string option
        property bool live
        property real scaleFactor: 1
        property real open: 0
        readonly property int beat: Math.round(420 * scaleFactor)
        SequentialAnimation on open {
            running: sample.live && !Flags.reduceMotion
            loops: Animation.Infinite
            alwaysRunToEnd: true
            NumberAnimation { to: 1; duration: sample.beat; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.morphCurve }
            PauseAnimation { duration: Math.round(sample.beat * 0.9) }
            NumberAnimation { to: 0; duration: sample.beat; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.morphCurve }
            PauseAnimation { duration: Math.round(sample.beat * 0.9) }
        }
        Rectangle {
            anchors.centerIn: parent
            width: 40 + (Math.min(parent.width - 24, 132) - 40) * sample.open
            height: Math.min(parent.height - 8, 16 + 10 * sample.open)
            radius: height / 2
            color: Qt.tint(Qt.alpha(Theme.foreground, 0.22), Qt.alpha(Theme.accent, 0.18 + 0.22 * sample.open))
            border.width: 1
            border.color: Qt.alpha(Theme.accent, 0.35)
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                x: 6 + 4 * sample.open
                width: 6; height: 6; radius: 3
                color: Theme.accent
            }
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                x: 20
                width: Math.max(0, parent.width - 34)
                height: 3; radius: 1.5
                color: Qt.alpha(Theme.foreground, 0.45)
                opacity: Math.max(0, (sample.open - 0.45) / 0.55)
            }
        }
    }

    // Music: the cover art of what's playing (or the wallpaper) with its bar.
    component MediaScene: Item {
        id: media
        readonly property string art: Players.artUrl || backdropUrl
        readonly property string backdropUrl: IslaPalette.wallpaper
            ? "file://" + IslaPalette.wallpaper.split("/").map(encodeURIComponent).join("/") : ""
        RoundedClip {
            id: cover
            width: parent.height; height: parent.height
            radius: 14
            color: Qt.alpha(Theme.accent, 0.3)
            Image {
                anchors.fill: parent
                source: media.art
                sourceSize.width: 160
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
            }
        }
        Column {
            anchors.left: cover.right; anchors.leftMargin: 14
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 3
            Text {
                width: parent.width
                text: I18n.tr("Azogue")
                elide: Text.ElideRight
                color: Theme.foreground
                font.family: Config.appearance.fontMediaFamily || Config.appearance.fontFamily
                font.pixelSize: 15
                font.weight: Font.DemiBold
            }
            Text {
                width: parent.width
                text: I18n.tr("Vista previa")
                elide: Text.ElideRight
                color: Qt.alpha(Theme.foreground, Theme.alphaIconSec)
                font.family: Config.appearance.fontFamily
                font.pixelSize: 12
            }
            Item { width: 1; height: 6 }
            Rectangle {
                width: parent.width; height: 4; radius: 2
                color: Qt.alpha(Theme.foreground, 0.16)
                Rectangle { width: parent.width * 0.38; height: parent.height; radius: 2; color: Theme.accent }
            }
            Item { width: 1; height: 4 }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 22
                Repeater {
                    model: ["skip_previous", "pause", "skip_next"]
                    MaterialIcon {
                        required property string modelData
                        iconName: modelData
                        animateChanges: false
                        width: 18; height: 18
                        font.pixelSize: 18
                        color: Theme.foreground
                        Accessible.ignored: true
                    }
                }
            }
        }
    }

    // Panel: the quick controls, with two switched on and the volume.
    component PanelScene: Column {
        spacing: 12
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 12
            Repeater {
                model: [{ icon: "wifi", on: true }, { icon: "bluetooth", on: true }, { icon: "dark_mode", on: false }, { icon: "notifications", on: false }]
                Rectangle {
                    required property var modelData
                    width: 50; height: 50; radius: 25
                    color: modelData.on ? Theme.accent : Qt.alpha(Theme.foreground, 0.1)
                    MaterialIcon {
                        anchors.centerIn: parent
                        iconName: parent.modelData.icon
                        animateChanges: false
                        width: 20; height: 20
                        font.pixelSize: 20
                        color: parent.modelData.on ? Theme.primaryContent : Theme.foreground
                        Accessible.ignored: true
                    }
                }
            }
        }
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 12
            MaterialIcon {
                anchors.verticalCenter: parent.verticalCenter
                iconName: "volume_up"
                animateChanges: false
                width: 18; height: 18
                font.pixelSize: 18
                color: Qt.alpha(Theme.foreground, 0.8)
                Accessible.ignored: true
            }
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 200; height: 8; radius: 4
                color: Qt.alpha(Theme.foreground, 0.16)
                Rectangle { width: parent.width * 0.62; height: parent.height; radius: 4; color: Theme.foreground }
            }
        }
    }
}
