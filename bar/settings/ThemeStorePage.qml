pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as Controls
import QtQuick.Layouts
import "../Singletons"
import "../components"

ColumnLayout {
    id: root
    objectName: "themeStorePage"
    spacing: 12
    signal requestThemeWallpaper()

    Text {
        Layout.fillWidth: true
        text: Themes.error || I18n.tr("Elige los colores del escritorio. Cada tema fijo conserva su paleta al cambiar de fondo.")
        color: Themes.error ? Theme.error : Theme.iconSecondary
        font.family: Theme.font
        font.pixelSize: Theme.fontSizeBody
        wrapMode: Text.Wrap
    }

    GridView {
        id: grid
        objectName: "themeStoreGrid"
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.leftMargin: 4
        readonly property int columns: Math.max(1, Math.floor((width - 8) / Math.max(275, Theme.fontSizeBody * 16)))
        cellWidth: Math.floor((width - 12) / columns)
        cellHeight: 247 + Math.max(0, Theme.fontSizeBodyLg - 16) * 2
        clip: true
        cacheBuffer: 120
        boundsBehavior: Flickable.StopAtBounds
        model: Themes.ids
        keyNavigationEnabled: false
        Controls.ScrollBar.vertical: Controls.ScrollBar { policy: Controls.ScrollBar.AsNeeded }

        function focusCard(index) {
            if (index < 0 || index >= count) return
            positionViewAtIndex(index, GridView.Contain)
            forceLayout()
            const item = itemAtIndex(index) as ThemeCard
            if (item) item.focusAction()
        }

        delegate: ThemeCard {
            width: grid.cellWidth - 10
            height: grid.cellHeight - 12
        }
    }

    component ThemeCard: Rectangle {
        id: card
        required property int index
        required property string modelData
        objectName: "themeCard-" + modelData
        readonly property var definition: Themes.definitions[modelData]
        readonly property var ink: Themes.preview(definition)
        readonly property var catalog: ThemeWallpapers.entries(modelData)
        readonly property int missing: ThemeWallpapers.missing(modelData).length
        readonly property bool downloading: ThemeWallpapers.batchTheme === modelData
        readonly property bool applied: Themes.active === modelData
        readonly property bool pending: !applied && Themes.switching && Themes.desired === modelData
        readonly property bool offerWallpaper: applied && modelData !== "dynamic" && Wallpapers.current !== ""
            && !Wallpapers.currentFitsTheme(modelData) && Wallpapers.current in Wallpapers.scannedColors
        // Applied but with pending backgrounds (download cancelled or failed): offers to fetch them.
        readonly property bool offerDownload: applied && missing > 0 && !offerWallpaper
        readonly property bool actionable: downloading ? !ThemeWallpapers.cancelling
            : applied ? (offerWallpaper && !Themes.switching && !Wallpapers.applying)
                || (offerDownload && !ThemeWallpapers.busy)
            : !ThemeWallpapers.busy && !Themes.switching && !Wallpapers.applying && Config.loaded && !Config.saving
                && (definition !== undefined || modelData === "dynamic")
        property bool downloadFailed: false
        property int failedCount: 0
        property bool entered: false
        opacity: entered || Flags.reduceMotion ? 1 : 0.72
        Behavior on opacity { enabled: !Flags.reduceMotion; NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
        Timer {
            interval: Math.min(card.index, 5) * 34 + 1
            running: !Flags.reduceMotion
            onTriggered: card.entered = true
        }

        radius: 16
        color: Qt.tint(Theme.cardBot, Qt.alpha(Theme.foreground, hover.hovered ? Theme.alphaFaint : Theme.alphaGhost))
        border.width: activeFocus || action.activeFocus ? 2 : 1
        border.color: activeFocus || action.activeFocus || card.applied ? Theme.accent : Theme.border
        HoverHandler { id: hover }
        Behavior on color { enabled: !Flags.reduceMotion; ColorAnimation { duration: Motion.hover } }

        // The action keeps focus when going from download to apply.
        function focusAction() { action.forceActiveFocus() }
        Keys.onLeftPressed: grid.focusCard(index - 1)
        Keys.onRightPressed: grid.focusCard(index + 1)
        Keys.onUpPressed: grid.focusCard(index - grid.columns)
        Keys.onDownPressed: grid.focusCard(index + grid.columns)
        Connections {
            target: ThemeWallpapers
            function onBatchFinished(theme, success) {
                if (theme !== card.modelData) return
                card.failedCount = ThemeWallpapers.failed
                card.downloadFailed = !success && ThemeWallpapers.batchState !== "cancelled"
            }
        }

        ColumnLayout {
            id: contents
            anchors.fill: parent
            anchors.margins: 12
            spacing: 8

            Rectangle {
                id: previewFrame
                Layout.fillWidth: true
                Layout.preferredHeight: 98
                radius: 10
                color: card.ink.background
                clip: true

                Row {
                    id: collage
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    anchors.margins: 4
                    height: 43
                    spacing: 2
                    visible: card.catalog.length > 0

                    Repeater {
                        model: card.catalog.slice(0, 3)
                        Rectangle {
                            id: still
                            required property var modelData
                            required property int index
                            readonly property string local: ThemeWallpapers.localThumb(card.modelData, modelData.id)
                            readonly property var colors: Array.isArray(modelData.colors) ? modelData.colors : []
                            width: (collage.width - (Math.min(card.catalog.length, 3) - 1) * collage.spacing) / Math.min(card.catalog.length, 3)
                            height: collage.height
                            color: /^#[0-9a-f]{6}$/i.test(colors[0] || "") ? colors[0] : card.ink.cardTop
                            MaterialIcon {
                                anchors.centerIn: parent
                                iconName: "wallpaper"
                                color: card.ink.iconSecondary
                                font.pixelSize: 14
                                visible: image.status !== Image.Ready
                            }
                            Image {
                                id: image
                                anchors.fill: parent
                                source: still.local ? Wallpapers.fileSource(still.local)
                                    : typeof still.modelData.thumb === "string" && /^https:\/\//i.test(still.modelData.thumb) ? still.modelData.thumb : ""
                                sourceSize: Qt.size(190, 90)
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                                opacity: status === Image.Ready ? 1 : 0
                                Behavior on opacity { enabled: !Flags.reduceMotion; NumberAnimation { duration: Motion.fast } }
                            }
                        }
                    }
                }

                // Each miniature bar is incubated separately to spread the cost across frames.
                Loader {
                    id: previewLoader
                    readonly property real viewportTop: card.y + contents.y + previewFrame.y + y - grid.contentY
                    width: parent.width
                    y: card.catalog.length > 0 ? 13 : 31
                    height: item ? (item as Item).implicitHeight : 0
                    asynchronous: true
                    // Created when it approaches the view and no longer destroyed when scrolling.
                    property bool seen: false
                    readonly property bool near: viewportTop + 120 > 0 && viewportTop < grid.height + 120
                    onNearChanged: if (near) seen = true
                    Component.onCompleted: if (near) seen = true
                    active: seen
                    visible: status === Loader.Ready
                    opacity: status === Loader.Ready ? 1 : 0
                    Behavior on opacity { enabled: !Flags.reduceMotion; NumberAnimation { duration: Motion.fast } }
                    sourceComponent: PreviewTopBar {
                        objectName: "themePreviewBar"
                        width: previewLoader.width
                        s: Math.max(0.35, Math.min(0.81, width / 460))
                        miniature: true
                        previewPalette: card.ink
                        live: false
                        liveClock: false
                        enabled: false
                        showAvatar: false
                        workspaceStyle: "numbers"
                        count: 3
                        Accessible.ignored: true
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                Text {
                    Layout.fillWidth: true
                    text: Themes.name(card.modelData)
                    color: Theme.foreground
                    font.family: Theme.fontDisplay
                    font.pixelSize: Math.max(16, Theme.fontSizeBodyLg)
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }
                Row {
                    spacing: 3
                    Repeater {
                        model: card.ink.swatches
                        Rectangle {
                            required property string modelData
                            width: 12; height: width; radius: width / 2
                            color: modelData
                            border.width: 1
                            border.color: Qt.alpha(Theme.foreground, Theme.alphaHairline)
                        }
                    }
                }
            }

            // Thin bar with the theme's accent: grows smoothly and, while the
            // file size is unknown, a shimmer runs along the track.
            Rectangle {
                id: progressTrack
                objectName: "themeDownloadProgress"
                readonly property real value: ThemeWallpapers.progress
                readonly property bool indeterminate: !(ThemeWallpapers.currentTransfer.total > 0)
                Layout.fillWidth: true
                Layout.preferredHeight: card.downloading ? 4 : 0
                opacity: card.downloading ? 1 : 0
                Behavior on Layout.preferredHeight { enabled: !Flags.reduceMotion; NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic } }
                Behavior on opacity { enabled: !Flags.reduceMotion; NumberAnimation { duration: Motion.fast } }
                radius: height / 2
                color: Qt.alpha(card.ink.foreground, 0.12)
                clip: true
                Accessible.role: Accessible.ProgressBar
                Accessible.name: I18n.tr("Descarga de fondos")
                Rectangle {
                    height: parent.height
                    radius: height / 2
                    width: Math.max(height, parent.width * Math.max(0, Math.min(1, progressTrack.value)))
                    color: card.ink.accent
                    Behavior on width { enabled: !Flags.reduceMotion; SmoothedAnimation { velocity: 240 } }
                }
                Rectangle {
                    id: shimmer
                    visible: progressTrack.indeterminate && card.downloading && !Flags.reduceMotion
                    width: parent.width * 0.28
                    height: parent.height
                    radius: height / 2
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0; color: "transparent" }
                        GradientStop { position: 0.5; color: Qt.alpha(card.ink.foreground, 0.45) }
                        GradientStop { position: 1; color: "transparent" }
                    }
                    NumberAnimation on x {
                        running: shimmer.visible
                        loops: Animation.Infinite
                        from: -progressTrack.width * 0.28; to: progressTrack.width
                        duration: 1100
                        easing.type: Easing.InOutSine
                    }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                Text {
                    objectName: "themeWallpaperCount-" + card.modelData
                    Layout.fillWidth: true
                    text: card.downloading ? (ThemeWallpapers.cancelling ? I18n.tr("Cancelando…")
                            : I18n.tr("Descargando fondo %1 de %2").arg(Math.min(ThemeWallpapers.completed + 1, ThemeWallpapers.batchSize)).arg(ThemeWallpapers.batchSize))
                        : card.downloadFailed ? (card.failedCount > 0
                            ? I18n.tr("%1 fondos no se pudieron descargar").arg(card.failedCount)
                            : I18n.tr("No se pudieron descargar los fondos."))
                        : card.modelData === "dynamic" ? I18n.tr("Colores del fondo actual")
                        : card.catalog.length ? I18n.tr("%1 de %2 fondos descargados").arg(card.catalog.length - card.missing).arg(card.catalog.length)
                        : I18n.tr("Sin fondos en el catálogo")
                    color: card.downloadFailed ? Theme.error : Theme.iconSecondary
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSizeSmall
                    elide: Text.ElideRight
                }
                Text {
                    visible: card.offerWallpaper
                    text: I18n.tr("Aplicado")
                    color: Theme.foreground
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSizeSmall
                    font.weight: Font.DemiBold
                }
            }
            EdotsButton {
                id: action
                objectName: "themeAction-" + card.modelData
                Layout.alignment: Qt.AlignLeft
                Layout.maximumWidth: parent.width
                text: card.downloading ? I18n.tr("Cancelar descarga")
                    : card.offerWallpaper ? I18n.tr("Elegir fondo del tema")
                    : card.offerDownload ? I18n.tr("Descargar fondos")
                    : card.applied ? I18n.tr("Aplicado") : card.pending ? I18n.tr("Aplicando…")
                    : card.missing ? I18n.tr("Aplicar y descargar fondos") : I18n.tr("Aplicar")
                symbol: card.downloading ? "close" : card.offerWallpaper ? "" : card.offerDownload ? "download"
                    : card.applied ? Icons.iCheck : card.missing ? "download" : ""
                flat: !card.actionable
                Accessible.role: card.actionable ? Accessible.Button : Accessible.StaticText
                Accessible.name: text + " · " + Themes.name(card.modelData)
                onActiveFocusChanged: if (activeFocus && (focusReason === Qt.TabFocusReason || focusReason === Qt.BacktabFocusReason))
                    grid.positionViewAtIndex(card.index, GridView.Contain)
                Keys.forwardTo: [card]
                onClicked: {
                    if (!card.actionable) return
                    card.downloadFailed = false
                    if (card.offerWallpaper) root.requestThemeWallpaper()
                    else if (card.downloading) ThemeWallpapers.cancel()
                    else if (card.offerDownload) ThemeWallpapers.downloadAll(card.modelData, false)
                    // Colors change instantly; backgrounds download afterwards, without waiting for 60 MB.
                    else if (Themes.choose(card.modelData) && card.missing) ThemeWallpapers.downloadAll(card.modelData, false)
                }
            }
        }
    }
}
