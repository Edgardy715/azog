pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "Spectrum.js" as Spectrum
import "../components"

/** Real audio spectrum. Cava emits explicit ASCII frames, consumed on demand. */
Singleton {
    id: root

    /** turns the cava process on/off (requested by MediaSurface). */
    property bool wanted: false

    // One surface per monitor can request CAVA. A plain boolean would make
    // closing one surface shut off another's stream, so we count consumers.
    property var consumers: ({})

    function setConsumer(id, active) {
        var next = Object.assign({}, root.consumers)
        if (active) next[id] = true
        else delete next[id]
        root.consumers = next
        root.wanted = Object.keys(next).length > 0
    }

    /** cava is installed; `hasFrame` tells whether the stream delivers data. */
    property bool available: false

    /** number of bars (= cava `bars`). */
    readonly property int bars: 24

    /** flat 0..1 array, normalized + envelope. Read by the surface. */
    property var values: (function () {
        var a = []
        for (var i = 0; i < root.bars; i++) a.push(0)
        return a
    })()

    readonly property string playerIdentity: Players.active ? Players.active.identity : ""
    readonly property string playerDesktop: Players.active ? Players.active.desktopEntry : ""
    readonly property string playerBus: Players.active ? Players.active.dbusName : ""
    readonly property string playerKey: playerIdentity + "|" + playerDesktop + "|" + playerBus
    onPlayerKeyChanged: sourceRestart.restart()
    Timer { id: sourceRestart; interval: 150 }

    /** low band (bars 0-3 of 24, RMS) of the last frame; 0 without data. */
    property real bass: 0

    function reset() {
        root.bass = 0
        root.hasFrame = false
        root.envelopeActive = false
        root.targets = []
        root.values = Array(root.bars).fill(0)
    }

    property bool hasFrame: false
    property bool envelopeActive: false

    // ---- probe: is cava installed? ----
    // At singleton load AND lazily: if something requests the viz (wanted=true)
    // but the initial probe said "no cava" (e.g. it was installed after boot),
    // re-probe. That way installing cava mid-session gets picked up on its own, no reload.
    Process {
        id: probe
        command: ["sh", "-c", "command -v cava >/dev/null 2>&1 && command -v parec >/dev/null 2>&1"]
        Component.onCompleted: probe.running = true
        onExited: (code) => root.available = (code === 0)
    }
    onWantedChanged: if (root.wanted && !root.available) probe.running = true

    // Capture only the selected player's stream. Unresolved identity stays silent.
    Process {
        id: stream
        running: root.wanted && root.available && !sourceRestart.running
        command: ["sh", decodeURIComponent(Qt.resolvedUrl("../services/cava-stream.sh").toString().replace(/^file:\/\//, "")),
                  Quickshell.processId.toString(),
                  "--identity", root.playerIdentity, "--desktop", root.playerDesktop, "--bus", root.playerBus]
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: (line) => root.parseFrame(line)
        }
        onStarted: root.reset()
        onExited: root.reset()
    }

    // Audio frames set targets; one clock owns the envelope, independent of refresh rate.
    property var targets: []
    property double lastFrameAt: 0

    function parseFrame(line) {
        var frame = Spectrum.parse(line, root.bars)
        if (!frame) return
        root.targets = frame
        root.bass = Spectrum.band(frame, 0, 6)
        root.lastFrameAt = Date.now()
        root.hasFrame = true
        if (frame.some(value => value > 0) || root.values.some(value => value > 0))
            root.envelopeActive = true
    }

    AmbientSubscription {
        running: root.wanted && root.hasFrame && root.envelopeActive && !Flags.reduceMotion
        onTriggered: dt => {
            var fresh = Date.now() - root.lastFrameAt < 250
            if (!fresh && root.bass !== 0) root.bass = 0
            root.values = Spectrum.advance(root.values, fresh ? root.targets : [], dt)
            if (root.values.every(value => value === 0)) root.envelopeActive = false
        }
    }

    /** turns everything off (called implicitly when QS closes; useful for hot-reload). */
    function stop() { root.wanted = false }
}
