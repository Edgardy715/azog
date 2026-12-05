import QtQuick
import Quickshell
import "Singletons"

// Uses the local library without applying or modifying wallpapers.
ShellRoot {
    Item {
        width: 1920; height: 1080
        Pill { id: pill; s: 1; screenName: "wallpaper-regression" }
    }
    function check(ok, message) {
        if (!ok) { console.error("FAIL", message); Qt.exit(1) }
    }
    function find(item, name) {
        if (item.objectName === name) return item
        for (let child of item.children) {
            const found = find(child, name)
            if (found) return found
        }
        return null
    }
    Timer {
        interval: 20; running: true
        onTriggered: { Config.update({ appearance: { reduceMotion: true } }); pill.surface = "wallpaper" }
    }
    Timer {
        interval: 1000; running: true
        onTriggered: {
            check(pill.surfaceItem && Wallpapers.count > 1, "local library must be available")
            pill.surfaceItem.cycle(1)
            pill.surfaceItem.cycle(1)
            pill.surfaceItem.cycle(-1)
        }
    }
    Timer {
        interval: 2300; running: true
        onTriggered: {
            const preview = find(pill, "wallpaperPreview")
            const hero = find(pill, "heroImage")
            const previous = find(pill, "previousPreview")
            const thumb = find(pill, "previewThumbnail")
            check(preview && preview.height > 0 && preview.height <= preview.parent.height,
                  "preview must fit its available height")
            check(hero && hero.status === Image.Ready && hero.opacity === 1, "latest image must be visible")
            check(previous.opacity === 0 && thumb.opacity === 0,
                  "previous image and thumbnail must not show under the settled preview")
            check(hero.fillMode === Image.PreserveAspectCrop, "preview fills like awww does")
            const sw = preview.Screen.width, sh = preview.Screen.height
            const expected = sw > 0 && sh > 0 ? Math.max(0.5, Math.min(3.6, sw / sh)) : 16 / 9
            check(Math.abs(preview.width / preview.height - expected) < 0.02,
                  "preview takes the monitor's shape")
            console.log("PASS: wallpaper bounds, rapid navigation, monitor-shaped preview")
            Qt.quit()
        }
    }
}
