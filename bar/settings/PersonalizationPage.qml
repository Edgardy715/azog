pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import "../components"
import "../Singletons"

// Settings → Personalization: the styles you can pick in Azog, each
// with its live preview built from the real components. Picking applies
// the change as a preview on the whole desktop; Save keeps it.
Item {
    id: root
    property bool active: visible
    property bool editsPending: false
    readonly property bool pickerOpen: backup.pickerOpen
    function closePicker() { backup.closePicker() }
    onActiveChanged: if (!active) closePicker()
    signal failed(string message)
    signal edited()

    // A sample song shared by the bars and the lock screen: advances on its own,
    // beats at 112 bpm and can be dragged without touching the real music.
    QtObject {
        id: sample
        readonly property string title: I18n.tr("Azogue")
        readonly property string artist: I18n.tr("Vista previa")
        readonly property string trackKey: "azog-settings-preview"
        // The cover art of what's playing; without music, the wallpaper stands in as the cover.
        readonly property string artUrl: Players.artUrl || backdropUrl
        readonly property string backdropUrl: IslaPalette.wallpaper
            ? "file://" + IslaPalette.wallpaper.split("/").map(encodeURIComponent).join("/") : ""
        readonly property real length: 214
        property real position: 61
        property bool playing: true
        property bool dragging: false
        property real dragFraction: 0
        property real energy: 0
        property real beatClock: 0
        readonly property real displayPosition: dragging ? dragFraction * length : position
        readonly property real progress: Math.max(0, Math.min(1, displayPosition / length))
        function time(seconds) {
            const t = Math.max(0, Math.round(seconds))
            const sec = t % 60
            return Math.floor(t / 60) + ":" + (sec < 10 ? "0" : "") + sec
        }
        function seek(seconds) { position = Math.max(0, Math.min(length, seconds)) }
        function beginDrag(fraction) { dragFraction = fraction; dragging = true }
        function commitDrag(fraction) { dragging = false; seek(fraction * length) }
    }
    FrameAnimation {
        running: root.active && root.visible && (timeline.live || lock.live)
        onTriggered: {
            const dt = Math.min(0.05, frameTime)
            if (!sample.dragging) {
                sample.position += dt
                // Stays within the shaped part of the song: returns before the end.
                if (sample.position > sample.length * 0.86) sample.position = sample.length * 0.18
            }
            sample.beatClock += dt
            const period = 60 / 112
            const beat = sample.beatClock % period
            const accent = Math.floor(sample.beatClock / period) % 4 === 0 ? 1 : 0.72
            sample.energy = Flags.reduceMotion ? 0 : 0.12 + 0.82 * accent * Math.exp(-beat * 9)
        }
    }

    ScrollView {
        id: scroll
        objectName: "personalizationScroll"
        anchors.fill: parent
        clip: true
        ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
        contentWidth: availableWidth

        ColumnLayout {
            id: content
            width: scroll.availableWidth - 14
            spacing: 34

            Text {
                Layout.fillWidth: true
                Layout.topMargin: 2
                text: I18n.tr("Pasa el puntero por una opción para probarla aquí. Al elegirla se aplica en todo el escritorio como vista previa; Guardar la conserva.")
                wrapMode: Text.WordWrap
                color: Qt.alpha(Theme.foreground, Theme.alphaIconSec)
                font.family: Config.appearance.fontFamily
                font.pixelSize: Math.max(12, Theme.fontSizeBody)
            }

            StyleSection {
                id: workspaces
                objectName: "styleWorkspaces"
                Layout.fillWidth: true
                key: "workspaceStyle"
                title: I18n.tr("Espacios de trabajo")
                description: I18n.tr("Cómo se dibujan tus escritorios en la barra. Toca uno en la vista previa para ver el salto.")
                live: root.active && root.near(workspaces)
                stageHeight: 132
                stage: Component {
                    PreviewStage {
                        emphasis: "rail"
                        workspaceStyle: option
                    }
                }
                tileMinWidth: 150
                tileHeight: 68
                tile: Component {
                    Item {
                        id: wsTile
                        property string option
                        property bool live
                        property int active: 2
                        Timer {
                            interval: 700; repeat: true
                            running: wsTile.live
                            onTriggered: wsTile.active = wsTile.active % 4 + 1
                        }
                        TopWorkspaceRail {
                            anchors.centerIn: parent
                            enabled: false
                            s: 0.8
                            style: wsTile.option
                            count: 4
                            activeId: wsTile.active
                            occupied: ({ 1: { occupied: true }, 2: { occupied: true }, 3: { occupied: true } })
                            availableWidth: wsTile.width - 8
                        }
                    }
                }
                onFailed: message => root.failed(message)
                onEdited: root.edited()
            }

            StyleSection {
                id: flash
                objectName: "styleWorkspaceFlash"
                Layout.fillWidth: true
                key: "workspaceFlashStyle"
                title: I18n.tr("Indicador de escritorio")
                description: I18n.tr("La animación que aparece junto al reloj al cambiar de escritorio.")
                live: root.active && root.near(flash)
                stageHeight: 132
                stage: Component {
                    PreviewStage {
                        emphasis: "bead"
                        flashStyle: option
                    }
                }
                tileMinWidth: 150
                tileHeight: 68
                tile: Component { PreviewFlash {} }
                onFailed: message => root.failed(message)
                onEdited: root.edited()
            }

            StyleSection {
                id: barLayout
                objectName: "styleBarLayout"
                Layout.fillWidth: true
                key: "barLayout"
                title: I18n.tr("Diseño de la barra")
                description: I18n.tr("Separada reparte los módulos por la parte de arriba; Compacta los reúne dentro de la isla.")
                live: root.active && root.near(barLayout)
                // One full-width row per option: at real size the difference shows.
                tileMinWidth: 460
                tileHeight: 92
                liveTiles: true
                tile: Component {
                    Item {
                        id: layoutTile
                        property string option
                        property bool live
                        PreviewBackdrop { anchors.fill: parent; radius: 0 }
                        PreviewTopBar {
                            readonly property real k: Math.min(1, layoutTile.width / 640)
                            width: layoutTile.width / k
                            height: implicitHeight
                            scale: k
                            transformOrigin: Item.TopLeft
                            y: (layoutTile.height - height * k) / 2
                            compact: layoutTile.option === "compact"
                            live: layoutTile.live
                        }
                    }
                }
                onFailed: message => root.failed(message)
                onEdited: root.edited()
            }

            StyleSection {
                id: timeline
                objectName: "styleMediaTimeline"
                Layout.fillWidth: true
                key: "mediaTimelineStyle"
                title: I18n.tr("Barra de reproducción")
                description: I18n.tr("La línea de tiempo del panel multimedia y del bloqueo. Puedes arrastrarla para probarla.")
                live: root.active && root.near(timeline)
                tileMinWidth: 260
                tileHeight: 124
                liveTiles: true
                interactiveTiles: true
                tile: Component { PreviewPlayer { demo: sample } }
                onFailed: message => root.failed(message)
                onEdited: root.edited()
            }

            StyleSection {
                id: lock
                objectName: "styleLockMedia"
                Layout.fillWidth: true
                Layout.bottomMargin: 12
                key: "lockMediaStyle"
                title: I18n.tr("Reproductor del bloqueo")
                description: I18n.tr("Qué ves en la pantalla de bloqueo mientras suena música.")
                live: root.active && root.near(lock)
                tileMinWidth: 260
                tileHeight: Math.min(260, Math.max(150, ((width - 10) / 2 - 12) * 0.625))
                liveTiles: true
                tile: Component { PreviewLock { demo: sample } }
                onFailed: message => root.failed(message)
                onEdited: root.edited()
            }

            SettingsBackupCard {
                id: backup
                objectName: "settingsBackup"
                Layout.fillWidth: true
                Layout.bottomMargin: 12
                editsPending: root.editsPending
                onEdited: root.edited()
                // The result appears at the end; the save bar may cover it.
                onMessageChanged: if (message.length) revealBackup.restart()
            }
        }
    }

    Timer {
        id: revealBackup
        interval: Motion.standard
        onTriggered: {
            const flick = scroll.contentItem
            revealScroll.to = Math.max(0, flick.contentHeight - flick.height)
            revealScroll.restart()
        }
    }
    NumberAnimation {
        id: revealScroll
        target: scroll.contentItem; property: "contentY"
        duration: Motion.standard; easing.type: Motion.easeStandard
    }

    // Scrolls the view to a section (tests and screenshots).
    function scrollTo(name, offset) {
        const flick = scroll.contentItem
        for (const section of content.children) {
            if (section.objectName !== name) continue
            const target = Math.max(0, Math.min(flick.contentHeight - flick.height, section.y - (offset || 0)))
            flick.contentY = target
            return target
        }
        return -1
    }
    readonly property real contentY: scroll.contentItem.contentY

    // Only what is in view moves: the rest of the page stays still.
    function near(item) {
        const flick = scroll.contentItem
        const top = item.y - flick.contentY
        return top < scroll.height + 80 && top + item.height > -80
    }

    // The stage: a slice of desktop with your wallpaper and the top bar.
    component PreviewStage: Item {
        id: stage
        property string option
        property bool live
        property alias emphasis: bar.emphasis
        property alias workspaceStyle: bar.workspaceStyle
        property alias flashStyle: bar.flashStyle
        PreviewBackdrop { anchors.fill: parent; radius: 18 }
        PreviewTopBar {
            id: bar
            readonly property real k: Math.min(1, stage.width / 600)
            width: stage.width / k
            height: implicitHeight
            scale: k
            transformOrigin: Item.TopLeft
            y: 6
            live: stage.live
            compact: Config.appearance.barLayout === "compact"
        }
    }
}
