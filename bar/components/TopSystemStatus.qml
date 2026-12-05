pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Io
import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower
import "../"
import "../Singletons"

Item {
    id: root
    required property string screenName
    property real s: 1
    property bool integrated: false
    property real integration: integrated ? 1 : 0
    property real availableWidth: 360
    property bool showApps: true
    property bool showAudio: true
    property bool showNetwork: true
    property bool showBattery: true
    property bool animateChanges: true
    property bool micActive: false
    property bool camActive: false
    property string micApp: ""
    property string camApp: ""
    // Privacy indicator: only takes space while something is capturing.
    readonly property real privacyWidth: privacy.visible ? privacy.width + 7 * s : 0
    signal requestSurface(string name)
    signal requestPrivacy()

    readonly property var monitor: Hyprland.monitors.values.find(m => m.name === screenName) || null
    readonly property var workspace: monitor ? monitor.activeWorkspace : null
    property var windows: appModule.active ? Hyprland.toplevels.values.filter(t => t.workspace === root.workspace) : []
    readonly property var apps: [...new Set(windows.map(t => t.lastIpcObject
        ? (t.lastIpcObject.class || "") : "").filter(c => c.length > 0))].sort()
    readonly property var appEntries: {
        const entries = ({})
        for (const app of apps) {
            const entry = DesktopEntries.heuristicLookup(app)
            entries[app] = { name: entry && entry.name ? entry.name : app,
                icon: entry && entry.icon ? entry.icon : app.toLowerCase() }
        }
        return entries
    }
    readonly property TopAppStrip appStrip: appModule.status === Loader.Ready ? (appModule.item as TopAppStrip) : null
    readonly property bool nameShown: appStrip && appStrip.nameShown
    readonly property real nameWidth: appStrip ? appStrip.nameWidth : 0
    readonly property int controlCount: Number(audioModule.active) + Number(networkModule.active) + Number(batteryModule.active)
    readonly property real controlsWidth: privacyWidth + ((audioModule.active ? 19 : 0) + (networkModule.active ? 19 : 0)
        + (batteryModule.active ? 27 : 0) + Math.max(0, controlCount - 1) * 7) * s
    readonly property real statusWidth: controlCount > 0 ? controlsWidth + 22 * s : 18 * s
    readonly property real appsWidth: appModule.active && apps.length
        ? (apps.length * 26 + (status.width > 0 ? 17 : 0)) * s + (nameShown ? nameWidth : 0) : 0
    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var audio: sink ? sink.audio : null
    // Wired machine: no Wi-Fi isn't "no network"; the Ethernet link is shown.
    property bool wiredConnected: false
    Process {
        id: wiredProbe
        command: ["sh", "-c", "nmcli -t -f TYPE,STATE device 2>/dev/null | grep -qx 'ethernet:connected'"]
        onExited: code => root.wiredConnected = code === 0
    }
    Timer { interval: 15000; running: true; repeat: true; triggeredOnStart: true; onTriggered: if (!wiredProbe.running) wiredProbe.running = true }
    readonly property var battery: UPower.displayDevice
    readonly property bool hasBattery: battery && battery.ready && battery.isLaptopBattery && battery.isPresent
    readonly property real batteryLevel: hasBattery ? battery.percentage : 0
    readonly property bool batteryCharging: hasBattery && (battery.state === UPowerDeviceState.Charging
        || battery.state === UPowerDeviceState.FullyCharged && !UPower.onBattery)
    readonly property bool batteryPaused: hasBattery && battery.state === UPowerDeviceState.PendingCharge
    readonly property string batteryStateText: batteryCharging ? I18n.tr("Cargando")
        : batteryPaused ? I18n.tr("Carga en espera")
        : batteryLevel <= 0.2 ? I18n.tr("Batería baja") : I18n.tr("En uso")
    readonly property real minimumWidth: privacyWidth + (22 + (showAudio ? 19 : 0) + (showNetwork ? 19 : 0)
        + (showBattery && hasBattery ? 27 : 0)
        + Math.max(0, (Number(showAudio) + Number(showNetwork) + Number(showBattery && hasBattery) - 1)) * 7
        + (showApps && apps.length ? 43 : 0)) * s
    readonly property bool hasContent: showAudio || showNetwork || showBattery && hasBattery || showApps && apps.length > 0
    readonly property bool fits: availableWidth >= minimumWidth && hasContent
    readonly property real contentWidth: Math.min(availableWidth, statusWidth + appsWidth)
    width: contentWidth
    Behavior on width {
        enabled: root.visible && root.animateChanges && !Flags.reduceMotion
        SmoothedAnimation { velocity: -1; duration: Motion.morph }
    }
    height: 38 * s
    visible: fits

    PwObjectTracker { objects: root.showAudio && root.sink ? [root.sink] : [] }

    PillMaterial {
        opacity: Math.min(1, (1 - root.integration) * 3)
        visible: opacity > 0
        s: root.s
        morphRadius: root.height / 2
        mode: "status"
    }

    Row {
        id: status
        width: root.controlsWidth
        anchors.right: parent.right
        anchors.rightMargin: 11 * root.s
        anchors.verticalCenter: parent.verticalCenter
        spacing: 7 * root.s

        PrivacyDots {
            id: privacy
            s: root.s
            plain: true
            gap: 0
            anchors.verticalCenter: undefined
            width: implicitWidth
            micActive: root.micActive
            camActive: root.camActive
            micApp: root.micApp
            camApp: root.camApp
            onActivated: kind => root.requestPrivacy()
        }
        OptionalModule {
            s: root.s
            id: audioModule
            visible: active
            presented: root.width - root.controlsWidth - 11 * root.s + audioModule.x >= 9 * root.s
            objectName: "statusAudioModule"
            requested: root.showAudio
            animateChanges: root.animateChanges
            sourceComponent: TopAudioStatus {
                s: root.s
                volume: root.audio ? root.audio.volume : 0
                muted: root.audio ? root.audio.muted : true
                onActivated: root.requestSurface("mixer")
            }
        }
        OptionalModule {
            s: root.s
            id: networkModule
            visible: active
            presented: root.width - root.controlsWidth - 11 * root.s + networkModule.x >= 9 * root.s
            objectName: "statusNetworkModule"
            requested: root.showNetwork
            animateChanges: root.animateChanges
            sourceComponent: TopNetworkStatus {
                s: root.s
                connected: Nmcli.wifiEnabled && !!Nmcli.active
                wired: root.wiredConnected
                onActivated: root.requestSurface("connectivity")
            }
        }
        OptionalModule {
            s: root.s
            id: batteryModule
            visible: active
            presented: root.width - root.controlsWidth - 11 * root.s + batteryModule.x >= 9 * root.s
            objectName: "statusBatteryModule"
            requested: root.showBattery && root.hasBattery
            animateChanges: root.animateChanges
            sourceComponent: TopBatteryStatus {
                s: root.s
                level: root.batteryLevel
                charging: root.batteryCharging
                chargePaused: root.batteryPaused
                stateText: root.batteryStateText
                onActivated: root.requestSurface("utils")
            }
        }
    }

    Rectangle {
        id: separator
        visible: x >= 9 * root.s
        anchors.right: status.left
        anchors.rightMargin: 11 * root.s
        anchors.verticalCenter: parent.verticalCenter
        width: Theme.borderHairline
        height: 15 * root.s
        color: Theme.hair
        opacity: appModule.exposure * (root.apps.length && status.width > 0 ? 1 : 0)
        Behavior on opacity { Anim { type: Anim.FastEffects } }
    }

    OptionalModule {
        id: appModule
        x: 9 * root.s
        anchors.verticalCenter: parent.verticalCenter
        width: Math.max(0, (status.width > 0 ? separator.x - 7 * root.s : root.width - 9 * root.s) - x)
        requested: root.showApps
        s: root.s
        animateChanges: root.animateChanges
        sourceComponent: TopAppStrip {
            s: root.s
            apps: root.apps
            appEntries: root.appEntries
            animateChanges: root.animateChanges
        }
    }
}
