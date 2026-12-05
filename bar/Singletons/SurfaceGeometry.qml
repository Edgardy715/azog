pragma Singleton
import QtQuick
import Quickshell

/** Base geometry for the Bead. Values are unscaled; consumers apply their s. */
Singleton {
    readonly property real restHeight: 38
    readonly property real compactRestHeight: 56
    readonly property size fallbackSurface: Qt.size(320, 300)

    readonly property size mixerSurface: Qt.size(760, 600 + Math.max(0, Flags.fontScale - 1.2) * 100)
    readonly property size mediaSurface: Qt.size(720, 440 + Math.max(0, Flags.fontScale - 1.2) * 180)
    readonly property size calendarSurface: Qt.size(660, 470)
    readonly property size notificationsSurface: Qt.size(380, 540)
    readonly property size wallpaperSurface: Qt.size(1000, 640)
    readonly property size launcherSurface: Qt.size(680, 620)
    readonly property size utilitiesSurface: Qt.size(360, NightLight.available ? 540 : 420)
    readonly property size appearanceSurface: Qt.size(410, 560)
    readonly property size sessionSurface: Qt.size(640, 470)
    readonly property size authSurface: Qt.size(0, 0)
    readonly property size overviewSurface: Qt.size(1000, 340)
    readonly property size captureSurface: Qt.size(400, 80 + Math.max(0, Flags.fontScale - 1) * 16)
    readonly property size switcherSurface: Qt.size(360, 104 + Math.max(0, Flags.fontScale - 1) * 16)
    readonly property size connectivitySurface: Qt.size(460, 520 + Math.max(0, Flags.fontScale - 1.2) * 160)
    readonly property size clipboardSurface: Qt.size(680, 600)
    readonly property size settingsSurface: Qt.size(1000, 700)
    readonly property size filesSurface: Qt.size(1120, 700)
    readonly property size shortcutsSurface: Qt.size(880, 560)
    readonly property size perfSurface: settingsSurface
    readonly property size focusSurface: Qt.size(440, 560 + Math.max(0, Flags.fontScale - 1.2) * 240)

    readonly property var surfaceSizes: ({
        mixer: mixerSurface,
        media: mediaSurface,
        calendar: calendarSurface,
        notifs: notificationsSurface,
        wallpaper: wallpaperSurface,
        launcher: launcherSurface,
        utils: utilitiesSurface,
        appearance: appearanceSurface,
        session: sessionSurface,
        auth: authSurface,
        overview: overviewSurface,
        capture: captureSurface,
        switcher: switcherSurface,
        connectivity: connectivitySurface,
        clipboard: clipboardSurface,
        settings: settingsSurface,
        files: filesSurface,
        shortcuts: shortcutsSurface,
        perf: perfSurface,
        focus: focusSurface,
        recording: focusSurface
    })
}
