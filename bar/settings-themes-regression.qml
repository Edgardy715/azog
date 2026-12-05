import QtQuick
import QtTest
import Quickshell
import "Singletons"
import "Singletons/SettingsBackup.js" as Backup
import "settings"

ShellRoot {
    settings.watchFiles: false
    Window {
        id: window
        visible: true
        width: 1100
        height: 780
        Rectangle {
            id: stage
            anchors.fill: parent
            color: Theme.background
            EdotsWindow { id: editor; anchors.fill: parent; page: 9 }
        }

        TestCase {
            id: checks
            name: "SettingsThemes"
            when: window.visible && Config.loaded && IslaPalette.loaded
            property string startAccent: ""
            property string endAccent: ""
            property bool observedBlend: false
            property int wallpaperRequests: 0

            Connections {
                target: editor
                function onRequestThemeWallpaper() { checks.wallpaperRequests++ }
            }

            Connections {
                target: IslaPalette
                function onAccentChanged() {
                    const accent = IslaPalette.accent.toString()
                    if (checks.startAccent && accent !== checks.startAccent && accent !== checks.endAccent)
                        checks.observedBlend = true
                }
            }

            function capture(name) {
                const output = Quickshell.env("ISLA_TEST_OUTPUT")
                if (!output) return
                let saved = false
                stage.grabToImage(image => { saved = image.saveToFile(output + "/" + name + ".png") })
                tryVerify(() => saved, 3000)
            }

            function test_storeAndTransition() {
                try { run() }
                catch (error) {
                    console.error("FAIL: SettingsThemes " + error.message + "\n" + error.stack)
                    console.error("Paleta " + IslaPalette.accent + ", progreso " + IslaPalette._progress
                                  + ", motion reducido " + Flags.reduceMotion)
                    Qt.exit(1)
                    throw error
                }
            }

            function run() {
                compare(Config.theme.mode, "dynamic")
                compare(IslaPalette.themeMode, "dynamic")
                tryCompare(Themes, "busy", false)
                tryVerify(() => Object.keys(Themes.definitions).length === 12)
                Config.update({ appearance: { reduceMotion: false } })
                verify(!Flags.reduceMotion)
                Config.discard()
                verify(!Flags.reduceMotion)
                tryVerify(() => !!findChild(editor, "themeStorePage"))
                const page = findChild(editor, "themeStorePage")
                verify(page && page.visible)
                const grid = findChild(page, "themeStoreGrid")
                compare(grid.count, 13)
                ThemeWallpapers.readCatalog("nord", JSON.stringify({ theme: "nord", wallpapers: [
                    { id: "nord1", file: "https://example.org/blue.png", colors: ["#3b4252"] },
                    { id: "nord2", file: "https://example.org/ice.png", colors: ["#5e81ac"] },
                    { id: "nord3", file: "https://example.org/snow.png", colors: ["#4c566a"] }
                ] }))
                const nord = Themes.definitions.nord
                const nordIndex = Themes.ids.indexOf("nord")
                const end = Qt.color(nord.palette.primary)
                const before = IslaPalette.accent
                verify(before !== end)
                wait(400)
                capture("01-tienda")
                grid.focusCard(nordIndex - 1)
                keyClick(Qt.Key_Right)
                const action = findChild(page, "themeAction-nord")
                verify(action !== null)
                tryCompare(action, "activeFocus", true)
                const card = findChild(page, "themeCard-nord")
                const wallpaperCount = findChild(card, "themeWallpaperCount-nord")
                tryVerify(() => findChild(card, "themePreviewBar") !== null, 3000)
                const preview = findChild(card, "themePreviewBar")
                compare(preview.previewPalette.accent, end)
                compare(action.text, I18n.tr("Aplicar y descargar fondos"))
                startAccent = before.toString()
                endAccent = end.toString()
                const scroll = grid.contentY
                verify(scroll > 0)
                const appliedStates = []
                const countsWhileApplying = []
                card.appliedChanged.connect(() => appliedStates.push(card.applied))
                wallpaperCount.textChanged.connect(() => {
                    if (!card.downloading) countsWhileApplying.push(wallpaperCount.text)
                })
                action.clicked()
                tryVerify(() => ThemeWallpapers.progress > 0 && ThemeWallpapers.progress < 1, 4000)
                capture("02-descarga-tienda")
                // Los colores cambian sin esperar a que terminen las descargas.
                tryCompare(IslaPalette, "themeMode", "nord", 9000)
                tryCompare(ThemeWallpapers, "busy", false, 9000)
                const settledCount = wallpaperCount.text
                compare(settledCount, I18n.tr("%1 de %2 fondos descargados").arg(3).arg(3))
                verify(card.applied && !card.pending)
                tryCompare(IslaPalette, "accent", end, 1500)
                verify(observedBlend, "La transición debe publicar al menos un color intermedio")
                startAccent = ""
                tryCompare(Config, "dirty", false, 3000)
                compare(Config.theme.mode, "nord")
                compare(wallpaperCount.text, settledCount)
                compare(appliedStates, [true])
                verify(countsWhileApplying.every(text => text === settledCount))
                compare(grid.contentY, scroll)
                compare(action.activeFocus, true)
                tryCompare(action, "text", I18n.tr("Elegir fondo del tema"))
                const initialWallpaper = Wallpapers.current
                verify(initialWallpaper.endsWith("/assets/wallpapers/azog-mercury.jpg"))
                action.clicked()
                compare(wallpaperRequests, 1)
                compare(Wallpapers.current, initialWallpaper)
                const backup = Backup.exportBackup(Config.snapshot().effective, "", "")
                compare(Backup.parse(JSON.stringify(backup), Config.context).selected.theme.mode, "nord")
                capture("03-nord")
                keyClick(Qt.Key_Right)
                tryCompare(findChild(page, "themeAction-one-dark"), "activeFocus", true)

                Config.update({ appearance: { reduceMotion: true } })
                verify(Flags.reduceMotion)
                verify(Themes.choose("dynamic"))
                tryCompare(IslaPalette, "themeMode", "dynamic", 5000)
                compare(IslaPalette.accent, before)
                Config.discard()
                window.width = 720
                wait(450)
                grid.focusCard(nordIndex)
                tryVerify(() => findChild(findChild(page, "themeCard-nord"), "themePreviewBar") !== null, 3000)
                const narrow = findChild(findChild(page, "themeCard-nord"), "themePreviewBar")
                const rail = findChild(narrow, "previewWorkspaceRail")
                const clock = findChild(narrow, "previewClockIsland")
                const lens = findChild(rail, "workspaceLens")
                verify(rail.visible && lens.visible)
                verify(rail.x + rail.width < clock.x)
                verify(lens.width <= rail.slot * 0.8 && !lens.layer.enabled)
                capture("04-tienda-estrecha")
                grid.focusCard(Themes.ids.length - 1)
                const last = findChild(page, "themeAction-" + Themes.ids[Themes.ids.length - 1])
                verify(last.activeFocus)
                const endScroll = grid.contentY
                last.clicked()
                tryCompare(Themes, "active", Themes.ids[Themes.ids.length - 1], 6000)
                tryCompare(Config, "dirty", false, 3000)
                compare(grid.contentY, endScroll)
                verify(last.activeFocus)
                console.log("PASS: tienda, persistencia y transición de color")
            }
        }
    }
}
