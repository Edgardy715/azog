import QtQuick
import QtTest
import Quickshell
import "../Singletons"
import "../settings"

ShellRoot {
    id: host
    settings.watchFiles: false
    property int exitCode: 0
    Timer { id: finish; interval: 200; onTriggered: Qt.exit(host.exitCode) }
    QtObject {
        id: backend
        property bool available: true
        property bool busy: false
        property bool dirty: false
        property int remaining: 15
        property string error: ""
        property bool initialized: false
        property string primary: "DP-1"
        function setPrimary(name) { primary = name }
        property var monitors: [
            {name: "eDP-1", model: "Built-in", width: 1920, height: 1080, x: 0, y: 0, scale: 1, transform: 0, vrrMode: 0, disabled: false, mode: "1920x1080@60.00Hz", availableModes: ["1920x1080@60.00Hz", "1920x1080@144.00Hz", "1280x720@60.00Hz"]},
            {name: "DP-1", model: "External", width: 2560, height: 1440, x: 1920, y: 0, scale: 1, transform: 0, vrrMode: 1, disabled: false, mode: "2560x1440@59.95Hz", availableModes: ["2560x1440@59.95Hz"]}
        ]
        property var baseline: []
        function initialize() { if (!initialized) baseline = JSON.parse(JSON.stringify(monitors)); initialized = true }
        function refresh() { error = "" }
        function update(name, patch) { monitors = monitors.map(m => m.name === name ? Object.assign({}, m, patch) : m); dirty = true; remaining = 15 }
        function save() { baseline = JSON.parse(JSON.stringify(monitors)); dirty = false }
        function discard() { monitors = JSON.parse(JSON.stringify(baseline)); dirty = false }
    }
    Window {
        id: window
        visible: true; width: 1000; height: 760
        color: Theme.background
        Rectangle { anchors.fill: parent; color: Theme.background }
        EdotsWindow { id: editor; anchors.fill: parent; displaysController: backend }
        TestCase {
            when: Config.loaded && window.visible
            function assert(ok, message) { if (!ok) throw new Error(message) }
            function capture(name) {
                window.contentItem.grabToImage(result => result.saveToFile(Quickshell.env("ISLA_TEST_OUTPUT") + "/" + name + ".png"))
                wait(200)
            }
            function test_displays() {
                try {
                    Config.update({appearance: {reduceMotion: true}})
                    editor.showSystem("displays"); wait(350)
                    const page = findChild(editor, "displaysPage")
                    assert(page.visible && backend.initialized, "page initialized in System")
                    assert(page.monitors.length === 2 && page.selectedName === "eDP-1", "list and initial selection")
                    const primaryButton = findChild(editor, "displayPrimary-DP-1")
                    assert(primaryButton.primaryDisplay && !primaryButton.enabled, "current primary checked and disabled")
                    assert(findChild(editor, "displayPrimaryMark-DP-1").visible, "primary canvas mark")
                    const makePrimary = findChild(editor, "displayPrimary-eDP-1")
                    makePrimary.forceActiveFocus(); keyClick(Qt.Key_Space); wait(30)
                    assert(backend.primary === "eDP-1" && !backend.dirty, "primary keyboard action without preview")
                    assert(makePrimary.primaryDisplay && !makePrimary.enabled && primaryButton.enabled, "primary controls follow state")
                    assert(findChild(editor, "displayPrimaryMark-eDP-1").visible && !findChild(editor, "displayPrimaryMark-DP-1").visible, "primary canvas mark follows state")
                    capture("displays-primary")
                    assert(page.frequencies[0].hz === 144 && page.frequencies[1].hz === 60, "rates grouped and sorted")
                    mouseClick(findChild(editor, "displaySelect-DP-1")); wait(30)
                    assert(page.selectedName === "DP-1", "list selection")
                    const arrangement = findChild(editor, "displayArrangement")
                    arrangement.selected("eDP-1"); wait(30)
                    assert(page.selectedName === "eDP-1", "canvas selection")
                    const rect = findChild(editor, "displayRect-eDP-1")
                    mousePress(rect, rect.width / 2, rect.height / 2)
                    mouseMove(rect, rect.width / 2 + 30, rect.height / 2 + 20, 60)
                    mouseMove(rect, rect.width / 2 + 40, rect.height / 2 + 30, 60)
                    mouseRelease(rect, rect.width / 2, rect.height / 2)
                    wait(30)
                    assert(backend.dirty, "pointer drag applies on release")
                    backend.discard(); wait(30)
                    const p = arrangement.snap("DP-1", 1910, 3)
                    assert(p.x === 1920 && p.y === 0, "edge snapping")
                    arrangement.moved("eDP-1", 0, 16); wait(30)
                    assert(backend.monitors[0].y === 16 && backend.dirty, "position applies on release")
                    assert(findChild(editor, "displaysConfirmation").visible, "confirmation banner")
                    capture("displays-pending")
                    mouseClick(findChild(editor, "displaysDiscard")); wait(30)
                    assert(!backend.dirty && backend.monitors[0].y === 0, "revert")
                    backend.update("eDP-1", {scale: 1.25}); wait(30)
                    mouseClick(findChild(editor, "displaysKeep")); wait(30)
                    assert(!backend.dirty && backend.baseline[0].scale === 1.25, "keep")
                    page.selectedName = "DP-1"; wait(30)
                    let mirrorField = findChild(editor, "displayField-mirror")
                    assert(mirrorField.field.type === "string" && mirrorField.options.join(",") === ",eDP-1", "mirror choices exclude self")
                    assert(mirrorField.field.optionLabels[0] === I18n.tr("Ninguna"), "mirror none translated")
                    findChild(mirrorField, "settingChoices").chosen("eDP-1"); wait(30)
                    assert(backend.monitors[1].mirror === "eDP-1" && backend.dirty, "mirror selector applies")
                    let mirrored = findChild(editor, "displayRect-DP-1")
                    let source = findChild(editor, "displayRect-eDP-1")
                    assert(mirrored.mirrored && mirrored.z > source.z && mirrored.x > source.x && mirrored.width === source.width, "mirror stacked over source geometry")
                    assert(mirrored.color.a < source.color.a, "mirror dimmed")
                    const mirrorX = backend.monitors[1].x
                    mirrored.forceActiveFocus(); keyClick(Qt.Key_Right); wait(30)
                    assert(backend.monitors[1].x === mirrorX, "mirror keyboard movement blocked")
                    mousePress(mirrored, mirrored.width / 2, mirrored.height / 2)
                    mouseMove(mirrored, mirrored.width / 2 + 40, mirrored.height / 2 + 30, 60)
                    mouseRelease(mirrored, mirrored.width / 2, mirrored.height / 2); wait(30)
                    assert(backend.monitors[1].x === mirrorX, "mirror pointer movement blocked")
                    capture("displays-mirror")
                    const scroll = findChild(editor, "displaysScroll")
                    mirrorField = findChild(editor, "displayField-mirror")
                    scroll.contentItem.contentY = mirrorField.y - 50; wait(100)
                    assert(scroll.contentItem.contentY > 0, "mirror selector scrolls into view")
                    capture("displays-mirror-selector")
                    scroll.contentItem.contentY = 0
                    mouseClick(findChild(editor, "displaysKeep")); wait(30)
                    assert(backend.baseline[1].mirror === "eDP-1", "mirror keep persists")
                    mirrorField = findChild(editor, "displayField-mirror")
                    findChild(mirrorField, "settingChoices").chosen(""); wait(30)
                    assert(!backend.monitors[1].mirror, "none removes mirror")
                    mouseClick(findChild(editor, "displaysDiscard")); wait(30)
                    assert(backend.monitors[1].mirror === "eDP-1", "mirror discard restores")
                    backend.monitors = backend.monitors.concat([
                        Object.assign({}, backend.monitors[1], {name: "HDMI-A-1", mirror: "DP-1"}),
                        Object.assign({}, backend.monitors[1], {name: "DP-2", disabled: true, mirror: ""})
                    ]); wait(30)
                    assert(page.mirrorTargets.join(",") === "eDP-1,HDMI-A-1", "mirror choices exclude disabled outputs")
                    assert(!findChild(editor, "displayPrimary-DP-2").enabled, "disabled output cannot be primary")
                    const chain = arrangement.mirrorPlacement(backend.monitors[2])
                    assert(chain.source.name === "eDP-1" && chain.depth === 2, "mirror chain resolves")
                    backend.update("eDP-1", {mirror: "HDMI-A-1"}); wait(30)
                    assert(arrangement.mirrorPlacement(backend.monitors[2]).depth === 0 && isFinite(arrangement.ratio), "cyclic input cannot loop canvas")
                    backend.discard(); wait(30)
                    backend.monitors = [backend.monitors[0]]; wait(30)
                    assert(!findChild(editor, "displayField-disabled").editorEnabled, "last active guarded")
                    assert(page.selectedName === "eDP-1", "hot removal selection")
                    window.width = 640; window.height = 560; wait(200)
                    capture("displays-narrow")
                    backend.available = false; backend.error = "hyprctl unavailable"; wait(30)
                    assert(!page.editable && findChild(editor, "displaysError").visible, "offline/error")
                    editor.searchQuery = "resolución"; wait(300)
                    assert(editor.displaysSearchMatch && findChild(editor, "displaysSearchResult").visible, "search integration")
                    Config.discard()
                    console.log("PASS: Displays QML list, selection, snapping, confirmation, revert, keep, last-active, hotplug, mirror selector, stacking, chains, persistence, offline and search")
                    finish.start()
                } catch (error) { console.error("FAIL:", error); host.exitCode = 1; finish.start() }
            }
        }
    }
    Timer { interval: 12000; running: true; onTriggered: { console.error("FAIL: regression timeout"); Qt.exit(2) } }
}
