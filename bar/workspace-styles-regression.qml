import QtQuick
import QtTest
import Quickshell
import "components"
import "settings"
import "Singletons"

ShellRoot {
    id: test
    readonly property var styles: ["numbers", "dots", "bars", "capsules", "pacman", "mercury", "pokeball", "snake", "mario", "hearts", "sharingan", "constellation"]
    readonly property var flashStyles: ["reel", "orbit", "wave", "deck", "dragon", "dice", "drop", "portal", "hyperspace", "coin"]
    property int step: 0
    function check(ok, message) { if (!ok) { console.error("FAIL: " + message); Qt.exit(1); throw new Error(message) } }
    function find(item, name) { if (item.objectName === name) return item; for (const child of item.children) { const match = find(child, name); if (match) return match } return null }
    Window {
        id: window
        visible: true; width: 900; height: 650; color: Theme.background
        visibility: Window.FullScreen
        Column {
            id: samples
            // Twelve styles: small rails on the left so every chip stays on screen at the right.
            x: 16; y: 16; spacing: 4
            Repeater {
                id: rows
                model: test.styles
                delegate: Row {
                    required property string modelData
                    spacing: 10
                    Text { width: 80; height: 28; verticalAlignment: Text.AlignVCenter; text: modelData; color: Theme.foreground }
                    TopWorkspaceRail { objectName: "split"; s: 0.58; style: modelData; activeId: 2; occupied: ({1: {occupied: true}, 4: {occupied: true, urgent: true}}) }
                    TopWorkspaceRail { objectName: "compact"; s: 0.58; style: modelData; integrated: true; activeId: 2; occupied: ({1: {occupied: true}, 4: {occupied: true, urgent: true}}) }
                }
            }
        }
        SettingsPage { id: settings; x: 380; y: 16; width: parent.width - 396; height: parent.height - 32; config: Config; fieldKeys: ["appearance.workspaceStyle", "appearance.workspaceFlashStyle"] }
    }
    TestCase { id: input; when: false; function test_input() {} }
    Timer {
        interval: 160; running: true; repeat: true
        onTriggered: {
            if (test.step < test.styles.length) {
                const style = test.styles[test.step]
                const choice = test.find(settings, "choice-" + style)
                test.check(choice !== null, "setting choice exists: " + style)
                input.mouseClick(choice, choice.width / 2, choice.height / 2)
                test.check(Config.appearance.workspaceStyle === style, "native choice applies: " + style)
                for (const candidate of test.styles) test.check(test.find(settings, "choice-" + candidate).checked === (candidate === style), "only current choice selected: " + candidate)
                if (test.step < test.flashStyles.length) {
                    const flash = test.flashStyles[test.step]
                    const button = test.find(settings, "choice-" + flash)
                    test.check(button !== null, "flash choice exists: " + flash)
                    input.mouseClick(button, button.width / 2, button.height / 2)
                    test.check(Config.appearance.workspaceFlashStyle === flash && Config.appearance.workspaceStyle === style,
                        "flash choice applies independently: " + flash)
                }
                for (let i = 0; i < rows.count; i++) {
                    const row = rows.itemAt(i)
                    for (const name of ["split", "compact"]) {
                        const rail = test.find(row, name)
                        test.check(rail.width <= rail.availableWidth, "rail fits: " + rail.style)
                        rail.activeId = test.step + 1
                    }
                }
            } else if (test.step === test.styles.length) {
                test.check(!Config.update({appearance: {workspaceStyle: "invalid"}}).ok, "unknown style rejected")
                Config.discard()
                test.check(Config.appearance.workspaceStyle === "numbers" && Config.appearance.workspaceFlashStyle === "reel", "discard restores default")
                test.check(Config.update({appearance: {workspaceStyle: "capsules", workspaceFlashStyle: "wave"}}).ok && Config.save(), "save style to isolated file")
            } else if (test.step === test.styles.length + 3) {
                test.check(!Config.saving && !Config.dirty && Config.error === "", "isolated save completes")
                Config.reload()
            } else if (test.step === test.styles.length + 4) {
                test.check(Config.appearance.workspaceStyle === "capsules" && Config.appearance.workspaceFlashStyle === "wave", "saved style survives reload")
                const directory = Quickshell.env("ISLA_WORKSPACE_CAPTURE_DIR")
                if (directory) samples.grabToImage(result => result.saveToFile(directory + "/styles.png"))
            } else if (test.step === test.styles.length + 7) {
                console.log("PASS: rail and flash styles, both layouts, native choices, validation, discard and persistence")
                Qt.quit()
            }
            test.step++
        }
    }
}
