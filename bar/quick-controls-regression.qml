import QtQuick
import QtTest
import Quickshell
import "components"
import "Singletons"

ShellRoot {
    id: test
    settings.watchFiles: false
    property var actions: []
    property bool panelActive: true

    Window {
        id: scene
        visible: true
        width: 560
        height: 620
        color: Theme.background

        QuickControlsView {
            id: view
            anchors.fill: parent
            s: 1.25
            contentReady: true
            showBrightness: test.panelActive
            brightnessPercent: 47.3
            brightnessLastWriteOk: false
            keepAwakeEnabled: false
            keepAwakeElapsedTime: "--:--"
            showNightLight: true
            activeProfile: "balanced"
            onRequestPage: (name) => test.actions.push(["page", name])
            onNightLightToggleRequested: test.actions.push(["nightLight"])
            onKeepAwakeToggleRequested: test.actions.push(["awake"])
            onBrightnessSetPercent: (percent) => test.actions.push(["brightness", percent])
            onBrightnessStepRequested: (amount) => test.actions.push(["step", amount])
            onProfileSelected: (profile) => test.actions.push(["profile", profile])
        }
        Timer { interval: 50; running: checks.finished; onTriggered: Qt.quit() }

        TestCase {
            id: checks
            name: "QuickControlsView"
            when: scene.visible
            property bool finished: false
            function action(kind) {
                for (let i = 0; i < test.actions.length; i++)
                    if (test.actions[i][0] === kind) return test.actions[i]
                return null
            }

            function test_mocked_controls() {
                wait(400)
                compare(findChild(view, "brightnessPercent").text, "47")
                verify(findChild(view, "brightnessWriteError").visible)
                compare(findChild(view, "powerProfileSummary").text, "Equilibrio · recomendado")

                const label = findChild(view, "brightnessLabel")
                compare(label.text, I18n.tr("Brillo"))
                view.brightnessScoped = true
                compare(label.text, I18n.tr("Pantalla integrada"))
                verify(label.visible)
                test.panelActive = false
                verify(!findChild(view, "brightnessSlider").visible)
                verify(!findChild(view, "brightnessSlider").enabled)
                verify(!label.visible)
                test.panelActive = true
                wait(400)
                view.brightnessScoped = false
                compare(label.text, I18n.tr("Brillo"))

                const slider = findChild(view, "brightnessSlider")
                slider.forceActiveFocus()
                keyClick(Qt.Key_Left)
                compare(action("step")[1], -5)

                mouseClick(slider, slider.width * 0.8, slider.height / 2)
                verify(action("brightness")[1] > 50 && action("brightness")[1] < 100)

                const toggle = findChild(view, "keepAwakeToggle")
                mouseClick(toggle, toggle.width / 2, toggle.height / 2)
                verify(action("awake") !== null)

                const nightLight = findChild(view, "nightLightToggle")
                const nightLightTile = findChild(view, "nightLightTile")
                verify(nightLight.visible)
                compare(nightLightTile.detail, I18n.tr("Desactivada"))
                mouseClick(nightLight, nightLight.width / 2, nightLight.height / 2)
                verify(action("nightLight") !== null)
                view.nightLightEnabled = true
                verify(nightLightTile.active)
                compare(nightLightTile.detail, I18n.tr("Activa · %1 K").arg(3800))
                view.nightLightSchedule = "21:00–07:00"
                compare(nightLightTile.detail, I18n.tr("Horario %1").arg("21:00–07:00"))
                view.showNightLight = false
                verify(!nightLight.visible)

                const performance = findChild(view, "profile-performance")
                mouseClick(performance, performance.width / 2, performance.height / 2)
                compare(action("profile")[1], "performance")

                const appearance = findChild(view, "appearanceAction")
                mouseClick(appearance, appearance.width / 2, appearance.height / 2)
                compare(action("page")[1], "appearance")

                const focus = findChild(view, "openFocus")
                verify(focus.mapToItem(view, 0, focus.height).y <= view.height)
                mouseClick(focus, focus.width / 2, focus.height / 2)
                compare(test.actions[test.actions.length - 1][1], "focus")
                focus.forceActiveFocus()
                keyClick(Qt.Key_Return)
                compare(test.actions[test.actions.length - 1][1], "focus")
                console.log("PASS: mocked quick controls render service state and emit brightness, keep-awake, night-light, profile and navigation actions; the activities tile is reachable")
                finished = true
            }
        }
    }
}
