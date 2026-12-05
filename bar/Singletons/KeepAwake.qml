pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Isla · KeepAwake. Wrapper for "keep awake" / "caffeine" (keeps the screen
 * awake). The native type `Quickshell.Wayland.IdleInhibitor` is NOT used in
 * this config because the master-compiled binary marks it as static_plugin
 * without automatic initialization (the linker discards qt_static_plugin_*). See
 * the comment in this file from the time of the migration.
 *
 * Why NOT name it `IdleInhibitor.qml`: in quickshell master, importing
 * `Quickshell.Wayland` registers the public type `IdleInhibitor` globally.
 * When a file in the same directory (Singletons/) declares
 * `pragma Singleton ... IdleInhibitor {...}`, QML gives precedence to the
 * imported type over the local singleton → the wrapper never gets instantiated and the
 * IpcHandler never gets registered. Renaming it to `KeepAwake` avoids the collision.
 *
 * Implementation: `systemd-inhibit --what=idle --who=Azog --why="Keep Awake"
 * sleep 100000000` started/killed via Process. It's systemd's standard
 * method (D-Bus to org.freedesktop.login1). Works with any compositor
 * that respects inhibitors (Hyprland, Sway, GNOME, KDE).
 *
 * Usage from keybinds:
 *   bind = $mainMod+Shift+comma, exec, qs -c azog ipc call keepAwake.toggle 0
 */
Singleton {
    id: root

    Component.onCompleted: console.log("[KeepAwake] wrapper instanciado (systemd-inhibit)")

    // Persistent state: the toggle survives quickshell's hot-reload.
    // `enabled` delegates to props.enabled; if the reload happens with the inhibitor
    // active, onEnabledChanged restarts the Process. `enabledSince` is NOT
    // persisted (date doesn't serialize well) → the counter restarts on reload.
    property alias enabled: props.enabled
    property date enabledSince: new Date(0)
    property date now: new Date()
    readonly property string elapsedTime: {
        if (!enabled || enabledSince.getTime() === 0) return "--:--"
        var secs = Math.floor((root.now.getTime() - enabledSince.getTime()) / 1000)
        var h = Math.floor(secs / 3600)
        var m = Math.floor((secs % 3600) / 60)
        var s = secs % 60
        return (h > 0 ? (h + ":") : "")
            + (m < 10 && h > 0 ? "0" : "") + m + ":"
            + (s < 10 ? "0" : "") + s
    }

    PersistentProperties {
        id: props
        reloadableId: "keepAwake"
        property bool enabled: false
    }

    // only runs while active (zero work at rest)
    Timer {
        interval: 1000
        repeat: true
        running: root.enabled
        onTriggered: root.now = new Date()
    }

    signal toggled(bool enabled)

    onEnabledChanged: {
        if (enabled) enabledSince = new Date()
        else enabledSince = new Date(0)
        inhibitProc.running = enabled
        root.toggled(enabled)
    }

    function toggle(): void { root.enabled = !root.enabled }
    function enable(): void { root.enabled = true }
    function disable(): void { root.enabled = false }

    Process {
        id: inhibitProc
        command: ["systemd-inhibit", "--what=idle",
                  "--who=Azog", "--why=Keep Awake",
                  "sleep", "100000000"]
        running: false
    }

    IpcHandler {
        target: "keepAwake"
        function isEnabled(): bool { return root.enabled }
        function enable(): void { root.enable() }
        function disable(): void { root.disable() }
        function toggle(): void { root.toggle() }
    }
}
