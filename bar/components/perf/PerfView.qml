pragma ComponentBehavior: Bound
import QtQuick
import "../../Singletons"
import ".."
import "PerfFormat.js" as Fmt

// Performance Center: sidebar of pages and the shared sampler. Composition level: it owns
// the PerfSampler and hands it to the pages, which only read from it. Pages stay instantiated
// (selection, scroll and histories survive switching) and only the visible one animates.
Item {
    id: root

    property bool active: true
    property string currentPage: "overview"
    readonly property var pages: ["overview", "processes", "shell"]
    readonly property int pageIndex: Math.max(0, pages.indexOf(currentPage))
    readonly property alias sampler: perfSampler
    signal closeRequested()

    PerfSampler {
        id: perfSampler
        active: root.active
        wantProcesses: root.currentPage === "processes"
        summaryOnly: root.currentPage === "overview"
    }

    function goTo(name) { if (pages.indexOf(name) >= 0) currentPage = name }

    Keys.onPressed: e => {
        const ctrl = (e.modifiers & Qt.ControlModifier) !== 0
        e.accepted = true
        if (ctrl && e.key === Qt.Key_1) goTo("overview")
        else if (ctrl && e.key === Qt.Key_2) goTo("processes")
        else if (ctrl && e.key === Qt.Key_3) goTo("shell")
        else if (ctrl && e.key === Qt.Key_Tab) goTo(pages[(pageIndex + 1) % pages.length])
        else if (ctrl && e.key === Qt.Key_W) closeRequested()
        else if (ctrl && e.key === Qt.Key_P || e.key === Qt.Key_Pause) perfSampler.paused = !perfSampler.paused
        else if (ctrl && e.key === Qt.Key_F) { goTo("processes"); processesPage.focusSearch() }
        else if (e.key === Qt.Key_Escape && currentPage !== "processes") closeRequested()
        else e.accepted = false
    }

    Component.onCompleted: forceActiveFocus()

    Rectangle {
        id: glass
        objectName: "glass"
        anchors.fill: parent
        // The Bead draws the glass and the materialize; this is only the layout frame.
        color: "transparent"

        // ---- sidebar ------------------------------------------------------------
        Item {
            id: side
            width: 196
            height: parent.height

            // One highlight glides between tabs instead of each tab fading its own fill.
            property real hlY: -1
            property bool hlReady: false
            Rectangle {
                id: navHighlight
                visible: side.hlY >= 0
                x: navCol.x
                y: side.hlY
                width: navCol.width
                height: 34
                radius: Theme.radiusSm
                color: Qt.alpha(Theme.accent, Theme.alphaFaint * 2)
                Behavior on y {
                    enabled: side.hlReady && !Flags.reduceMotion
                    NumberAnimation { duration: Motion.standard; easing.type: Easing.OutCubic }
                }
                Rectangle {
                    x: 0
                    anchors.verticalCenter: parent.verticalCenter
                    width: 3; height: 16; radius: 1.5
                    color: Theme.accent
                }
            }

            Column {
                id: navCol
                x: Theme.spacingMd
                y: Theme.spacingXl + 4
                width: parent.width - 2 * Theme.spacingMd
                spacing: 2

                Text {
                    x: Theme.spacingXl
                    text: I18n.tr("Rendimiento")
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSizeTitle
                    font.weight: Font.DemiBold
                    color: Theme.foreground
                }
                Item { width: 1; height: Theme.spacingXl }

                Repeater {
                    model: [
                        { name: "overview", icon: "monitoring", label: I18n.tr("Resumen"), key: "Ctrl+1" },
                        { name: "processes", icon: "list", label: I18n.tr("Procesos"), key: "Ctrl+2" },
                        { name: "shell", icon: "deployed_code", label: "Azog", key: "Ctrl+3" }
                    ]
                    delegate: Rectangle {
                        id: tab
                        required property var modelData
                        readonly property bool current: root.currentPage === modelData.name
                        width: parent.width
                        height: 34
                        radius: Theme.radiusSm
                        color: !current && tabArea.containsMouse ? Qt.alpha(Theme.foreground, Theme.alphaFaint) : "transparent"
                        function place() { if (current) side.hlY = navCol.y + y }
                        onCurrentChanged: place()
                        onYChanged: place()
                        Component.onCompleted: { place(); Qt.callLater(() => side.hlReady = true) }
                        Behavior on color { enabled: !Flags.reduceMotion; ColorAnimation { duration: Motion.fast } }
                        Accessible.role: Accessible.PageTab
                        Accessible.name: modelData.label
                        Text {
                            id: tabGlyph
                            x: Theme.spacingXl
                            anchors.verticalCenter: parent.verticalCenter
                            text: tab.modelData.icon
                            font.family: "Material Symbols Rounded"
                            font.pixelSize: 20
                            color: tab.current ? Theme.accent : Qt.alpha(Theme.foreground, Theme.alphaIconSec)
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            x: tabGlyph.x + tabGlyph.width + Theme.spacingMd
                            text: tab.modelData.label
                            font.family: Theme.font
                            font.pixelSize: Theme.fontSizeSmall
                            color: Theme.foreground
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.right: parent.right
                            anchors.rightMargin: Theme.spacingMd
                            text: tab.modelData.key
                            visible: tabArea.containsMouse
                            font.family: Theme.font
                            font.pixelSize: Theme.fontSizeCaption
                            color: Qt.alpha(Theme.foreground, Theme.alphaDisabled)
                        }
                        MouseArea {
                            id: tabArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.goTo(tab.modelData.name)
                        }
                    }
                }
            }

            // Footer: sampling state and the monitor's own measured cost.
            Column {
                x: Theme.spacingXl + Theme.spacingMd
                anchors.bottom: parent.bottom
                anchors.bottomMargin: Theme.spacingXl
                width: parent.width - x - Theme.spacingMd
                spacing: 3

                Row {
                    spacing: Theme.spacingSm
                    Rectangle {
                        id: liveDot
                        width: 7; height: 7; radius: 3.5
                        anchors.verticalCenter: parent.verticalCenter
                        color: perfSampler.error.length ? Theme.error
                             : perfSampler.paused ? Qt.alpha(Theme.foreground, Theme.alphaDisabled) : Theme.accent
                        opacity: !perfSampler.paused && perfSampler.inFlight && !Flags.reduceMotion ? 0.55 : 1
                        Behavior on opacity { enabled: !Flags.reduceMotion; NumberAnimation { duration: Motion.fast } }
                    }
                    Text {
                        text: perfSampler.error.length ? I18n.tr("Sin datos")
                            : perfSampler.paused ? I18n.tr("En pausa")
                            : perfSampler.stale ? I18n.tr("Retrasado")
                            : I18n.tr("Cada %1 s").arg(perfSampler.interval / 1000)
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSizeCaption
                        color: Qt.alpha(Theme.foreground, Theme.alphaIconSec)
                    }
                }
                Text {
                    width: parent.width
                    wrapMode: Text.WordWrap
                    visible: perfSampler.error.length > 0
                    text: perfSampler.error
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSizeCaption
                    color: Theme.error
                }
                Text {
                    width: parent.width
                    elide: Text.ElideRight
                    readonly property var s: perfSampler.latest ? perfSampler.latest.sampler : null
                    text: s ? I18n.tr("Monitor: %1 CPU · %2").arg(Fmt.percent(s.cpu, 2)).arg(Fmt.bytes(s.rss)) : " "
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSizeCaption
                    font.features: { "tnum": 1 }
                    color: Qt.alpha(Theme.foreground, Theme.alphaDisabled)
                    PerfHint { text: I18n.tr("Coste medido del muestreador (proceso aparte): CPU de toda la máquina y memoria residente.") }
                }
                Text {
                    text: I18n.tr("Ctrl+P pausa · Ctrl+W cierra")
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSizeCaption
                    color: Qt.alpha(Theme.foreground, Theme.alphaDisabled)
                }
            }
        }

        Rectangle {
            x: side.width
            y: Theme.spacingXl
            width: 1
            height: parent.height - 2 * Theme.spacingXl
            color: Qt.alpha(Theme.foreground, Theme.alphaHair)
        }

        // ---- pages ----------------------------------------------------------------
        // Switching: the outgoing page fades while the incoming one fades in and settles a few px
        // in the direction of travel (Motion.standard). reduceMotion: crossfade only.
        Item {
            id: pagesArea
            x: side.width + 1
            width: parent.width - x
            height: parent.height
            clip: true

            PerfOverviewPage {
                id: overviewPage
                sampler: perfSampler
                anchors.fill: parent
                shown: root.pageIndex === 0
                direction: root.pageIndex > 0 ? -1 : 1
            }
            PerfProcessesPage {
                id: processesPage
                sampler: perfSampler
                anchors.fill: parent
                shown: root.pageIndex === 1
                direction: root.pageIndex > 1 ? -1 : 1
                onCloseRequested: root.closeRequested()
            }
            PerfShellPage {
                id: shellPage
                sampler: perfSampler
                anchors.fill: parent
                shown: root.pageIndex === 2
                direction: root.pageIndex > 2 ? -1 : 1
            }
        }
    }

    onCurrentPageChanged: if (currentPage === "processes") Qt.callLater(processesPage.focusList)
}
