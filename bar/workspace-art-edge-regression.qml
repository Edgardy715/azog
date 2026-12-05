import QtQuick
import QtTest
import Quickshell
import "components"
import "Singletons"

// ISLA_CONFIG=/tmp/isla-art-edge.json QT_QPA_PLATFORM=offscreen quickshell -p bar/workspace-art-edge-regression.qml
// Edge cases of the workspace art styles: Snake under reduced motion mid-trip, capture and burst
// after a click on the hovered desktop (and none for a hover that ends elsewhere), the Mercury
// droplet on a long jump, and the coin, die and drop timing of the clock-side flash.
ShellRoot {
    id: test
    settings.watchFiles: false
    FloatingWindow {
        visible: true
        implicitWidth: 460; implicitHeight: 70
        color: Theme.background
        TopWorkspaceRail {
            id: rail
            x: 8; y: 8
            availableWidth: 440
            count: 6
            activeId: 1
            style: "snake"
            occupied: ({ 1: { occupied: true }, 3: { occupied: true } })
        }
        Item { id: holder; x: 8; y: 60; width: 120; height: 38 }
    }
    Timer { running: true; interval: 60000; onTriggered: { console.error("FAIL: art edge timeout"); Qt.exit(1) } }
    // A stand-in for WorkspaceFlashArt: the flash styles only read these properties.
    Item {
        id: fakeArt
        property real s: 1
        property real reveal: 1
        property real travel: 0
        property int direction: 1
        property string fromText: "4"
        property string toText: "5"
        property real numberWidth: 16
        readonly property real beat: Math.sin(Math.PI * travel)
    }
    Component { id: coinComponent; FlashCoin { art: fakeArt; width: 40; height: 38 } }
    Component { id: diceComponent; FlashDice { art: fakeArt; width: 40; height: 38 } }
    Component { id: dropComponent; FlashDrop { art: fakeArt; width: 40; height: 38 } }

    TestCase {
        name: "WorkspaceArtEdges"
        when: Config.loaded
        function check(ok, message) { if (!ok) throw new Error(message) }
        function same(actual, expected, message) { check(actual === expected, message + ": " + actual + " vs " + expected) }
        function find(item, name) {
            if (item.objectName === name) return item
            for (const child of item.children) { const match = find(child, name); if (match) return match }
            return null
        }
        function art() { return find(rail, "workspaceArt").item }
        function useStyle(style, count) {
            Config.update({ appearance: { reduceMotion: false } })
            rail.hoverId = 0
            rail.count = count
            rail.activeId = 1
            rail.style = style
            wait(400)
            check(art() !== null, "art loaded: " + style)
        }

        function test_all() {
            try {
                case_snake_reduced_motion_mid_trip()
                case_snake_walks_when_the_rail_resizes()
                case_blocks_hit_a_desktop_the_rail_has_not_grown_yet()
                case_pokeball_click_on_hovered()
                case_constellation_click_on_hovered()
                case_mercury_stays_on_glass()
                case_coin_swaps_on_its_back()
                case_die_hides_its_landing_face()
                case_drop_waits_for_the_slot()
                console.log("PASS: snake under reduced motion and rail resize, blocks on a grown rail, click on hovered desktop (capture, burst), mercury on glass, coin back-face swap, die face, drop on open")
                Qt.quit()
            } catch (error) {
                console.error("FAIL:", error.message)
                Qt.callLater(() => Qt.exit(1))
            }
        }
        function case_snake_reduced_motion_mid_trip() {
            useStyle("snake", 6)
            rail.activeId = 6
            wait(150)
            Config.update({ appearance: { reduceMotion: true } })
            wait(120)
            const snake = art()
            same(snake.head.col, snake.targetCol, "snake reaches its desktop when motion is reduced mid-trip")
            same(snake.head.lane, 0, "and rests on the centre lane")
            Config.update({ appearance: { reduceMotion: false } })
        }

        function hoverThenClick(style, probe) {
            useStyle(style, 6)
            rail.hoverId = 3
            wait(700)
            check(!rail.lensAnimating, style + ": lens settled under the pointer")
            rail.activeId = 3
            rail.hoverId = 0
            let played = false
            for (let i = 0; i < 20 && !played; i++) { wait(25); played = probe() }
            check(played, style + ": a click on the hovered desktop plays at once")
            wait(1400)
            // A hover that ends somewhere else must not replay it.
            rail.hoverId = 6
            wait(700)
            rail.hoverId = 0
            let replayed = false
            for (let i = 0; i < 40 && !replayed; i++) { wait(25); replayed = probe() }
            check(!replayed, style + ": no late replay after hovering away")
        }
        // Hyprland drops an empty desktop 6 when you leave it, so the rail shrinks in the same
        // instant the destination changes; growing to 6 is the mirror case.
        function case_snake_walks_when_the_rail_resizes() {
            useStyle("snake", 5)
            const snake = art()
            rail.count = 6
            rail.activeId = 6
            wait(60)
            check(snake.head.col < snake.targetCol - 4, "snake walks to a new sixth desktop (head " + snake.head.col + ")")
            wait(900)
            same(snake.head.col, snake.targetCol, "and arrives")
            rail.activeId = 1
            rail.count = 5
            wait(60)
            check(snake.head.col > snake.targetCol + 4, "snake walks back when the rail shrinks (head " + snake.head.col + ")")
            wait(900)
            same(snake.head.col, snake.targetCol, "and arrives back")
        }
        function case_blocks_hit_a_desktop_the_rail_has_not_grown_yet() {
            useStyle("mario", 5)
            // The switch lands first and the rail grows a moment later.
            rail.activeId = 6
            rail.count = 6
            let coin = 0
            for (let i = 0; i < 20 && coin === 0; i++) {
                wait(25)
                const sixth = art().children.find(child => child.wsId === 6)
                coin = sixth ? sixth.coin : 0
            }
            check(coin > 0, "the new sixth block takes the hit and pops its coin")
        }
        function case_pokeball_click_on_hovered() {
            hoverThenClick("pokeball", () => Math.abs(art().wobble) > 0.5)
        }
        function case_constellation_click_on_hovered() {
            hoverThenClick("constellation", () => art().burst > 0.05)
        }

        function case_mercury_stays_on_glass() {
            useStyle("mercury", 10)
            rail.activeId = 10
            wait(900)
            const drop = art()
            let low = Infinity, high = -Infinity
            rail.activeId = 1
            for (let i = 0; i < 60; i++) { wait(16); low = Math.min(low, drop.tailX); high = Math.max(high, drop.tailX) }
            rail.activeId = 10
            for (let i = 0; i < 60; i++) { wait(16); low = Math.min(low, drop.tailX); high = Math.max(high, drop.tailX) }
            check(low >= rail.navWidth + drop.r - 0.5, "droplet stays right of the glass edge: " + low.toFixed(1))
            check(high <= rail.width - drop.r + 0.5, "droplet stays left of the glass end: " + high.toFixed(1))
        }

        function case_coin_swaps_on_its_back() {
            const coin = createTemporaryObject(coinComponent, holder)
            fakeArt.direction = 1
            for (let t = 0.02; t < 1; t += 0.02) {
                fakeArt.travel = t
                if (coin.value !== fakeArt.fromText) {
                    check(coin.facing < 0, "digit changes while the back faces us (t " + t.toFixed(2) + ")")
                    break
                }
            }
            fakeArt.travel = 0
        }

        function case_die_hides_its_landing_face() {
            const die = createTemporaryObject(diceComponent, holder)
            for (let target = 1; target <= 6; target++) {
                fakeArt.toText = String(target)
                for (let t = 0.01; t < 0.7; t += 0.01) {
                    fakeArt.travel = t
                    check(die.face !== target, "face " + target + " not shown early (t " + t.toFixed(2) + ")")
                }
            }
            fakeArt.travel = 0
            fakeArt.toText = "5"
        }

        function case_drop_waits_for_the_slot() {
            fakeArt.reveal = 0.2
            const drop = createTemporaryObject(dropComponent, holder)
            wait(300)
            same(drop.fall, 1, "no drop while the slot is still opening")
            fakeArt.reveal = 1
            wait(60)
            check(drop.fall < 1, "drop falls once the slot is open")
            fakeArt.reveal = 1
        }
    }
}
