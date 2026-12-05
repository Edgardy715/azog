//@ pragma Env QML_DISABLE_DISTANCEFIELD=1
// ↑ Text with FreeType and system hinting instead of distance fields:
// at 1:1 strokes land on pixels and small type doesn't look washed out. The large
// clock stays on CurveRendering, which is crisp at any scale.
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "Singletons"
import "lockscreen"
import Quickshell.Services.Pam

ShellRoot {
    id: root

    settings.watchFiles: false

    readonly property bool preview: Quickshell.env("QS_LOCK_PREVIEW") === "1"
    readonly property string home: Quickshell.env("HOME") || ""
    readonly property string username: Quickshell.env("USER") || "Usuario"

    property var palette: ({})
    property string wallpaper: ""
    property bool busy: false
    property bool waitingForResponse: false
    property bool authenticated: false
    property string pendingSecret: ""
    property string promptText: I18n.tr("Contraseña")
    property string errorText: ""
    property var weather: ({})

    function authenticate(secret: string): void {
        if (root.preview || !sessionLock.secure || root.authenticated || !secret || root.busy) return

        root.errorText = ""
        root.busy = true
        if (pam.active && root.waitingForResponse) {
            root.waitingForResponse = false
            pam.respond(secret)
            return
        }
        if (pam.active) return

        root.pendingSecret = secret
        pam.user = root.username
        if (!pam.start()) {
            root.pendingSecret = ""
            root.busy = false
            root.errorText = I18n.tr("No se pudo iniciar la autenticación")
        }
    }

    function authenticationFailed(message: string): void {
        root.pendingSecret = ""
        root.waitingForResponse = false
        root.busy = false
        root.promptText = I18n.tr("Contraseña")
        root.errorText = message || I18n.tr("Contraseña incorrecta. Inténtalo de nuevo.")
    }

    function power(action: string): void {
        if (root.preview) return
        if (action === "suspend" || action === "reboot" || action === "poweroff")
            Quickshell.execDetached(["systemctl", action])
    }

    FileView {
        id: paletteFile
        path: Config.paletteFile
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                const data = JSON.parse(paletteFile.text())
                root.palette = data
                root.wallpaper = data.wallpaper || ""
            } catch (e) {
                root.palette = ({})
            }
        }
    }

    // One weather request for all lock surfaces, including multi-monitor sessions.
    Process {
        id: weatherRequest
        command: ["curl", "-fsS", "--connect-timeout", "3", "--max-time", "8", "https://wttr.in/?format=j1"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const current = JSON.parse(text || "{}").current_condition?.[0]
                    if (current?.temp_C !== undefined)
                        root.weather = ({temp: current.temp_C + "°", feels: current.FeelsLikeC + "°", humidity: current.humidity + "%", code: Number(current.weatherCode) || 0})
                    else root.weather = ({})
                } catch (e) { root.weather = ({}) }
            }
        }
    }
    Timer {
        interval: 15 * 60 * 1000
        repeat: true
        running: true
        triggeredOnStart: true
        onTriggered: if (!weatherRequest.running) weatherRequest.running = true
    }

    PamContext {
        id: pam
        config: "hyprlock"
        user: root.username

        onResponseRequiredChanged: {
            if (!responseRequired) return
            if (root.pendingSecret.length > 0) {
                const secret = root.pendingSecret
                root.pendingSecret = ""
                respond(secret)
            } else {
                root.promptText = message || I18n.tr("Contraseña")
                root.waitingForResponse = true
                root.busy = false
            }
        }

        onCompleted: result => {
            if (result === PamResult.Success) {
                root.pendingSecret = ""
                root.authenticated = true
                successTimer.start()
            } else if (result !== PamResult.Error || root.errorText.length === 0) {
                root.authenticationFailed(I18n.tr("Contraseña incorrecta. Inténtalo de nuevo."))
            }
        }

        onError: error => root.authenticationFailed(I18n.tr("No se pudo verificar la contraseña"))
    }

    // Desktop frames captured by lock.sh right before locking, one per output.
    readonly property string snapshotDir: Quickshell.env("ISLA_LOCK_SNAPSHOT_DIR") || ""
    function snapshotFor(screen) {
        if (root.preview) {
            const file = Quickshell.env("QS_LOCK_PREVIEW_SNAPSHOT") || ""
            return file ? "file://" + file : ""
        }
        return root.snapshotDir && screen && screen.name ? "file://" + root.snapshotDir + "/" + screen.name + ".ppm" : ""
    }

    // The lock is held until a surface finishes its return to the desktop;
    // the timer only bounds that wait if no surface reports back.
    property bool released: false
    function release() {
        if (!root.authenticated || root.released) return
        root.released = true
        successTimer.stop()
        if (!root.preview) sessionLock.locked = false
        quitTimer.start()
    }
    Timer {
        id: successTimer
        interval: Flags.reduceMotion ? 700 : Motion.standard + Motion.fast + Motion.morph * 2.2 + 600
        onTriggered: root.release()
    }

    Timer {
        id: quitTimer
        interval: 220
        onTriggered: Qt.quit()
    }

    Timer {
        running: !root.preview && !root.authenticated && !sessionLock.secure
        interval: 4000
        onTriggered: {
            if (!sessionLock.secure) {
                console.error("Azog: no se pudo asegurar la sesión")
                Qt.exit(3)
            }
        }
    }

    WlSessionLock {
        id: sessionLock
        locked: !root.preview

        surface: Component {
            WlSessionLockSurface {
                id: lockWindow
                color: Theme.background

                LockSurface {
                    anchors.fill: parent
                    player: Players.active
                    artUrl: Players.artUrl
                    trackKey: Players.trackKey
                    username: root.username
                    wallpaper: root.wallpaper
                    palette: root.palette
                    weather: root.weather
                    authenticated: root.authenticated
                    busy: root.busy
                    secured: sessionLock.secure
                    responseVisible: pam.responseVisible
                    promptText: root.promptText
                    errorText: root.errorText
                    snapshotSource: root.snapshotFor(lockWindow.screen)
                    onEntryActivated: root.errorText = ""
                    onExitFinished: root.release()
                    onUnlockRequested: secret => root.authenticate(secret)
                    onPowerRequested: action => root.power(action)
                }
            }
        }
    }

    // Preview never acquires a Wayland session lock or starts PAM.
    Window {
        visible: root.preview
        width: Number(Quickshell.env("QS_LOCK_PREVIEW_WIDTH")) || 1440
        height: Number(Quickshell.env("QS_LOCK_PREVIEW_HEIGHT")) || 900
        title: I18n.tr("Azog · Vista previa del bloqueo")
        color: Theme.background

        Loader {
            id: previewLoader
            anchors.fill: parent
            active: root.preview
            sourceComponent: Component {
                LockSurface {
                    player: Players.active
                    artUrl: Players.artUrl
                    trackKey: Players.trackKey
                    username: root.username
                    wallpaper: root.wallpaper
                    palette: root.palette
                    weather: root.weather
                    preview: true
                    snapshotSource: root.snapshotFor(null)
                    busy: false
                    secured: true
                    responseVisible: false
                    promptText: I18n.tr("Contraseña")
                    errorText: ""
                }
            }
        }

        Timer {
            running: root.preview && Quickshell.env("QS_LOCK_PREVIEW_SHOT") !== ""
            interval: Number(Quickshell.env("QS_LOCK_PREVIEW_DELAY")) || 1200
            onTriggered: {
                if (previewLoader.status !== Loader.Ready) return
                previewLoader.item.grabToImage(result => {
                    result.saveToFile(Quickshell.env("QS_LOCK_PREVIEW_SHOT"))
                    Qt.quit()
                })
            }
        }
    }
}
