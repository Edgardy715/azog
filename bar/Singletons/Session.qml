pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Isla · Session. Envuelve los comandos logout/shutdown/reboot/lock/hibernate con
 * `Quickshell.execDetached` + IPC `session.*`. Inspira en
 * caelestia/services/SessionManager.qml.
 *
 * Comandos son default seguros (hyprland/systemd). Edite en Flags si quiere
 * `sddm`/`greetd`/`systemd`/`niri msg` etc.
 *
 * Uso desde keybinds:
 *   bind = $mainMod+L, exec, qs -c azog ipc call session.lock ""
 *   bind = SUPER+M, exec, qs -c azog ipc call azog session "" # abre surface
 */
Singleton {
    id: root

    Component.onCompleted: console.log("[Session] singleton instanciado")

    // Comandos predeterminados del sistema.
    // azog-lock verifies the lock and falls back to hyprlock; if it is not installed, hyprlock directly.
    readonly property string lockCmd: "l=\"$HOME/.local/bin/azog-lock\"; [ -x \"$l\" ] && exec \"$l\"; exec hyprlock"
    readonly property string logoutCmd: "if command -v uwsm >/dev/null 2>&1 && uwsm check is-active >/dev/null 2>&1; then uwsm stop; else loginctl terminate-session \"${XDG_SESSION_ID:?}\"; fi"
    readonly property string shutdownCmd: "systemctl poweroff"
    readonly property string rebootCmd: "systemctl reboot"
    readonly property string hibernateCmd: "systemctl hibernate"
    readonly property string suspendCmd: "systemctl suspend"

    function _run(cmd: string): void {
        if (!cmd || cmd.length === 0) return
        try { Quickshell.execDetached(["sh", "-c", cmd]) } catch (e) {}
    }

    function lock(): void { _run(lockCmd) }
    function logout(): void { _run(logoutCmd) }
    function shutdown(): void { _run(shutdownCmd) }
    function reboot(): void { _run(rebootCmd) }
    function hibernate(): void { _run(hibernateCmd) }
    function suspend(): void { _run(suspendCmd) }

    IpcHandler {
        target: "session"
        function lock(): void { root.lock() }
        function logout(): void { root.logout() }
        function shutdown(): void { root.shutdown() }
        function reboot(): void { root.reboot() }
        function hibernate(): void { root.hibernate() }
        function suspend(): void { root.suspend() }
    }
}
