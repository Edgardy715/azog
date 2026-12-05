pragma Singleton
import QtQuick
import Quickshell

// What the explorer surface opens with: the folder asked for by `ipc call azog files <path>`, or the
// last one shown when none is given. State lives in a plain object so reading it in a binding never
// re-triggers that binding; requests arrive as the `requestIssued` signal (also when the same path
// is asked twice).
Singleton {
    id: root
    property var _state: ({ requested: "", last: "" })
    signal requestIssued(string path)

    function request(path) { _state.requested = path; requestIssued(path) }
    function remember(path) { _state.last = path }
    // Starting folder for a surface being built; consumes a pending request.
    function take() {
        const p = _state.requested.length ? _state.requested : _state.last
        _state.requested = ""
        return p
    }
}
