import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import "../"
import "../components"
import "../Singletons"
import "../surfaces"
import "../body"

PanelWindow {
    id: overlay
    required property SurfaceRouter router
    required property var modelData
    readonly property real s: modelData ? (modelData.height / 1080) * Flags.uiScale : 1
    // When a monitor is removed modelData becomes null before the overlay is destroyed.
    readonly property string screenName: modelData ? modelData.name : ""
    readonly property real topGap: 8 * Flags.topGap * s
    readonly property bool compact: layoutTransition.compact
    readonly property bool layoutChanging: layoutTransition.active
    readonly property int layoutPhase: layoutTransition.phase
    readonly property bool layoutDocking: layoutTransition.docking
    readonly property real layoutIntegration: layoutTransition.integration
    readonly property bool layoutContentWithdrawn: sideModules.withdrawn && pill.restHeaderOpacity < 0.01
    BarLayoutTransition {
        id: layoutTransition
        requestedCompact: Config.appearance.barLayout === "compact"
        canDock: !overlay.monFullscreen && inputPolicy.sideModulesPresented && !pill.surfaceOpen
            && Math.abs(pill.width - pill.restW) <= 1 && Math.abs(pill.height - pill.coreH) <= 1
            && !pill.notifMorphing && !overlay.launcherFlightBusy
        animateChanges: Config.modules.animateChanges
        exitReady: (overlay.layoutDocking || overlay.layoutContentWithdrawn)
            && fluidCompanion.phase === "idle"
            && recordingCompanion.phase === "idle"
            && (!overlay.mediaOpen || !pill.surfaceOpen && pill.morphCloseness > 0.999)
        settleReady: pill.morphCloseness > 0.999
    }
    readonly property var mediaSurfaceItem: compact || pulledMedia ? pill.surfaceItem : fluidCompanion.surfaceItem
    readonly property real compactLateralAvailable: Math.min(500 * s, (width - pill.restCenterWidth - 72 * s) / 2)
    readonly property real splitLateralAvailable: (width - Math.max(pill.width, pill.targetW)) / 2 - 48 * s
    readonly property real splitDockBudget: (width - pill.restCenterWidth - 36 * s) / 2 - 48 * s
    readonly property real lateralAvailable: Math.max(0, layoutDocking
        ? splitDockBudget + (compactLateralAvailable - splitDockBudget) * layoutIntegration
        : compact ? compactLateralAvailable : splitLateralAvailable)
    readonly property real recordingLeftBoundary: !compact && sideModules.workspaceModule.active
        ? sideModules.x + sideModules.workspaceModule.x + sideModules.workspaceModule.width + 12 * s : 12 * s
    readonly property bool recordingHasRoom: Math.min(pill.x, (width - Math.max(pill.width, pill.targetW)) / 2)
        - recordingLeftBoundary >= Math.max(recordingCompanion.compactWidth, recordingCompanion.hoverWidth) + recordingCompanion.gap
    readonly property string surface: router.openMon === screenName ? router.openSurface : ""
    readonly property bool surfaceOpen: surface.length > 0
    readonly property bool overviewOpen: surface === "overview"
    readonly property bool switcherOpen: surface === "switcher"
    property bool pulledMedia: false
    property bool recordingFromDrop: false
    property bool notificationFromDrop: false
    // Device card (Bluetooth/USB): reuses the centred bud of the
    // notifications, only on the focused monitor and yielding to a notification.
    readonly property bool deviceCardShown: monitorIsFocused && !!DeviceMoments.card
        && (DeviceMoments.cardOpen || DeviceMoments.returning) && !pill.notifDropOpen && !notificationFromDrop
    readonly property bool deviceCardOpen: deviceCardShown && DeviceMoments.cardOpen
    property bool notificationDropOpening: false
    readonly property var pullSettings: Config._effective.gestures
    readonly property bool pullMediaVisible: router.mediaAvailable && Players.has
        && (mediaOpen || (compact ? sideModules.mediaModule.interactive : fluidCompanion.visible && fluidCompanion.open))
    readonly property string pullTarget: pill.pullGesture.resolveTarget(pullSettings.pullTarget, pullMediaVisible, Activities.hasLive)
    function togglePull(target) {
        const visibleMedia = pullMediaVisible
        if (target === "auto") target = pullTarget
        if (target === "focus" && Activities.hasLive) Activities.requestList = true
        const wantsMedia = target === "media" || target === "auto" && visibleMedia
        if (wantsMedia) pulledMedia = true
        const accepted = router.pull(screenName, target, target === "focus" ? surface !== "focus" : undefined, visibleMedia)
        if (!accepted && surface !== "media") pulledMedia = false
        return accepted
    }
    onSurfaceChanged: {
        if (surface !== "media") pulledMedia = false
        if (surface !== "recording" && surface !== "focus") recordingFromDrop = false
        if (surface !== "notifs") notificationFromDrop = false
    }
    readonly property bool mediaOpen: surface === "media"
    readonly property bool settingsOpen: surface === "settings"
    // Building the editor costs 0.4–0.7 s on a busy shell, while freeing it returns only ~10 MB
    // (types, fonts and caches stay). Build it once the desktop settles and keep it.
    property bool settingsKept: false
    onSettingsOpenChanged: if (settingsOpen) settingsKept = true
    Timer { running: !overlay.settingsKept; interval: 4000; onTriggered: overlay.settingsKept = true }
    readonly property bool settingsReturning: !settingsOpen && settingsCompanion.active && surface !== "auth"
    property int profileRequest: 0
    readonly property bool settingsPickerOpen: settingsOpen && settingsCompanion.surfaceItem && settingsCompanion.surfaceItem.pathPickerOpen
    readonly property bool settingsClearsSearch: settingsOpen && settingsCompanion.surfaceItem
        && settingsCompanion.surfaceItem.escapeClearsSearch
    Connections {
        target: settingsCompanion.surfaceItem as SettingsSurface
        function onRequestThemeWallpaper() {
            Qt.callLater(() => overlay.router.toggleSurface(overlay.screenName, "wallpaper"))
        }
    }
    Connections {
        target: overlay.wallpaperOpen ? pill.surfaceItem as WallpaperSurface : null
        function onRequestFolder(path) {
            FilesCenter.request(path)
            Qt.callLater(() => overlay.router.toggleSurface(overlay.screenName, "files"))
        }
    }
    readonly property bool filesOpen: surface === "files"
    readonly property bool filesReturning: !filesOpen && filesCompanion.active && surface !== "auth"
    readonly property bool filesClaimsEscape: filesOpen && filesCompanion.surfaceItem && !!filesCompanion.surfaceItem.escapeClaimed
    readonly property bool mixerPopupOpen: surface === "mixer" && pill.surfaceItem && !!pill.surfaceItem.popupOpen
    readonly property bool sessionOpen: surface === "session"
    readonly property bool wallpaperOpen: surface === "wallpaper"
    readonly property bool mediaPanelOpen: wallpaperOpen || overviewOpen
        || (surface === "calendar" && !settingsReturning && !filesReturning)
    property bool mediaPanelReturning: false
    onMediaPanelOpenChanged: {
        mediaPanelReturnTimer.stop()
        mediaPanelReturning = !mediaPanelOpen && !Flags.reduceMotion
        if (mediaPanelReturning) mediaPanelReturnTimer.restart()
    }
    Timer {
        id: mediaPanelReturnTimer
        interval: Motion.morph
        onTriggered: overlay.mediaPanelReturning = false
    }
    readonly property bool launcherOpen: surface === "launcher"
    // Hyprland monitor of this overlay and its work area (discounting reserved zones).
    readonly property var hyprMonitor: {
        const list = Hyprland.monitors.values
        for (let i = 0; i < list.length; ++i) if (modelData && list[i].name === modelData.name) return list[i]
        return null
    }
    readonly property rect workArea: {
        const r = hyprMonitor && hyprMonitor.lastIpcObject && hyprMonitor.lastIpcObject.reserved
            ? hyprMonitor.lastIpcObject.reserved : [0, 0, 0, 0]
        return Qt.rect(r[0], r[1], Math.max(1, width - r[0] - r[2]), Math.max(1, height - r[1] - r[3]))
    }
    readonly property bool mediaDocking: router.mediaDockPendingMon === screenName
    readonly property bool launcherClosing: launcherOpen && router.launcherClosePhase !== 0
    readonly property bool launcherReturning: launcherOpen && router.launcherClosePhase === 2
    // The launcher is the pill itself: it gathers into a drop, falls into place and opens;
    // on close it gathers, rises and becomes the pill again (LauncherDropMotion).
    readonly property bool launcherCardOpen: launcherOpen && !launcherClosing
    // While it travels or settles, the middle drop stays absorbed in the pill.
    readonly property bool launcherFlightBusy: launcherDrop.active || launcherSettling
    // After returning up the pill still widens to its rest size: the middle drop
    // waits for it to finish so it doesn't bud against a growing pill.
    property bool launcherSettling: false
    function updateLauncherSettling() {
        if (launcherDrop.active) launcherSettling = true
        else if (launcherSettling && !launcherOpen && (pill.morphCloseness > 0.999 || pill.surfaceOpen))
            launcherSettling = false
    }
    onLauncherOpenChanged: updateLauncherSettling()
    Connections {
        target: launcherDrop
        function onActiveChanged() { overlay.updateLauncherSettling() }
    }
    Connections {
        target: pill
        function onMorphClosenessChanged() { overlay.updateLauncherSettling() }
        function onSurfaceOpenChanged() { overlay.updateLauncherSettling() }
    }
    LauncherDropMotion {
        id: launcherDrop
        s: overlay.s
        open: overlay.launcherCardOpen
        reduceMotion: Flags.reduceMotion
        // Same place as the launcher anchored at the top before: centred on screen.
        landing: Math.max(overlay.topGap * 2, (overlay.height - SurfaceGeometry.launcherSurface.height * overlay.s) / 2)
            - overlay.topGap
        dropSize: pill.dropSize
        pillW: pill.width
        pillH: pill.height
        holdAtTop: !overlay.compact && fluidCompanion.active
    }
    OverlayInputPolicy {
        id: inputPolicy
        objectName: "beadInputPolicy"
        monitorName: overlay.modelData ? overlay.modelData.name : ""
        focusedMonitorName: Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : ""
        monitors: Hyprland.monitors.values
        surface: overlay.surface
        launcherClosing: overlay.launcherClosing
        pointerPull: (pill.pullGesture.candidate || pill.pullGesture.active) && !pill.pullGesture.scrolling
        wheelHold: pill.pullGesture.scrolling && pill.pullGesture.wasOpen
            || fluidCompanion.gestureCandidate || recordingCompanion.gestureCandidate || sessionCompanion.gestureCandidate || notificationCompanion.gestureCandidate
        pillX: pill.x; pillY: pill.y
        pillWidth: pill.width; pillHeight: pill.height
        pillTargetW: pill.targetW; pillTargetH: pill.targetH
        mediaActive: !overlay.compact && fluidCompanion.active
        mediaX: fluidCompanion.xPos; mediaY: fluidCompanion.yPos
        mediaW: fluidCompanion.wPos; mediaH: fluidCompanion.hPos
        recordingActive: recordingCompanion.active && !overlay.monFullscreen
        recordingX: recordingCompanion.visualX; recordingY: recordingCompanion.yPos
        recordingW: recordingCompanion.wPos; recordingH: recordingCompanion.hPos
        sessionActive: sessionCompanion.active
        sessionX: sessionCompanion.visualX; sessionY: sessionCompanion.yPos
        sessionW: sessionCompanion.wPos; sessionH: sessionCompanion.hPos
        settingsActive: overlay.settingsOpen && settingsCompanion.active
        settingsX: settingsCompanion.visualX; settingsY: settingsCompanion.yPos
        settingsW: settingsCompanion.wPos; settingsH: settingsCompanion.hPos
        filesActive: overlay.filesOpen && filesCompanion.active
        filesX: filesCompanion.visualX; filesY: filesCompanion.yPos
        filesW: filesCompanion.wPos; filesH: filesCompanion.hPos
    }
    /** This monitor is the focused one (so the overview/wallpaper only
     *  steal the keyboard on it and the arrows/Tab operate on the right screen). */
    readonly property bool monitorIsFocused: inputPolicy.monitorIsFocused
    /** An open surface must always keep its close route. We
     *  don't depend on the focused monitor: an IPC call can open it
     *  during the same frame in which Hyprland hasn't yet updated
     *  `focusedMonitor`, and that left ESC without a receiver. */
    readonly property bool kbFocusWanted: inputPolicy.kbFocusWanted
    // modal = grabs full-screen input + backdrop-dismiss. ONLY when a real
    // surface is open (overview/media/calendar/…). At rest NEVER:
    // neither hover nor peek capture the screen (pill.pinned is only visual).
    // BEFORE it included `pill.pinned` → on pill hover the overlay set
    // fullRegion and the whole screen swallowed clicks/scroll (the "frozen
    // mouse": the dismiss MouseArea ate them; if the HoverHandler never
    // released hovered, it stayed stuck forever). Tide uses a union
    // of per-surface regions (never full-screen) — here we remove the cause.
    readonly property bool modal: inputPolicy.modal

    /**
     * True while the active workspace of this monitor has a
     * window in real fullscreen: the pill retracts and the whole layer
     * is click-through. (defensive: if lastIpcObject is missing → false)
     */
    readonly property bool monFullscreen: inputPolicy.monFullscreen
    // A single progress to withdraw the pill and drops in fullscreen: before, the pill
    // slid/faded while the drops vanished at once, ending up
    // loose. With reduceMotion it resolves without travel.
    property real fullscreenHide: monFullscreen && !switcherOpen ? 1 : 0
    Behavior on fullscreenHide {
        enabled: !Flags.reduceMotion
        NumberAnimation {
            duration: Motion.morph
            easing.type: Motion.easeMorph
            easing.bezierCurve: Motion.morphCurve
        }
    }
    readonly property real fullscreenLift: -fullscreenHide * (pill.height + topGap)

    function dismissInFullscreen() {
        if (monFullscreen && !switcherOpen) router.dismissMonitor(screenName)
    }
    onMonFullscreenChanged: dismissInFullscreen()
    Connections {
        target: router
        function onOpenSurfaceChanged() { Qt.callLater(overlay.dismissInFullscreen) }
        function onOpenMonChanged() { Qt.callLater(overlay.dismissInFullscreen) }
        function onMediaDockPendingMonChanged() { Qt.callLater(overlay.dismissInFullscreen) }
        function onPeekMonChanged() { Qt.callLater(overlay.dismissInFullscreen) }
    }

    screen: modelData
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    // Every modal surface must receive keyboard input without a preliminary click.
    WlrLayershell.keyboardFocus: inputPolicy.exclusiveFocus && !Screenshot.picking
        ? WlrKeyboardFocus.Exclusive
        : WlrKeyboardFocus.None
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell.azog"

    anchors { top: true; left: true; right: true; bottom: true }

    mask: Screenshot.picking || inputPolicy.maskMode === "hidden" ? hiddenRegion : (inputPolicy.maskMode === "full" ? fullRegion : pillRegion)
    Region { id: hiddenRegion }
    Region {
        id: pillRegion
        readonly property real baseW: inputPolicy.baseW
        readonly property real baseH: inputPolicy.baseH
        x: inputPolicy.maskX
        y: inputPolicy.maskY
        width: inputPolicy.maskW
        height: inputPolicy.maskH
        onXChanged: changed()
        onYChanged: changed()
        onWidthChanged: changed()
        onHeightChanged: changed()
        Region {
            x: notificationCompanion.visualX; y: notificationCompanion.yPos
            width: notificationCompanion.active ? notificationCompanion.wPos : 0
            height: notificationCompanion.active ? notificationCompanion.hPos : 0
        }
        Region {
            x: messenger.hitItem.x; y: messenger.hitItem.y
            width: messenger.acceptsClick ? messenger.hitItem.width : 0
            height: messenger.acceptsClick ? messenger.hitItem.height : 0
            shape: RegionShape.Ellipse
        }
        Region {
            readonly property bool acceptsInput: sideModules.workspaceModule.interactive
            x: acceptsInput ? sideModules.x + sideModules.workspaceModule.x : 0
            y: acceptsInput ? sideModules.y + sideModules.workspaceModule.y : 0
            width: acceptsInput ? sideModules.workspaceModule.width : 0
            height: acceptsInput ? sideModules.workspaceModule.height : 0
        }
        Region {
            readonly property bool acceptsInput: sideModules.userModule.interactive
            x: acceptsInput ? sideModules.x + sideModules.userModule.x : 0
            y: acceptsInput ? sideModules.y + sideModules.userModule.y : 0
            width: acceptsInput ? sideModules.userModule.width : 0
            height: acceptsInput ? sideModules.userModule.height : 0
        }
        Region {
            readonly property bool acceptsInput: sideModules.statusModule.interactive
            x: acceptsInput ? sideModules.x + sideModules.statusModule.x : 0
            y: acceptsInput ? sideModules.y + sideModules.statusModule.y : 0
            width: acceptsInput ? sideModules.statusModule.width : 0
            height: acceptsInput ? sideModules.statusModule.height : 0
        }
        Region {
            readonly property bool acceptsInput: sideModules.mediaModule.interactive
            x: acceptsInput ? sideModules.x + sideModules.mediaModule.x : 0
            y: acceptsInput ? sideModules.y + sideModules.mediaModule.y : 0
            width: acceptsInput ? sideModules.mediaModule.width : 0
            height: acceptsInput ? sideModules.mediaModule.height : 0
        }
    }
    Region {
        id: fullRegion
        width: overlay.width
        height: overlay.height
    }

    // glass backdrop of the overview: subtle dim when open. It is not
    // the "dark screen" of the separate-window approach — it only dims slightly
    // so the pill-morph (with the overview inside) dominates visually.
    // The dim stays below the compositor's blur threshold (layer rule ignore_alpha 0.15):
    // crossing it switched a full-screen blur on or off in a single frame. A whole-screen
    // change also starts and ends gently; a decelerating curve put a quarter of it in frame one.
    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, Theme.shadowOpacity > 0 ? 0.4 : 0.36)
        opacity: overlay.overviewOpen ? 0.34 : 0
        visible: opacity > 0.005
        z: 0
        Behavior on opacity {
            NumberAnimation { duration: Motion.standardLarge; easing.type: Easing.InOutSine }
        }
    }

    // backdrop dismiss: click outside the pill → closes (overview or surface).
    // enabled follows modal (= surfaceOpen): rest/peek never capture.
    MouseArea {
        anchors.fill: parent
        enabled: overlay.surfaceOpen && !overlay.settingsPickerOpen
        acceptedButtons: Qt.AllButtons
        z: 0
        onPressed: (mouse) => {
            if (overlay.surfaceOpen) {
                if (inputPolicy.outsideBodies(mouse.x, mouse.y)) router.close();
            } else {
                router.peekMon = "";
            }
        }
    }

    // Askpass needs compositor-level focus, not just QML activeFocus.
    // Limit the grab to auth so ordinary surfaces keep their normal
    // click-through behavior.
    HyprlandFocusGrab {
        active: inputPolicy.authFocusGrab && !Screenshot.picking
        windows: [overlay]
    }

    function dismissSurface() {
        if (overlay.mediaOpen && overlay.mediaSurfaceItem && overlay.mediaSurfaceItem.lyricsOpen)
            overlay.mediaSurfaceItem.lyricsOpen = false
        else router.close()
    }

    // Fallback window-level shortcut: also closes when a
    // surface (for example the launcher's TextInput) has focus.
    Shortcut {
        sequence: "Escape"
        enabled: inputPolicy.escapeShortcutEnabled && !overlay.settingsPickerOpen && !overlay.mixerPopupOpen && !overlay.settingsClearsSearch && !overlay.filesClaimsEscape
        onActivated: overlay.dismissSurface()
    }
    Shortcut {
        sequence: "Meta+I"
        enabled: overlay.settingsOpen && !overlay.settingsPickerOpen
        onActivated: router.close()
    }

    FocusScope {
        id: focusScope
        objectName: "beadOverlayContent"
        anchors.fill: parent
        // Closed surfaces release keyboard input to the desktop.
        focus: overlay.kbFocusWanted
        // When the monitor is removed, forceActiveFocus() emits focusChanged again
        // on the dying window and recurses until the stack is exhausted.
        property bool grabbing: false
        onFocusChanged: if (focus && !grabbing) {
            grabbing = true
            focusScope.forceActiveFocus()
            grabbing = false
        }
        // focus re-grab when the morph settles: the first forceActiveFocus()
        // may run before the compositor grants Exclusive keyboard
        // (race) and then Tab/arrows wouldn't arrive. We re-grab once.
        Timer {
            running: overlay.kbFocusWanted && overlay.surface !== "auth"
            interval: Motion.morph + 40
            repeat: false
            onTriggered: if (overlay.kbFocusWanted) {
                if (!focusScope.activeFocus) focusScope.forceActiveFocus()
                if (overlay.settingsOpen && settingsCompanion.surfaceItem)
                    settingsCompanion.surfaceItem.activate()
            }
        }

        HoverHandler {
            parent: pill
            onHoveredChanged: pill.hovered = hovered
            onPointChanged: {
                pill.pointerX = point.position.x
                pill.pointerY = point.position.y
            }
        }

        TopBarModules {
            id: sideModules
            objectName: "beadModules"
            x: overlay.layoutDocking ? (overlay.width - width) / 2 : overlay.compact ? pill.x : 0
            y: overlay.layoutDocking ? overlay.topGap * integration : overlay.compact ? pill.y : 0
            width: overlay.layoutDocking ? overlay.width + (contentWidth - overlay.width) * integration
                : overlay.compact ? pill.width : overlay.width
            height: overlay.layoutDocking ? pill.coreH
                : overlay.compact ? pill.height : overlay.height
            z: overlay.compact || overlay.layoutDocking ? 3 : 1
            compact: overlay.compact
            integration: overlay.layoutIntegration
            docking: overlay.layoutDocking
            inputAllowed: !overlay.layoutChanging
            topGap: docking ? overlay.topGap * (1 - integration) + 4 * overlay.s * integration
                + 8 * overlay.s * Math.pow(Math.sin(Math.PI * integration), 2)
                : overlay.compact ? (height - 48 * overlay.s) / 2 : overlay.topGap
            // Depth: while a surface owns attention the side modules recede a step (opacity only,
            // no travel, so reduceMotion keeps it); each module composites as one layer meanwhile.
            property real lateralDepth: !overlay.compact && pill.surfaceOpen && !pill.launcherReturning ? 0.82 : 1
            Behavior on lateralDepth {
                enabled: Config.modules.animateChanges && !Flags.reduceMotion
                NumberAnimation { duration: Motion.standard; easing.type: Motion.easeStandard }
            }
            depth: lateralDepth
            opacity: docking || !overlay.compact ? 1 : pill.opacity * ((!pill.surfaceOpen || pill.launcherReturning)
                && !pill.notifMorphing ? pill.morphRestReturn
                    * Math.max(0, Math.min(1, (pill.width - pill.restW + 40 * overlay.s) / (40 * overlay.s))) : 0)
            s: overlay.s
            screenName: overlay.screenName
            availableWidth: overlay.lateralAvailable
            centerWidth: pill.restCenterWidth
            presented: (!overlay.layoutChanging || docking) && inputPolicy.sideModulesPresented
                && (!overlay.compact || !pill.notifMorphing)
            onRequestSurface: name => {
                if (name === "profile") {
                    overlay.profileRequest++
                    if (!overlay.settingsOpen && router.mediaDockPendingSurface !== "settings")
                        router.toggleSurface(overlay.screenName, "settings")
                } else router.toggleSurface(overlay.screenName, name)
            }
        }

        // ---- overview keyboard navigation ----
        // Tab cycles controls; →/↓ = next ws · ←/↑ = previous
        // h/l = left/right · j/k = down/up (rows)
        // 1-9,0 = jump to the ws at position N of the group
        // Enter/Space = go to the selected ws · Esc = close
        // Super+Tab = close (toggle off, same bind that opened it)
        Keys.onPressed: (event) => {
            if (!overlay.surfaceOpen || overlay.settingsPickerOpen) return
            var it = overlay.sessionOpen ? sessionCompanion.surfaceItem : pill.surfaceItem
            if (overlay.surface === "session" && it && it.handleKey) {
                it.handleKey(event)
                if (event.accepted) return
            }
            if ((event.modifiers & Qt.MetaModifier) && event.key === Qt.Key_Tab) {
                router.close(); event.accepted = true; return
            }
            // ESC closes any open surface (notifs, calendar, mixer…)
            if (event.key === Qt.Key_Escape) {
                overlay.dismissSurface(); event.accepted = true; return
            }
            // Keyboard navigation (Tab/arrows/hjkl/numbers/Enter) only
            // applies to the overview and the wallpaper picker.
            if (!overlay.overviewOpen && !overlay.wallpaperOpen) return
            if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) return
            if (overlay.wallpaperOpen && event.key === Qt.Key_Space && it && it.holdPressed) {
                // Tap applies; holding peeks at the selection full screen until release.
                if (!event.isAutoRepeat) it.holdPressed()
                event.accepted = true; return
            }
            if (overlay.wallpaperOpen && it && it.shuffle && (event.key === Qt.Key_Home || event.key === Qt.Key_End || event.key === Qt.Key_R)) {
                if (event.key === Qt.Key_Home) it.first()
                else if (event.key === Qt.Key_End) it.last()
                else it.shuffle()
                event.accepted = true; return
            }
            if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                if (it && it.commitSelection) it.commitSelection()
                event.accepted = true; return
            }
            // numbers 1-9, 0 → direct jump to the ws at that position of the group
            if (event.key >= Qt.Key_0 && event.key <= Qt.Key_9 && !(event.modifiers & Qt.ControlModifier)) {
                if (it && it.goIndex) it.goIndex(event.key === Qt.Key_0 ? 0 : event.key - Qt.Key_0)
                event.accepted = true; return
            }
            var dir = 0
            if (event.key === Qt.Key_Right || event.key === Qt.Key_Down || event.key === Qt.Key_L || event.key === Qt.Key_J) dir = 1
            else if (event.key === Qt.Key_Left || event.key === Qt.Key_Up || event.key === Qt.Key_H || event.key === Qt.Key_K) dir = -1
            if (dir !== 0) {
                // j/k (vertical) move by rows, h/l and arrows by columns
                if ((event.key === Qt.Key_J || event.key === Qt.Key_K)
                        && it && it.cycleRow) it.cycleRow(dir)
                else if (it && it.cycle) it.cycle(dir)
                event.accepted = true
            }
        }

        Keys.onReleased: (event) => {
            if (event.key !== Qt.Key_Space || event.isAutoRepeat || !overlay.wallpaperOpen) return
            const it = pill.surfaceItem
            if (it && it.holdReleased) { it.holdReleased(); event.accepted = true }
        }

        // wheel over the grid → scrolls the workspace group
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.NoButton
            enabled: overlay.overviewOpen
            onWheel: (wheel) => {
                if (pill.surfaceItem && pill.surfaceItem.shiftGroup)
                    pill.surfaceItem.shiftGroup(wheel.angleDelta.y > 0 ? -1 : 1)
        }
    }

    BodyMessenger {
        id: messenger
        objectName: "bodyMessenger"
        anchors.fill: parent
        z: 1
        hitParent: overlay.contentItem
        engine: pill.bodyPresentation.engine
        bodyShader: pill.bodyPresentation.shader
        bodyOrigin: Qt.point(pill.x + pill.bodyPresentation.x - pill.bodyPresentation.margin,
            pill.y + pill.bodyPresentation.y - pill.bodyPresentation.margin)
        reduceMotion: Flags.reduceMotion
        acceptFiles: Config.appearance.personality && Config.appearance.bodyMessenger === true
        enabled: acceptFiles && pill.bodyPresentation.resting && pill.bodyPresentation.running
            && pill.bodyPresentation.shaderSupported && !pill.bodyPresentation.shaderFailed
            && !overlay.monFullscreen
    }
    Binding { target: pill.bodyPresentation; property: "messengerActive"; value: messenger.shaderActive }
    Binding { target: pill.bodyPresentation; property: "docked"; value: messenger.docked }
    Binding { target: pill.bodyPresentation; property: "dock"; value: messenger.dock }
    Binding { target: pill.bodyPresentation; property: "dockHovered"; value: messenger.dockHovered }
    Binding { target: pill.bodyPresentation; property: "dockPressed"; value: messenger.dockPressed }
    Binding { target: messenger; property: "dockProgress"; value: pill.bodyPresentation.dockProgress }
    Connections {
        target: overlay.router
        function onFileActivationRequested(monitor) {
            if (monitor === overlay.screenName) messenger.activate()
        }
        function onFileOffered(monitor, path) {
            if (monitor === overlay.screenName) messenger.offerFile(path)
        }
    }
    Connections {
        target: Recording
        function onSaved(path) {
            const monitor = overlay.router.focusedMonitorName || (DisplaySettings.primaryScreen ? DisplaySettings.primaryScreen.name : "")
            if (monitor === overlay.screenName) messenger.offerFile(path)
        }
    }

    Pill {
            id: pill
            objectName: "beadPill"
            z: overlay.surface === "auth" ? 5 : 2
            anchors.top: parent.top
            // The launcher travels with the pill: launcherDrop.offset lowers it as a drop
            // to the centre of the screen and raises it again on close.
            // The wallpaper gives extra breathing room below the top edge so it does
            // NOT look like a dock stuck to the screen (it acts floating).
            anchors.topMargin: (overlay.wallpaperOpen
                ? Math.max(overlay.topGap * 2, 18 * overlay.s)
                : overlay.topGap) + launcherDrop.offset
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.alignWhenCentered: false

            Behavior on anchors.topMargin {
                enabled: !Flags.reduceMotion && !launcherDrop.active && !overlay.launcherOpen
                SmoothedAnimation { duration: Motion.morph; velocity: -1 }
            }
            s: overlay.s
            screenName: overlay.screenName
            notificationExternalSettling: notificationCompanion.active && !notificationCompanion.settled
            recordingDetached: recordingCompanion.open || recordingCompanion.active
            companionBlocked: overlay.launcherOpen || overlay.launcherFlightBusy || overlay.surface === "auth"
            companionCodeFocused: {
                const top = Hyprland.activeToplevel
                const app = top && top.lastIpcObject ? String(top.lastIpcObject.class || "").toLowerCase() : ""
                return /(^|[. -])(kitty|alacritty|foot|wezterm|ghostty|konsole|code|codium|zed|neovide|emacs|terminal)([. -]|$)/.test(app)
            }
            layoutChanging: overlay.layoutChanging
            layoutDocking: overlay.layoutDocking
            interactionOpen: overlay.surfaceOpen
            restIntegration: layoutTransition.outlineIntegration
            restHeight: SurfaceGeometry.restHeight
                + (SurfaceGeometry.compactRestHeight - SurfaceGeometry.restHeight) * restIntegration
            restLeftWidth: overlay.compact || overlay.layoutDocking ? sideModules.leftWidth : 0
            restRightWidth: overlay.compact || overlay.layoutDocking ? sideModules.rightWidth : 0
            surface: (overlay.mediaOpen && !overlay.pulledMedia && (!overlay.compact || overlay.layoutChanging)) || overlay.sessionOpen || overlay.settingsOpen || overlay.settingsReturning || overlay.filesOpen || overlay.filesReturning
                || overlay.notificationFromDrop && overlay.surface === "notifs"
                || overlay.recordingFromDrop && (overlay.surface === "recording" || overlay.surface === "focus") ? "" : overlay.surface
            launcherClosing: overlay.launcherClosing
            launcherClosePhase: router.launcherClosePhase
            dropMode: launcherDrop.dropMode
            forcePinned: router.peekMon === overlay.screenName
            fluidCompanion0: fluidCompanion
            fluidCompanion1: sessionCompanion
            fluidCompanion2: overlay.filesOpen || filesCompanion.active ? filesCompanion : settingsCompanion
            fluidCompanion3: recordingCompanion
            fluidCompanion4: notificationCompanion
            fluidJoined: (!overlay.compact && (!overlay.surfaceOpen || overlay.sessionOpen) && fluidCompanion.joined)
                || sessionCompanion.joined || settingsCompanion.joined || filesCompanion.joined || recordingCompanion.joined
                || notificationCompanion.joined
            fluidEdgeExposure: Math.min(
                !overlay.compact && (!overlay.surfaceOpen || overlay.sessionOpen) ? fluidCompanion.edgeExposure : 1,
                sessionCompanion.edgeExposure, settingsCompanion.edgeExposure, filesCompanion.edgeExposure, recordingCompanion.edgeExposure,
                notificationCompanion.edgeExposure)
            fluidCaptureExtra: settingsCompanion.active ? settingsCompanion.captureExtra
                : filesCompanion.active ? filesCompanion.captureExtra
                : overlay.compact || overlay.surfaceOpen && !overlay.sessionOpen ? 0 : fluidCompanion.captureExtra
            fluidCaptureLeftExtra: Math.max(sessionCompanion.captureExtra, recordingCompanion.captureExtra)
            opacity: 1 - overlay.fullscreenHide
            visible: opacity > 0.005
            transform: Translate { y: overlay.fullscreenLift }

            pullEnabled: overlay.pullSettings.enabled && !overlay.sessionOpen && !overlay.settingsOpen
                && !overlay.switcherOpen
                && !overlay.settingsReturning && !overlay.filesOpen && !overlay.filesReturning && !overlay.monFullscreen
                && !launcherDrop.dropMode && !launcherDrop.moving
                && (overlay.surfaceOpen || overlay.pullTarget !== "media" || overlay.router.mediaAvailable)
            pullTarget: overlay.pullTarget
            onPullPrepare: name => {
                if (name === "media") overlay.pulledMedia = true
                if (name === "focus" && Activities.hasLive) Activities.requestList = true
                // Deferred: pointer/wheel handlers emit this mid-delivery, and
                // swapping surfaces there frees items Qt is still iterating.
                Qt.callLater(() => overlay.router.pull(overlay.screenName, name, true))
            }
            onPullSettled: (name, opened) => {
                if (name === "media" && opened) overlay.pulledMedia = true
                Qt.callLater(() => overlay.router.pull(overlay.screenName, name, opened))
            }
            onRequestSurface: (name) => router.toggleSurface(overlay.screenName, name)
            onRequestClose: router.close()

            // ---- notification morph (Bead) ----
            // The pill morphs to show the active notif (replaces Toast).
            // Only the focused monitor shows the morph; the rest see the pill at rest.
            notificationsEnabled: overlay.monitorIsFocused
        }

        // Apps are born from the island: the drop of the launched icon flies to its window.
        // Only draws during the flight; it captures no input and doesn't touch the mask.
        LaunchFlight {
            id: launchFlight
            objectName: "beadLaunchFlight"
            anchors.fill: parent
            z: 3
            s: overlay.s
            monitorName: overlay.modelData ? overlay.modelData.name : ""
            fullscreen: overlay.monFullscreen
            bodyX: pill.x; bodyY: pill.y
            bodyW: pill.width; bodyH: pill.height
            bodyRadius: pill.morphRadius
            workArea: overlay.workArea
            workspaceTarget: sideModules.workspaceModule.active
                ? Qt.rect(sideModules.x + sideModules.workspaceModule.x, sideModules.y + sideModules.workspaceModule.y,
                          sideModules.workspaceModule.width, sideModules.workspaceModule.height)
                : Qt.rect(0, 0, 0, 0)
            visibleWorkspaceId: overlay.hyprMonitor && overlay.hyprMonitor.activeWorkspace ? overlay.hyprMonitor.activeWorkspace.id : -1
            Connections {
                target: Apps
                function onLaunchAnnounced(info) {
                    if (overlay.launcherOpen) launchFlight.begin(info)
                }
            }
        }

        FluidRecordingCompanion {
            id: recordingCompanion
            objectName: "beadRecordingCompanion"
            anchors.fill: parent
            z: 3
            body: pill
            waterBody: pill.bodyPresentation
            leftSide: true
            s: overlay.s
            screenName: overlay.screenName
            recordingActive: Recording.engaged
            focusRemainingSeconds: FocusSession.remainingSeconds
            activity: Activities.primary
            activityCount: Activities.count
            recordingPhase: Recording.uncertain ? "unknown" : Recording.phase
            elapsedText: Recording.timeText
            tallBar: overlay.compact
            countdown: Recording.countdown
            focusActive: !Recording.engaged && FocusSession.active
            open: (Recording.engaged || FocusSession.active || Activities.count > 0) && !overlay.layoutChanging && !overlay.monFullscreen
                && overlay.recordingHasRoom && !overlay.sessionOpen && sessionCompanion.phase === "idle"
                && !overlay.settingsOpen && settingsCompanion.phase === "idle"
                && !overlay.filesOpen && filesCompanion.phase === "idle"
            bodyBusy: pill.surfaceOpen || pill.notifMorphing
            opacity: 1 - overlay.fullscreenHide
            transform: Translate { y: overlay.fullscreenLift }
            gesturesEnabled: overlay.pullSettings.enabled
            expanded: overlay.recordingFromDrop && (overlay.surface === "recording" || overlay.surface === "focus")
            onRequestOpen: name => {
                if (Activities.count > 0) Activities.requestList = true
                if (router.openFromDrop(overlay.screenName, name)) overlay.recordingFromDrop = true
            }
            onRequestRecording: {
                if (Activities.count > 0) Activities.requestList = true
                router.toggleSurface(overlay.screenName, recordingCompanion.surfaceName)
            }
        }

        FluidCompanion {
            id: sessionCompanion
            anchors.fill: parent
            z: 3
            body: pill
            waterBody: pill.bodyPresentation
            leftSide: true
            gesturesEnabled: overlay.pullSettings.enabled
            onRequestOpen: name => router.openFromDrop(overlay.screenName, name)
            surfaceName: "session"
            surfaceSize: SurfaceGeometry.sessionSurface
            open: overlay.sessionOpen && !overlay.settingsReturning && !overlay.filesReturning && recordingCompanion.phase === "idle"
            expanded: overlay.sessionOpen && !overlay.settingsReturning && !overlay.filesReturning
            bodyBusy: pill.surfaceOpen || pill.notifMorphing
            s: overlay.s
            screenName: overlay.screenName
            opacity: 1 - overlay.fullscreenHide
            transform: Translate { y: overlay.fullscreenLift }
            onRequestToggle: { if (overlay.sessionOpen) router.close() }
        }

        FluidCompanion {
            id: settingsCompanion
            anchors.fill: parent
            z: overlay.settingsReturning ? 1 : 4
            body: pill
            waterBody: pill.bodyPresentation
            centered: true
            surfaceName: "settings"
            surfaceSize: SurfaceGeometry.settingsSurface
            // Settings is the largest surface (~2,400 items), built asynchronously in idle time
            // after startup (settingsKept). The page survives here across rebuilds.
            QtObject { id: settingsMemory; property int page: 0; property string systemTab: "general" }
            expandedContent: Component {
                SettingsSurface {
                    memory: settingsMemory
                    profileRequest: overlay.profileRequest
                    s: overlay.s
                    open: overlay.settingsOpen || (settingsCompanion.active && settingsCompanion.cardContentProgress > 0.01)
                    closing: !overlay.settingsOpen
                    morphCloseness: settingsCompanion.cardContentProgress
                    onRequestClose: router.close()
                }
            }
            retainExpandedContent: overlay.settingsOpen || settingsCompanion.active || overlay.settingsKept
            asynchronousExpandedContent: true
            open: overlay.settingsOpen
            expanded: overlay.settingsOpen
            bodyBusy: pill.surfaceOpen || pill.notifMorphing
            s: overlay.s
            screenName: overlay.screenName
            opacity: 1 - overlay.fullscreenHide
            transform: Translate { y: overlay.fullscreenLift }
            onRequestToggle: { if (overlay.settingsOpen) router.close() }
        }

        // The explorer hangs from the pill exactly like settings: its own centred body.
        FluidCompanion {
            id: filesCompanion
            anchors.fill: parent
            z: overlay.filesReturning ? 1 : 4
            body: pill
            waterBody: pill.bodyPresentation
            centered: true
            surfaceName: "files"
            surfaceSize: SurfaceGeometry.filesSurface
            expandedContent: Component {
                FilesSurface {
                    s: overlay.s
                    open: overlay.filesOpen || (filesCompanion.active && filesCompanion.cardContentProgress > 0.01)
                    closing: !overlay.filesOpen
                    morphCloseness: filesCompanion.cardContentProgress
                    onRequestClose: router.close()
                }
            }
            retainExpandedContent: overlay.filesOpen || filesCompanion.active
            asynchronousExpandedContent: true
            open: overlay.filesOpen
            expanded: overlay.filesOpen
            bodyBusy: pill.surfaceOpen || pill.notifMorphing
            s: overlay.s
            screenName: overlay.screenName
            opacity: 1 - overlay.fullscreenHide
            transform: Translate { y: overlay.fullscreenLift }
            onRequestToggle: { if (overlay.filesOpen) router.close() }
        }

        // Informational notifications bud below the pill; it keeps its content.
        // Its gesture keeps the same focus/mask capture as the pill and side drops.
        FluidCompanion {
            id: notificationCompanion
            objectName: "beadNotificationCompanion"
            anchors.fill: parent
            z: 5
            body: pill
            waterBody: pill.bodyPresentation
            centered: true
            below: true
            springRate: 1.5
            surfaceName: overlay.deviceCardShown ? "device" : overlay.notificationFromDrop ? "notifs" : "notification"
            surfaceSize: overlay.deviceCardShown ? Qt.size(380, DeviceMoments.card && DeviceMoments.card.kind === "storage" ? 112 : 84)
                : overlay.notificationFromDrop ? SurfaceGeometry.notificationsSurface : Qt.size(380, 72)
            property QtObject notificationDragMotion: QtObject {
                property real width: notificationCompanion.wPos
                property real height: notificationCompanion.hPos
                property real radius: notificationCompanion.cardRadius
                property real coreH: notificationCompanion.moduleH
                property real restW: coreH
                property bool integrating: !notificationCompanion.settled
                property real velW: notificationCompanion.vw
                property real velH: notificationCompanion.vh
                property bool grabbed: false
                property bool gestureSpring: false
                property real grabW: width
                property real grabH: height
                property real grabRadius: radius
                property real grabProgress: 0
                function grab() {
                    grabW = width; grabH = height; grabRadius = radius
                    grabbed = true
                }
                onGrabWChanged: if (grabbed) {
                    notificationCompanion.wPos = grabW
                    notificationCompanion.xPos = notificationCompanion.bodyX + (notificationCompanion.bodyW - grabW) / 2
                }
                onGrabHChanged: if (grabbed) notificationCompanion.hPos = grabH
                function release(vw, vh, gesture) {
                    notificationCompanion.vw = vw; notificationCompanion.vh = vh
                    grabbed = false
                    notificationCompanion.gestureCandidate = false
                }
            }
            expandedContentDelay: 0.6
            expandedContent: overlay.deviceCardShown ? deviceContent : overlay.notificationFromDrop ? null : notificationContent
            Component {
                id: deviceContent
                DeviceMomentCard {
                    readonly property var moment: DeviceMoments.card
                    readonly property bool isStorage: !!moment && moment.kind === "storage"
                    s: overlay.s
                    pillWidth: notificationCompanion.cardW
                    pillHeight: notificationCompanion.cardH
                    closeness: 1
                    kind: isStorage ? "storage" : "bluetooth"
                    glyph: isStorage ? "usb" : moment ? (DeviceMoments.kindGlyphs[moment.deviceKind] || "bluetooth") : "bluetooth"
                    title: moment ? moment.name : ""
                    subtitle: isStorage ? moment.sizeLabel : ""
                    batteries: moment && !isStorage ? DeviceMoments.batteriesOf(moment.device) : []
                    ejectState: DeviceMoments.cardState
                    errorText: DeviceMoments.cardError
                    onHoverChanged: hovered => DeviceMoments.cardHovered = hovered
                    onActivated: DeviceMoments.activateCard()
                    onOpenRequested: DeviceMoments.openMount()
                    onEjectRequested: DeviceMoments.eject()
                }
            }
            Component {
                id: notificationContent
                BeadNotification {
                    gestureMotion: notificationCompanion.notificationDragMotion
                    gesturesEnabled: overlay.pullSettings.enabled
                    onGestureStarted: {
                        notificationCompanion.gestureCandidate = true
                        pill.pauseNotification()
                    }
                    onGestureFinished: action => {
                        if (action === "open") {
                            overlay.notificationDropOpening = true
                        }
                        pill.finishNotification(action)
                    }
                    onGestureSettled: (name, opened) => {
                        if (opened) Qt.callLater(() => {
                            overlay.notificationFromDrop = true
                            overlay.router.pull(overlay.screenName, "notifs", true)
                            overlay.notificationDropOpening = false
                            notificationCompanion.bloom()
                        })
                    }

                    notification: pill.activeNotif
                    s: overlay.s
                    pillWidth: notificationCompanion.cardW
                    pillHeight: notificationCompanion.cardH
                    closeness: 1
                    iconResolved: pill._notifIconResolved
                    iconSource: pill.notificationIcon
                }
            }
            retainExpandedContent: true
            open: pill.notifDropOpen || overlay.notificationFromDrop || overlay.notificationDropOpening || overlay.deviceCardOpen
            expanded: pill.notifDropOpen || overlay.notificationFromDrop || overlay.notificationDropOpening || overlay.deviceCardOpen
            bodyBusy: pill.surfaceOpen
            s: overlay.s
            screenName: overlay.screenName
            opacity: 1 - overlay.fullscreenHide
            transform: Translate { y: overlay.fullscreenLift }
        }

        // Priority context for device moments: only the focused monitor
        // publishes it and only it shows them.
        Binding {
            target: DeviceMoments
            property: "context"
            when: overlay.monitorIsFocused
            value: ({
                surfaceOpen: overlay.surfaceOpen,
                fullscreen: overlay.monFullscreen,
                gesture: inputPolicy.pointerPull,
                notification: !!pill.activeNotif || pill.notifDropOpen,
                dnd: Notifs.dnd
            })
        }
        Connections {
            target: DeviceMoments
            enabled: overlay.monitorIsFocused
            function onNoticeRequested(text, kind) { pill.notice(text, kind) }
            function onSurfaceRequested(surface) { router.toggleSurface(overlay.screenName, surface) }
        }
        Connections {
            target: pill
            function onNotifDropOpenChanged() { if (pill.notifDropOpen) DeviceMoments.interrupt() }
        }

        FluidMediaCompanion {
            id: fluidCompanion
            objectName: "beadMediaCompanion"
            z: fluidCompanion.cardFraction > 0.05 ? 3 : 1
            opacity: overlay.compact ? 0 : 1 - overlay.fullscreenHide
            transform: Translate { y: overlay.fullscreenLift }
            visible: opacity > 0.005
            anchors.fill: parent
            body: pill
            waterBody: pill.bodyPresentation
            gesturesEnabled: overlay.pullSettings.enabled
            onRequestOpen: name => router.openFromDrop(overlay.screenName, name)
            open: !dismissedUntilTrackChange && !overlay.pulledMedia && !overlay.layoutChanging && !overlay.compact && (Players.has || overlay.mediaOpen) && !overlay.launcherOpen && !overlay.launcherFlightBusy && !overlay.mediaPanelOpen
                && !overlay.mediaPanelReturning && !overlay.mediaDocking
            // Once the drop is concealed inside the body the dock is visually done;
            // its hidden springs settling to idle used to hold the launcher ~0.5 s.
            // The returning drop's content is gone once its centre is inside the
            // body; a surface growing in place covers the rest, so waiting for the
            // capture to stretch around it only held it ~0.2 s. The launcher carries
            // the body away from the top row and must wait until the drop is hidden.
            readonly property bool docked: phase === "idle" || phase === "absorbiendo" && concealed
                || phase === "retornando" && contentExposure <= 0 && router.mediaDockPendingSurface !== "launcher"
            onDockedChanged: if (docked && overlay.mediaDocking)
                Qt.callLater(() => router.finishMediaDock(overlay.screenName))
            // Safety net: a dock that never conceals must not hold the surface.
            Timer {
                interval: 900
                running: overlay.mediaDocking
                onTriggered: router.finishMediaDock(overlay.screenName)
            }
            Connections {
                target: overlay
                function onMediaDockingChanged() {
                    if (overlay.mediaDocking && fluidCompanion.docked)
                        Qt.callLater(() => router.finishMediaDock(overlay.screenName))
                }
            }
            expanded: !overlay.pulledMedia && !overlay.layoutChanging && !overlay.compact && overlay.mediaOpen && !overlay.mediaDocking && !overlay.settingsReturning && !overlay.filesReturning
            bodyBusy: overlay.surfaceOpen && !overlay.mediaOpen && !overlay.sessionOpen || pill.notifMorphing
            s: overlay.s
            screenName: overlay.screenName
            onRequestMedia: router.toggleSurface(overlay.screenName, "media")
        }
    }

    WallpaperPeek {
        objectName: "wallpaperPeek"
        anchors.fill: parent
        z: 100
        s: overlay.s
        readonly property var wallpaper: overlay.wallpaperOpen ? pill.surfaceItem as WallpaperSurface : null
        shown: !!wallpaper && wallpaper.peeking
        source: wallpaper ? wallpaper.peekSource : ""
        previewSize: wallpaper ? wallpaper.peekPreviewSize : Qt.size(1280, 720)
        name: wallpaper ? wallpaper.selName : ""
    }
}
