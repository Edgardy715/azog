import QtQuick
import Quickshell.Io
import "PathUtil.js" as PathUtil

// Folder tree data for the sidebar. Non-visual: publishes `nodes`, a flat list of the visible
// rows [{path, name, depth, expanded}] under `rootPath`. Children are listed lazily, one folder
// at a time, with `find` (argv only, never a shell; names come NUL-separated, so any byte but
// "/" is safe). `reveal(path)` expands the ancestors of the shown folder.
QtObject {
    id: root

    property string rootPath: ""
    property bool showHidden: false
    property bool active: true
    readonly property int childLimit: 500
    property var nodes: []
    property var _stale: ({})           // path -> true while a refresh() relist is pending
    property var _children: ({})        // path -> [names], listed folders only
    property var _expanded: ({})        // path -> true
    property var _queue: []
    property string _listing: ""

    function toggle(path) {
        const open = Object.assign({}, _expanded)
        if (open[path]) delete open[path]
        else { open[path] = true; _want(path) }
        _expanded = open
        _rebuild()
    }
    // Expands every ancestor of `path` below the root, so the shown folder is visible in the tree.
    function reveal(path) {
        const target = PathUtil.normalize(path), base = PathUtil.normalize(rootPath)
        if (!base.length || (target !== base && target.indexOf(base === "/" ? "/" : base + "/") !== 0)) return
        const open = Object.assign({}, _expanded)
        const parts = target.slice(base.length).split("/").filter(p => p.length)
        let at = base
        open[at] = true
        _want(at)
        for (let i = 0; i < parts.length - 1; i++) {
            at = at === "/" ? "/" + parts[i] : at + "/" + parts[i]
            open[at] = true
            _want(at)
        }
        _expanded = open
        _rebuild()
    }
    // Drops cached listings (folders created or removed); expanded folders are listed again.
    function refresh() {
        const stale = {}
        for (const path in _expanded) stale[path] = true
        _stale = stale
        for (const path in _expanded) _want(path)
    }

    function _want(path) {
        if ((_children[path] !== undefined && !_stale[path]) || _queue.indexOf(path) >= 0 || _listing === path) return
        _queue = _queue.concat([path])
        _next()
    }
    function _next() {
        if (!root.active || lister.running || !_queue.length) return
        _listing = _queue[0]
        _queue = _queue.slice(1)
        lister.target = _listing
        lister.running = true
    }
    function _done(path, text) {
        const names = text.split("\u0000").filter(n => n.length && (root.showHidden || n[0] !== "."))
        names.sort((a, b) => a.localeCompare(b, undefined, { sensitivity: "base", numeric: true }))
        const kids = Object.assign({}, _children)
        kids[path] = names.slice(0, root.childLimit)
        _children = kids
        if (_stale[path]) { const s = Object.assign({}, _stale); delete s[path]; _stale = s }
        _listing = ""
        _rebuild()
        _next()
    }
    function _rebuild() {
        const out = []
        const walk = (path, depth) => {
            const kids = _children[path]
            if (!_expanded[path] || !kids) return
            for (const name of kids) {
                const child = path === "/" ? "/" + name : path + "/" + name
                out.push({ path: child, name: name, depth: depth, expanded: _expanded[child] === true })
                walk(child, depth + 1)
            }
        }
        walk(PathUtil.normalize(rootPath), 0)
        nodes = out
    }

    onShowHiddenChanged: refresh()
    onActiveChanged: _next()
    onRootPathChanged: { _children = ({}); _expanded = ({}); _queue = []; nodes = [] }

    property Process lister: Process {
        property string target: ""
        command: ["find", target, "-mindepth", "1", "-maxdepth", "1", "-type", "d", "-printf", "%f\\0"]
        // A folder that cannot be read still closes the stream (empty or partial listing).
        stdout: StdioCollector { onStreamFinished: root._done(root._listing, text) }
    }
}
