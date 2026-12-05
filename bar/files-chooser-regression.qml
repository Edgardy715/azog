import QtQuick
import Quickshell
import Quickshell.Io
import "components/files"
import "Singletons"

// Run: python3 bar/tests/activity-qml.py bar/files-chooser-regression.qml
// FilesView in chooser mode (file-chooser portal): what chooserAccept() returns for open, multiple,
// directory and save, and that a double click on a file accepts. Fixture under mktemp, never HOME.
ShellRoot {
    id: suite
    settings.watchFiles: false
    property string root: ""
    property var got: []
    property int checks: 0
    property var failures: []

    function check(name, ok) { checks++; if (!ok) failures = failures.concat([name]) }
    function same(a, b) { return JSON.stringify(a) === JSON.stringify(b) }

    Process {
        running: true
        command: ["sh", "-c", 'r=$(mktemp -d "${TMPDIR:-/tmp}/isla-chooser-test.XXXXXX"); mkdir "$r/sub"; : > "$r/a.txt"; : > "$r/b.txt"; printf %s "$r"']
        stdout: StdioCollector { onStreamFinished: suite.root = text.trim() }
    }
    Loader {
        id: host
        active: suite.root.length > 0
        sourceComponent: FilesView {
            id: view
            width: 900; height: 600
            startPath: suite.root
            chooserMode: "open"
            onChooserAccepted: paths => suite.got = paths
        }
    }
    Timer {
        id: runTimer
        interval: 100; repeat: true
        running: host.item !== null
        onTriggered: {
            const v = host.item
            if (!v.model.ready || v.model.count < 3) return
            stop()
            // order: sub, a.txt, b.txt (folders first)
            v.selection.select(2)
            suite.got = []; suite.check("open single returns accepted", v.chooserAccept() && suite.same(suite.got, [suite.root + "/b.txt"]))
            v.selection.select(0)
            suite.got = []; suite.check("a folder is not a file", !v.chooserAccept() && suite.got.length === 0 && v.notice.length > 0)
            v.selection.select(1); v.selection.extendTo(2)
            suite.got = []; v.chooserAccept(); suite.check("single mode keeps one", suite.got.length === 1)
            v.chooserMultiple = true
            suite.got = []; v.chooserAccept(); suite.check("multiple returns both", suite.same(suite.got, [suite.root + "/a.txt", suite.root + "/b.txt"]))
            v.chooserMultiple = false
            suite.got = []; v.openEntry(1); suite.check("double click on a file accepts", suite.same(suite.got, [suite.root + "/a.txt"]))
            v.chooserDirectory = true
            v.selection.clear()
            suite.got = []; suite.check("directory with no selection returns the open folder", v.chooserAccept() && suite.same(suite.got, [suite.root]))
            v.selection.select(0)
            suite.got = []; v.chooserAccept(); suite.check("directory picks the selected folder", suite.same(suite.got, [suite.root + "/sub"]))
            v.chooserDirectory = false
            v.chooserMode = "save"
            v.chooserName = "new.txt"
            suite.got = []; suite.check("save returns folder + name", v.chooserAccept() && suite.same(suite.got, [suite.root + "/new.txt"]))
            v.chooserName = "a/b"
            suite.got = []; suite.check("save rejects a slash", !v.chooserAccept() && suite.got.length === 0)
            v.chooserName = "  "
            suite.check("save rejects an empty name", !v.chooserAccept())
            done.start()
        }
    }
    Process { id: cleaner; command: ["rm", "-rf", suite.root]; onExited: Qt.quit() }
    Timer {
        id: done
        interval: 50
        onTriggered: {
            console.log(suite.failures.length === 0 ? "PASS: " + suite.checks + "/" + suite.checks + " chooser checks"
                                                    : "FAIL: " + suite.failures.join("; "))
            cleaner.running = true
        }
    }
    Timer { interval: 20000; running: true; onTriggered: { console.log("FAIL: timeout"); Qt.quit() } }
}
