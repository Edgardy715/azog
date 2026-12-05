import QtQuick
import QtTest
import Quickshell
import "components"
import "Singletons"

ShellRoot {
    settings.watchFiles: false
    BarLayoutTransition { id: transition }
    BarLayoutTransition { id: dock; canDock: true; exitReady: true; settleReady: true }
    SpringValue {
        id: limited
        manualStep: true
        spring: ({ omega: 24, zeta: 0.9, maxDrive: 32 })
    }
    PillHeaderView { id: header; width: 600; height: 78; launcherHeaderVisible: true }
    TestCase {
        name: "BarLayoutTransition"
        when: Config.loaded
        function test_dockLimitsDriveButKeepsBraking() {
            Config.update({appearance: {reduceMotion: false, motionScale: 1}})
            const dt = 1 / 120
            limited.target = 1
            limited.step(dt)
            fuzzyCompare(limited.velocity, 32 * dt, 0.00001)
            const forwardVelocity = limited.velocity
            limited.target = -1
            compare(limited.velocity, forwardVelocity)
            limited.step(dt)
            verify(limited.velocity < 0, "the drive cap must not slow down braking")
        }
        function test_dockKeepsProgressOnReverse() {
            Config.update({appearance: {reduceMotion: false}})
            dock.requestedCompact = true
            compare(dock.phase, 2, "a clear dock starts without waiting for a polling tick")
            verify(dock.compact)
            tryVerify(() => dock.integration > 0.15)
            verify(dock.integration < 1 && dock.active && dock.docking)
            verify(dock.outlineIntegration > 0 && dock.outlineIntegration < dock.integration)
            const progress = dock.integration
            dock.requestedCompact = false
            compare(dock.integration, progress)
            tryVerify(() => dock.integration < progress && !dock.compact)
            tryCompare(dock, "active", false)
            compare(dock.integration, 0)
            compare(dock.outlineIntegration, 0)
            dock.exitReady = false
            dock.requestedCompact = true
            compare(dock.phase, 1)
            verify(!dock.compact)
            dock.exitReady = true
            compare(dock.phase, 2, "a blocked dock starts as soon as the exit is clear")
            tryVerify(() => dock.integration > 0 && dock.integration < 1)
            dock.animateChanges = false
            compare(dock.integration, 1)
            compare(dock.active, false)
            dock.requestedCompact = false
            compare(dock.integration, 0)
            console.log("PASS: docking advances from rest, reverses continuously, settles, and snaps when animations are disabled")
        }
        function test_gatesAndRetarget() {
            Config.update({appearance: {reduceMotion: false}})
            transition.requestedCompact = true
            compare(transition.phase, 1)
            wait(90)
            verify(!transition.compact, "never reparent visible content")
            transition.exitReady = true
            tryCompare(transition, "phase", 2)
            verify(transition.compact)
            wait(100)
            verify(transition.active, "wait for real geometry, not a fixed timeout")
            transition.requestedCompact = false
            tryVerify(() => !transition.compact && transition.phase === 2)
            transition.settleReady = true
            tryCompare(transition, "phase", 0)
            transition.exitReady = false
            transition.requestedCompact = true
            compare(transition.phase, 1)
            transition.requestedCompact = false
            compare(transition.phase, 0)
            transition.requestedCompact = true
            Config.update({appearance: {reduceMotion: true}})
            verify(transition.compact && !transition.active)
            Config.update({appearance: {reduceMotion: false}})
            for (const surface of ["launcher", "auth", ""]) {
                header.surface = surface
                header.launcherHeaderVisible = surface === "launcher"
                header.layoutChanging = false
                tryVerify(() => header.restOpacity > 0.99)
                header.layoutChanging = true
                tryVerify(() => header.restOpacity < 0.01)
            }
            console.log("PASS: layout exit/settle gates, reversals, reduced motion and launcher/auth header withdrawal")
        }
    }
}
