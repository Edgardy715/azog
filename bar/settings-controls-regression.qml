import QtQuick
import QtTest
import Quickshell
import "Singletons"
import "settings"
import "kit"

ShellRoot {
    settings.watchFiles: false
    Window {
        id: window
        visible: true; width: 880; height: 720
        visibility: Window.FullScreen
        color: Theme.background
        Item {
            id: bounds
            x: 20; y: 20; width: 840; height: 680
            ModuleComposer { id: composer; x: 0; y: 0; width: 800; config: Config }
            SettingRow {
                id: switchRow; x: 0; y: 205; width: 600
                reducedMotion: Config.appearance.reduceMotion
                fieldKey: "time12h"; field: Config.schema.sections.appearance.time12h
                value: Config.appearance.time12h
                onChangeRequested: next => Config.update({appearance: {time12h: next}})
                onResetRequested: Config.update({appearance: {time12h: field.default}})
            }
            SettingRow {
                id: sliderRow; x: 0; y: 285; width: 600
                reducedMotion: Config.appearance.reduceMotion
                fieldKey: "fontScale"; field: Config.schema.sections.appearance.fontScale
                value: Config.appearance.fontScale
                onChangeRequested: next => Config.update({appearance: {fontScale: next}})
            }
            SettingRow {
                id: fontRow; x: 0; y: 435; width: 650
                popupBounds: bounds
                reducedMotion: Config.appearance.reduceMotion
                fieldKey: "fontFamily"; field: Config.schema.sections.appearance.fontFamily
                value: Config.appearance.fontFamily
                onChangeRequested: next => { Config.update({appearance: {fontFamily: next}}); draftText = undefined }
                onDraftChanged: text => draftText = text
                onAccepted: draftText = undefined
            }
            EdotsTextField { id: input; x: 0; y: 620; width: 400; placeholderText: "Nombre" }
            IslaComboBox {
                id: shortCombo
                x: 650; y: 350; width: 160
                popupBounds: bounds
                model: ["A", "B", "C"]
                editable: false
                visible: false
            }
        }
        Timer { interval: 100; running: checks.finished; onTriggered: Qt.quit() }
        TestCase {
            id: checks
            name: "EdotsControls"
            when: window.visible
            property bool finished: false
            function verify(ok, message) {
                if (!ok) {
                    const error = new Error(message || "assertion failed")
                    console.error("FAIL: Edots controls: " + error.message + "\n" + error.stack)
                    throw error
                }
            }
            function compare(actual, expected, message) { verify(actual === expected, (message || "value") + ": " + actual + " != " + expected) }
            function tryCompare(object, key, expected) {
                for (let i = 0; i < 100 && object[key] !== expected; i++) wait(20)
                compare(object[key], expected, key)
            }
            function typeText(text) { for (let i = 0; i < text.length; i++) keyClick(text.charAt(i)) }
            function findType(item, typeName) {
                if (String(item).startsWith(typeName + "_")) return item
                for (const child of item.children || []) { const found = findType(child, typeName); if (found) return found }
                return null
            }
            function findReset(item) {
                if (item.objectName === "settingReset" && typeof item.clicked === "function") return item
                for (const child of item.children || []) { const found = findReset(child); if (found) return found }
                return null
            }
            function test_native_controls() {
                tryCompare(Config, "loaded", true)
                wait(180)
                const parentButton = findChild(composer, "module-systemStatus")
                const appsButton = findChild(composer, "module-apps")
                mouseClick(parentButton, parentButton.width / 2, parentButton.height / 2)
                compare(Config.modules.systemStatus, false)
                verify(appsButton.enabled, "apps remains enabled when systemStatus is off")
                mouseClick(appsButton, appsButton.width / 2, appsButton.height / 2)
                compare(Config.modules.apps, true)
                compare(Config.modules.systemStatus, true)
                compare(parentButton.checked, true)
                mouseClick(appsButton, appsButton.width / 2, appsButton.height / 2)
                compare(Config.modules.apps, false)
                mouseClick(appsButton, appsButton.width / 2, appsButton.height / 2)
                compare(Config.modules.apps, true)
                const combo = findChild(fontRow, "fontPicker")
                verify(combo, "font picker exists")
                const original = Config.appearance.fontFamily
                mouseClick(combo, combo.width - 18, combo.height / 2)
                tryCompare(combo.popup, "visible", true)
                compare(Config.appearance.fontFamily, original)
                verify(combo.popup.height <= 280, "font popup height is bounded: " + combo.popup.height)
                const bottom = bounds.mapToItem(combo.popup.parent, 0, bounds.height).y
                verify(combo.popup.y + combo.popup.height <= bottom - 11,
                       "font popup bottom is within bounds: " + (combo.popup.y + combo.popup.height) + " <= " + (bottom - 11))
                const list = combo.popup.contentItem
                const selectedIndex = combo.model.indexOf("Inter")
                verify(selectedIndex >= 0, "font model contains Inter")
                list.positionViewAtIndex(selectedIndex, ListView.Center)
                wait(150)
                const option = list.itemAtIndex(selectedIndex)
                verify(option, "native option instantiated")
                mouseClick(option, option.width / 2, option.height / 2)
                tryCompare(combo.popup, "visible", false)
                tryCompare(Config.appearance, "fontFamily", "Inter")
                compare(combo.editText, "Inter")
                compare(fontRow.draftText, undefined)
                combo.forceActiveFocus()
                keyClick(Qt.Key_Down, Qt.AltModifier)
                tryCompare(combo.popup, "visible", true)
                keyClick(Qt.Key_Down)
                keyClick(Qt.Key_Return)
                tryCompare(combo.popup, "visible", false)
                verify(Config.appearance.fontFamily !== "Inter", "keyboard selection committed")
                const beforeEscape = Config.appearance.fontFamily
                keyClick(Qt.Key_Down, Qt.AltModifier)
                tryCompare(combo.popup, "visible", true)
                keyClick(Qt.Key_Down)
                keyClick(Qt.Key_Escape)
                tryCompare(combo.popup, "visible", false)
                compare(Config.appearance.fontFamily, beforeEscape, "Escape cancels highlighted option")
                combo.contentItem.forceActiveFocus()
                keyClick(Qt.Key_A, Qt.ControlModifier)
                typeText("Edots Custom Font")
                keyClick(Qt.Key_Return)
                wait(120)
                compare(Config.appearance.fontFamily, "Edots Custom Font")
                compare(combo.editText, "Edots Custom Font")
                keyClick(Qt.Key_A, Qt.ControlModifier)
                typeText("Edots Tab Font")
                keyClick(Qt.Key_Tab)
                wait(120)
                compare(Config.appearance.fontFamily, "Edots Tab Font", "Tab commits custom text")
                input.forceActiveFocus()
                typeText("isla")
                compare(input.text, "isla")
                keyClick(Qt.Key_A, Qt.ControlModifier)
                compare(input.selectedText, "isla")
                keyClick(Qt.Key_Backspace)
                compare(input.text, "")
                const toggle = findType(switchRow, "IslaSwitch")
                verify(toggle, "time12h switch exists")
                const beforeToggle = Config.appearance.time12h
                mouseClick(toggle, toggle.width / 2, toggle.height / 2)
                compare(Config.appearance.time12h, !beforeToggle)
                toggle.forceActiveFocus()
                keyClick(Qt.Key_Space)
                compare(Config.appearance.time12h, beforeToggle)
                Config.update({appearance: {time12h: !switchRow.field.default}})
                wait(50)
                const reset = findReset(switchRow)
                verify(reset, "modified row loads reset")
                reset.forceActiveFocus()
                keyClick(Qt.Key_Space)
                compare(Config.appearance.time12h, switchRow.field.default, "keyboard reset applied")
                wait(50)
                compare(findReset(switchRow), null, "default row releases reset")
                keyClick(Qt.Key_Tab)
                verify(window.activeFocusItem && window.activeFocusItem.visible && window.activeFocusItem.Accessible.name.length > 0,
                       "Tab remains usable after focused reset unloads")
                keyClick(Qt.Key_Tab, Qt.ShiftModifier)
                verify(window.activeFocusItem && window.activeFocusItem.visible && window.activeFocusItem.Accessible.name.length > 0,
                       "Shift+Tab remains usable after reset")
                const slider = findType(sliderRow, "IslaSlider")
                verify(slider, "font scale slider exists")
                mouseClick(slider, slider.width * 0.75, slider.height / 2)
                verify(Config.appearance.fontScale > 1, "pointer raises font scale: " + Config.appearance.fontScale)
                Config.update({appearance: {reduceMotion: true}})
                combo.popup.open()
                wait(100)
                compare(combo.popup.scale, 1)
                fontRow.visible = false
                tryCompare(combo.popup, "visible", false)
                shortCombo.visible = true
                shortCombo.currentIndex = 1
                shortCombo.popup.open()
                tryCompare(shortCombo.popup, "visible", true)
                const anchorCenter = shortCombo.mapToItem(shortCombo.popup.parent, 0, shortCombo.height / 2).y
                const selectedCenter = shortCombo.popup.y + shortCombo.popup.topPadding + shortCombo.optionHeight * 1.5
                verify(Math.abs(anchorCenter - selectedCenter) < 1, "short menu selection aligns with control")
                shortCombo.popup.close()
                verify(Config.update({appearance: {menuSelectionAnchor: false}}).ok, "menuSelectionAnchor update accepted")
                shortCombo.popup.open()
                tryCompare(shortCombo.popup, "visible", true)
                verify(Math.abs(shortCombo.popup.y + shortCombo.popup.topPadding + shortCombo.optionHeight * 1.5 - anchorCenter) > 10,
                    "disabled anchor uses bounded placement")
                shortCombo.popup.close()
                Config.discard()
                console.log("PASS: native combo pointer/keyboard/custom font, bounded popup, text editing, switch/slider and module restoration")
                finished = true
            }
        }
    }
}
