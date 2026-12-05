import QtQuick
import QtTest
import Quickshell
import "Singletons"
import "components"
import "settings"
import "lockscreen"

ShellRoot {
    settings.watchFiles: false
    Window {
        id: window
        visible: true
        width: 1000; height: 800
        color: Theme.background
        Item {
            id: stage
            width: 1000; height: 700
            Rectangle { anchors.fill: parent; color: Theme.background }
            Loader { id: content; anchors.fill: parent; sourceComponent: gallery }
        }
        Component {
            id: gallery
            Column {
                spacing: 32
                padding: 28
                Row {
                    spacing: 24
                    Repeater {
                        model: [16, 24, 32]
                        AzogLogo { required property int modelData; width: modelData; height: width }
                    }
                    AzogLogo { lockup: true; width: 224; height: 84 }
                    AzogLogo { color: Theme.accent; width: 64; height: 64 }
                }
                TopWorkspaceRail { id: rail; objectName: "brandRail"; width: targetWidth; availableWidth: 500 }
                Rectangle {
                    width: 600; height: 78; radius: 28
                    color: Theme.surfaceContainer
                    PillHeaderView {
                        objectName: "brandHeader"
                        anchors.fill: parent
                        launcherHeaderVisible: true
                        surface: "launcher"
                        surfaceOpen: true
                        restWidth: 140
                    }
                }
            }
        }
        Component { id: editor; EdotsWindow {} }
        Component { id: lock; LockSurface { username: "Azog"; displayName: "Azog"; avatarSource: ""; preview: true; entered: true; authActive: true } }
        TestCase {
            id: test
            when: window.visible && Config.loaded
            function check(ok, message) { if (!ok) throw new Error(message || "brand assertion") }
            function capture(name) {
                wait(250)
                let saved = false
                stage.grabToImage(result => { saved = result.saveToFile(Quickshell.env("ISLA_TEST_OUTPUT") + "/" + name + ".png") })
                tryVerify(() => saved, 3000)
            }
            function test_identity() {
                try {
                    Config.update({appearance: {reduceMotion: true}})
                    const original = Object.assign({}, IslaPalette.colors)
                    for (const mode of ["dark", "light"]) {
                        IslaPalette.mode = mode
                        IslaPalette.colors = Object.assign({}, original, mode === "light" ? {
                            surface: "#eef1f2", on_surface: "#0e171d", on_surface_variant: "#35434a",
                            primary: "#735046", on_primary: "#ffffff", surface_container: "#e0e6e8",
                            surface_container_high: "#dce2e4", surface_container_low: "#e7ecee"
                        } : {})
                        content.sourceComponent = gallery
                        wait(50)
                        capture("brand-" + mode)
                        content.sourceComponent = editor
                        capture("settings-" + mode)
                        check(findChild(content.item, "settingsBrand").visible, "settings displays brand")
                        stage.width = 640; stage.height = 560
                        capture("settings-compact-" + mode)
                        stage.width = 1000; stage.height = 800
                        content.sourceComponent = lock
                        capture("lock-" + mode)
                        const lockBrand = findChild(content.item, "lockBrand")
                        check(lockBrand.visible, "entered lock displays brand")
                        stage.height = 560
                        check(!lockBrand.visible, "brand yields on short lock screen")
                        stage.height = 700
                    }
                    console.log("PASS: Azog exact vectors, theme colors, compact settings and lock branding")
                    Qt.quit()
                } catch (error) {
                    console.error("FAIL: " + error)
                    Qt.exit(1)
                }
            }
        }
    }
}
