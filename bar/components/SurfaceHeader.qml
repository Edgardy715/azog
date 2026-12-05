pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import "../Singletons"
import "../"

/**
 * Isla · SurfaceHeader. Unified surface header: large DemiBold title
 * (same hierarchy as Clipboard, Sound and Connectivity) + trailing (counter
 * chip, text or action). No decorative icon: the title leads.
 * With a subtle animated entrance (opacity + translate) when `entered`.
 *
 * Props:
 *   title    — main text
 *   subtitle — small text below (optional)
 *   s        — host scale
 *   entered  — entrance animation gate (surfaces: turns on post-morph)
 *   delay    — stagger delay in ms
 *   trailing — optional component (chip/icon) on the right
 */
Item {
    id: root

    property string title: ""
    property string subtitle: ""
    property real s: 1
    property bool entered: true
    property int delay: 0
    property Component trailing: null

    implicitHeight: Math.max(32 * root.s, labels.implicitHeight)
    opacity: root.entered ? 1 : 0
    visible: opacity > 0.01
    transform: Translate {
        id: entryT
        y: root.entered ? 0 : 8 * root.s
        Behavior on y { enabled: !Flags.reduceMotion; Anim { type: Anim.EmphasizedIn } }
    }
    Behavior on opacity { enabled: !Flags.reduceMotion; Anim { type: Anim.EmphasizedIn } }

    RowLayout {
        anchors.fill: parent
        spacing: Theme.spacingMd * root.s

        ColumnLayout {
            id: labels
            readonly property bool pullGrabZone: true
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            spacing: Theme.spacingXxs * root.s
            Layout.alignment: Qt.AlignVCenter
            Text {
                Layout.fillWidth: true
                text: root.title
                color: Theme.foreground
                font.family: Theme.font
                font.pixelSize: Theme.fontSizeDisplayLg * root.s
                font.weight: Font.DemiBold
                font.letterSpacing: -0.3 * root.s
                elide: Text.ElideRight
            }
            Text {
                Layout.fillWidth: true
                text: root.subtitle
                color: Theme.iconSecondary
                font.family: Theme.font
                font.pixelSize: Theme.fontSizeSmall * root.s
                visible: root.subtitle.length > 0
                elide: Text.ElideRight
            }
        }

        Loader {
            sourceComponent: root.trailing
            active: root.trailing !== null
        }
    }
}
