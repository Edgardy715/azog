import QtQuick
import QtTest
import Quickshell
import "Singletons"
import "settings"

// Settings backup: importing creates a draft (without writing the file), discarding it
// reverts it and invalid files change nothing. Uses a temporary AZOG_CONFIG.
ShellRoot {
    settings.watchFiles: false
    Window {
        id: window
        visible: true; width: 600; height: 300
        SettingsBackupCard { id: card; anchors.fill: parent }
        Timer { interval: 100; running: checks.finished; onTriggered: Qt.quit() }

        TestCase {
            id: checks
            name: "SettingsBackup"
            when: Config.loaded && window.visible
            property bool finished: false

            function backup(settings) { return JSON.stringify({ azogSettings: 1, exportedAt: "x", settings: settings }) }

            function test_import() {
                const before = Config.snapshot().effective.appearance.uiScale
                const next = before === 1.2 ? 1.1 : 1.2
                card.importBackup(backup({ appearance: { uiScale: next }, profile: { name: "no" } }))
                verify(Config.dirty)
                compare(Config.snapshot().effective.appearance.uiScale, next)
                verify(card.message.length > 0)
                Config.discard()
                verify(!Config.dirty)
                compare(Config.snapshot().effective.appearance.uiScale, before)

                card.importBackup("{ roto")
                verify(!Config.dirty)
                card.importBackup(JSON.stringify({ azogSettings: 2, settings: {} }))
                verify(!Config.dirty)
                card.importBackup(backup({ appearance: { uiScale: 99 } }))
                verify(!Config.dirty)

                card.editsPending = true
                card.importBackup(backup({ appearance: { uiScale: next } }))
                verify(!Config.dirty)
                card.editsPending = false
                finished = true
                console.log("PASS: settings backup import creates a draft and rejects invalid files")
            }
        }
    }
}
