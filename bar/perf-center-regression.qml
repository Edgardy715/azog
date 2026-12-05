import QtQuick
import QtTest
import Quickshell
import Quickshell.Io
import "components/perf"
import "surfaces"
import "Singletons"

// Performance Center regression (offscreen, run with tests/perf-center-qml.py).
// Synthetic samples check the model mirror, bounded histories, null gaps, selection persistence
// and the data-derived risk rules. The live part signals only a disposable `sleep` started here.
ShellRoot {
    id: suite
    settings.watchFiles: false
    property int exitCode: 0
    Timer { id: finish; interval: 100; onTriggered: Qt.exit(suite.exitCode) }

    function row(key, extra) {
        const r = { key: key, pid: parseInt(key.slice(1)) || 100, ppid: 1, name: "n" + key, cmd: "cmd " + key, user: "me",
                    mine: true, kthread: false, state: "S", cpu: 0, mem: 1024, threads: 1, started: 0 }
        for (const k in extra || {}) r[k] = extra[k]
        return r
    }
    function sample(procs, extra) {
        const s = { op: "sample", cpu: { total: 10, cores: [] }, mem: { used: 1, total: 4 }, net: { rx: 1, tx: 2 },
                    disk: { read: 0, write: 0 }, gpus: [],
                    shell: { alive: true, key: "S", cpu: 1, mem: 10, pss: 5, ancestors: ["P"],
                             helpers: [{ key: "H", cmd: "python3 /x/perf_sampler.py" }, { key: "J", cmd: "foo" }] },
                    procs: procs }
        for (const k in extra || {}) s[k] = extra[k]
        return s
    }
    function keysOf(model) { const out = []; for (let i = 0; i < model.count; i++) out.push(model.get(i).key); return out }
    function walk(item, pred, out) {
        if (!item) return out
        if (pred(item)) out.push(item)
        for (let i = 0; i < item.children.length; i++) walk(item.children[i], pred, out)
        return out
    }
    function find(item, name) {
        if (!item) return null
        if (item.objectName === name) return item
        for (let i = 0; i < item.children.length; i++) { const f = find(item.children[i], name); if (f) return f }
        return null
    }

    PerfSampler { id: synth; active: false }
    PerfSampler { id: synth2; active: false }
    PerfSampler { id: live; active: true; interval: 1000; scope: "mine"; query: "3171"; wantGpu: false }
    Process { id: victim; command: ["sleep", "3171"]; running: true }

    Window {
        visible: true
        width: 1000; height: 700
        PerfProcessesPage { id: page; sampler: synth; shown: true; width: 1000; height: 700 }
        PerfOverviewPage { id: overview; sampler: synth2; shown: false; width: 1000; height: 700 }
        PerfShellPage { id: shellPage; sampler: synth2; shown: false; width: 1000; height: 700 }
        PerfProcessesPage { id: livePage; sampler: live; shown: false; width: 1000; height: 700 }
        Loader { id: surfaceLoader; active: false; width: 1000; height: 700
                 sourceComponent: PerfSurface { open: true } }

        TestCase {
            name: "PerfCenter"
            when: true

            SignalSpy { id: inserted; target: synth.processes; signalName: "rowsInserted" }
            SignalSpy { id: signalled; target: live; signalName: "signalled" }

            function test_1_model_and_histories() {
                try {
                    synth._applySample(suite.sample([suite.row("A"), suite.row("B"), suite.row("C")]))
                    compare(suite.keysOf(synth.processes), ["A", "B", "C"])
                    const before = inserted.count
                    synth._applySample(suite.sample([suite.row("C"), suite.row("A"), suite.row("B")]))
                    compare(suite.keysOf(synth.processes), ["C", "A", "B"])
                    compare(inserted.count, before, "a re-sort moves rows instead of re-inserting them")
                    synth._applySample(suite.sample([suite.row("D"), suite.row("C"), suite.row("A")]))
                    compare(suite.keysOf(synth.processes), ["D", "C", "A"])
                    compare(synth._keys, ["D", "C", "A"])
                    compare(synth.processes.get(0).cpu, 0)
                    synth._applySample(suite.sample([suite.row("D", { cpu: null })]))
                    compare(synth.processes.get(0).cpu, -1, "unknown CPU is -1 (shown as —), never 0")
                    for (let i = 0; i < 70; i++) synth._applySample(suite.sample([suite.row("D")]))
                    compare(synth.cpuHistory.length, synth.historyLength)
                    synth._applySample(suite.sample([suite.row("D")], { mem: null, cpu: { total: null } }))
                    compare(synth.memHistory[synth.memHistory.length - 1], null, "missing memory is a gap")
                    compare(synth.cpuHistory[synth.cpuHistory.length - 1], null, "missing CPU is a gap")
                    compare(synth.cpuHistory.length, synth.historyLength)
                    console.log("PASS: in-place model mirror (moves, no re-insert), -1 for unknown CPU, 60-sample bound, null gaps")
                } catch (error) { console.error("FAIL: model", error, error.stack); suite.exitCode = 1 }
            }

            function test_2_selection_and_risk() {
                try {
                    const list = suite.find(page, "processList")
                    verify(list)
                    synth._applySample(suite.sample([suite.row("A"), suite.row("B", { cpu: 3 }), suite.row("C")]))
                    page.select("B")
                    compare(synth.selectedKey, "B")
                    compare(list.currentIndex, 1)
                    synth._applySample(suite.sample([suite.row("B", { cpu: 9 }), suite.row("C"), suite.row("A")]))
                    compare(list.currentIndex, 0, "selection follows the key after a re-sort")
                    compare(page.selectedRow.key, "B")
                    compare(synth.selectedCpuHistory[synth.selectedCpuHistory.length - 1], 9)
                    synth._applySample(suite.sample([suite.row("C"), suite.row("A")]))
                    verify(page.selectionGone)
                    compare(page.selectedRow.key, "B", "last known row is kept for the inspector")
                    compare(synth.selectedCpuHistory[synth.selectedCpuHistory.length - 1], null)
                    page.askSignal("TERM")
                    compare(page.confirmSig, "", "no signal for a process that is gone")

                    const R = (extra, key) => page.risk(suite.row(key || "Z", extra))
                    compare(R({}, "S").level, "shell")
                    compare(R({}, "P").level, "session")
                    compare(R({}, "H").level, "helper")
                    verify(R({}, "H").text.indexOf("muestreador") >= 0)
                    compare(R({}, "J").level, "helper")
                    verify(R({ mine: false, user: "root" }).blocked)
                    verify(R({ kthread: true, mine: false }).blocked)
                    compare(R({}).level, "")
                    verify(!R({}, "S").blocked, "Azog itself is warned about, not blocked")

                    synth._applySample(suite.sample([suite.row("S"), suite.row("X", { mine: false, user: "root" })]))
                    page.select("X")
                    page.askSignal("TERM")
                    compare(page.confirmSig, "", "other users' processes cannot be signalled (no escalation)")
                    page.select("S")
                    page.askSignal("KILL")
                    compare(page.confirmSig, "KILL")
                    verify(page.selectedRisk.text.length > 0)
                    page.cancelConfirm()
                    compare(page.confirmSig, "")
                    console.log("PASS: selection by key survives re-sort/removal; risk derived from tree; blocked users/kthreads; cancel")
                } catch (error) { console.error("FAIL: selection", error, error.stack); suite.exitCode = 1 }
            }

            // Audit fixes: each case failed before its fix (selection jump, false "Terminado", empty
            // flash, sheet text flip, teleporting row, rebuilt rows, emptied panel on close).
            function test_2a_audit_fixes() {
                try {
                    const list = suite.find(page, "processList")
                    const rows = []
                    for (let i = 0; i < 30; i++) rows.push(suite.row("K" + i))

                    // A first sample without processes must not claim the view is empty.
                    synth._applySample(suite.sample([]))
                    synth.processes.clear(); synth._keys = []
                    const emptyText = () => suite.walk(page, x => x.text === I18n.tr("No hay procesos en esta vista") && x.visible, []).length
                    const noProcs = suite.sample([]); delete noProcs.procs
                    synth._applySample(noProcs)
                    wait(20)
                    compare(emptyText(), 0, "no empty-state text before processes were sampled")
                    synth._applySample(suite.sample([]))
                    wait(20)            // ListView.count follows the model at its next layout
                    compare(emptyText(), 1, "empty-state text once an empty list was sampled")

                    // Focused list: the selected process exits -> the selection stays on it (gone).
                    synth._applySample(suite.sample(rows))
                    list.forceActiveFocus()
                    page.select("K20")
                    synth._applySample(suite.sample(rows.filter(r => r.key !== "K20")))
                    wait(50)            // the list moves its current index at its next layout
                    compare(page.selectedKey, "K20", "selection never jumps to another process")
                    verify(page.selectionGone)
                    synth._applySample(suite.sample(rows))
                    page.select("K3")
                    keyClick(Qt.Key_Down)
                    compare(page.selectedKey, "K4", "arrow keys still select the next row")
                    keyClick(Qt.Key_Up); keyClick(Qt.Key_Up)
                    compare(page.selectedKey, "K2")

                    // Hidden by the filter (sampler reports it on its own) is not "gone".
                    page.select("K5")
                    synth._applySample(suite.sample([suite.row("K1")], { selectedKey: "K5", selected: suite.row("K5", { cpu: 4, state: "R" }) }))
                    verify(!page.selectionGone, "a filtered-out process is still alive")
                    compare(page.selectedRow.cpu, 4, "its row keeps updating")
                    compare(page.selectedRow.pstate, "R")
                    compare(synth.selectedCpuHistory[synth.selectedCpuHistory.length - 1], 4)
                    synth._applySample(noProcs)
                    verify(!page.selectionGone, "a summary leaves the last selected process available")
                    compare(page.selectedRow.cpu, 4)
                    synth._applySample(suite.sample([suite.row("K1")], { selectedKey: "K9", selected: null }))
                    verify(page.selectionGone, "an answer for another key falls back to the list")
                    synth._applySample(suite.sample([suite.row("K1")], { selectedKey: "K5", selected: null }))
                    verify(page.selectionGone, "null = the process exited")

                    // The sheet keeps its text while fading out after a cancel.
                    synth._applySample(suite.sample(rows))
                    page.select("K6")
                    page.askSignal("KILL")
                    const killTitle = I18n.tr("¿Forzar el cierre de %1?").arg("nK6")
                    const title = () => suite.walk(page, x => x.text === killTitle, [])
                    compare(title().length, 1)
                    page.cancelConfirm()
                    compare(title().length, 1, "the fading sheet still reads as the KILL sheet")

                    // A row moved by a re-sort glides instead of jumping over its neighbours.
                    if (!Flags.reduceMotion) {
                        list.contentY = 0
                        wait(400)               // samples arrive a second apart: let the list settle
                        const moved = rows.slice(); moved.unshift(moved.splice(8, 1)[0])
                        synth._applySample(suite.sample(moved))
                        // Pooled delegates keep stale roles, so take the one at model index 0.
                        const at = () => suite.walk(list.contentItem, x => x.key === "K8" && x.index === 0 && x.height === 34, [])[0].y
                        wait(50)
                        const mid = at()
                        wait(400)
                        const end = at()       // slot 0 (the list origin may be negative)
                        verify(mid > end + 1 && mid < end + 8 * 34 - 1, "moved row is between its old and new place mid-move: " + mid + " end " + end)
                    }

                    // Disk and helper rows survive a sample whose values changed.
                    const s2 = v => { const x = suite.sample([]); x.disk.filesystems = [{ mount: "/", device: "d", fs: "btrfs", used: v, total: 10, available: 10 - v }]
                                      x.shell.helpers = [{ key: "H", pid: 5, name: "py", cmd: "x", cpu: v, mem: 1 }]; return x }
                    synth2._applySample(s2(1))
                    const fsRow = () => suite.walk(overview, x => x.info && x.info.mount === "/", [])[0]
                    const helperRow = () => suite.walk(shellPage, x => x.info && x.info.key === "H", [])[0]
                    const f1 = fsRow(), h1 = helperRow()
                    verify(f1 && h1)
                    synth2._applySample(s2(3))
                    verify(fsRow() === f1 && helperRow() === h1, "rows are updated in place, not rebuilt")
                    compare(h1.info.cpu, 3)

                    // Deactivating (the close morph) keeps the last sample on screen.
                    synth2.active = true
                    synth2.active = false
                    verify(synth2.latest !== null && synth2.cpuHistory.length > 0, "data kept while the panel fades out")
                    console.log("PASS: audit fixes: no selection jump, filtered != gone, no empty flash, sheet text, row glide, in-place rows, data kept on close")
                } catch (error) { console.error("FAIL: audit", error, error.stack); suite.exitCode = 1 }
            }

            function test_3_live_term_disposable() {
                try {
                    verify(victim.running)
                    tryVerify(() => live.processes.count > 0 && suite.keysOf(live.processes).some(
                                  k => live.processes.get(suite.keysOf(live.processes).indexOf(k)).cmd.indexOf("sleep 3171") >= 0), 15000)
                    let key = ""
                    for (let i = 0; i < live.processes.count; i++)
                        if (live.processes.get(i).cmd.indexOf("sleep 3171") >= 0) key = live.processes.get(i).key
                    verify(key.length > 0)
                    livePage.select(key)
                    compare(livePage.selectedRisk.level, "helper", "a child of this quickshell is recognised as a helper")
                    verify(!livePage.selectedRisk.blocked)

                    // Stale key (same PID, wrong start time) must be refused without signalling.
                    const pid = key.split(":")[0]
                    live.sendSignal(pid + ":1", "TERM")
                    tryVerify(() => signalled.count >= 1, 5000)
                    compare(signalled.signalArguments[0][0].ok, false)
                    compare(signalled.signalArguments[0][0].error, "gone")
                    verify(victim.running, "PID reuse guard: nothing was sent")

                    livePage.askSignal("TERM")
                    compare(livePage.confirmSig, "TERM")
                    livePage.confirm()
                    tryVerify(() => signalled.count >= 2, 5000)
                    compare(signalled.signalArguments[1][0].ok, true)
                    tryVerify(() => !victim.running, 5000)
                    tryVerify(() => livePage.notice.length > 0, 2000)
                    console.log("PASS: live TERM on a disposable sleep after confirmation; stale key refused as gone")
                } catch (error) { console.error("FAIL: live", error, error.stack); suite.exitCode = 1 }
            }

            function test_4_surface_lifecycle() {
                try {
                    const helpersNamed = () => (live.latest && live.latest.shell ? live.latest.shell.helpers : [])
                                               .filter(h => /perf_sampler\.py|azog-perf-sampler/.test(h.cmd || "")).length
                    tryVerify(() => helpersNamed() === 1, 5000)
                    PerfCenter.page = "processes"
                    surfaceLoader.active = true
                    tryVerify(() => surfaceLoader.status === Loader.Ready, 5000)
                    compare(surfaceLoader.item.view.currentPage, "processes", "opens on the page asked over IPC")
                    tryVerify(() => helpersNamed() === 2, 6000)
                    const sampler = surfaceLoader.item.view.sampler
                    tryVerify(() => sampler.latest && sampler.latest.counts !== null, 5000)
                    surfaceLoader.item.view.goTo("shell")
                    compare(PerfCenter.page, "shell", "tab choice is remembered for the next open")
                    PerfCenter.page = "overview"
                    compare(surfaceLoader.item.view.currentPage, "overview", "IPC page still switches after a tab change")
                    tryVerify(() => sampler.latest && sampler.latest.counts === null, 5000)
                    verify(sampler.latest.shell.alive && sampler.shellDetails.alive)
                    surfaceLoader.item.view.goTo("shell")
                    tryVerify(() => sampler.latest && sampler.latest.counts !== null && !sampler.latest.procs, 5000)
                    surfaceLoader.item.view.goTo("processes")
                    tryVerify(() => sampler.latest && Array.isArray(sampler.latest.procs), 5000)
                    console.log("PASS: Overview uses summary samples and both detail pages request full data")
                    surfaceLoader.active = false
                    tryVerify(() => helpersNamed() === 1, 6000)
                    console.log("PASS: Bead surface opens on the requested page; its sampler helper exists only while loaded")
                } catch (error) { console.error("FAIL: surface", error, error.stack); suite.exitCode = 1 }
                finish.start()
            }
        }
    }
}
