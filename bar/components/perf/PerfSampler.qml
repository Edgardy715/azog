import QtQuick
import Quickshell.Io

// Single telemetry source of the Performance Center. Owns the sampler helper (alive only while
// `active`), paces requests (one in flight at most, so a slow sample delays, never queues), keeps
// bounded histories and mirrors the process rows into `processes` in place, so selection, delegates
// and scroll survive each refresh. Pages only read from here.
Item {
    id: root
    visible: false

    property bool active: false
    property bool paused: false
    property bool wantProcesses: true
    property bool summaryOnly: false
    property bool wantGpu: true
    property int interval: 1000
    property string sortKey: "cpu"
    property bool sortDesc: true
    property string query: ""
    property string scope: "mine"           // mine | all | kernel
    readonly property int historyLength: 60
    property string pythonPath: "python3"
    property string helperPath: decodeURIComponent(Qt.resolvedUrl("../../services/perf_sampler.py").toString().replace(/^file:\/\//, ""))
    // Rust build of the same helper; used when present and executable, else the Python one runs.
    property string helperBinary: decodeURIComponent(Qt.resolvedUrl("../../services/perf-sampler/target/release/azog-perf-sampler").toString().replace(/^file:\/\//, ""))

    property var latest: null
    // Keep the last topology available while switching to a detail page.
    property var shellDetails: null
    property var processSelection: null
    property bool ready: latest !== null
    property string error: ""
    readonly property bool stale: inFlight && Date.now() - _sentAt > Math.max(3000, interval * 3) && _staleTick >= 0
    property bool inFlight: false
    property real lastLatencyMs: -1          // request -> answer, measured here (includes IPC)
    property int samples: 0

    // Histories (oldest first). null = no reading for that sample (drawn as a gap, never as 0).
    property var cpuHistory: []
    property var memHistory: []
    property var rxHistory: []
    property var txHistory: []
    property var readHistory: []
    property var writeHistory: []
    property var gpuHistory: []
    property var shellCpuHistory: []
    property var shellMemHistory: []
    property var selectedCpuHistory: []
    property var selectedMemHistory: []
    property string selectedKey: ""
    onSelectedKeyChanged: { selectedCpuHistory = []; selectedMemHistory = [] }

    readonly property ListModel processes: ListModel {}
    property var _keys: []
    property double _sentAt: 0
    property int _staleTick: 0
    property int _seq: 0
    property int _restarts: 0
    property bool _pending: false           // a refresh asked for while a sample was in flight

    signal inspected(var info)
    signal signalled(var result)

    // A refresh during a sample is sent as soon as that answer lands (the timer never queues).
    function refresh() { if (!active) return; if (inFlight) _pending = true; else _send() }
    function inspect(key) { _write({ op: "inspect", key: key }) }
    function sendSignal(key, sig) { _write({ op: "signal", key: key, sig: sig }) }

    function _write(obj) {
        if (!proc.running) return false
        proc.write(JSON.stringify(obj) + "\n")
        return true
    }
    function _send() {
        if (inFlight || !proc.running) return
        const ok = _write({ op: "sample", seq: ++_seq, procs: wantProcesses, summaryOnly: summaryOnly, gpu: wantGpu,
                            sort: sortKey, desc: sortDesc, query: query, scope: scope, selected: selectedKey })
        if (ok) { inFlight = true; _sentAt = Date.now() }
    }
    function _push(list, value) {
        const next = list.length >= historyLength ? list.slice(list.length - historyLength + 1) : list.slice()
        next.push(value === undefined ? null : value)
        return next
    }

    function _onLine(line) {
        let msg
        try { msg = JSON.parse(line) } catch (e) { _fail("bad sampler output"); return }
        if (!msg || typeof msg !== "object") { _fail("bad sampler response"); return }
        if (msg.op === "sample") {
            if (!_metrics(msg.cpu, ["total"]) || !_metrics(msg.net, ["rx", "tx"])
                    || !_metrics(msg.disk, ["read", "write"])
                    || (msg.mem != null && !_metrics(msg.mem, ["used", "total"]))
                    || (msg.procs !== undefined && (!Array.isArray(msg.procs)
                        || !msg.procs.every(r => _object(r) && typeof r.key === "string")))
                    || (msg.gpus !== undefined && (!Array.isArray(msg.gpus) || !msg.gpus.every(_object)))) {
                _fail("incomplete sampler response")
                return
            }
            _applySample(msg)
        }
        else if (msg.op === "inspect") inspected(msg)
        else if (msg.op === "signal") signalled(msg)
        else if (msg.op === "error") { error = msg.error || "sampler error"; inFlight = false }
        else _fail("unknown sampler response")
    }

    function _object(value) { return value !== null && typeof value === "object" && !Array.isArray(value) }
    function _metrics(value, keys) {
        return _object(value) && keys.every(k => value[k] === null
            || (typeof value[k] === "number" && Number.isFinite(value[k])))
    }

    function _fail(reason) {
        error = reason
        inFlight = false
        _pending = false
        // onExited owns the bounded restart; never start a second helper alongside this one.
        proc.running = false
    }

    function _applySample(s) {
        inFlight = false
        lastLatencyMs = Date.now() - _sentAt
        error = ""
        samples++
        _restarts = 0
        cpuHistory = _push(cpuHistory, s.cpu.total)
        memHistory = _push(memHistory, s.mem && s.mem.total > 0 && s.mem.used !== null ? 100 * s.mem.used / s.mem.total : null)
        rxHistory = _push(rxHistory, s.net.rx)
        txHistory = _push(txHistory, s.net.tx)
        readHistory = _push(readHistory, s.disk.read)
        writeHistory = _push(writeHistory, s.disk.write)
        const g = (s.gpus || []).find(x => x.util !== null && x.util !== undefined)
        gpuHistory = _push(gpuHistory, g ? g.util : null)
        shellCpuHistory = _push(shellCpuHistory, s.shell && s.shell.alive ? s.shell.cpu : null)
        shellMemHistory = _push(shellMemHistory, s.shell && s.shell.alive ? (s.shell.pss || s.shell.mem) : null)
        if (s.procs) _sync(s.procs)
        if (selectedKey.length && s.procs) {
            const i = _keys.indexOf(selectedKey)
            const own = _selectedIn(s)
            const row = own !== undefined ? own : i >= 0 ? s.procs[i] : null
            selectedCpuHistory = _push(selectedCpuHistory, row ? row.cpu : null)
            selectedMemHistory = _push(selectedMemHistory, row ? row.mem : null)
        }
        if (s.counts !== null) shellDetails = s.shell
        if (s.procs) processSelection = { selectedKey: s.selectedKey, selected: s.selected }
        latest = s
        if (_pending) { _pending = false; Qt.callLater(refresh) }
    }
    // The selection's own row, also when the filter, scope or row cap hides it from `procs`:
    // undefined = unknown (no answer for this key), null = the process is gone.
    function _selectedIn(s) {
        if (!s || !selectedKey.length || s.selectedKey !== selectedKey) return undefined
        return s.selected || null
    }

    // In-place mirror: rows that keep their position are updated, moved rows are moved, so the
    // ListView keeps delegates, current item and contentY. `_keys` mirrors the model order.
    function _row(r) {
        return { key: r.key, pid: r.pid, ppid: r.ppid, name: r.name, cmd: r.cmd, user: r.user, mine: r.mine,
                 kthread: r.kthread, pstate: r.state, cpu: r.cpu === null ? -1 : r.cpu, mem: r.mem,
                 threads: r.threads, started: r.started }
    }
    function _sync(rows) {
        const keys = _keys
        for (let i = 0; i < rows.length; i++) {
            const r = rows[i]
            if (i < keys.length && keys[i] === r.key) { processes.set(i, _row(r)); continue }
            const j = keys.indexOf(r.key, i + 1)
            if (j >= 0) {
                processes.move(j, i, 1)
                keys.splice(i, 0, keys.splice(j, 1)[0])
                processes.set(i, _row(r))
            } else {
                processes.insert(i, _row(r))
                keys.splice(i, 0, r.key)
            }
        }
        if (keys.length > rows.length) {
            processes.remove(rows.length, keys.length - rows.length)
            keys.length = rows.length
        }
    }

    // The helper lives exactly as long as `active` (imperative, so a restart cannot outlive it).
    // The data is kept: `active` drops as the close morph starts, and the fading content must
    // still show the last sample, not empty states. The surface unloads (and frees it) after.
    onActiveChanged: { proc.running = active; if (!active) { restartTimer.stop(); _pending = false } }
    Component.onCompleted: proc.running = active
    // Sorting/filter changes answer on the next sample without waiting a full interval.
    onSortKeyChanged: Qt.callLater(refresh)
    onSortDescChanged: Qt.callLater(refresh)
    onQueryChanged: Qt.callLater(refresh)
    onScopeChanged: Qt.callLater(refresh)
    onWantProcessesChanged: if (wantProcesses) Qt.callLater(refresh)
    onSummaryOnlyChanged: if (!summaryOnly) Qt.callLater(refresh)

    Process {
        id: proc
        stdinEnabled: true
        command: ["sh", "-c", 'if [ -x "$1" ]; then exec "$1"; fi; exec "$2" "$3"', "sh", root.helperBinary, root.pythonPath, root.helperPath]
        onStarted: root._send()
        stdout: SplitParser { splitMarker: "\n"; onRead: line => root._onLine(line) }
        stderr: SplitParser { onRead: line => { if (line.length) console.warn("perf sampler:", line) } }
        onExited: (code) => {
            root.inFlight = false
            if (!root.active) return
            if (!root.error.length) root.error = "sampler exited (" + code + ")"
            if (root._restarts < 3) { root._restarts++; restartTimer.restart() }
        }
    }
    Timer {
        interval: 250
        repeat: true
        running: root.active && root.inFlight
        onTriggered: if (Date.now() - root._sentAt > Math.max(3000, root.interval * 3)) root._fail("sampler timed out")
    }
    Timer {
        id: restartTimer
        interval: 1500
        onTriggered: if (root.active && !proc.running) proc.running = true
    }
    Timer {
        interval: root.interval
        repeat: true
        running: root.active && !root.paused && proc.running
        onTriggered: { root._staleTick++; root._send() }
    }
}
