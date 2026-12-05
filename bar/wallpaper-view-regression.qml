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
        width: 1040; height: 720
        Rectangle {
            id: stage
            anchors.centerIn: parent
            width: 1000; height: 640
            color: Theme.background
            ListModel { id: library }
            WallpaperView {
                id: view
                anchors.fill: parent
                open: true
                wallpaperModel: library
                previewAccent: Theme.accent
                property int closes: 0
                property int commits: 0
                onRequestClose: closes++
                property point lastOrigin: Qt.point(-1, -1)
                property string requestedPath: ""
                onCommitRequested: (index, origin) => { commits++; lastOrigin = origin }
                onApplyPathRequested: (path, origin) => { requestedPath = path; lastOrigin = origin }
            }
        }
        TestCase {
            id: checks
            name: "WallpaperView"
            property bool completed: false
            when: window.visible
            function assertTrue(value, message) {
                if (!value) { console.error("FAIL: wallpaper view", message); Qt.exit(1); throw new Error(message) }
            }
            function assertEqual(actual, expected, message) { assertTrue(actual === expected, message || (actual + " !== " + expected)) }
            function waitFor(predicate, timeout) {
                const deadline = Date.now() + (timeout || 3000)
                while (!predicate() && Date.now() < deadline) wait(15)
                assertTrue(predicate(), "timed out awaiting wallpaper state " + new Error().stack)
            }
            function expectProperty(item, key, value) { waitFor(() => item[key] === value); assertEqual(item[key], value, key) }
            function capture(name) {
                const dir = Quickshell.env("ISLA_TEST_OUTPUT")
                if (!dir) return
                let saved = false
                stage.grabToImage(image => { saved = image.saveToFile(dir + "/" + name + ".png") })
                waitFor(() => saved, 3000)
            }
            function pathViewItemX(index) {
                const strip = find(view, "wallpaperThumbnails")
                return strip.itemAtIndex(index).x
            }
            function find(item, name) {
                if (item.objectName === name) return item
                for (const child of item.children) { const found = find(child, name); if (found) return found }
                return null
            }
            function test_journey() {
                Config.update({appearance:{reduceMotion:false}})
                for (const color of ["#888888", "#ffff00", "#0000ff", "#b776ab"]) {
                    view.previewAccent = color
                    const luminance = view.previewLuminance
                    const content = view.onPreviewAccent.r === 0 ? 0 : 1
                    assertTrue((Math.max(luminance,content)+0.05)/(Math.min(luminance,content)+0.05) >= 4.5, "apply label contrast")
                }
                view.previewAccent = Theme.accent
                const paths = ["wallhaven-5yk6k9.jpg", "wallhaven-d8ey2m.png", "wallhaven-7pzrwv.png"]
                const imageDir = Quickshell.env("ISLA_TEST_WALLPAPER_DIR") || Quickshell.shellDir + "/../wallpapers/Wallpapers"
                for (const name of paths) library.append({path: imageDir + "/" + name, baseName:name, thumb:"", thumbSource:"file://" + imageDir + "/" + name, thumbReady:true, thumbFailed:false, applied:false})
                wait(700)
                const hero = find(view, "heroImage")
                expectProperty(hero, "status", Image.Ready)
                expectProperty(hero, "opacity", 1)
                view.commitSelection()
                const selected = find(view, "wallpaperThumbnail")
                assertTrue(Math.abs(view.lastOrigin.x - view.selectionOrigin().x) < 0.001 && Math.abs(view.lastOrigin.y - view.selectionOrigin().y) < 0.001, "keyboard origin follows selected thumbnail")
                const button = find(view, "wallpaperApplyButton")
                mouseClick(button, 12, 8)
                const clicked = view.originFor(button, 12, 8)
                assertTrue(Math.abs(view.lastOrigin.x - clicked.x) < 0.001 && Math.abs(view.lastOrigin.y - clicked.y) < 0.001, "apply origin follows pointer")
                mouseDoubleClickSequence(selected, selected.width / 2, selected.height / 2)
                assertEqual(view.requestedPath, selected.path, "double click applies clicked thumbnail")
                const doubled = view.originFor(selected, selected.width / 2, selected.height / 2)
                assertTrue(Math.abs(view.lastOrigin.x - doubled.x) < 0.001 && Math.abs(view.lastOrigin.y - doubled.y) < 0.001, "double click origin follows pointer")
                view.commits = 0
                capture("01-gallery")
                view.cycle(1); waitFor(() => hero.opacity > 0 && hero.opacity < 1, 3000); capture("motion-midpoint")
                const midSource = hero.source.toString()
                const midOpacity = hero.opacity
                view.cycle(1)
                assertEqual(hero.source.toString(), midSource, "retarget keeps visible fade")
                assertTrue(hero.opacity >= midOpacity, "retarget never resets opacity")
                wait(500)
                view.selectIndex(0); wait(450)
                for (let i=0; i<8; i++) { view.cycle(1); wait(35) }
                expectProperty(hero, "opacity", 1)
                assertEqual(view.currentIndex, 2)
                capture("02-navigation")
                // Mercury bead: stretches while travelling, gathers itself back at rest.
                const bead = find(view, "wallpaperSelectionBead")
                assertTrue(bead && bead.visible, "selection bead present")
                view.cycle(-1); wait(70)
                assertTrue(bead.stretch > 1, "selection bead stretches while it travels")
                waitFor(() => bead.stretch < 0.5 && Math.abs(bead.x - pathViewItemX(view.currentIndex) - (112 - bead.restWidth) / 2) < 1, 3000)
                assertEqual(view.navDirection, -1, "preview enters from the side travelled to")
                const beforeShuffle = view.currentIndex
                view.shuffle(); assertTrue(view.currentIndex !== beforeShuffle, "shuffle always changes wallpaper")
                view.first(); assertEqual(view.currentIndex, 0)
                view.last(); assertEqual(view.currentIndex, 2)
                wait(450)
                // Throwing the preview sideways moves to the neighbour; a short drag springs back.
                const gesture = find(view, "wallpaperPreviewGesture")
                mouseDrag(gesture, gesture.width / 2, gesture.height / 2, 140, 0)
                assertEqual(view.currentIndex, 1, "throw right shows the previous wallpaper")
                mouseDrag(gesture, gesture.width / 2, gesture.height / 2, 20, 0)
                assertEqual(view.currentIndex, 1, "short drag keeps the selection")
                waitFor(() => Math.abs(view.dragTravel) < 0.5, 2000)
                wait(450)
                // Space: a hold peeks without applying, a tap applies.
                view.commits = 0
                view.holdPressed(); wait(420)
                assertTrue(view.peeking, "holding Space peeks")
                view.holdReleased()
                assertTrue(!view.peeking && view.commits === 0, "peek never applies")
                view.holdPressed(); view.holdReleased()
                assertEqual(view.commits, 1, "tapping Space applies")
                view.commits = 0
                view.selectIndex(2); wait(450)
                const checkInline = find(view, "wallpaperInlineConfirmation")
                view.transitionOrigin = view.originFor(button, 12, 8)
                view.applying = true; view.feedback = "applying"
                if (view.GraphicsInfo.api !== GraphicsInfo.Software) {
                    assertTrue(view.layer.enabled, "accepted action immediately starts a panel-wide ripple")
                    const pos = button.mapToItem(view, 12, 8)
                    if (view.transitionOrigin.x < 1 && view.transitionOrigin.y < 1)
                        assertTrue(Math.abs(pos.x-view.actionContact.x)<2 && Math.abs(pos.y-view.actionContact.y)<2, "wave stays at the click")
                    capture("03-contact")
                    wait(90); capture("03-front")
                    wait(140); capture("03-propagation")
                }
                const selection = view.currentIndex
                view.cycle(1); assertEqual(view.currentIndex, selection)
                wait(250)
                assertTrue(checkInline.busy && checkInline.visible, "loading belongs to wallpaper view")
                capture("03-applying")
                waitFor(() => !view.layer.enabled)
                view.applying = false; view.feedback = "error"; view.applyError = "No se pudo actualizar la paleta. Puedes volver a intentarlo."
                stage.width = 640
                Config.update({appearance:{fontScale:1.4}})
                wait(150); capture("04-error-compact")
                library.setProperty(view.currentIndex, "applied", true)
                wait(30); assertTrue(view.selApplied, "applied marker updates for current selection")
                view.commitSelection(); assertEqual(view.commits, 1, "partial apply can retry colors")
                view.feedback = "done"; view.applied(); wait(100)
                view.closing = true; view.open = false; wait(100)
                view.closing = false; view.open = true
                wait(950); assertEqual(view.closes, 0, "reopen cancels old completion close")
                Config.update({appearance:{fontScale:1.75}})
                wait(80); capture("06-large-type")
                Config.update({appearance:{fontScale:1,reduceMotion:true}})
                view.cycle(1); wait(100)
                expectProperty(hero,"opacity",1)
                view.feedback = ""; stage.width = 1000
                library.setProperty(view.currentIndex, "path", "/tmp/isla-wallpaper-missing.png")
                expectProperty(hero, "status", Image.Error)
                assertEqual(find(view, "previewThumbnail").opacity, 1, "failed hero retains thumbnail fallback")
                library.clear(); wait(100); capture("05-empty")
                view.commitSelection(); assertEqual(view.commits,1)
                completed = true
                console.log("PASS: wallpaper preview, rapid navigation, busy gating, error layout, reopen and reduced motion")
            }
        }
        Timer { interval: 100; running: checks.completed; onTriggered: Qt.quit() }
    }
}
