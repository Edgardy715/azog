import QtQuick
import QtTest
import Quickshell
import "components"
import "body"
import "Singletons"

ShellRoot {
    settings.watchFiles: false
    Window {
        id: scene
        visible: true
        width: 1100; height: 250
        color: Theme.background
        Pill {
            id: pill
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.alignWhenCentered: false
            y: 40
            screenName: "workspace-position-test"
            notificationsEnabled: false
            restHeight: modules.compact ? SurfaceGeometry.compactRestHeight : SurfaceGeometry.restHeight
            restLeftWidth: modules.compact ? modules.leftWidth : 0
            restRightWidth: modules.compact ? modules.rightWidth : 0
        }
        TopBarModules {
            id: modules
            screenName: "workspace-position-test"
            compact: false
            hasMedia: false
            x: compact ? pill.x : 0
            y: compact ? pill.y : 40
            width: compact ? pill.width : scene.width
            height: compact ? pill.height : scene.height
            availableWidth: Math.max(0, Math.min(500, (scene.width - pill.restCenterWidth - 72) / 2))
            centerWidth: pill.restCenterWidth
        }
        BodyEngine { id: probe; active: false; manualStep: true; breathe: false; mood: "timida" }
        TestCase {
            name: "WorkspacePosition"
            when: scene.visible
            function find(item, predicate) {
                if (predicate(item)) return item
                for (const child of item.children || []) {
                    const found = find(child, predicate)
                    if (found) return found
                }
                return null
            }
            function test_position() {
                try {
                    tryVerify(() => Config.loaded)
                    Config.update({appearance: {reduceMotion: false, motionScale: 0.7}, modules: {workspaceRail: true, systemStatus: true, userAvatar: true}})
                    const probeState = probe.state, probeDrop = probe.dropState
                    probe.pointer = Qt.point(130, 10)
                    probe.step(0.02)
                    probe.dropCommand("release")
                    const offset = probe.state.hw.x - probe.baseW / 2
                    const velocity = probe.state.hw.v
                    probe.baseW += 24
                    if (probe.state !== probeState || probe.dropState !== probeDrop)
                        throw new Error("layout recreates body or drop state")
                    if (Math.abs(probe.state.hw.x - probe.baseW / 2 - offset) > 0.0001
                        || probe.state.hw.v !== velocity || probe.state.mood !== "timida"
                        || probe.state.mouse.x !== 130 || probe.dropMode !== "out")
                        throw new Error("layout continuity: " + JSON.stringify({offset:probe.state.hw.x-probe.baseW/2, expected:offset, velocity:probe.state.hw.v, expectedVelocity:velocity, mood:probe.state.mood, mouse:probe.state.mouse, drop:probe.dropMode}))
                    probe.manualStep = false
                    probe.baseW -= 24
                    probe.active = true
                    probe.refresh()
                    if (Math.abs(probe.state.hw.x - probe.baseW / 2 - offset) > 0.0001)
                        throw new Error("inactive layout fails to rebase on wake")
                    probe.active = false
                    const status = find(pill, item => typeof item.flashWorkspace === "function" && typeof item.showBattery === "function" && typeof item.now !== "undefined" && typeof item.capsLockOn !== "undefined" && typeof item.restContentWidth === "undefined" && typeof item.coreH !== "undefined")
                    if (!status) throw new Error("status missing")
                    const engine = findChild(pill, "pillBodyEngine")
                    for (const mode of [{compact:false, scale:1, style:"reel"}, {compact:true, scale:1, style:"wave"},
                        {compact:false, scale:1.35, style:"orbit"}, {compact:true, scale:1.35, style:"deck"}]) {
                        const compact = mode.compact
                        Config.update({appearance: {reduceMotion: true, workspaceFlashStyle: mode.style}})
                        pill.s = mode.scale
                        modules.s = mode.scale
                        modules.compact = compact
                        wait(100)
                        Config.update({appearance: {reduceMotion: false}})
                        wait(1200)
                        const state = engine.state
                        const dropState = engine.dropState
                        status.flashWorkspace(2)
                        for (let i = 0; i < 140; ++i) {
                            if (i === 95) status.flashWorkspace(3)
                            wait(16)
                            if (engine.dropState !== dropState) throw new Error("body drop resets during workspace resize")
                            if (engine.state !== state) throw new Error("body engine resets during workspace resize at sample " + i)
                            const out = Quickshell.env("ISLA_TEST_OUTPUT")
                            if (out && i % 4 === 0) grabImage(scene.contentItem).save(out + "/position-" + compact + "-" + mode.scale + "-" + i + ".png")
                            if (Math.abs(pill.x + pill.width / 2 - scene.width / 2) > 0.01) throw new Error("pill center " + pill.x + "/" + pill.width + "/" + scene.width)
                        }
                        wait(2200)
                    }
                    Config.update({appearance: {reduceMotion: true}})
                    status.flashWorkspace(12)
                    wait(50)
                    if (Math.abs(pill.x + pill.width / 2 - scene.width / 2) > 0.01)
                        throw new Error("reduced-motion pill loses center")
                    console.log("PASS: full pill centering, stable body/drop state, expressive continuity, wake, resize reversal and two scales")
                    Qt.quit()
                } catch (error) { console.error("FAIL: workspace position", error); Qt.exit(1) }
            }
        }
    }
}
