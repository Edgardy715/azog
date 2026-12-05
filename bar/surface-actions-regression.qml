import QtQuick
import QtTest
import Quickshell
import "components"
import "Singletons"

// Pointer routes use pure views: no session command, workspace dispatch or real player.
ShellRoot {
    settings.watchFiles: false
    Window {
        id: window
        visible: true; width: 900; height: 720
        color: Theme.background
        Item {
            width: 840; height: 640
            SessionView {
                id: session
                anchors.fill: parent
                open: visible
                property int calls: 0
                property int closes: 0
                property string last: ""
                onActionRequested: action => { calls++; last = action }
                onCloseRequested: closes++
            }
            OverviewView {
                id: overview
                anchors.fill: parent
                visible: false; open: visible
                property int last: 0
                onWorkspaceRequested: id => last = id
            }
            MediaView {
                id: media
                anchors.fill: parent
                visible: false; open: visible
                playerCount: 2
                playback: ({hasPlayer:true, isPlaying:false, title:"Pointer fixture", artist:"Test", album:"", albumDistinct:false,
                    canSeek:true, canShuffle:true, canRepeat:true, canPrevious:true, canNext:true, canToggle:true,
                    dragging:false, dragFraction:0, progress:0.25, displayPosition:30, remaining:90, length:120,
                    repeatOne:false, shuffleEnabled:false, repeatEnabled:false, displayTime:"0:30", remainingTime:"1:30"})
                property int calls: 0
                onPreviousRequested: calls++
                onNextRequested: calls++
                onTogglePlayingRequested: calls++
                onToggleShuffleRequested: calls++
                onCycleRepeatRequested: calls++
                onCyclePlayerRequested: calls++
            }
        }
        TestCase {
            when: window.visible && Config.loaded
            function find(item, predicate) {
                if (predicate(item)) return item
                for (const child of item.children || []) {
                    const found = find(child, predicate)
                    if (found) return found
                }
                return null
            }
            function click(item) {
                verify(item !== null, "control exists")
                verify(item.visible && item.enabled && item.width > 0 && item.height > 0, "control is actionable")
                mouseClick(item, item.width / 2, item.height / 2)
            }
            function label(root, text) {
                return find(root, item => item.visible && item.enabled &&
                    (item.accessibleName === I18n.tr(text) || (item.text === I18n.tr(text) && typeof item.clicked === "function")))
            }
            function test_pointer_routes() {
                try {
                    for (const reduced of [false, true]) {
                        Config.update("appearance.reduceMotion", reduced)
                        session.visible = true; overview.visible = false; media.visible = false
                        wait(700)
                        for (const index of [1,2,3]) {
                            const before = session.calls
                            const tile = find(session, item => item.objectName === "sessionAction" + index)
                            click(tile); wait(200)
                            compare(session.pending, index)
                            compare(session.calls, before)
                            click(label(session, "Cancelar")); wait(200)
                            compare(session.pending, -1); compare(session.calls, before)
                            click(tile); wait(200)
                            click(label(session, "Confirmar")); wait(200)
                            compare(session.calls, before + 1)
                            compare(session.last, session.choices[index].action)
                        }
                        click(find(session, item => item.objectName === "sessionAction4"))
                        compare(session.last, "suspend")
                        wait(200); click(label(session, "Bloquear")); compare(session.last, "lock")
                        const closes = session.closes
                        click(label(session, "Cerrar panel")); compare(session.closes, closes + 1)
                        session.visible = false; overview.visible = true; wait(700)
                        for (let id = 1; id <= 4; id++) {
                            click(label(overview, "Ir al escritorio %1".replace("%1", id)))
                            compare(overview.last, id)
                        }
                        click(label(overview, "Grupo siguiente")); compare(overview.groupBase, 5)
                        click(label(overview, "Grupo anterior")); compare(overview.groupBase, 1)
                        overview.visible = false; media.visible = true; wait(700)
                        for (const name of ["Reproductor anterior", "Siguiente reproductor", "Aleatorio", "Anterior", "Reproducir", "Siguiente", "Repetir"]) {
                            const before = media.calls
                            click(label(media, name)); compare(media.calls, before + 1)
                        }
                    }
                    console.log("PASS: pointer routes for session confirmation/cancel/lock/suspend/close, overview tiles/groups and seven media controls in both motion modes")
                    Qt.quit()
                } catch (error) {
                    console.error("FAIL: surface pointer routes", error.message)
                    Qt.exit(1)
                }
            }
        }
    }
    Timer { interval: 40000; running: true; onTriggered: { console.error("FAIL: pointer watchdog"); Qt.exit(1) } }
}
