import QtQuick
import QtTest
import Quickshell
import "Singletons"
import "components"

ShellRoot {
    settings.watchFiles: false
    Window {
        id: window
        visible: true
        width: 1050
        height: 710
        Rectangle {
            anchors.fill: parent
            color: Theme.background
        }
        WallpaperController {
            id: controller
            open: view.open
            selectedIndex: view.currentIndex
            onSelectionRequested: index => view.selectIndex(index)
        }
        WallpaperView {
            id: view
            anchors.fill: parent
            open: true
            themePickerEnabled: true
            wallpaperModel: controller.wallpaperModel
            previewAccent: controller.previewAccent
            onCommitRequested: (index, origin) => controller.commitIndex(index, origin)
            onApplyPathRequested: (path, origin) => controller.applyPath(path, origin)
            onDownloadRequested: (theme, id, origin) => controller.downloadAndApply(theme, id, origin)
        }

        TestCase {
            name: "WallpaperThemes"
            when: window.visible && Config.loaded && IslaPalette.loaded

            function capture(name) {
                const output = Quickshell.env("ISLA_TEST_OUTPUT")
                if (!output) return
                let saved = false
                window.contentItem.grabToImage(image => { saved = image.saveToFile(output + "/" + name + ".png") })
                tryVerify(() => saved, 3000)
            }

            function test_catalogAndFilter() {
                try { run() }
                catch (error) {
                    console.error("FAIL: WallpaperThemes " + error.message + "\n" + error.stack)
                    Qt.exit(1)
                    throw error
                }
            }

            function run() {
                const model = controller.wallpaperModel
                const selector = findChild(view, "wallpaperThemeSelector")
                compare(selector.currentText, I18n.tr("Dinámico"))
                tryCompare(model, "count", 5, 5000)
                const folder = Config.wallpaperDir
                const near = folder + "/nord-local.png"
                const far = folder + "/otro.png"
                const mercury = folder + "/azog-mercury.jpg"
                const paper = folder + "/azog-paper.png"
                const offAccent = folder + "/nord-con-magenta.png"
                compare(ThemeWallpapers.entries("nord").length, 0)
                ThemeWallpapers.readCatalog("nord", JSON.stringify({ theme: "nord", wallpapers: [
                    { id: "abc123", file: "https://example.org/image.png", colors: ["#5e81ac"] },
                    { id: "abc123", file: "https://example.org/duplicate.png" },
                    { id: "../escape", file: "https://example.org/invalid.png" }
                ] }))
                compare(ThemeWallpapers.entries("nord").length, 1)
                selector.forceActiveFocus()
                keyClick(Qt.Key_Return)
                tryCompare(selector, "menuOpen", true)
                const options = findChild(selector, "wallpaperThemeOptions")
                tryCompare(options, "activeFocus", true)
                compare(options.count, 13)
                compare(options.currentIndex, 0)
                keyClick(Qt.Key_Up)
                compare(options.currentIndex, 12)
                keyClick(Qt.Key_Escape)
                tryCompare(selector, "menuOpen", false)
                tryCompare(selector, "activeFocus", true)
                compare(Themes.desired, "dynamic")
                keyClick(Qt.Key_Down)
                tryCompare(selector, "menuOpen", true)
                for (let i = 0; i < Themes.ids.indexOf("nord"); i++) keyClick(Qt.Key_Down)
                keyClick(Qt.Key_Return)
                tryCompare(IslaPalette, "themeMode", "nord", 5000)
                tryCompare(selector, "activeFocus", true)
                tryVerify(() => !!Wallpapers.scannedColors[near], 8000)
                tryVerify(() => Object.keys(Themes.definitions).length === 12)
                for (const [id, definition] of Object.entries(Themes.definitions)) {
                    verify(!Wallpapers.matchesTheme(far, definition.palette), id + " · magenta puro")
                    compare(Wallpapers.matchesTheme(paper, definition.palette), id === "catppuccin-latte", id + " · azog paper")
                }
                verify(!Wallpapers.matchesTheme(mercury, Themes.definitions.nord.palette))
                verify(!Wallpapers.matchesTheme(mercury, Themes.definitions["rose-pine"].palette))
                verify(Wallpapers.matchesTheme(mercury, Themes.definitions["one-dark"].palette))
                verify(!Wallpapers.matchesTheme(offAccent, Themes.definitions.nord.palette))
                compare(model.count, 2)
                compare(model.get(0).path, near)
                compare(model.get(1).remoteId, "abc123")
                compare(selector.currentText, "Nord")
                tryCompare(selector, "available", true)
                keyClick(Qt.Key_Return)
                tryCompare(selector, "menuOpen", true)
                verify(Theme.contrast(options.currentItem.fill, options.currentItem.ink) >= 4.5)
                capture("09-selector-nord")
                keyClick(Qt.Key_Escape)
                tryCompare(selector, "menuOpen", false)
                view.selectIndex(0)
                tryCompare(view, "remoteId", "")
                wait(500)
                capture("05-fondos-compatibles")
                view.selectIndex(1)
                tryCompare(view, "remoteId", "abc123")
                const button = findChild(view, "wallpaperApplyButton")
                compare(button.accessibleName, I18n.tr("Descargar y aplicar"))
                wait(300)
                capture("06-fondo-del-catalogo")
                const accent = IslaPalette.accent
                view.commitSelection()
                tryCompare(ThemeWallpapers, "busy", true)
                tryVerify(() => ThemeWallpapers.progress > 0 && ThemeWallpapers.progress < 1, 4000)
                capture("07-descarga")
                tryVerify(() => ThemeWallpapers.localPath("nord", "abc123") !== "", 5000)
                const local = ThemeWallpapers.localPath("nord", "abc123")
                tryVerify(() => !!Wallpapers.colorIndex[local])
                tryCompare(view, "remoteId", "")
                compare(model.get(1).path, local)
                // The selection is re-read on the next turn of the event loop after the row swap.
                tryVerify(() => view.sel && view.sel.path === local, 2000)
                // Download and apply is one step: the landed file is applied without another press.
                tryCompare(Wallpapers, "current", local, 5000)
                compare(IslaPalette.accent, accent)
                tryCompare(IslaPalette, "wallpaper", local, 3000)
                Config.update({ appearance: { reduceMotion: true } })
                verify(Flags.reduceMotion)
                verify(Themes.choose("catppuccin-latte"))
                tryCompare(IslaPalette, "themeMode", "catppuccin-latte", 5000)
                tryCompare(Config, "saving", false)
                tryVerify(() => selector.available)
                selector.forceActiveFocus()
                tryCompare(selector, "activeFocus", true)
                keyClick(Qt.Key_Return)
                tryCompare(selector, "menuOpen", true, 250)
                const row = options.currentItem
                compare(row.modelData, "catppuccin-latte")
                capture("08-selector-latte")
                verify(Theme.contrast(row.fill, row.ink) >= 4.5, row.fill + " / " + row.ink)
                verify(Theme.contrast(Theme.cardBot, Theme.foreground) >= 4.5)
                keyClick(Qt.Key_Escape)
                tryCompare(selector, "menuOpen", false, 250)
                verify(Themes.choose("dynamic"))
                tryCompare(IslaPalette, "themeMode", "dynamic", 5000)
                tryCompare(model, "count", 6)
                console.log("PASS: selector, descarga, índice y aplicación de fondos")
            }
        }
    }
}
