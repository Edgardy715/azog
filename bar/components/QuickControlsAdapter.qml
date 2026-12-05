import QtQuick
import Quickshell
import Quickshell.Io
import "../Singletons"
import "ProfileProbe.js" as ProfileProbe

Item {
    id: root
    property real s: 1
    property bool contentReady: false
    property bool open: parent && "open" in parent ? parent.open : visible
    property bool showBrightness: Brightness.available
    // Without a profiles daemon (power-profiles-daemon masked) the section adds nothing.
    property bool showProfile: activeProfile.length > 0 || !profileReadFailed && profileExpected
    readonly property bool profileExpected: ProfileProbe.available
    readonly property real contentHeight: view.contentHeight
    property bool brightnessScoped: Brightness.multipleMonitors
    property real brightnessPercent: Brightness.percent
    property bool brightnessLastWriteOk: Brightness.lastWriteOk
    property bool keepAwakeEnabled: KeepAwake.enabled
    property string keepAwakeElapsedTime: KeepAwake.elapsedTime
    property string activeProfile: ""
    property string profileError: ""
    property bool profileReadFailed: false
    property string pendingProfile: ""
    property bool profileSetFailed: false
    readonly property bool profileBusy: profileReader.running || profileWriter.running || pendingProfile.length > 0
    readonly property var profiles: ["performance", "balanced", "power-saver"]

    signal requestPage(string name)

    function setProfile(profile) {
        if (root.profiles.indexOf(profile) < 0 || root.profileBusy) return
        root.pendingProfile = profile
        root.profileError = ""
        root.profileReadFailed = false
        profileWriter.command = ["powerprofilesctl", "set", profile]
        profileWriter.running = true
    }

    function refreshProfile() {
        if (!root.profileBusy) profileReader.running = true
    }

    // The internal panel may be off (laptop with an external monitor): re-detected on open.
    onOpenChanged: if (open) { refreshProfile(); Brightness.detect() }

    QuickControlsView {
        id: view
        anchors.fill: parent
        s: root.s
        contentReady: root.contentReady
        showBrightness: root.showBrightness
        showProfile: root.showProfile
        brightnessScoped: root.brightnessScoped
        brightnessPercent: root.brightnessPercent
        brightnessLastWriteOk: root.brightnessLastWriteOk
        keepAwakeEnabled: root.keepAwakeEnabled
        keepAwakeElapsedTime: root.keepAwakeElapsedTime
        showNightLight: NightLight.available
        nightLightEnabled: NightLight.enabled
        nightLightTemperature: NightLight.temperature
        nightLightSchedule: NightLight.scheduled ? NightLight.start + "–" + NightLight.end : ""
        nightLightBusy: NightLight.busy
        activeProfile: root.activeProfile
        profileBusy: root.profileBusy
        profileError: root.profileError
        profiles: root.profiles
        onRequestPage: (name) => root.requestPage(name)
        onNightLightToggleRequested: NightLight.toggle()
        onKeepAwakeToggleRequested: KeepAwake.toggle()
        onBrightnessSetPercent: (percent) => Brightness.setPercent(percent)
        onBrightnessStepRequested: (amount) => Brightness.stepPercent(amount)
        onProfileSelected: (profile) => root.setProfile(profile)
    }

    Component.onCompleted: refreshProfile()
    Timer {
        interval: 3000
        repeat: true
        running: root.open
        onTriggered: root.refreshProfile()
    }
    Process {
        id: profileWriter
        onExited: code => {
            root.profileSetFailed = code !== 0
            profileReader.running = true
        }
    }
    Process {
        id: profileReader
        command: ["powerprofilesctl", "get"]
        stdout: StdioCollector { id: profileOutput }
        onExited: code => Qt.callLater(() => {
            const profile = (profileOutput.text || "").trim().toLowerCase()
            const valid = code === 0 && root.profiles.indexOf(profile) >= 0
            if (valid) root.activeProfile = profile
            if (valid || !root.pendingProfile.length) ProfileProbe.available = valid
            if (root.pendingProfile.length) {
                root.profileError = root.profileSetFailed ? I18n.tr("No se pudo aplicar el perfil.")
                    : !valid || profile !== root.pendingProfile ? I18n.tr("No se pudo confirmar el perfil.") : ""
                root.pendingProfile = ""
            } else if (!valid) {
                root.profileError = I18n.tr("No se pudo leer el perfil.")
                root.profileReadFailed = true
            } else if (root.profileReadFailed) {
                root.profileError = ""
                root.profileReadFailed = false
            }
        })
    }
}
