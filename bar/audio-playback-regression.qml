import QtQuick
import QtTest
import Quickshell
import "components"
import "components/audio"

ShellRoot {
    id: test
    settings.watchFiles: false
    property var actions: []
    MixerAdapter { active: false; visible: false }
    QtObject {
        id: player
        property string identity: "Firefox"
        property string desktopEntry: "firefox"
        property string dbusName: "org.mpris.MediaPlayer2.firefox.instance_test"
        property string trackTitle: "Song"
        property bool isPlaying: true
        property bool canControl: true
        property bool canTogglePlaying: true
        property int calls: 0
        function togglePlaying() { calls++; isPlaying = !isPlaying }
    }
    QtObject {
        id: other
        property string identity: "Spotify"
        property string desktopEntry: "spotify"
        property string dbusName: "org.mpris.MediaPlayer2.spotify"
        property string trackTitle: "Other song"
        property bool isPlaying: true
        property bool canControl: true
        property bool canTogglePlaying: true
        property int calls: 0
        function togglePlaying() { calls++; isPlaying = !isPlaying }
    }
    AudioPlayback {
        id: sessions
        streams: [{id:"21", appName:"Firefox", mediaName:"Song", channels:[]}]
        players: [player, other]
    }
    Window {
        id: window
        visible: true
        width: 700; height: 300
        AudioEndpoint {
            id: endpoint
            width: parent.width
            kind: "playback"
            endpoint: sessions.rows[0]
            onRequested: (action, args) => {
                test.actions.push(action)
                if (action === "togglePlayback") sessions.toggle(args.id)
            }
        }
        TestCase {
            name: "AudioPlayback"
            when: window.visible
            function check(condition, message) {
                if (!condition) {
                    console.error("FAIL: audio playback", message)
                    Qt.exit(1)
                    throw new Error(message)
                }
            }
            function find(item, name) {
                if (item.objectName === name) return item
                for (const child of item.children || []) {
                    const result = find(child, name)
                    if (result) return result
                }
                return null
            }
            function test_pause_resume() {
                const button = find(endpoint, "stop-playback-21")
                check(button !== null, "playback button exists")
                mouseClick(button)
                check(test.actions[0] === "togglePlayback", "playback must pause without killing its stream")
                check(player.isPlaying === false, "player is paused")
                check(button.symbol === "play_arrow", "resume icon")
                sessions.streams = []
                wait(20)
                check(endpoint.endpoint.mediaOnly, "paused app without a Pulse stream remains available")
                const resume = find(endpoint, "stop-playback-mpris:" + player.dbusName)
                check(resume !== null && resume.enabled, "resume remains available after stream disappears")
                check(!find(endpoint, "mute-playback-mpris:" + player.dbusName).visible, "no mute for nonexistent stream")
                mouseClick(resume)
                check(player.isPlaying === true, "player resumes")
                check(player.calls === 2, "same player receives both actions")
                check(resume.symbol === "pause", "pause icon")
                check(other.calls === 0, "unrelated player stays playing")
                check(!sessions.toggle("stale-id"), "stale row cannot control another player")
                player.canTogglePlaying = false
                check(!sessions.toggle(endpoint.endpoint.id), "unsupported action rejected")
                wait(20)
                check(!resume.enabled, "capability changes disable control")
                sessions.streams = [{id:"22", appName:"Discord", channels:[]}]
                wait(20)
                check(!find(endpoint, "stop-playback-22").enabled, "non-MPRIS app cannot be disconnected by pause")
                check(find(endpoint, "mute-playback-22").visible, "non-MPRIS app retains reversible mute")
                other.identity = player.identity
                other.desktopEntry = player.desktopEntry
                sessions.streams = [{id:"23", appName:"Firefox", channels:[]}]
                wait(20)
                check(sessions.rows[0].player === null, "ambiguous app does not select an arbitrary player")
                sessions.streams = [{id:"23", appName:"Firefox", mediaName:"Song", channels:[]}]
                wait(20)
                check(sessions.rows[0].player === player, "track disambiguates browser sessions")
                console.log("PASS: selected playback pauses/resumes, missing streams remain resumable, unrelated and unsupported players are protected")
                Qt.quit()
            }
        }
    }
}
