import QtQuick
import Quickshell.Widgets
import "../"
import "../Singletons"
import "."

Item {
    id: root
    property real s: 1
    property bool open: false
    property bool closing: false
    property var wallpaperModel: null
    property bool applying: false
    property string applyPhase: ""
    property point transitionOrigin: Qt.point(0.5, 0)
    property point actionContact
    property real actionProgress: 0
    onApplyingChanged: {
        if (applying && active && !Flags.reduceMotion && GraphicsInfo.api !== GraphicsInfo.Software) {
            actionContact = mapFromGlobal(Screen.virtualX + transitionOrigin.x * Screen.width,
                                          Screen.virtualY + transitionOrigin.y * Screen.height)
            actionSweep.restart()
        }
    }
    NumberAnimation {
        id: actionSweep
        target: root
        property: "actionProgress"
        from: 0; to: 1
        duration: 690
        easing.type: Easing.Linear
    }
    layer.enabled: actionSweep.running && active && !Flags.reduceMotion
    layer.effect: ShaderEffect {
        readonly property vector2d extent: Qt.vector2d(root.width, root.height)
        readonly property vector2d contact: Qt.vector2d(root.actionContact.x, root.actionContact.y)
        readonly property color accent: root.previewAccent
        readonly property real progress: root.actionProgress
        readonly property real strength: 1
        fragmentShader: Qt.resolvedUrl("shaders/wallpaper-action.frag.qsb")
    }
    property bool themePickerEnabled: false
    // With several monitors, the "own wallpaper" button is decided by the controller.
    property bool multiMonitor: false
    property bool ownWallpaper: false
    signal ownWallpaperToggleRequested()
    // Per-wallpaper colour analysis (path or file name → {hue, sat, val}), handed in by the surface.
    property var colorIndex: ({})
    // A muted tone of the wallpaper paints its card while the thumbnail decodes.
    function placeholderFor(path, fallback) {
        const item = colorIndex[path] || colorIndex[String(path).split("/").pop()]
        if (!item || !Number.isFinite(item.hue)) return fallback
        return Qt.hsva(item.hue / 360, Math.min(0.42, item.sat || 0),
                       Math.max(0.2, Math.min(0.46, item.val || 0)), 1)
    }
    readonly property string remoteId: sel?.remoteId || ""
    readonly property var transfer: remoteId ? ThemeWallpapers.state(Themes.desired, remoteId) : ({})
    readonly property bool downloading: transfer.status === "downloading"
    property bool scanning: false
    property string applyError: ""
    property string feedback: ""
    property color previewAccent: "white"
    property bool mediaHas: false
    property string mediaArtUrl: ""
    property bool mediaHasProgress: false
    property real mediaProgress: 0
    property string mediaTitle: ""
    property string mediaArtist: ""
    property bool navigating: false
    // Sign of the last step (+1 forward, -1 back): the preview enters from that side.
    property int navDirection: 1
    // Hold Space or press-and-hold the preview: the overlay shows the selection full screen.
    property bool peeking: false
    readonly property bool canPeek: active && !applying && !!sel && !remoteId && previewDecodable
    readonly property url peekSource: canPeek ? desiredPreview : ""
    onCanPeekChanged: if (!canPeek) peeking = false
    // Horizontal drag on the preview: follows the pointer, a long enough throw changes wallpaper.
    property real dragTravel: 0
    Behavior on dragTravel {
        enabled: !previewGesture.dragging && !Flags.reduceMotion
        SpringAnimation { spring: 4.2; damping: 0.32; epsilon: 0.3 }
    }
    property bool footerEntered: false
    property real wheelTravel: 0
    property url previousPreview: ""
    property url readyPreview: ""
    property url previewSource: ""
    readonly property url desiredPreview: sel && !remoteId ? "file://" + sel.path.split("/").map(encodeURIComponent).join("/") + "?v=" + (sel.cacheRevision || 0) : ""
    // The full-size preview decodes and uploads after the surface has materialised; until then the
    // hero shows the cached thumbnail, so the opening spring never shares frames with that upload.
    property bool previewHeld: false
    Timer { id: previewHold; interval: 420; onTriggered: { root.previewHeld = false; root.updatePreview() } }
    function updatePreview() {
        if (active && !previewHeld && !heroReveal.running && previewSource !== desiredPreview) previewSource = desiredPreview
    }
    // Apply only if the shown preview is the selection's and it decodes (QA-12).
    readonly property bool previewDecodable: previewSource === desiredPreview && heroImage.status !== Image.Error
    // The selected file cannot be read as an image: say so instead of offering a dead button.
    readonly property bool previewBroken: previewSource === desiredPreview && heroImage.status === Image.Error && !applying && !remoteId
    onDesiredPreviewChanged: Qt.callLater(root.updatePreview)
    readonly property int count: wallpaperModel ? wallpaperModel.count : 0
    readonly property bool active: open && !closing
    readonly property bool compact: width < 720 * s || Flags.fontScale > 1.25
    readonly property real screenAspect: Screen.width > 0 && Screen.height > 0
        ? Math.max(0.5, Math.min(3.6, Screen.width / Screen.height)) : 16 / 9
    // One decode size per monitor shape; it never follows the opening morph, so no reloads mid-spring.
    readonly property size heroDecode: Qt.size(1280, Math.round(1280 / screenAspect))
    readonly property real thumbGrow: 1.06
    readonly property real heroTravel: Flags.reduceMotion ? 0 : 42 * s
    property var sel: null
    function refreshSelection() {
        if (!wallpaperModel || wallpaperModel.count === 0) { sel = null; return }
        const item = wallpaperModel.get(Math.max(0, Math.min(pathView.currentIndex, wallpaperModel.count - 1)))
        sel = {path: item.path, baseName: item.baseName, thumbSource: item.thumbSource,
               applied: item.applied, cacheRevision: item.cacheRevision,
               remoteId: themePickerEnabled ? (item.remoteId || "") : ""}
    }
    onWallpaperModelChanged: Qt.callLater(root.refreshSelection)
    onCountChanged: Qt.callLater(root.refreshSelection)
    Connections {
        target: root.wallpaperModel
        function onDataChanged() { Qt.callLater(root.refreshSelection) }
    }
    readonly property string selName: sel ? displayName(sel.baseName || "") : ""
    readonly property bool selApplied: sel ? sel.applied === true : false
    function linearChannel(value) { return value <= 0.04045 ? value / 12.92 : Math.pow((value + 0.055) / 1.055, 2.4) }
    readonly property real previewLuminance: 0.2126 * linearChannel(previewAccent.r) + 0.7152 * linearChannel(previewAccent.g) + 0.0722 * linearChannel(previewAccent.b)
    readonly property color onPreviewAccent: previewLuminance > 0.179 ? "#000000" : "#ffffff"
    readonly property int currentIndex: pathView.currentIndex
    signal requestClose()
    signal selectionChanged(int index)
    signal commitRequested(int index, point origin)
    signal applyPathRequested(string path, point origin)
    signal refreshRequested()
    signal thumbnailRequested(string path, string thumb)
    signal openFolderRequested()
    signal downloadRequested(string theme, string id, point origin)
    function displayName(name) {
        if (name.startsWith("wallhaven-")) return "Wallhaven  ·  " + name.slice(10).toUpperCase()
        return name.replace(/[_-]+/g, " ")
    }
    function selectIndex(index, direction) {
        if (!active || !wallpaperModel || wallpaperModel.count === 0 || applying) return
        const target = ((index % wallpaperModel.count) + wallpaperModel.count) % wallpaperModel.count
        if (target === pathView.currentIndex) return
        closeTimer.stop()
        navigating = true
        navigateTimer.restart()
        navDirection = direction || (target > pathView.currentIndex ? 1 : -1)
        pathView.currentIndex = target
    }
    function cycle(dir) { selectIndex(pathView.currentIndex + dir, dir > 0 ? 1 : -1) }
    function first() { selectIndex(0) }
    function last() { if (count > 0) selectIndex(count - 1) }
    // A different wallpaper at random; never the one already shown.
    function shuffle() {
        if (count < 2) return
        const step = 1 + Math.floor(Math.random() * (count - 1))
        selectIndex((pathView.currentIndex + step) % count)
    }
    function beginPeek() { if (canPeek) peeking = true }
    function endPeek() { peeking = false }
    function goIndex(num) {
        if (!wallpaperModel || wallpaperModel.count === 0) return
        var idx = num === 0 ? 9 : num - 1
        if (idx >= 0 && idx < wallpaperModel.count) selectIndex(idx)
    }
    function originFor(item, x, y) {
        if (!item || root.Screen.width <= 0 || root.Screen.height <= 0) return Qt.point(0.5, 0)
        const position = item.mapToGlobal(x, y)
        return Qt.point(Math.max(0, Math.min(1, (position.x - root.Screen.virtualX) / root.Screen.width)),
                        Math.max(0, Math.min(1, (position.y - root.Screen.virtualY) / root.Screen.height)))
    }
    function selectionOrigin() {
        const item = pathView.currentItem
        return item ? originFor(item, item.width / 2, item.height / 2) : Qt.point(0.5, 0)
    }
    function commitSelection(origin) {
        if (!active || applying || Themes.busy) return
        if (remoteId) {
            downloadRequested(Themes.desired, remoteId, origin || selectionOrigin())
            return
        }
        if (previewDecodable && count > 0 && (!selApplied || feedback === "error"))
            commitRequested(pathView.currentIndex, origin || selectionOrigin())
    }
    function applyPath(path, origin) { applyPathRequested(path, origin || selectionOrigin()) }
    // Space: a tap applies, holding it peeks at the selection full screen.
    property bool holdDown: false
    Timer { id: holdTimer; interval: 260; onTriggered: root.beginPeek() }
    function holdPressed() {
        if (holdDown) return
        holdDown = true
        if (canPeek) holdTimer.restart()
        else { holdDown = false; commitSelection() }
    }
    function holdReleased() {
        if (!holdDown) return
        holdDown = false
        if (holdTimer.running) { holdTimer.stop(); commitSelection() }
        endPeek()
    }
    function applied() { if (active) closeTimer.restart() }
    onActiveChanged: {
        closeTimer.stop()
        wheelTravel = 0
        if (active) { navigating = false; footerEntered = false; previewHeld = !Flags.reduceMotion; if (previewHeld) previewHold.restart(); else updatePreview() }
        else { actionSweep.stop(); navigateTimer.stop(); previewHold.stop(); holdTimer.stop(); holdDown = false; peeking = false; dragTravel = 0; previewHeld = false; navigating = false; heroReveal.complete() }
    }
    Connections {
        target: Flags
        function onReduceMotionChanged() {
            if (Flags.reduceMotion) { actionSweep.stop(); heroReveal.complete() }
        }
    }
    Timer { id: navigateTimer; interval: 2000; onTriggered: root.navigating = false }
    Timer {
        interval: Motion.stagger(6)
        running: root.active && !root.footerEntered
        onTriggered: root.footerEntered = true
    }
    Timer {
        id: closeTimer
        interval: Math.max(900, Math.round(1100 * Motion.mult))
        onTriggered: if (root.active) root.requestClose()
    }
    Item {
        id: header

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: (root.themePickerEnabled ? 108 : 72) * s
        z: 10
        opacity: root.footerEntered ? 1 : 0

        SurfaceHeader {
            x: 23 * s
            y: 14 * s
            width: Math.max(0, (headerMedia.visible ? headerMedia.x : headerActions.x - 62 * root.s) - x - 16 * root.s)
            title: I18n.tr("Fondos")
            subtitle: root.count === 1 ? I18n.tr("1 fondo disponible") : I18n.tr("%1 fondos disponibles").arg(root.count)
            s: root.s
        }

        Row {
            id: headerActions
            anchors.right: parent.right
            anchors.rightMargin: 22 * s
            y: 18 * s
            spacing: 8 * s

            HeaderButton {
                s: root.s
                live: root.active
                objectName: "wallpaperMonitorButton"
                visible: root.multiMonitor
                icon: "dashboard"
                checked: root.ownWallpaper
                label: root.ownWallpaper ? I18n.tr("Volver al fondo común en este monitor")
                                         : I18n.tr("Fondo propio para este monitor")
                enabled: root.active && !root.applying
                onActivated: root.ownWallpaperToggleRequested()
            }
            HeaderButton {
                s: root.s
                live: root.active
                objectName: "wallpaperShuffleButton"
                icon: "shuffle"
                label: I18n.tr("Fondo al azar")
                enabled: root.active && !root.applying && root.count > 1
                onActivated: root.shuffle()
            }
            HeaderButton {
                s: root.s
                live: root.active
                objectName: "wallpaperFolderButton"
                icon: "folder_open"
                label: I18n.tr("Abrir carpeta de fondos")
                enabled: root.active
                onActivated: root.openFolderRequested()
            }
            HeaderButton {
                s: root.s
                live: root.active
                id: refreshButton
                icon: "refresh"
                label: I18n.tr("Actualizar fondos")
                enabled: root.active && !root.applying
                busy: root.scanning
                onActivated: root.refreshRequested()
            }
            HeaderButton {
                s: root.s
                live: root.active
                id: closeButton
                icon: "close"
                label: I18n.tr("Cerrar")
                onActivated: root.requestClose()
            }
        }

        Row {
            id: headerMedia
            objectName: "wallpaperHeaderMedia"
            anchors.right: headerActions.left
            anchors.rightMargin: 116 * root.s
            anchors.verticalCenter: headerActions.verticalCenter
            spacing: 10 * root.s
            visible: root.mediaHas

            BeadMediaSummary {
                s: root.s
                coverDiameter: 32 * root.s
                textWidth: Math.max(0, Math.min(200 * root.s, root.width - 740 * root.s))
                spacing: textWidth > 0 ? 10 * root.s : 0
                metadataSpacing: 2 * root.s
                titlePixelSize: 13 * root.s
                artistPixelSize: 11 * root.s
                artUrl: root.mediaArtUrl
                hasProgress: root.mediaHasProgress
                progress: hasProgress ? Math.max(0, Math.min(1,
                    root.mediaProgress)) : 0
                title: root.mediaTitle
                artist: root.mediaArtist
            }
        }

        // Counter: when browsing wallpapers only the index digits roll.
        Row {
            anchors.right: headerActions.left
            anchors.rightMargin: 16 * s
            anchors.verticalCenter: headerActions.verticalCenter
            RollingNumber {
                visible: root.count > 0
                value: pathView.currentIndex + 1
                widthSample: String(Math.max(1, root.count)).replace(/./g, "0")
                color: Theme.iconSecondary
                font.family: Theme.font
                font.features: Theme.fontNumeric
                font.pixelSize: 12 * s
                font.weight: Font.Medium
            }
            Text {
                text: root.count > 0 ? " / " + root.count : "—"
                color: Theme.iconSecondary
                font.family: Theme.font
                font.features: Theme.fontNumeric
                font.pixelSize: 12 * s
                font.weight: Font.Medium
            }
        }

        WallpaperThemePicker {
            id: themeSelector
            objectName: "wallpaperThemeSelector"
            visible: root.themePickerEnabled
            enabled: root.active
            available: Themes.canChoose && !Themes.switching && !root.applying && !ThemeWallpapers.applyAfter
            s: root.s
            availableBelow: root.height - header.y - y
            x: 23 * root.s
            y: 62 * root.s
            width: Math.min(Math.max(270 * root.s, Theme.fontSizeBodyLg * 15 * root.s), header.width - 46 * root.s)
            height: Math.max(34 * root.s, labelSize + 14 * root.s)
        }

        Text {
            anchors.left: themeSelector.right
            anchors.leftMargin: 12 * root.s
            anchors.right: parent.right
            anchors.rightMargin: 22 * root.s
            anchors.verticalCenter: themeSelector.verticalCenter
            visible: root.themePickerEnabled && text !== ""
            text: Themes.busy ? I18n.tr("Aplicando tema…") : Themes.error
            color: Themes.busy ? Theme.iconSecondary : Theme.error
            font.family: Theme.font
            font.pixelSize: Theme.fontSizeSmall * root.s
            elide: Text.ElideRight
        }

        Behavior on opacity {
            Anim {
                type: Anim.DefaultEffects
            }

        }

    }

    Item {
        id: shelf
        anchors.top: header.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: footer.top
        anchors.margins: 12 * root.s
        visible: root.count > 0

        Item {
            id: previewArea
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: pathView.top
            anchors.bottomMargin: 18 * root.s

            Item {
                id: preview
                objectName: "wallpaperPreview"
                anchors.centerIn: parent
                // Shaped like the monitor and cropped the way awww fills it, so what you
                // see here is what lands on the desktop.
                height: Math.max(0, Math.min(parent.height, parent.width / root.screenAspect))
                width: height * root.screenAspect
                readonly property bool software: GraphicsInfo.api === GraphicsInfo.Software
                // The image follows a drag with resistance, like pulling on a liquid.
                transform: Translate { x: root.dragTravel * 0.32 }

                ClippingRectangle {
                    id: roundedPreview
                    anchors.fill: parent
                    visible: !preview.software
                    radius: 16 * root.s
                    color: Qt.alpha(Theme.background, 0.5)
                    border.width: Theme.borderHairline
                    border.color: Qt.alpha(Theme.foreground, 0.18)
                }
                Rectangle {
                    id: softwarePreview
                    anchors.fill: parent
                    visible: preview.software
                    radius: 16 * root.s
                    color: roundedPreview.color
                    border.width: roundedPreview.border.width
                    border.color: roundedPreview.border.color
                    clip: true
                }
                Item {
                    parent: preview.software ? softwarePreview : roundedPreview.contentItem
                    anchors.fill: parent

                    Image {
                        anchors.fill: parent
                        id: remotePreview
                        objectName: "previewThumbnail"
                        source: root.sel ? root.sel.thumbSource : ""
                        opacity: root.remoteId || heroImage.status === Image.Error ? 1 : root.previousPreview.toString().length > 0 ? 0 : 1 - heroImage.opacity
                        sourceSize: Qt.size(640, 360)
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                    }
                    Image {
                        anchors.fill: parent
                        id: previousImage
                        objectName: "previousPreview"
                        source: root.previousPreview
                        opacity: root.remoteId || heroImage.status === Image.Error ? 0 : 1 - heroImage.opacity
                        sourceSize: root.heroDecode
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        // The outgoing image drifts the other way: a parallax push, not a swap.
                        // Overscanned by its own travel, so no edge of the box ever shows through.
                        transform: [
                            Scale {
                                origin.x: previousImage.width / 2; origin.y: previousImage.height / 2
                                xScale: 1 + (previousImage.width > 0 ? 2 * root.heroTravel * 0.45 * heroImage.opacity / previousImage.width : 0); yScale: xScale
                            },
                            Translate { x: -root.navDirection * root.heroTravel * 0.45 * heroImage.opacity }
                        ]
                    }
                    Image {
                        id: heroImage
                        objectName: "heroImage"
                        anchors.fill: parent
                        source: root.previewSource
                        sourceSize: root.heroDecode
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        opacity: 0
                        // Arrives from the side you moved towards and settles as it fades in.
                        transform: [
                            Scale {
                                origin.x: heroImage.width / 2; origin.y: heroImage.height / 2
                                xScale: 1 + (1 - heroImage.opacity) * (0.035 + (heroImage.width > 0 ? 2 * root.heroTravel / heroImage.width : 0)); yScale: xScale
                            },
                            Translate { x: root.navDirection * root.heroTravel * (1 - heroImage.opacity) }
                        ]
                        function revealReady() {
                            if (status !== Image.Ready || heroReveal.running || opacity === 1) return
                            heroReveal.restart()
                        }
                        onSourceChanged: {
                            root.previousPreview = root.readyPreview
                            heroReveal.stop()
                            opacity = 0
                            Qt.callLater(revealReady)
                        }
                        onStatusChanged: if (status === Image.Ready) Qt.callLater(revealReady)
                        NumberAnimation {
                            id: heroReveal
                            target: heroImage
                            property: "opacity"
                            from: 0; to: 1
                            duration: Flags.reduceMotion ? 0 : Motion.emphasized
                            easing.type: Easing.OutCubic
                            onFinished: {
                                if (heroImage.status === Image.Ready) root.readyPreview = heroImage.source
                                Qt.callLater(root.updatePreview)
                            }
                        }
                    }
                    Rectangle {
                        anchors.fill: parent
                        z: 2
                        color: Theme.background
                        // Once done, the veil lifts enough to show the new wallpaper behind the confirmation.
                        opacity: !root.active ? 0 : root.feedback === "done" && !root.applying ? 0.5
                            : root.applying || root.feedback === "error" ? (root.applyPhase === "transition" && !Flags.reduceMotion ? 0.56 : 0.86) : 0
                        Behavior on opacity { NumberAnimation { duration: Flags.reduceMotion ? 0 : Motion.standardSmall; easing.type: Motion.easeStandard } }
                    }
                    WallpaperApplyFeedback {
                        objectName: "wallpaperInlineConfirmation"
                        anchors.centerIn: parent
                        z: 3
                        s: root.s
                        phase: !root.active ? "" : root.applying ? (root.applyPhase || "preparing") : root.feedback === "done" ? "done" : root.feedback === "error" ? "error" : ""
                        errorText: root.applyError
                        allowed: root.active
                    }
                    Rectangle {
                        anchors.top: parent.top
                        anchors.right: parent.right
                        anchors.margins: 14 * root.s
                        width: currentLabel.implicitWidth + 24 * root.s
                        height: 28 * root.s
                        radius: height / 2
                        color: Qt.alpha(Theme.background, 0.82)
                        visible: root.selApplied
                        Text {
                            id: currentLabel
                            anchors.centerIn: parent
                            text: I18n.tr("Fondo actual")
                            color: Theme.foreground
                            font.family: Theme.font
                            font.pixelSize: 11 * root.s
                        }
                    }
                    MaterialIcon {
                        anchors.centerIn: parent
                        visible: root.remoteId ? remotePreview.status !== Image.Ready : heroImage.status === Image.Error
                        iconName: root.remoteId ? "download" : "broken_image"
                        color: Theme.iconSecondary
                        font.pixelSize: 30 * root.s
                    }
                }
            }
        }

        Repeater {
            model: ["chevron_left", "chevron_right"]
            delegate: Rectangle {
                required property int index
                required property string modelData
                x: index === 0 ? pathView.x - 46 * root.s : pathView.x + pathView.width + 10 * root.s
                anchors.verticalCenter: pathView.verticalCenter
                width: 36 * root.s; height: 44 * root.s
                radius: Theme.radiusLg * root.s
                color: Qt.alpha(Theme.foreground, railMouse.containsMouse ? 0.11 : 0.04)
                opacity: railMouse.enabled ? 1 : 0.4
                Behavior on color { ColorAnimation { duration: Motion.fast } }
                MaterialIcon {
                    anchors.centerIn: parent
                    iconName: modelData
                    interaction: railMouse.motion
                    hovered: railMouse.containsMouse
                    color: Theme.foreground
                    font.pixelSize: 24 * root.s
                }
                MotionArea {
                    id: railMouse
                    anchors.fill: parent
                    accessibleName: index === 0 ? I18n.tr("Fondo anterior") : I18n.tr("Fondo siguiente")
                    enabled: root.active && !root.applying && root.count > 1
                    onClicked: root.cycle(index === 0 ? -1 : 1)
                }
            }
        }

        ListView {
            id: pathView
            objectName: "wallpaperThumbnails"
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            width: Math.min(Math.max(0, parent.width - 92 * root.s), root.count * 112 * root.s + Math.max(0, root.count - 1) * spacing + leftMargin + rightMargin)
            // Room for the swollen selection and its halo at either end of the strip.
            leftMargin: 8 * root.s
            rightMargin: 8 * root.s
            height: 82 * root.s
            orientation: ListView.Horizontal
            spacing: 10 * root.s
            model: root.wallpaperModel
            clip: true
            interactive: !root.applying
            boundsBehavior: Flickable.StopAtBounds
            highlightRangeMode: ListView.ApplyRange
            preferredHighlightBegin: width / 2 - 56 * root.s
            preferredHighlightEnd: width / 2 + 56 * root.s
            highlightMoveDuration: Flags.reduceMotion ? 0 : Motion.standard
            highlightResizeDuration: 0
            cacheBuffer: 320 * root.s
            // The built-in highlight only drives scrolling; the visible ring is the mercury bead below.
            highlight: Item {}
            onCurrentIndexChanged: {
                Qt.callLater(root.refreshSelection)
                root.selectionChanged(currentIndex)
            }
            onCurrentItemChanged: bead.place()

            // Mercury bead under the strip: the edge on the side you travel towards springs ahead
            // and the other lags behind, so the bead stretches into a drop, thins as it pulls, and
            // gathers itself back under the new selection.
            Rectangle {
                id: bead
                objectName: "wallpaperSelectionBead"
                parent: pathView.contentItem
                z: 3
                property real leftEdge: 0
                property real rightEdge: 0
                property int heading: 1
                property bool animate: false
                readonly property real restWidth: 38 * root.s
                readonly property real thickness: 6 * root.s
                readonly property real stretch: Math.max(0, rightEdge - leftEdge - restWidth)
                visible: pathView.count > 0 && !!pathView.currentItem
                x: leftEdge
                width: Math.max(0, rightEdge - leftEdge)
                height: thickness - Math.min(2.5 * root.s, stretch * 0.014)
                y: pathView.height - 5 * root.s - thickness + (thickness - height) / 2
                radius: height / 2
                color: root.previewAccent
                function place() {
                    const item = pathView.currentItem
                    if (!item) return
                    const left = item.x + (item.width - restWidth) / 2, right = left + restWidth
                    const jump = Math.abs(left - leftEdge) > 5 * (112 + 10) * root.s
                    animate = root.active && !Flags.reduceMotion && visible && !jump
                    heading = left >= leftEdge ? 1 : -1
                    leftEdge = left
                    rightEdge = right
                }
                Connections {
                    target: root
                    function onActiveChanged() { if (root.active) Qt.callLater(bead.place) }
                }
                Behavior on leftEdge {
                    enabled: bead.animate
                    SpringAnimation { spring: bead.heading < 0 ? 5.2 : 2.1; damping: bead.heading < 0 ? 0.32 : 0.42; epsilon: 0.2 }
                }
                Behavior on rightEdge {
                    enabled: bead.animate
                    SpringAnimation { spring: bead.heading > 0 ? 5.2 : 2.1; damping: bead.heading > 0 ? 0.32 : 0.42; epsilon: 0.2 }
                }
            }

            delegate: Item {
                id: thumbnail
                objectName: "wallpaperThumbnail"
                required property int index
                required property string thumbSource
                required property string path
                required property string thumb
                required property bool thumbReady
                required property bool applied
                required property bool thumbFailed
                readonly property bool selected: ListView.isCurrentItem
                readonly property bool remote: path.startsWith("catalog:/")
                Component.onCompleted: {
                    if (!thumbReady && !thumbFailed) root.thumbnailRequested(path, thumb)
                }
                readonly property string remoteKey: remote ? path.slice("catalog:/".length) : ""
                readonly property var transfer: remoteKey ? (ThemeWallpapers.transfers[remoteKey] || ({})) : ({})
                readonly property bool downloading: transfer.status === "downloading"
                width: 112 * root.s
                height: pathView.height
                Rectangle {
                    id: card
                    anchors.centerIn: parent
                    width: parent.width
                    height: 63 * root.s
                    transform: Translate {
                        y: Flags.reduceMotion ? 0 : thumbnail.selected ? -3 * root.s : -Motion.iconLift * thumbMouse.motion.presence
                        Behavior on y { enabled: root.active && !Flags.reduceMotion; SmoothedAnimation { duration: Motion.standardSmall; velocity: -1 } }
                    }
                    // The selection swells a touch on a spring; hover keeps its own press feel.
                    property real selectionScale: thumbnail.selected && !Flags.reduceMotion ? root.thumbGrow : 1
                    Behavior on selectionScale { enabled: root.active && !Flags.reduceMotion; SpringAnimation { spring: 3.6; damping: 0.3; epsilon: 0.002 } }
                    scale: thumbMouse.motion.visualScale * selectionScale
                    radius: 8 * root.s
                    // Before the picture decodes, the card already wears the wallpaper's own colour.
                    color: root.placeholderFor(thumbnail.path, Theme.cardBot)
                    border.width: thumbnail.selected ? 2 * root.s : Theme.borderHairline
                    border.color: thumbnail.selected ? root.previewAccent : Theme.border
                    opacity: thumbnail.selected || thumbMouse.containsMouse ? 1 : 0.8
                    Behavior on opacity { Anim { type: Anim.FastEffects } }
                    Behavior on color { ColorAnimation { duration: Motion.standard } }
                    Item {
                        // Loading sheen, only while the picture is on its way.
                        anchors.fill: parent
                        anchors.margins: 3 * root.s
                        clip: true
                        visible: thumbnailImage.status !== Image.Ready && !thumbnail.thumbFailed && !Flags.reduceMotion && root.active
                        Rectangle {
                            id: sheen
                            width: parent.width * 0.45
                            height: parent.height
                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                GradientStop { position: 0; color: "transparent" }
                                GradientStop { position: 0.5; color: Qt.alpha(Theme.foreground, 0.14) }
                                GradientStop { position: 1; color: "transparent" }
                            }
                            NumberAnimation on x {
                                running: sheen.parent.visible
                                loops: Animation.Infinite
                                from: -sheen.width; to: sheen.parent.width
                                duration: 1200
                                easing.type: Easing.InOutSine
                            }
                        }
                    }
                    Image {
                        anchors.fill: parent
                        anchors.margins: 3 * root.s
                        id: thumbnailImage
                        objectName: "wallpaperThumbnailImage"
                        source: thumbnail.thumbSource
                        sourceSize: Qt.size(192, 108)
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        opacity: status === Image.Ready ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: Motion.standardSmall; easing.type: Motion.easeStandard } }
                    }
                    Rectangle {
                        anchors.right: parent.right; anchors.bottom: parent.bottom
                        anchors.margins: 5 * root.s
                        width: 18 * root.s; height: width; radius: width / 2
                        color: Theme.background
                        visible: thumbnail.applied
                        MaterialIcon {
                            anchors.centerIn: parent
                            iconName: Icons.iCheck
                            color: Theme.foreground
                            font.pixelSize: 13 * root.s
                        }
                    }
                    Rectangle {
                        // Download progress for catalogue wallpapers, on the card itself.
                        objectName: "wallpaperThumbnailProgress"
                        anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                        anchors.margins: 6 * root.s
                        height: 3 * root.s
                        radius: height / 2
                        color: Qt.alpha(Theme.background, 0.7)
                        visible: thumbnail.downloading
                        Rectangle {
                            id: progressFill
                            readonly property bool known: thumbnail.transfer.total > 0
                            height: parent.height
                            radius: height / 2
                            color: root.previewAccent
                            width: known ? Math.max(height, parent.width * thumbnail.transfer.fraction) : parent.width * 0.3
                            Behavior on width { enabled: !Flags.reduceMotion; SmoothedAnimation { velocity: 160 } }
                            SequentialAnimation on x {
                                running: !progressFill.known && thumbnail.downloading && !Flags.reduceMotion
                                loops: Animation.Infinite
                                NumberAnimation { from: 0; to: progressFill.parent.width * 0.7; duration: 700; easing.type: Easing.InOutSine }
                                NumberAnimation { from: progressFill.parent.width * 0.7; to: 0; duration: 700; easing.type: Easing.InOutSine }
                            }
                            onKnownChanged: if (known) x = 0
                        }
                    }
                    MaterialIcon {
                        interaction: thumbMouse.motion
                        hovered: thumbMouse.containsMouse
                        scale: thumbMouse.motion.visualScale
                        anchors.centerIn: parent
                        visible: thumbnail.thumbFailed || (thumbnail.remote && thumbnailImage.status !== Image.Ready && !thumbnail.downloading)
                        iconName: thumbnail.remote ? "download" : "broken_image"
                        color: Theme.iconSecondary
                        font.pixelSize: 18 * root.s
                    }

                }
                MotionArea {
                    id: thumbMouse
                    accessibleName: I18n.tr("Seleccionar fondo %1: %2").arg(thumbnail.index + 1).arg(root.displayName(thumbnail.path.split("/").pop()))
                    focusOnTab: false
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: root.active && !root.applying
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.selectIndex(thumbnail.index)
                    onDoubleClicked: mouse => { if (!thumbnail.remote && (!thumbnail.applied || root.feedback === "error")) root.applyPath(thumbnail.path, root.originFor(thumbMouse, mouse.x, mouse.y)) }
                }
            }
        }

        MouseArea {
            id: previewGesture
            objectName: "wallpaperPreviewGesture"
            anchors.fill: previewArea
            enabled: root.active && root.count > 0
            acceptedButtons: Qt.LeftButton
            preventStealing: true
            cursorShape: root.peeking ? Qt.BlankCursor : root.canPeek ? (pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor) : Qt.ArrowCursor
            property real pressX: 0
            property bool dragging: false
            readonly property real throwDistance: 72 * root.s
            onPressed: mouse => {
                pressX = mouse.x
                dragging = false
                if (root.canPeek) peekDelay.restart()
            }
            onPositionChanged: mouse => {
                const travel = mouse.x - pressX
                if (!dragging && Math.abs(travel) > 8 * root.s && !root.peeking && !root.applying && root.count > 1) {
                    dragging = true
                    peekDelay.stop()
                }
                if (dragging) root.dragTravel = travel
            }
            onReleased: finish()
            onCanceled: finish()
            function finish() {
                peekDelay.stop()
                root.endPeek()
                if (dragging && Math.abs(root.dragTravel) >= throwDistance) root.cycle(root.dragTravel < 0 ? 1 : -1)
                dragging = false
                root.dragTravel = 0
            }
            Timer { id: peekDelay; interval: 320; onTriggered: root.beginPeek() }
            onWheel: (wheel) => {
                const delta = wheel.angleDelta.y !== 0 ? wheel.angleDelta.y : wheel.pixelDelta.y
                root.wheelTravel += delta
                if (Math.abs(root.wheelTravel) >= (wheel.angleDelta.y !== 0 ? 90 : 32)) {
                    root.cycle(root.wheelTravel > 0 ? -1 : 1)
                    root.wheelTravel = 0
                }
                wheel.accepted = true
            }
        }
    }

    Item {
        id: footer

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: (root.compact ? 104 + 36 * Flags.fontScale : 98) * s
        visible: root.count > 0
        opacity: root.footerEntered ? 1 : 0

        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            height: 1
            color: Theme.sheen
        }

        Column {
            x: 26 * s
            y: 14 * s
            width: Math.max(1, root.compact ? footer.width - 52 * s : applyActions.x - x - 24 * s)
            spacing: 5 * s

            AnimatedLabel {
                width: parent.width
                value: root.selName
                color: Theme.foreground
                font.family: Theme.font
                font.pixelSize: Theme.fontSizeHeadline * s
                font.weight: Font.DemiBold
                elide: Text.ElideMiddle
            }

            Text {
                width: parent.width
                text: root.remoteId ? root.transfer.status === "error" ? I18n.tr("No se pudo descargar el fondo.")
                        : root.downloading ? (root.transfer.total > 0 ? I18n.tr("Descargando… %1 %").arg(Math.floor(root.transfer.fraction * 100)) : I18n.tr("Descargando fondo…"))
                        : I18n.tr("Disponible para descargar")
                    : root.previewBroken ? I18n.tr("Esta imagen no se puede abrir. Elige otra.")
                    : root.feedback === "applying" ? (Themes.desired === "dynamic" ? I18n.tr("Cambiando fondo y colores…") : I18n.tr("Cambiando fondo…"))
                    : root.feedback === "done" ? (Themes.desired === "dynamic" ? I18n.tr("Fondo y colores actualizados") : I18n.tr("Fondo actualizado"))
                    : root.feedback === "error" ? root.applyError : ""
                color: root.feedback === "error" || root.previewBroken ? Theme.error : root.feedback === "done" ? root.previewAccent : Qt.alpha(Theme.foreground, Theme.alphaIconSec)
                font.family: Theme.font
                font.pixelSize: Theme.fontSizeSmall * s
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
            }

        }

        Row {
            id: applyActions
            anchors.right: parent.right
            anchors.rightMargin: 24 * s
            anchors.bottom: parent.bottom
            anchors.bottomMargin: (root.compact ? 12 : 29) * root.s
            spacing: 8 * s

            Rectangle {
                id: applyButton
                width: Math.max(164 * root.s, applyLabel.implicitWidth + 58 * root.s)
                height: 40 * root.s
                radius: Theme.radiusLg * root.s
                // Already applied: calm state (tint, not fill) instead of a dimmed button.
                readonly property bool settled: root.selApplied && !root.applying && root.feedback === ""
                color: root.previewBroken ? Qt.alpha(Theme.foreground, Theme.alphaFaint) : settled ? Qt.alpha(root.previewAccent, Theme.alphaChip) : applyMouse.pressed ? Qt.darker(root.previewAccent, 1.1) : applyMouse.containsMouse ? Qt.lighter(root.previewAccent, 1.1) : root.previewAccent
                opacity: applyMouse.enabled || settled || root.previewBroken ? 1 : 0.65

                MotionArea {
                    id: applyMouse
                    objectName: "wallpaperApplyButton"
                    accessibleName: applyLabel.value

                    anchors.fill: parent
                    enabled: root.active && !Themes.busy && !root.applying
                        && (root.remoteId ? root.downloading || !ThemeWallpapers.busy
                            : root.previewDecodable && root.feedback !== "done" && (!root.selApplied || root.feedback === "error"))
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: mouse => root.commitSelection(mouse ? root.originFor(applyMouse, mouse.x, mouse.y) : root.selectionOrigin())
                }

                Behavior on color {
                    ColorAnimation {
                        duration: Motion.fast
                    }

                }

                Row {
                    id: applyContent
                    anchors.centerIn: parent
                    spacing: 7 * root.s

                    MaterialIcon {
                        id: applyIcon
                        compressWithControl: true
                        interaction: applyMouse.motion
                        anchors.verticalCenter: parent.verticalCenter
                        hovered: applyMouse.containsMouse
                        iconName: root.remoteId ? root.downloading ? "close" : "download" : root.previewBroken ? "broken_image" : root.feedback === "done" || applyButton.settled ? Icons.iCheck : "wallpaper"
                        color: root.previewBroken ? Theme.iconSecondary : applyButton.settled ? root.previewAccent : root.onPreviewAccent
                        font.pixelSize: 18 * root.s
                        opacity: root.applying ? 0 : 1

                        Behavior on opacity {
                            NumberAnimation {
                                duration: Motion.fast
                                easing.type: Motion.easeStandard
                            }

                        }

                    }

                    AnimatedLabel {
                        scale: applyMouse.motion.visualScale
                        transform: Translate { y: -Motion.labelTravel * applyMouse.motion.presence }
                        anchors.verticalCenter: parent.verticalCenter
                        id: applyLabel
                        value: I18n.tr(root.remoteId ? root.downloading ? "Cancelar descarga" : "Descargar y aplicar" : root.previewBroken ? "No disponible" : root.feedback === "done" ? "Listo" : root.applying ? "Aplicando…" : root.feedback === "error" ? "Reintentar" : root.selApplied ? "Aplicado" : "Aplicar fondo")  // i18n: key
                        color: root.previewBroken ? Theme.iconSecondary : applyButton.settled ? root.previewAccent : root.onPreviewAccent
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSizeBodyLg * root.s
                        font.weight: Font.DemiBold
                    }

                }

                // The working arc takes the glyph's place, tinted for the filled button.
                ConfirmationIndicator {
                    x: applyContent.x + applyIcon.x + (applyIcon.width - width) / 2
                    y: applyContent.y + applyIcon.y + (applyIcon.height - height) / 2
                    width: 20 * root.s
                    height: width
                    s: root.s
                    busyColor: root.onPreviewAccent
                    status: root.applying && root.active ? "busy" : ""
                }

            }

        }

        Behavior on opacity {
            Anim {
                type: Anim.DefaultEffects
            }

        }

    }

    // ══════════════ EMPTY / SCANNING ══════════════
    Column {
        anchors.centerIn: parent
        spacing: Theme.spacingLg * s
        visible: root.count === 0

        Rectangle {
            id: scanBadge
            anchors.horizontalCenter: parent.horizontalCenter
            width: 56 * s
            height: 56 * s
            radius: Theme.radiusFull * s
            color: Qt.alpha(Theme.foreground, Theme.alphaGhost)
            border.width: Theme.borderHairline
            border.color: Theme.border

            MaterialIcon {
                anchors.centerIn: parent
                iconName: "wallpaper"
                color: Theme.iconSecondary
                font.pixelSize: Theme.fontSizeHero * s
            }

            // Scanning uses the shared working arc instead of a breathing badge.
            ConfirmationIndicator {
                anchors.fill: parent
                s: root.s
                status: root.scanning && root.active ? "busy" : ""
            }

        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.scanning ? I18n.tr("Escaneando fondos…") : I18n.tr("Sin fondos")
            color: Theme.foreground
            font.family: Theme.font
            font.pixelSize: Theme.hBody * s
            font.weight: Font.Medium
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: !root.scanning
            text: root.themePickerEnabled && Themes.desired !== "dynamic"
                ? I18n.tr("No hay fondos compatibles con este tema.") : I18n.tr("Añade imágenes a tu carpeta de fondos.")
            color: Theme.iconSecondary
            font.family: Theme.font
            font.pixelSize: Theme.fontSizeSmall * s
        }

        Rectangle {
            id: emptyFolder
            objectName: "wallpaperEmptyFolderButton"
            anchors.horizontalCenter: parent.horizontalCenter
            visible: !root.scanning && !(root.themePickerEnabled && Themes.desired !== "dynamic")
            width: emptyFolderRow.implicitWidth + 36 * root.s
            height: 40 * root.s
            radius: Theme.radiusLg * root.s
            color: emptyFolderMouse.pressed ? Qt.darker(Theme.accent, 1.1) : emptyFolderMouse.containsMouse ? Qt.lighter(Theme.accent, 1.08) : Theme.accent
            Behavior on color { ColorAnimation { duration: Motion.fast } }
            MotionArea {
                id: emptyFolderMouse
                accessibleName: I18n.tr("Abrir carpeta de fondos")
                anchors.fill: parent
                enabled: root.active
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.openFolderRequested()
            }
            Row {
                id: emptyFolderRow
                anchors.centerIn: parent
                spacing: 8 * root.s
                MaterialIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    compressWithControl: true
                    interaction: emptyFolderMouse.motion
                    hovered: emptyFolderMouse.containsMouse
                    iconName: "folder_open"
                    color: Theme.primaryContent
                    font.pixelSize: 18 * root.s
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: I18n.tr("Abrir carpeta de fondos")
                    color: Theme.primaryContent
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSizeBodyLg * root.s
                    font.weight: Font.DemiBold
                }
            }
        }

    }

    Behavior on previewAccent {
        ColorAnimation {
            duration: Flags.reduceMotion ? 0 : Motion.standard
            easing.type: Motion.easeStandard
        }

    }


    component HeaderButton: Rectangle {
        id: button
        property string icon: ""
        property string label: ""
        property bool busy: false
        property bool checked: false
        property real s: 1
        property bool live: true
        signal activated()
        width: 36 * button.s
        height: width
        radius: Theme.radiusSm * button.s
        color: button.checked ? Qt.alpha(Theme.accent, area.containsMouse ? 0.42 : 0.32)
            : area.containsMouse && button.enabled ? Qt.alpha(Theme.foreground, 0.13) : Qt.alpha(Theme.foreground, 0.06)
        opacity: button.enabled || button.busy ? 1 : 0.4
        Behavior on color { ColorAnimation { duration: Motion.fast } }
        Behavior on opacity { NumberAnimation { duration: Motion.fast; easing.type: Motion.easeStandard } }

        MotionArea {
            id: area
            accessibleName: button.label
            anchors.fill: parent
            enabled: button.enabled
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: button.activated()
        }

        MaterialIcon {
            compressWithControl: true
            interaction: area.motion
            hovered: area.containsMouse
            anchors.centerIn: parent
            iconName: button.icon
            color: Theme.foreground
            font.pixelSize: 18 * button.s
            opacity: button.busy ? 0 : 1
            Behavior on opacity { NumberAnimation { duration: Motion.fast; easing.type: Motion.easeStandard } }
        }

        ConfirmationIndicator {
            anchors.centerIn: parent
            width: 22 * button.s
            height: width
            s: button.s
            status: button.busy && button.live ? "busy" : ""
        }
    }
}
