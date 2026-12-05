import QtQuick
import "../Singletons"

Item {
    id: root
    property real s: 1
    property bool active: false
    readonly property bool popupOpen: view.popupOpen
    // The privacy dot opens Sound on the input page.
    onActiveChanged: if (active && DeviceMoments.consumeIntent("mixer") === "input") view.page = 1
    Component.onCompleted: if (active && DeviceMoments.consumeIntent("mixer") === "input") view.page = 1
    AudioController {
        id: audio
        active: root.active
        meterSources: view.meterSources
    }
    AudioPlayback {
        id: playbackControl
        streams: audio.playback
        players: Players.list
    }
    MixerView {
        id: view
        anchors.fill: parent
        s: root.s
        active: root.active
        ready: audio.ready
        busy: audio.busy
        error: audio.error
        outputs: audio.outputs
        inputs: audio.inputs
        playback: playbackControl.rows
        recording: audio.recording
        cards: audio.cards
        defaultOutput: audio.defaultOutput
        defaultInput: audio.defaultInput
        levels: audio.levels
        onRequested: (action, args) => {
            if (action === "togglePlayback") {
                audio.error = playbackControl.toggle(args.id) ? "" : I18n.tr("Pausa no disponible")
            } else audio.request(action, args)
        }
        onRefreshRequested: audio.refresh()
    }
}
