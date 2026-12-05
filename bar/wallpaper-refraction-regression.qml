import QtQuick
import QtTest
import Quickshell
import "components"

ShellRoot {
    settings.watchFiles: false
    Window {
        id: scene
        visible: true
        width: 640; height: 360
        color: "black"
        Image {
            id: photo
            anchors.fill: parent
            source: "file://" + Quickshell.shellDir + "/../assets/wallpapers/azog-mercury.jpg"
            fillMode: Image.PreserveAspectCrop
        }
        WallpaperRefraction {
            id: wave
            anchors.fill: parent
            source: photo
            origin: Qt.point(0.33, 0.72)
            playing: false
        }
        TestCase {
            when: scene.visible && photo.status === Image.Ready
            function check(ok, msg) { if (!ok) throw new Error(msg) }
            function test_wave() {
                try {
                    check(wave.supported, "requires a texture-capable Qt Quick backend")
                    waitForRendering(photo)
                    const still = grabImage(scene.contentItem)
                    const dir = Quickshell.env("ISLA_TEST_OUTPUT")
                    if (dir) still.save(dir + "/still.png")
                    wave.playing = true
                    tryVerify(() => wave.visible && wave.progress > 0.03)
                    let changed = 0
                    for (let i = 0; i < 34; ++i) {
                        const frame = grabImage(scene.contentItem)
                        if (dir) frame.save(dir + "/wave-" + i + ".png")
                        if (!frame.equals(still)) changed++
                        wait(27)
                    }
                    check(changed > 3, "wave must change rendered pixels across multiple frames")
                    tryVerify(() => !wave.visible)
                    check(grabImage(scene.contentItem).equals(still), "settles to the exact wallpaper")
                    wave.playing = false
                    wave.playing = true
                    tryVerify(() => wave.visible)
                    wave.playing = false
                    check(!wave.visible, "cancels immediately")
                    console.log("PASS: GPU refraction, animated pixels, unchanged final image and cancellation")
                    Qt.quit()
                } catch (e) { console.error("FAIL:", e); Qt.exit(1) }
            }
        }
    }
    Timer { running: true; interval: 15000; onTriggered: {console.error("FAIL: refraction timed out"); Qt.exit(1)} }
}
