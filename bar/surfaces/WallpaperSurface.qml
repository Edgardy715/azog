import QtQuick
import "../"
import "../Singletons"
import "../components"

PillSurface {
    id: root
    mTop: Theme.marginSm
    mLeft: Theme.marginXl
    mRight: Theme.marginXl
    mBottom: Theme.marginXs
    readonly property color previewAccent: view.previewAccent
    readonly property var sel: view.sel
    readonly property string selName: view.selName
    readonly property bool selApplied: view.selApplied
    function cycle(dir) { view.cycle(dir) }
    function goIndex(num) { view.goIndex(num) }
    function selectIndex(index) { view.selectIndex(index) }
    function commitSelection(origin) { view.commitSelection(origin) }
    function applyPath(path, origin) { controller.applyPath(path, origin) }
    function first() { view.first() }
    function last() { view.last() }
    function shuffle() { view.shuffle() }
    function holdPressed() { view.holdPressed() }
    function holdReleased() { view.holdReleased() }
    readonly property bool peeking: view.peeking
    readonly property url peekSource: view.peekSource
    readonly property size peekPreviewSize: view.heroDecode
    signal requestFolder(string path)

    WallpaperController {
        id: controller
        open: root.open
        navigating: view.navigating
        selectedIndex: view.currentIndex
        accentFallback: Theme.accent
        onSelectionRequested: index => view.selectIndex(index)
        onApplied: { view.applied(); root.approved() }
    }
    WallpaperView {
        id: view
        anchors.fill: parent
        s: root.s
        open: root.open
        closing: root.closing
        wallpaperModel: controller.wallpaperModel
        themePickerEnabled: true
        colorIndex: Wallpapers.colorIndex
        applying: controller.applying
        applyPhase: Wallpapers.applyPhase
        transitionOrigin: Wallpapers.transitionOrigin
        scanning: controller.scanning
        applyError: controller.applyError
        feedback: controller.feedback
        previewAccent: controller.previewAccent
        mediaHas: Players.has
        mediaArtUrl: Players.artUrl
        mediaHasProgress: Players.lengthOf(Players.active) > 0
        mediaProgress: Players.progressOf(Players.active)
        mediaTitle: Players.title
        mediaArtist: Players.artist
        onRequestClose: root.requestClose()
        onSelectionChanged: index => { if (index >= 0) controller.selectedIndex = index }
        onCommitRequested: (index, origin) => controller.commitIndex(index, origin)
        onApplyPathRequested: (path, origin) => controller.applyPath(path, origin)
        onRefreshRequested: controller.refresh()
        onThumbnailRequested: (path, thumb) => controller.requestThumbnail(path, thumb)
        onDownloadRequested: (theme, id, origin) => controller.downloadAndApply(theme, id, origin)
        onOpenFolderRequested: root.requestFolder(Wallpapers.wallDir)
        multiMonitor: controller.multiMonitor
        ownWallpaper: controller.ownWallpaper
        onOwnWallpaperToggleRequested: controller.toggleOwnWallpaper()
    }
}
