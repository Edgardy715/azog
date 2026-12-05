import QtQuick
import QtTest
import Quickshell
import "Singletons"
import "components"

// First-run welcome: intro choreography, one shortcut per step, the real
// surface opening and closing, the summary, the exit and reduced motion.
// A stand-in Bead is drawn above the scene, where the Bead layer would be.
ShellRoot {
    settings.watchFiles: false
    Window {
        id: window
        visible: true
        width: 1920; height: 1080
        color: "#1b2328"
        Item {
            id: stage
            anchors.fill: parent
            // Stand-in desktop: two windows behind the scrim.
            Rectangle { x: 120; y: 120; width: 820; height: 860; radius: 14; color: "#2c3a42" }
            Rectangle { x: 980; y: 120; width: 820; height: 860; radius: 14; color: "#33434c" }
            WelcomeScene {
                id: scene
                anchors.fill: parent
                s: 1
                beadY: 8 + 19
                beadHeight: 38
            }
            Rectangle {
                id: bead
                objectName: "standInBead"
                width: 190; height: 38; radius: 19
                x: (parent.width - width) / 2; y: 8
                color: "#0b0f12"
                Text { anchors.centerIn: parent; text: "12:45"; color: "#eef1f2"; font.pixelSize: 15; font.family: Theme.font }
            }
        }
        SignalSpy { id: finished; target: scene; signalName: "finished" }
        TestCase {
            id: test
            when: window.visible && Config.loaded
            function check(ok, message) { if (!ok) throw new Error(message || "welcome assertion") }
            function capture(name) {
                let saved = false
                stage.grabToImage(result => { saved = result.saveToFile(Quickshell.env("ISLA_TEST_OUTPUT") + "/" + name + ".png") })
                tryVerify(() => saved, 3000)
            }
            function settle(index) {
                if (index !== undefined) tryVerify(() => scene.shownIndex === index, 4000)
                tryVerify(() => scene.keysIn >= 1 && scene.contentShow >= 1, 4000)
            }
            function test_welcome() {
                try {
                    Config.update({appearance: {reduceMotion: false}})
                    scene.start()
                    check(scene.phase === "intro" && scene.wantsKeys, "intro starts and takes the keyboard")
                    // Sample the intro by phase values rather than wall time.
                    tryVerify(() => scene.beadIn > 0.6, 3000); capture("intro-1-bead")
                    tryVerify(() => scene.travel > 0.55, 3000); capture("intro-2-drop")
                    tryVerify(() => scene.travel > 0.93, 3000); capture("intro-3-neck")
                    tryVerify(() => scene.wordReveal > 0.6, 3000); capture("intro-4-lockup")
                    tryVerify(() => scene.subtitle >= 1, 4000); capture("intro-5-greeting")
                    tryVerify(() => scene.lift > 0.45, 5000); capture("intro-6-return")
                    tryVerify(() => scene.phase === "tour", 4000)
                    settle(); wait(300)
                    capture("step-1-bead")
                    check(scene.step.surface === "" && scene.step.keys[0] === "Enter", "first step points at the Bead")

                    scene.next(); settle(1)
                    check(scene.shownIndex === 1 && scene.step.surface === "launcher", "Enter moves to the launcher")
                    capture("step-2-launcher")
                    scene.openSurface = "launcher"
                    check(scene.stepState === "opened", "opening the real surface completes the step")
                    wait(400); capture("step-2-launcher-opened")
                    scene.openSurface = ""
                    settle(2)
                    check(scene.shownIndex === 2 && scene.stepState === "invite", "closing the surface advances")
                    scene.openSurface = "mixer"; scene.openSurface = ""
                    check(scene.shownIndex === 2, "another surface does not complete the step")

                    while (scene.shownIndex < scene.steps.length - 1) { const next = scene.shownIndex + 1; scene.next(); settle(next) }
                    capture("step-9-shortcuts")
                    scene.next()
                    tryVerify(() => scene.phase === "summary" && scene.summaryIn >= 1, 4000)
                    wait(Motion.morph + 100); capture("summary")
                    scene.next()
                    check(scene.phase === "outro" && !scene.wantsKeys, "exit releases the keyboard")
                    tryVerify(() => finished.count === 1, 4000)
                    check(scene.phase === "idle" && scene.scrim === 0, "scene clears the screen")

                    // Escape during the intro still hands the logo back to the Bead.
                    scene.start(); tryVerify(() => scene.travel > 0.5, 3000)
                    keyPress(Qt.Key_Escape)
                    tryVerify(() => finished.count === 2, 4000)

                    Config.update({appearance: {reduceMotion: true}})
                    scene.start()
                    tryVerify(() => scene.phase === "tour", 6000)
                    check(scene.travel === 1, "reduced motion resolves the fusion directly")
                    keyPress(Qt.Key_Escape)
                    tryVerify(() => finished.count === 3, 4000)
                    console.log("PASS: welcome intro, guided shortcuts, real-surface steps, summary, exit and reduced motion")
                    Qt.quit()
                } catch (error) {
                    console.error("FAIL: " + error)
                    Qt.exit(1)
                }
            }
        }
    }
}
