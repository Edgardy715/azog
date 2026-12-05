import QtQuick
import Quickshell
import Quickshell.Hyprland
import "../Singletons"

// Desktop services are adapted here; SurfaceRouter keeps navigation state only.
Item {
    id: root
    required property SurfaceRouter router

    Binding {
        target: root.router; property: "focusedMonitorName"
        value: Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : ""
    }
    Binding { target: root.router; property: "reduceMotion"; value: Flags.reduceMotion }
    Binding { target: root.router; property: "resultsDuration"; value: Motion.launcherCloseResults }
    Binding { target: root.router; property: "morphDuration"; value: Motion.launcherCloseReturn }
    Binding { target: Recording; property: "observe"; value: root.router.openSurface === "focus" || root.router.openSurface === "recording" || Recording.engaged || Recording.busy }
    Binding { target: Notifs; property: "centerOpen"; value: root.router.openSurface === "notifs" }

    Connections {
        target: root.router
        function onAuthCloseRequested() {
            if (Auth.sudoActive) Auth.cancelSudo()
            if (Auth.active) Auth.cancel()
        }
        function onOpenSurfaceChanged() {
            if (root.router.openSurface === "auth"
                    || WindowSwitcher.visible && root.router.openSurface !== "switcher")
                WindowSwitcher.cancel()
            WinMap.active = root.router.openSurface === "overview"
            if (WinMap.active) WinMap.updateAll()
            if (root.router.openSurface === "notifs") Notifs.clearToasts()
        }
    }

    Connections {
        target: WindowSwitcher
        function onOpened(monitor) { root.router.present(monitor, "switcher") }
        function onClosed() {
            if (root.router.openSurface === "switcher") root.router.close()
        }
        function onFocusRequested(address) {
            Quickshell.execDetached(["hyprctl", "dispatch", 'hl.dsp.focus({ window = "address:' + address + '" })'])
        }
    }

    Component.onCompleted: {
        // Hyprland loads its models on connection; an initial refresh can race it.
        Config.loaded
        HyprlandSettings.initialize()
        DisplaySettings.initialize()
        Brightness.available
        Session.lockCmd
        Auth.active
        KeepAwake.enabled
        NightLight.available
        SystemUpdates.initialize()
        Agenda.initialize()
    }

    Connections {
        target: SystemUpdates
        function onOpenRequested() {
            const monitor = Hyprland.focusedMonitor || DisplaySettings.primaryScreen
            root.router.present(monitor ? monitor.name : "", "settings")
        }
    }

    Binding {
        target: Auth; property: "polkitFeedbackDuration"
        value: Flags.reduceMotion ? 220 : Math.max(750, Motion.morph + Motion.iconSwap + Motion.fast)
    }
    Binding {
        target: Auth; property: "sudoFeedbackDuration"
        value: Flags.reduceMotion ? 220 : Math.max(1100, Motion.morph + Motion.iconSwap + Motion.fast)
    }

    // Polkit and the sudo askpass bridge present through the same router.
    Connections {
        target: Auth
        function openAuthSurface() {
            var mon = Hyprland.focusedMonitor
            if (!mon && Quickshell.screens.length > 0)
                mon = DisplaySettings.primaryScreen
            root.router.present(mon ? mon.name : "", "auth")
            console.log("[Auth] surface monitor:", root.router.openMon)
        }
        function onAuthenticationRequestStarted() {
            openAuthSurface()
        }
        function onSudoRequestStarted() {
            console.log("[Auth] opening sudo surface")
            openAuthSurface()
        }
        function onPresentingChanged() {
            if (Auth.presenting) {
                if (root.router.openSurface !== "auth") openAuthSurface()
            } else if (root.router.openSurface === "auth") root.router.close()
        }
    }

    // Only raw events that change rendered state require a model refresh.
    readonly property var refreshEvents: ({
        workspace: true, workspacev2: true,
        createworkspace: true, createworkspacev2: true,
        destroyworkspace: true, destroyworkspacev2: true,
        moveworkspace: true, moveworkspacev2: true,
        renameworkspace: true, activespecial: true,
        focusedmon: true, focusedmonv2: true,
        openwindow: true, closewindow: true,
        movewindow: true, movewindowv2: true,
        fullscreen: true, urgent: true,
        monitoradded: true, monitoraddedv2: true, monitorremoved: true
    })

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            const monitor = event.name === "custom" && event.data === "azog-switcher:begin"
                && root.router.openSurface !== "auth"
                ? root.router.focusedMonitorName || (DisplaySettings.primaryScreen?.name ?? "") : ""
            WindowSwitcher.handleEvent(event.name, event.data, monitor)
            if (!root.refreshEvents[event.name]) return
            Hyprland.refreshMonitors()
            Hyprland.refreshWorkspaces()
            Hyprland.refreshToplevels()
        }
    }
}
