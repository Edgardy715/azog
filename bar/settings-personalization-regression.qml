import QtQuick
import QtTest
import Quickshell
import "Singletons"
import "settings"

// Settings → Personalization: sections, hover to try, picking as a preview,
// Motion without styles and search. With ISLA_TEST_OUTPUT it saves screenshots
// and a frame sequence (FRAME <file> <ms>) for assembling a video.
// Uses a temporary ISLA_CONFIG: picking a style marks the configuration as dirty.
ShellRoot {
    settings.watchFiles: false
    Window {
        id: window
        visible: true; width: 1000; height: 700
        color: Theme.background
        // Fixed size even if the compositor tiles the window.
        Item {
            id: stage
            width: 1000; height: 700
            Rectangle { anchors.fill: parent; color: Theme.background }
            EdotsWindow { id: editor; anchors.fill: parent }
            // Pointer drawn for the video: screenshots don't include the system one.
            Rectangle {
                id: pointer
                visible: checks.output !== "" && x > 0
                z: 1000
                width: 18; height: 18; radius: 9
                color: Qt.rgba(1, 1, 1, 0.9)
                border.width: 2; border.color: Qt.rgba(0, 0, 0, 0.45)
                transform: Translate { x: -9; y: -9 }
                Rectangle {
                    id: ring
                    anchors.centerIn: parent
                    width: 18; height: 18; radius: width / 2
                    color: "transparent"
                    border.width: 2; border.color: Theme.accent
                    opacity: 0
                    ParallelAnimation {
                        id: tap
                        NumberAnimation { target: ring; property: "width"; from: 18; to: 54; duration: 420; easing.type: Easing.OutCubic }
                        NumberAnimation { target: ring; property: "height"; from: 18; to: 54; duration: 420; easing.type: Easing.OutCubic }
                        NumberAnimation { target: ring; property: "opacity"; from: 0.9; to: 0; duration: 420 }
                    }
                }
            }
        }
        TestCase {
            id: checks
            name: "SettingsPersonalization"
            when: Config.loaded && window.visible
            readonly property string output: Quickshell.env("ISLA_TEST_OUTPUT") || ""
            property int frame: 0
            property double started: 0
            function grab(name) {
                if (!output) return
                let done = false
                stage.grabToImage(image => { done = image.saveToFile(output + "/" + name + ".png") })
                tryVerify(() => done, 3000)
            }
            // Records `ms` milliseconds of frames while `step(t)` (0..1) runs.
            function film(ms, step) {
                const begin = Date.now()
                for (;;) {
                    const t = Math.min(1, (Date.now() - begin) / ms)
                    if (step) step(t)
                    if (!output) { wait(40) } else {
                        const name = "frame-" + String(frame).padStart(5, "0")
                        grab("frames/" + name)
                        console.log("FRAME " + name + ".png " + (Date.now() - started))
                        frame++
                    }
                    if (t >= 1) break
                }
            }
            function center(item) { return item.mapToItem(stage, item.width / 2, item.height / 2) }
            function move(x, y) { pointer.x = x; pointer.y = y; mouseMove(stage, x, y) }
            function hover(item) { const p = center(item); move(p.x, p.y) }
            function press(item) { hover(item); tap.restart(); mouseClick(item) }
            function glide(page, name, offset) {
                const from = page.contentY
                const target = page.scrollTo(name, offset)
                const flick = findChild(page, "personalizationScroll").contentItem
                flick.contentY = from
                film(650, t => { const e = 1 - Math.pow(1 - t, 3); flick.contentY = from + (target - from) * e })
            }

            function test_personalization() {
                try {
                    run()
                    console.log("PASS: settings personalization")
                } catch (error) {
                    console.error("FAIL: settings personalization: " + error.message)
                    throw error
                }
            }
            function run() {
                Config.update({ appearance: { reduceMotion: false } })
                editor.page = 1
                wait(900)
                const page = findChild(editor, "personalizationPage")
                verify(page && page.visible, "personalization page shown")
                compare(editor.titles[1], I18n.tr("Personalización"))
                for (const name of ["styleWorkspaces", "styleWorkspaceFlash", "styleBarLayout", "styleMediaTimeline", "styleLockMedia"])
                    verify(findChild(page, name) !== null, name)
                verify(!editor.pageFields[0].includes("appearance.workspaceStyle"), "Appearance no longer lists workspace styles")
                verify(!editor.pageFields[3].includes("appearance.mediaTimelineStyle") && !editor.pageFields[3].includes("appearance.lockMediaStyle"),
                    "Motion keeps only motion settings")
                verify(editor.pageFields[3].includes("appearance.motionScale"), "Motion keeps the speed")

                // One card per option of each setting.
                const fields = Config.schema.sections.appearance
                for (const key of ["workspaceStyle", "workspaceFlashStyle", "barLayout", "mediaTimelineStyle", "lockMediaStyle"])
                    for (const option of fields[key].options)
                        verify(findChild(page, "styleOption-" + option) !== null, key + " · " + option)

                // Only what is in view animates.
                const workspaces = findChild(page, "styleWorkspaces")
                const lock = findChild(page, "styleLockMedia")
                verify(workspaces.live, "first section live")
                verify(!lock.live, "off-screen section idle")

                // Hovering tries without picking.
                const before = Config.appearance.workspaceStyle
                const probe = before === "pacman" ? "hearts" : "pacman"
                hover(findChild(page, "styleOption-" + probe))
                tryCompare(workspaces, "shown", probe, 1500)
                compare(Config.appearance.workspaceStyle, before, "probing does not change the setting")
                verify(!Config.dirty, "probing keeps the configuration clean")

                // Clicking picks as a preview; Discard reverts it.
                const target = before === "dots" ? "bars" : "dots"
                mouseClick(findChild(page, "styleOption-" + target))
                tryVerify(() => Config.appearance.workspaceStyle === target, 1500, "click chooses")
                verify(Config.dirty, "choice waits for Save")
                Config.discard()
                tryVerify(() => Config.appearance.workspaceStyle === before, 1500, "discard restores")
                mouseMove(stage, 5, 5)

                // Search still finds the styles.
                editor.searchQuery = "mediaTimelineStyle"
                tryVerify(() => editor.resultCount >= 1, 1500, "search finds playback bar")
                editor.searchQuery = ""
                wait(700)
                verify(page.visible, "page returns after search")

                // Diagnostics for the previews' background.
                const report = item => {
                    if (item.objectName === "previewBackdropImage")
                        console.log("BACKDROP " + JSON.stringify({ source: String(item.source), status: item.status,
                            w: item.width, h: item.height, painted: [item.paintedWidth, item.paintedHeight],
                            implicit: [item.implicitWidth, item.implicitHeight], sourceSize: [item.sourceSize.width, item.sourceSize.height],
                            parent: [item.parent.width, item.parent.height], grand: [item.parent.parent.width, item.parent.parent.height] }))
                    for (const child of item.children || []) report(child)
                }
                report(page)

                if (!output) return
                // Fixed screenshots and a short movie of the page.
                started = Date.now()
                page.scrollTo("styleWorkspaces", 60)
                film(2600)
                for (const option of ["pacman", "mercury", "sharingan"]) {
                    const tile = findChild(page, "styleOption-" + option)
                    hover(tile)
                    film(1500)
                }
                grab("1-espacios")
                glide(page, "styleWorkspaceFlash", 12)
                film(1400)
                for (const option of ["dice", "portal", "coin"]) {
                    const tile = findChild(page, "styleOption-" + option)
                    hover(tile)
                    film(1700)
                }
                grab("2-indicador")
                move(-20, -20)
                glide(page, "styleBarLayout", 12)
                film(1600)
                // Pick Compact: the stage above and the island change; then it is discarded.
                press(findChild(page, "styleOption-compact"))
                film(2400)
                Config.discard()
                move(-20, -20)
                film(900)
                grab("3-diseno")
                glide(page, "styleMediaTimeline", 12)
                film(1800)
                const timeline = findChild(page, "styleOption-tide")
                film(2200, t => {
                    const p = timeline.mapToItem(stage, 40 + (timeline.width - 80) * t, 70)
                    move(p.x, p.y)
                })
                grab("4-reproduccion")
                move(-20, -20)
                glide(page, "styleLockMedia", 12)
                film(3200)
                grab("5-bloqueo")
                // Narrow size: cards reflow without overflowing.
                stage.width = 700; stage.height = 640
                wait(500)
                page.scrollTo("styleWorkspaces", 0)
                wait(300)
                grab("6-estrecho")
                // The whole page at once: the stage grows to fit its content.
                stage.width = 1000
                const flick = findChild(page, "personalizationScroll").contentItem
                stage.height = 700 + flick.contentHeight - flick.height + 40
                wait(600)
                flick.contentY = 0
                wait(600)
                grab("0-pagina-completa")
            }
        }
    }
}
