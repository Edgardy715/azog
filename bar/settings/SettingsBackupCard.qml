pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import "../Singletons"
import "../Singletons/SettingsBackup.js" as Backup

ColumnLayout {
    id: root
    property bool editsPending: false
    readonly property alias pickerOpen: picker.visible
    readonly property string currentWallpaper: Wallpapers.current || IslaPalette.wallpaper
    readonly property bool busy: String(input.path) !== "" || String(output.path) !== "" || wallpaperCheck.running
    property var pendingBackup: null
    property string message: ""
    property bool messageIsError: false
    property string awaitingWallpaper: ""
    signal edited()

    function closePicker() { picker.close() }

    function readBackup(url) {
        message = ""
        input.path = url
    }

    function writeBackup(folder) {
        message = ""
        const date = new Date().toISOString()
        const name = "azog-settings-" + date.replace(/[:.]/g, "-") + ".json"
        const destination = folder.replace(/\/$/, "") + "/" + name
        if (destination === Config.configFile) {
            message = I18n.tr("No se pudo escribir la copia de ajustes.")
            messageIsError = true
            return
        }
        const backup = Backup.exportBackup(Config.snapshot().effective, Config.draftWallpaper || currentWallpaper, date)
        output.path = picker.toUrl(destination)
        output.setText(JSON.stringify(backup, null, 2) + "\n")
    }

    function importBackup(text) {
        const backup = Backup.parse(text, Config.context)
        messageIsError = !!backup.error
        if (backup.error === "json") message = I18n.tr("El archivo no contiene JSON válido.")
        else if (backup.error === "version") message = I18n.tr("La versión de la copia de ajustes no es compatible.")
        else if (backup.error === "format") message = I18n.tr("El archivo no es una copia de ajustes de Azog.")
        else if (backup.error === "wallpaper") message = I18n.tr("La ruta del fondo de la copia no es válida.")
        else if (backup.error === "settings") message = I18n.tr("La copia contiene ajustes inválidos.") + " " + backup.errors.join(" · ")
        else if (backup.wallpaper) {
            pendingBackup = backup
            wallpaperCheck.exec(["test", "-f", backup.wallpaper])
        } else applyBackup(backup, false)
    }

    function applyBackup(backup, missingWallpaper) {
        if (editsPending || !Config.loaded || Config.saving) {
            message = I18n.tr("Guarda o descarta las ediciones de campos antes de importar.")
            messageIsError = true
            return
        }
        if (missingWallpaper) backup.wallpaper = undefined
        const diff = Backup.diff(backup, Config.snapshot().effective, Config.draftWallpaper || currentWallpaper)
        const wallpaper = diff.wallpaper === currentWallpaper ? "" : diff.wallpaper
        if (diff.count) {
            const result = Config.update(diff.patch, wallpaper)
            if (!result.ok) {
                message = I18n.tr("No se pudo importar la copia de ajustes.") + " " + result.errors.join(" · ")
                messageIsError = true
                return
            }
            edited()
        }
        messageIsError = false
        message = diff.count ? I18n.tr("Ajustes cambiados en el borrador: %1.").arg(diff.count)
            : I18n.tr("La copia no cambia ningún ajuste.")
        if (diff.wallpaper && !missingWallpaper && wallpaper)
            message += "\n" + I18n.tr("El fondo se aplicará al guardar.")
        if (missingWallpaper) message += "\n" + I18n.tr("El archivo del fondo no está disponible en este equipo.")
        if (backup.ignored.length)
            message += "\n" + I18n.tr("Se ignoraron %1 ajustes que no se copian entre equipos.").arg(backup.ignored.length)
    }

    EdotsPathPicker {
        id: picker
        onPathChosen: value => {
            if (folderMode) root.writeBackup(pathText(value))
            else root.readBackup(value)
        }
    }

    FileView {
        id: output
        atomicWrites: true
        printErrors: false
        onSaved: {
            root.messageIsError = false
            root.message = I18n.tr("Copia guardada en %1.").arg(picker.pathText(path))
            path = ""
        }
        onSaveFailed: {
            path = ""
            root.messageIsError = true
            root.message = I18n.tr("No se pudo escribir la copia de ajustes.")
        }
    }

    FileView {
        id: input
        printErrors: false
        onLoaded: {
            const data = text()
            path = ""
            root.importBackup(data)
        }
        onLoadFailed: {
            path = ""
            root.messageIsError = true
            root.message = I18n.tr("No se pudo leer la copia de ajustes.")
        }
    }

    Process {
        id: wallpaperCheck
        onExited: function(exitCode, exitStatus) {
            const backup = root.pendingBackup
            root.pendingBackup = null
            root.applyBackup(backup, exitCode !== 0 || exitStatus !== 0)
        }
    }

    Connections {
        target: Config
        function onWallpaperSaved(path) { root.awaitingWallpaper = path }
    }

    Connections {
        target: Wallpapers
        function onApplyFinished(path, success) {
            if (path !== root.awaitingWallpaper) return
            root.awaitingWallpaper = ""
            root.messageIsError = !success
            root.message = success ? I18n.tr("Fondo aplicado.") : Wallpapers.applyError
        }
    }

    spacing: 14

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 4
        Text {
            Layout.fillWidth: true
            text: I18n.tr("Copia de ajustes")
            elide: Text.ElideRight
            color: Theme.foreground
            font.family: Config.appearance.fontDisplayFamily
            font.pixelSize: 17 * Math.min(1.35, Config.appearance.fontScale)
            font.weight: Font.DemiBold
        }
        Text {
            Layout.fillWidth: true
            text: I18n.tr("Guarda tu estilo, módulos y fondo en un archivo para llevarlos a otro equipo. Al importar se crea un borrador que puedes guardar o descartar.")
            wrapMode: Text.WordWrap
            color: Qt.alpha(Theme.foreground, Theme.alphaIconSec)
            font.family: Config.appearance.fontFamily
            font.pixelSize: Math.max(12, Theme.fontSizeBody)
        }
    }

    Flow {
        Layout.fillWidth: true
        spacing: 8

        EdotsButton {
            text: I18n.tr("Exportar ajustes")
            symbol: "upload"
            enabled: Config.loaded && !Config.saving && !root.busy
            onClicked: picker.start(text, Config.home, true, "json")
        }

        EdotsButton {
            text: I18n.tr("Importar ajustes")
            symbol: "download"
            enabled: Config.loaded && !Config.saving && !root.busy
            onClicked: picker.start(text, Config.home + "/azog-settings.json", false, "json")
        }
    }

    Text {
        objectName: "settingsBackupMessage"
        Layout.fillWidth: true
        visible: opacity > 0.01
        opacity: root.message.length ? 1 : 0
        text: root.message
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        color: root.messageIsError ? Theme.error : Qt.alpha(Theme.foreground, Theme.alphaIconSec)
        font.family: Config.appearance.fontFamily
        font.pixelSize: Math.max(12, Theme.fontSizeBody)
        Behavior on opacity { NumberAnimation { duration: Motion.fast; easing.type: Motion.easeStandard } }
    }
}
