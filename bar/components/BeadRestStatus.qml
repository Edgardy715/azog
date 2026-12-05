pragma ComponentBehavior: Bound
import QtQuick
import "../"
import "../Singletons"
import "WorkspaceFlashLayout.js" as WorkspaceFlashLayout

/** The compact status section shown before the optional media chip. */
Row {
    id: root
    property var previewPalette: Theme

    property real s: 1
    property real coreH: 38
    property bool capsLockOn: false
    property date now: Regional.now()
    // Settings changes it to show each style without touching the configuration.
    property string flashStyle: Config.appearance.workspaceFlashStyle
    signal requestCalendar()
    property string activityText: ""
    property string recordingPhase: ""
    property int recordingCountdown: 0

    readonly property bool workspaceAnimating: workspaceFlash.shown || workspaceFlash.width > 0.01

    spacing: 0

    function flashWorkspace(number) {
        workspaceFlash.number = number
        workspaceFlash.expanded = true
        workspaceFlash.shown = true
        workspaceFlashHold.restart()
    }
    function showVolume(progress, muted) { volumeChip.showVolume(progress, muted) }
    function showMic(progress, muted) { volumeChip.showMic(progress, muted) }
    function showBrightness(progress) { volumeChip.showBrightness(progress) }
    function showBattery(percent, status) { batteryChip.show(percent, status) }

    Item {
        id: workspaceFlash
        property bool shown: false
        property bool expanded: false
        property int number: 1
        property real presence: shown ? 1 : 0
        Behavior on presence {
            enabled: !Flags.reduceMotion
            NumberAnimation { id: workspaceFade; duration: Motion.fast; easing.type: Motion.easeStandard }
        }
        onPresenceChanged: if (presence === 0 && !shown) expanded = false
        readonly property string style: root.flashStyle
        // [extra width, number offset, number size, art draws the number itself]
        readonly property var layout: WorkspaceFlashLayout.of(style)
        readonly property real slotWidth: Math.max(24 * root.s, reel.implicitWidth + 2 * root.s)
            + layout[0] * root.s
        width: expanded ? slotWidth : 0
        height: root.coreH
        clip: true
        Behavior on width {
            enabled: !Flags.reduceMotion
            SmoothedAnimation { id: workspaceResize; duration: Motion.morph; velocity: -1 }
        }
        Timer {
            id: workspaceFlashHold
            interval: 1600
            onTriggered: workspaceFlash.shown = false
        }
        // Let the number leave at full width before moving the clock back.
        readonly property real reveal: {
            const t = Math.max(0, Math.min(1, (width / slotWidth - 0.55) / 0.45))
            return t * t * (3 - 2 * t)
        }
        Item {
            width: workspaceFlash.slotWidth
            height: parent.height
            opacity: workspaceFlash.presence * workspaceFlash.reveal
            scale: 0.8 + 0.2 * workspaceFlash.reveal
            visible: opacity > 0.001
            Accessible.role: Accessible.StaticText
            Accessible.name: I18n.tr("Escritorio %1").arg(workspaceFlash.number)
            Loader {
                anchors.fill: parent
                active: workspaceFlash.style !== "reel" && workspaceFlash.expanded
                sourceComponent: WorkspaceFlashArt {
                    style: workspaceFlash.style
                    s: root.s
                    reveal: workspaceFlash.reveal
                    travel: reel.travel
                    direction: reel.rollDirection
                    numberWidth: reel.implicitWidth
                    fromText: reel.shown
                    toText: reel.incoming
                }
            }
            // Only the old and the new number roll, never every desktop between them;
            // the first number of a flash appears without a roll.
            ClockReel {
                id: reel
                anchors.centerIn: parent
                anchors.horizontalCenterOffset: workspaceFlash.layout[1] * root.s
                // Still rolls when hidden: its timing drives the styles that draw their own number.
                opacity: workspaceFlash.layout[3] ? 0 : 1
                text: String(workspaceFlash.number)
                widthSample: "0".repeat(Math.max(2, text.length))
                numericDirection: true
                duration: Motion.standard
                motionEnabled: visible && workspaceFlash.shown && !Flags.reduceMotion && workspaceFlash.reveal > 0.01
                font.family: Theme.fontDisplay
                font.pixelSize: workspaceFlash.layout[2] * root.s
                font.weight: Font.DemiBold
                color: root.previewPalette.accent
            }
        }
        Connections {
            target: Flags
            function onReduceMotionChanged() {
                if (!Flags.reduceMotion) return
                workspaceFade.complete()
                workspaceFlash.expanded = workspaceFlash.shown
                workspaceResize.complete()
            }
        }
    }

    VolumeChip { id: volumeChip; s: root.s; coreH: root.coreH }
    BatteryChip { id: batteryChip; s: root.s; coreH: root.coreH }

    Text {
        anchors.verticalCenter: parent.verticalCenter
        text: "⇪"
        color: root.previewPalette.accent
        font.family: Theme.fontMono
        font.pixelSize: Theme.fontSizeSmall * root.s
        opacity: root.capsLockOn ? 1 : 0
        visible: opacity > 0.01
        Behavior on opacity { Anim { type: Anim.FastEffects } }
    }
    Item {
        width: root.capsLockOn ? 6 * root.s : 0; height: 1
        Behavior on width { enabled: !Flags.reduceMotion; SmoothedAnimation { velocity: -1; duration: Motion.standardSmall } }
    }

    BeadActivityChip {
        id: activityChip
        s: root.s; coreH: root.coreH
        label: root.activityText
        recordingPhase: root.recordingPhase
        recordingCountdown: root.recordingCountdown
    }

    Item {
        id: clockArea
        width: clockText.implicitWidth
        height: root.coreH

        Row {
            id: clockText
            scale: clockHit.motion.visualScale
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: 1.5 * root.s
            height: root.coreH
            property font clockFont: Qt.font({family: Theme.fontDisplay, pixelSize: Theme.fontSizeHeadline * root.s, weight: Font.DemiBold, underline: clockHit.activeFocus, features: Theme.fontNumeric})
            ClockReel {
                color: root.previewPalette.foreground
                objectName: "clockHours"
                // A one-digit hour doesn't reserve the two-digit gap: «9:41», not «9 :41».
                widthSample: text.length > 1 ? "00" : "0"
                width: implicitWidth; height: root.coreH
                font: clockText.clockFont
                text: Flags.time12h ? String(root.now.getHours() % 12 || 12) : Qt.formatDateTime(root.now, "HH")
            }
            Text {
                height: root.coreH
                verticalAlignment: Text.AlignVCenter
                text: ":"; font: clockText.clockFont; color: root.previewPalette.foreground
            }
            ClockReel {
                color: root.previewPalette.foreground
                objectName: "clockMinutes"
                width: implicitWidth; height: root.coreH
                font: clockText.clockFont
                text: Qt.formatDateTime(root.now, "mm")
            }
            TextMetrics { id: amMetrics; font: periodText.font; text: "AM" }
            TextMetrics { id: pmMetrics; font: periodText.font; text: "PM" }
            Text {
                id: periodText
                // 24-hour clocks have no AM/PM.
                visible: Flags.time12h
                width: Math.max(amMetrics.advanceWidth, pmMetrics.advanceWidth) + 4 * root.s
                height: root.coreH
                leftPadding: 4 * root.s
                verticalAlignment: Text.AlignVCenter
                text: Qt.formatDateTime(root.now, "ap").toUpperCase()
                color: root.previewPalette.iconSecondary
                font.family: Theme.fontDisplay
                font.pixelSize: 12 * root.s
                font.weight: Font.DemiBold
                font.underline: clockHit.activeFocus
            }
        }
        MotionArea {
            id: clockHit
            objectName: "clockCalendarHit"
            feedbackEnabled: false
            accessibleName: I18n.tr("Abrir calendario")
            anchors.fill: parent
            anchors.margins: -6 * root.s
            cursorShape: Qt.PointingHandCursor
            onClicked: root.requestCalendar()
        }
    }
}
