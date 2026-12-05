import QtQuick
import QtTest
import Quickshell
import "Singletons"
import "settings"

// Settings → Motion: the motion preview. Walks through the scenes, the
// speeds and Reduce motion, and checks that nothing spills out of its card.
// With ISLA_TEST_OUTPUT it saves screenshots and a frame sequence
// (FRAME <file> <ms>) for assembling a video. Uses a temporary ISLA_CONFIG.
ShellRoot {
    settings.watchFiles: false
    Window {
        id: window
        visible: true
        width: stage.width; height: stage.height
        color: Theme.background
        Item {
            id: stage
            width: Number(Quickshell.env("ISLA_TEST_WIDTH") || 1000)
            height: Number(Quickshell.env("ISLA_TEST_HEIGHT") || 700)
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
            name: "SettingsMotion"
            when: Config.loaded && window.visible
            readonly property string output: Quickshell.env("ISLA_TEST_OUTPUT") || ""
            readonly property string prefix: Quickshell.env("ISLA_TEST_PREFIX") || ""
            property int frame: 0
            property double started: 0
            function grab(name) {
                if (!output) return
                let done = false
                const file = name.indexOf("frames/") === 0 ? "frames/" + prefix + name.slice(7) : prefix + name
                stage.grabToImage(image => { done = image.saveToFile(output + "/" + file + ".png") })
                tryVerify(() => done, 3000)
            }
            function film(ms, step) {
                const begin = Date.now()
                for (;;) {
                    const t = Math.min(1, (Date.now() - begin) / ms)
                    if (step) step(t)
                    if (!output) { wait(40) } else {
                        const name = "frame-" + String(frame).padStart(5, "0")
                        grab("frames/" + name)
                        console.log("FRAME " + prefix + name + ".png " + (Date.now() - started))
                        frame++
                    }
                    if (t >= 1) break
                }
            }
            function center(item) { return item.mapToItem(stage, item.width / 2, item.height / 2) }
            function move(x, y) { pointer.x = x; pointer.y = y; mouseMove(stage, x, y) }
            function hover(item) { const p = center(item); move(p.x, p.y) }
            function press(item) { hover(item); tap.restart(); mouseClick(item) }
            // Moves the pointer to a control while recording, and clicks it.
            function reach(item, ms) {
                const from = Qt.point(pointer.x || stage.width * 0.55, pointer.y || stage.height * 0.6)
                const to = center(item)
                film(ms || 380, t => { const e = 1 - Math.pow(1 - t, 3); move(from.x + (to.x - from.x) * e, from.y + (to.y - from.y) * e) })
                press(item)
            }
            function visibleChain(item) {
                for (let it = item; it; it = it.parent) if (!it.visible || it.opacity === 0) return false
                return true
            }
            // Finds a visible control by its text inside `root`.
            function byText(root, text) {
                if (!root) return null
                if (root.text === text && root.clicked !== undefined && visibleChain(root)) return root
                for (const child of root.children || []) { const found = byText(child, text); if (found) return found }
                return null
            }
            function byName(root, name) { return findChild(root, name) }
            // Visible children that spill out of `box`'s rectangle.
            function overflow(box, item, out) {
                for (const child of item.children || []) {
                    if (!child.visible || child.opacity === 0 || child.width <= 0) continue
                    const p = child.mapToItem(box, 0, 0)
                    if (p.x < -0.5 || p.y < -0.5 || p.x + child.width > box.width + 0.5 || p.y + child.height > box.height + 0.5)
                        out.push(String(child).split("(")[0] + (child.text ? " '" + child.text + "'" : "")
                            + " @" + Math.round(p.x) + "," + Math.round(p.y) + " " + Math.round(child.width) + "x" + Math.round(child.height))
                    else overflow(box, child, out)
                }
                return out
            }
            function previewItem() {
                const named = byName(editor, "motionPreview")
                if (named) return named
                const find = item => {
                    if (String(item).indexOf("BeadStudio") === 0 && visibleChain(item)) return item
                    for (const child of item.children || []) { const f = find(child); if (f) return f }
                    return null
                }
                return find(editor)
            }
            function report(preview, label) {
                const p = preview.mapToItem(stage, 0, 0)
                console.log("PREVIEW " + label + " " + JSON.stringify({ x: Math.round(p.x), y: Math.round(p.y), w: Math.round(preview.width), h: Math.round(preview.height) }))
                const out = overflow(preview, preview, [])
                for (const line of out) console.log("OVERFLOW " + label + " " + line)
                return out
            }

            function test_motion() {
                try {
                    run()
                    console.log("PASS: settings motion preview")
                } catch (error) {
                    console.error("FAIL: settings motion preview: " + error.message)
                    throw error
                }
            }
            function run() {
                Config.update({ appearance: { reduceMotion: false, motionScale: 1 } })
                editor.page = editor.motionPage
                wait(900)
                const preview = previewItem()
                verify(preview !== null, "motion preview shown")
                const overflowed = report(preview, "rest")
                grab("motion-rest")
                started = Date.now()
                const strict = Quickshell.env("ISLA_TEST_STRICT") === "1"

                // The scenes, in the order they appear on the card.
                const scenes = (Quickshell.env("ISLA_TEST_SCENES") || "Música,Panel,Reposo").split(",")
                film(500)
                for (const label of scenes) {
                    const button = byText(preview, label)
                    if (!button) { console.log("MISSING scene " + label); continue }
                    reach(button)
                    film(1300)
                    report(preview, label)
                    const morph = byName(preview, "motionMorph")
                    if (morph) console.log("MORPH " + label + " " + JSON.stringify({ w: Math.round(morph.width), h: Math.round(morph.height),
                        content: morph.contentProgress.toFixed(2), growth: morph.surfaceGrowth.toFixed(2) }))
                    grab("motion-" + label.toLowerCase())
                }

                // The speeds: the same scene change at each pace.
                const speeds = (Quickshell.env("ISLA_TEST_SPEEDS") || "Pausado,Ágil,Natural").split(",")
                const replay = Quickshell.env("ISLA_TEST_REPLAY") || "Música"
                for (const label of speeds) {
                    const option = ({ "Ágil": "0.7", "Natural": "1", "Pausado": "1.4" })[label]
                    const button = byName(preview, "styleOption-" + option) || byText(editor, label)
                    if (!button) { console.log("MISSING speed " + label); continue }
                    reach(button)
                    film(300)
                    const scene = byText(preview, replay)
                    if (scene) { reach(scene); film(1500) }
                    const back = byText(preview, scenes[scenes.length - 1])
                    if (back) { reach(back); film(1200) }
                    console.log("SPEED " + label + " motionScale=" + Config.appearance.motionScale)
                }

                // Reduce motion: the preview jumps with no travel.
                Config.update({ appearance: { reduceMotion: true } })
                film(300)
                const reducedScene = byText(preview, replay)
                if (reducedScene) { reach(reducedScene); film(900) }
                report(preview, "reduced")
                grab("motion-reduced")
                Config.update({ appearance: { reduceMotion: false } })
                Config.discard()

                if (strict) compare(overflowed.length, 0, "nothing spills out of the preview card")
            }
        }
    }
}
