import QtQuick
import Quickshell
import "../../Singletons"
import "FileKinds.js" as Kinds
import "PathUtil.js" as PathUtil

// One file cell (grid) or row (list). Deliberately minimal: an icon glyph, one lazily
// loaded Image and one or four Text items; no handlers, no effects. Pointer and keyboard
// live in the view. Video thumbnails come from `thumbResolver(path, size, cb)` and are
// requested only while the delegate is on screen.
Item {
    id: root
    objectName: "fileDelegate"

    required property int index
    property var entry: ({})
    property bool compact: false          // list row instead of grid cell
    // ListColumns.layout(width) of the list view; the default shows the name only.
    property var columns: ({ size: null, type: null, modified: null, nameRight: width - 12 })
    property real iconSize: 64
    property bool onScreen: true
    property bool pooled: false
    property var thumbResolver: null
    // function (path, size, cb, stamp): withdraws a request made through thumbResolver (optional).
    property var thumbCancel: null
    // False while the window is hidden: a thumbnail then appears without its fade.
    property bool fadeThumbs: true
    signal built()

    readonly property string name: entry.name ?? ""
    readonly property string path: entry.path ?? ""
    readonly property string stamp: String(entry.modified ?? "")
    readonly property string _key: path + "|" + stamp
    readonly property bool isDir: entry.isDir === true
    readonly property string kind: Kinds.kindOf(name, isDir)
    readonly property string _home: Quickshell.env("HOME") || ""
    readonly property int thumbStatus: thumb.status
    readonly property real thumbOpacity: thumb.opacity
    property string videoThumb: ""
    property string _videoFor: ""
    property int thumbEpoch: 0     // bumped by the view when its resolver or folder changes
    onThumbEpochChanged: { _cancelVideo(); _videoFor = ""; if (kind === "video") _requestVideo() }
    readonly property bool live: onScreen && !pooled && path.length > 0
    readonly property string thumbSource: !live ? ""
        : kind === "image" ? (entry.url || PathUtil.toUrl(path))
        : kind === "video" ? videoThumb : ""

    // The request in flight, so it can be withdrawn when the delegate is recycled or destroyed.
    property var _pending: null
    function _cancelVideo() {
        const p = _pending
        _pending = null
        if (p && thumbCancel) thumbCancel(p.path, p.size, p.cb, p.stamp)
    }
    function _requestVideo() {
        if (!live || kind !== "video" || !thumbResolver) return
        if (_videoFor === _key) return
        _cancelVideo()
        const requested = _key
        _videoFor = requested
        videoThumb = ""
        const size = Math.round(iconSize * 2), at = path, mod = stamp
        const cb = (thumbPath, ok) => {
            if (root && root._pending && root._pending.cb === cb) root._pending = null
            if (ok && root && root._videoFor === requested && thumbPath) root.videoThumb = PathUtil.toUrl(thumbPath)
        }
        _pending = { path: at, size: size, cb: cb, stamp: mod }
        // 4th argument (modified stamp) is only used by the view's memo, not by the resolver.
        thumbResolver(at, size, cb, mod)
    }
    onLiveChanged: { if (!live && _pending) { _cancelVideo(); _videoFor = "" } if (kind === "video") _requestVideo() }
    on_KeyChanged: { if (_videoFor !== _key) { _cancelVideo(); videoThumb = ""; _videoFor = "" } if (kind === "video") _requestVideo() }
    onKindChanged: if (kind === "video") _requestVideo()
    Component.onCompleted: { if (kind === "video") _requestVideo(); built() }
    Component.onDestruction: _cancelVideo()

    Item {
        id: box
        width: root.iconSize
        height: root.iconSize
        x: root.compact ? 10 : (root.width - width) / 2
        y: root.compact ? (root.height - height) / 2 : 6
        FileIcon {
            anchors.fill: parent
            size: root.iconSize
            kind: root.kind
            name: root.name
            glyph: root.isDir && root.path === root._home + "/" + root.name ? Kinds.folderGlyph(root.name) : ""
            visible: thumb.opacity < 1
            opacity: 1 - thumb.opacity
        }
        Image {
            id: thumb
            anchors.fill: parent
            source: root.thumbSource
            asynchronous: true
            cache: true
            sourceSize: Qt.size(root.iconSize * 2, root.iconSize * 2)
            fillMode: Image.PreserveAspectFit
            opacity: 0
            // Fade only after a real asynchronous load (status went through Loading). A cache hit on a
            // recycled delegate reaches Ready directly and shows at once, so scrolling never re-fades.
            property bool _loaded: false
            onStatusChanged: {
                if (status === Image.Loading) { _loaded = true; thumbFade.stop(); opacity = 0 }
                else if (status === Image.Ready) {
                    if (_loaded && root.fadeThumbs && root.live) thumbFade.restart()
                    else { thumbFade.stop(); opacity = 1 }
                    _loaded = false
                } else { _loaded = false; thumbFade.stop(); opacity = 0 }
            }
            NumberAnimation { id: thumbFade; target: thumb; property: "opacity"; from: 0; to: 1; duration: Motion.fast; easing.type: Easing.OutCubic }
        }
    }

    Text {
        id: label
        text: root.name
        textFormat: Text.PlainText
        color: Theme.foreground
        font.family: Theme.font
        font.pixelSize: Theme.fontSizeBody
        elide: Text.ElideMiddle
        wrapMode: root.compact ? Text.NoWrap : Text.Wrap
        maximumLineCount: root.compact ? 1 : 2
        horizontalAlignment: root.compact ? Text.AlignLeft : Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        x: root.compact ? box.x + box.width + 12 : 6
        y: root.compact ? (root.height - height) / 2 : box.y + box.height + 6
        width: root.compact ? Math.max(40, root.columns.nameRight - x) : root.width - 12
    }
    // List columns (compact only): positions come from ListColumns.layout via `columns`.
    readonly property var _type: Kinds.typeOf(name, isDir)
    readonly property bool _cols: compact && path.length > 0
    Text {
        id: sizeText
        objectName: "colSize"
        visible: root._cols && root.columns.size !== null
        text: !root._cols ? "" : root.isDir ? "—" : Kinds.formatSize(root.entry.size)
        x: visible ? root.columns.size.x : 0
        width: visible ? root.columns.size.width : 0
        horizontalAlignment: Text.AlignRight
        y: (root.height - height) / 2
        textFormat: Text.PlainText
        elide: Text.ElideRight
        color: Qt.alpha(Theme.foreground, Theme.alphaIconSec)
        font.family: Theme.font
        font.pixelSize: Theme.fontSizeBody
    }
    Text {
        objectName: "colType"
        visible: root._cols && root.columns.type !== null
        text: !root._cols ? "" : I18n.tr(root._type.label) + (root._type.ext.length ? " " + root._type.ext : "")
        x: visible ? root.columns.type.x : 0
        width: visible ? root.columns.type.width : 0
        y: (root.height - height) / 2
        textFormat: Text.PlainText
        elide: Text.ElideRight
        color: Qt.alpha(Theme.foreground, Theme.alphaIconSec)
        font.family: Theme.font
        font.pixelSize: Theme.fontSizeBody
    }
    Text {
        objectName: "colModified"
        visible: root._cols && root.columns.modified !== null
        readonly property var date: root.entry.modified
        text: root._cols && date instanceof Date && !isNaN(date) ? date.toLocaleString(Regional.locale, "d MMM yyyy, HH:mm") : ""
        x: visible ? root.columns.modified.x : 0
        width: visible ? root.columns.modified.width : 0
        y: (root.height - height) / 2
        textFormat: Text.PlainText
        elide: Text.ElideRight
        color: Qt.alpha(Theme.foreground, Theme.alphaIconSec)
        font.family: Theme.font
        font.pixelSize: Theme.fontSizeBody
    }
}
