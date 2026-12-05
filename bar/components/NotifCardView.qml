import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets
import "../"
import "../Singletons"

/** Card shared by history and toast; icons fall back through image, app, theme and generic glyph.
 */
Item {
    id: card
    // modelData is `required` to force both callers (Toast.qml
    // delegate root, NotifsSurface via StaggerItem) to provide it. BEFORE, the
    // Repeater delegate in NotifsSurface was a `StaggerItem` with NotifCard
    // as its child; Qt's rule "if the delegate contains required
    // properties, context properties are disabled" broke the injection of the
    // Repeater's `modelData` context property → the required NotifCard
    // was left unassigned and the delegate wasn't instantiated → empty center.
    // Fix: the delegate now captures modelData in a local `notif` prop and
    // passes it to NotifCard explicitly.
    required property var modelData
    property bool compact: false
    property real s: 1
    property string resolvedIconPath: ""
    signal dismissRequested()
    // History only: the card leaves the history (native close), unlike the
    // toast dismiss, which only hides the popup.
    signal closeRequested()
    signal linkRequested(string link)
    signal actionRequested(var action)
    signal lockRequested(var notification, var owner)
    signal unlockRequested(var notification, var owner)

    readonly property var md: modelData
    readonly property bool critical: md ? md.isCritical : false
    readonly property bool hasImage: md ? (!!md.image && md.image.length > 0) : false
    readonly property bool hasAppIcon: md ? (!!md.appIcon && md.appIcon.length > 0) : false
    readonly property bool isIconUrl: hasImage && ("" + md.image).indexOf("image://icon/") === 0
    // name of the icon ENCLOSED in image://icon/<name>. Quickshell puts in there
    // both theme icons ("input-keyboard") and file paths — when the
    // original was a path, the provider leaves it as "image://icon//path/to/img"
    // (double slash): we tell both cases apart so as not to break the provider.
    readonly property string iconUrlName: isIconUrl ? ("" + md.image).slice(("image://icon/").length) : ""
    // was the icon actually a file path (double slash)?
    readonly property bool isPathIcon: iconUrlName.length > 0 && iconUrlName.charAt(0) === "/"

    readonly property string iconPath: resolvedIconPath
    readonly property real iconSize: (compact ? 34 : 40) * s

    // glyph fallback: heuristic from the summary (Icons singleton, caelestia style)
    readonly property string fallbackGlyph: {
        if (!md) return Icons.iBell
        return Icons.getNotifIcon(md.summary, md.urgency)
    }

    implicitHeight: glass.implicitHeight + 24 * s
    implicitWidth: 320 * s
    Behavior on implicitHeight { Anim { type: Anim.DefaultSpatial } }

    // ---- swipe to dismiss (history) ----
    // Locked to the pointer while dragging; on release it either flies out in
    // the drag direction and then closes, or springs back.
    property real swipeX: 0
    property bool leaving: false
    readonly property real swipeProgress: width > 0 ? Math.min(1, Math.abs(swipeX) / width) : 0
    readonly property bool hovered: cardHover.hovered || closeArea.activeFocus
    opacity: 1 - 0.75 * swipeProgress
    transform: Translate { x: card.swipeX }

    function requestClose(direction) {
        if (leaving || compact) return
        leaving = true
        if (Flags.reduceMotion) { swipeX = 0; closeRequested(); return }
        settle.stop()
        flyOut.to = (direction < 0 ? -1 : 1) * (width + 24 * s)
        flyOut.restart()
    }
    NumberAnimation {
        id: flyOut
        target: card; property: "swipeX"
        duration: Motion.fast; easing.type: Motion.easeStandard
        onFinished: card.closeRequested()
    }
    NumberAnimation {
        id: settle
        target: card; property: "swipeX"; to: 0
        duration: Motion.standard; easing.type: Easing.OutBack; easing.overshoot: 1.1
    }
    HoverHandler { id: cardHover; enabled: !card.compact }
    DragHandler {
        id: swipe
        enabled: !card.compact && !card.leaving
        target: null
        xAxis.enabled: true
        yAxis.enabled: false
        cursorShape: active ? Qt.ClosedHandCursor : Qt.ArrowCursor
        onActiveChanged: {
            if (active) { settle.stop(); return }
            const fling = Math.abs(centroid.velocity.x) > 900 * card.s
                && Math.sign(centroid.velocity.x) === Math.sign(card.swipeX)
            if (Math.abs(card.swipeX) > card.width * 0.35 || fling) card.requestClose(card.swipeX)
            else if (Flags.reduceMotion) card.swipeX = 0
            else settle.restart()
        }
        onTranslationChanged: if (active) card.swipeX = translation.x
    }

    // ---- expand/collapse ----
    property bool expanded: false
    // Clip only while the height eases: a permanent clip would also trim the
    // close button's enlarged hit area at the glass edge.
    property bool resizing: false
    onExpandedChanged: { resizing = true; resizeHold.restart() }
    Timer { id: resizeHold; interval: Motion.standardLarge + 40; onTriggered: card.resizing = false }
    readonly property int bodyMaxLines: card.expanded ? 20 : 3
    readonly property bool bodyTruncated: card.md && card.md.body
        && card.md.body.length > 120

    Component.onCompleted: if (md) lockRequested(md, card)
    Component.onDestruction: if (md) unlockRequested(md, card)


    // ---- glass body ----
    Rectangle {
        id: body
        anchors.fill: parent
        radius: Motion.rTile
        // Tonal card (DIRECCION.md): no border or shadow of its own; only the urgent one gets an accent ring.
        color: Theme.tonalFill
        border.width: critical ? Theme.borderHairline : 0
        border.color: Qt.alpha(Theme.accent, Theme.alphaCritical)

        InnerGlow {
            anchors.fill: parent
            opacity: critical ? 0.72 : 0
        }

        // medium critical glow (border breathes)
        Rectangle {
            id: glowMid
            anchors.fill: parent; radius: body.radius; color: "transparent"
            border.width: Theme.borderEmphasis * card.s
            border.color: Qt.alpha(Theme.accent, 0)
            visible: critical
            SequentialAnimation {
                running: critical && card.visible && !Flags.reduceMotion; loops: Animation.Infinite
                ColorAnimation { target: glowMid.border; property: "color"; from: Qt.alpha(Theme.accent, Theme.alphaTransparent); to: Qt.alpha(Theme.accent, Theme.alphaSelected); duration: Math.round(Motion.breathe * 0.6); easing.type: Motion.easeBreathe }
                ColorAnimation { target: glowMid.border; property: "color"; from: Qt.alpha(Theme.accent, Theme.alphaSelected); to: Qt.alpha(Theme.accent, Theme.alphaTransparent); duration: Math.round(Motion.breathe * 0.6); easing.type: Motion.easeBreathe }
                PauseAnimation { duration: Math.round(400 * Motion.mult) }
            }
        }

        // hover wash: the single hover layer for both toast and history
        Rectangle {
            anchors.fill: parent; radius: body.radius
            color: Theme.foreground
            opacity: (card.compact ? ma.containsMouse : card.hovered) ? 0.07 : 0
            Behavior on opacity { Anim { type: Anim.FastEffects } }
        }
    }

    // Toast: the whole card dismisses. History: hover only, presses go to the
    // swipe and to the controls inside.
    MotionArea {
        id: ma
        accessibleName: card.compact ? I18n.tr("Cerrar notificación") : ""
        acceptedButtons: card.compact ? Qt.LeftButton : Qt.NoButton
        hoverWash: false
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: card.compact ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: if (card.compact && card.md) card.dismissRequested()
    }

    // ---- content ----
    ColumnLayout {
        id: glass
        anchors.fill: parent
        anchors.margins: 12 * s
        spacing: Theme.spacingMd * s
        z: 1
        // The card height eases on expand/collapse; the new lines must not
        // spill past the glass while it catches up.
        clip: !card.compact && card.resizing

        RowLayout {
            Layout.fillWidth: true
            spacing: Theme.spacingLg * s

            // ---- icon slot ----
            Item {
                id: iconSlot
                Layout.preferredWidth: card.iconSize
                Layout.preferredHeight: card.iconSize

                // tint circle
                Rectangle {
                    anchors.fill: parent; radius: width / 2
                    gradient: Gradient {
                        orientation: Gradient.Vertical
                        GradientStop { position: 0.0; color: card.critical ? Qt.alpha(Theme.accentStrong, Theme.alphaEmphasis) : Qt.alpha(Theme.accent, Theme.alphaChip) }
                        GradientStop { position: 1.0; color: card.critical ? Qt.alpha(Theme.accentStrong, Theme.alphaGlow) : Qt.alpha(Theme.accent, Theme.alphaSoft) }
                    }
                    border.color: card.critical ? Qt.alpha(Theme.accentStrong, Theme.alphaCritical) : Qt.alpha(Theme.foreground, Theme.alphaSoft)
                    border.width: Theme.borderHairline
                }

                // route 1: image://icon/<name> → Quickshell's IconImage. Only when
                // the icon is a real theme name (NOT a double-slash path).
                IconImage {
                    id: iconImg
                    anchors.centerIn: parent
                    width: card.iconSize * 0.62; height: card.iconSize * 0.62
                    source: card.isIconUrl && !card.isPathIcon ? card.md.image : ""
                    visible: card.isIconUrl && !card.isPathIcon && status === IconImage.Ready
                }
                // route 2: real file path (Spotify artwork, screenshot, etc.)
                Image {
                    id: img
                    anchors.centerIn: parent
                    width: card.iconSize * 0.62; height: card.iconSize * 0.62
                    source: card.iconPath.length > 0 ? card.iconPath : ""
                    fillMode: Image.PreserveAspectFit
                    cache: false; asynchronous: true
                    visible: card.iconPath.length > 0 && status === Image.Ready
                }
                // route 3: glyph fallback (Material Symbols) — when no previous
                // route resolved. Covers nonexistent theme icons and summaries
                // without an icon (keyboard, screenshot without a file, etc.).
                MaterialIcon {
                    compressWithControl: true
                    interaction: ma.motion
                    anchors.centerIn: parent
                    visible: (card.iconPath.length === 0 || img.status !== Image.Ready)
                             && iconImg.status !== IconImage.Ready
                    iconName: card.fallbackGlyph
                    color: card.critical ? Theme.accentStrong : Theme.accent
                    font.pixelSize: card.iconSize * 0.5
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: Theme.spacingXs * s

                // title (summary) + app chip
                RowLayout {
                    Layout.fillWidth: true
                    spacing: Theme.spacingMd * s

                    Text {
                        scale: ma.motion.visualScale
                        transform: Translate { y: -Motion.labelTravel * ma.motion.presence }
                        Layout.fillWidth: true
                        text: card.md.summary || (card.md.appName || "")
                        textFormat: card.md.plainSummary ? Text.PlainText : Text.AutoText
                        color: Theme.foreground
                        font.family: Theme.font
                        font.pixelSize: (card.compact ? 12 : 13) * card.s
                        font.weight: Font.Medium
                        font.letterSpacing: -0.05 * card.s
                        elide: Text.ElideRight
                    }

                    // urgency badge for criticals
                    Rectangle {
                        visible: card.critical && !card.compact
                        Layout.preferredWidth: urgTxt.implicitWidth + 10 * s
                        Layout.preferredHeight: Math.max(16 * s, urgTxt.implicitHeight + 4 * s)
                        Layout.alignment: Qt.AlignVCenter
                        radius: height / 2
                        color: Qt.alpha(Theme.accentStrong, Theme.alphaChip)
                        border.color: Qt.alpha(Theme.accentStrong, Theme.alphaDisabled); border.width: Theme.borderHairline
                        Text {
                            scale: ma.motion.visualScale
                            transform: Translate { y: -Motion.labelTravel * ma.motion.presence }
                            id: urgTxt
                            anchors.centerIn: parent
                            text: I18n.tr("URGENTE")
                            color: Theme.accentStrong
                            font.family: Theme.font; font.pixelSize: Theme.fontSizeCaption * card.s
                            font.weight: Font.Bold
                            font.letterSpacing: 0.6
                        }
                    }

                    // close (history): appears with hover or keyboard focus
                    Rectangle {
                        id: closeButton
                        visible: !card.compact
                        Layout.preferredWidth: 20 * card.s
                        Layout.preferredHeight: 20 * card.s
                        Layout.alignment: Qt.AlignVCenter
                        radius: width / 2
                        opacity: card.hovered || closeArea.containsMouse ? 1 : 0
                        scale: (0.86 + 0.14 * opacity) * closeArea.motion.visualScale
                        color: closeArea.containsMouse ? Qt.alpha(Theme.foreground, Theme.alphaChip) : Qt.alpha(Theme.foreground, Theme.alphaFaint)
                        Behavior on opacity { Anim { type: Anim.FastEffects } }
                        Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeStandard } }
                        MaterialIcon {
                            anchors.centerIn: parent
                            iconName: Icons.iClose
                            color: closeArea.containsMouse ? Theme.foreground : Theme.iconSecondary
                            font.pixelSize: 13 * card.s
                        }
                        MotionArea {
                            id: closeArea
                            objectName: "notificationClose"
                            anchors.fill: parent
                            anchors.margins: -4 * card.s
                            enabled: !card.compact && !card.leaving
                            feedbackEnabled: false
                            accessibleName: I18n.tr("Descartar notificación")
                            onClicked: card.requestClose(1)
                        }
                    }
                }

                // app · time
                Text {
                    scale: ma.motion.visualScale
                    transform: Translate { y: -Motion.labelTravel * ma.motion.presence }
                    Layout.fillWidth: true
                    visible: text.length > 0
                    text: {
                        var app = card.md.appName || ""
                        return app.length > 0 ? (app + "  ·  " + card.md.timeStr) : card.md.timeStr
                    }
                    color: Theme.iconSecondary
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSizeLabel * card.s
                    font.letterSpacing: 0.1 * card.s
                    elide: Text.ElideRight
                }

                // body with expand/collapse
                Text {
                    scale: ma.motion.visualScale
                    transform: Translate { y: -Motion.labelTravel * ma.motion.presence }
                    id: bodyText
                    Layout.fillWidth: true
                    visible: text.length > 0
                    text: card.md.body
                    color: Theme.iconSecondary
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSizeSmall * card.s
                    textFormat: card.md.bodyIsRich ? Text.RichText : Text.PlainText
                    wrapMode: card.compact ? Text.NoWrap : Text.WrapAtWordBoundaryOrAnywhere
                    maximumLineCount: card.compact ? 1 : card.bodyMaxLines
                    elide: Text.ElideRight
                    onLinkActivated: function(link) {
                        if (card.compact) return
                        card.linkRequested(link)
                    }
                }

                // expand toggle
                Text {
                    scale: ma.motion.visualScale
                    transform: Translate { y: -Motion.labelTravel * ma.motion.presence }
                    Layout.fillWidth: true
                    visible: !card.compact && card.bodyTruncated
                    text: card.expanded ? I18n.tr("mostrar menos") : "···"
                    color: Qt.alpha(Theme.accent, Theme.alphaIconSec)
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSizeLabel * card.s
                    font.weight: Font.Medium
                    MotionArea {
                        accessibleName: card.expanded ? I18n.tr("Mostrar menos") : I18n.tr("Expandir notificación")
                        anchors.fill: parent
                        anchors.margins: -4 * s
                        cursorShape: Qt.PointingHandCursor
                        onClicked: card.expanded = !card.expanded
                    }
                }
            }
        }

        // actions (full mode only)
        RowLayout {
            Layout.fillWidth: true
            spacing: Theme.spacingMd * s
            visible: !card.compact && card.md && card.md.actions.length > 0
            Repeater {
                model: card.md ? card.md.actions : []
                delegate: Rectangle {
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.preferredHeight: 28 * card.s
                    radius: Theme.radiusSm * card.s
                    color: act.containsMouse ? Qt.alpha(Theme.accent, Theme.alphaChip) : Qt.alpha(Theme.foreground, Theme.alphaFaint)
                    border.color: Qt.alpha(Theme.foreground, Theme.alphaSoft); border.width: Theme.borderHairline
                    transformOrigin: Item.Center
                    Behavior on color { ColorAnimation { duration: Motion.fast; easing.type: Motion.easeStandard } }

                    MotionArea {
                        id: act
                        objectName: "notificationAction"
        accessibleName: modelData.text || I18n.tr("Acción de notificación")
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (modelData) card.actionRequested(modelData)
                    }

                    Text {
                        scale: act.motion.visualScale
                        transform: Translate { y: -Motion.labelTravel * act.motion.presence }
                        anchors.centerIn: parent
                        text: modelData.text || ""
                        color: Theme.foreground
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSizeSmall * card.s
                        font.weight: Font.Medium
                        elide: Text.ElideRight
                    }

}
            }
        }
    }
}
