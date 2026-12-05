pragma ComponentBehavior: Bound
import QtQuick
import "../../Singletons"
import "PerfFormat.js" as Fmt

// Azog's own footprint. Every figure says where it comes from: measured (read from /proc for the
// quickshell process and its children), derived (computed from measured values) or not measured
// (the sampler has no source for it; shown as such, never estimated).
PerfPage {
    id: page

    readonly property var sh: sampler ? sampler.shellDetails : null
    readonly property var mon: sampler && sampler.latest ? sampler.latest.sampler : null
    readonly property bool alive: !!sh && sh.alive
    readonly property real pad: Theme.spacingXl + 4
    readonly property real gap: Theme.spacingMd
    readonly property real colW: (stack.width - gap) / 2

    // Small "source" tag used beside each figure: measured / derived / not measured.
    component Source: Rectangle {
        id: srcPill
        property string kind: "measured"
        readonly property color tone: kind === "none" ? Theme.error : kind === "derived" ? Theme.accent
                                                       : Qt.alpha(Theme.foreground, Theme.alphaIconSec)
        width: srcText.implicitWidth + 2 * Theme.spacingMd
        height: 18
        radius: height / 2
        color: kind === "measured" ? Qt.alpha(Theme.foreground, Theme.alphaFaint) : Qt.alpha(tone, Theme.alphaSoft)
        border.width: kind === "none" ? 1 : 0
        border.color: Qt.alpha(Theme.error, 0.45)
        Text {
            id: srcText
            anchors.centerIn: parent
            text: srcPill.kind === "measured" ? I18n.tr("medido") : srcPill.kind === "derived" ? I18n.tr("derivado") : I18n.tr("sin medir")
            font.family: Theme.font
            font.pixelSize: Theme.fontSizeCaption - 1
            font.weight: Font.Medium
            color: srcPill.tone
        }
    }
    component Fact: Item {
        id: fact
        property string label: ""
        property string value: ""
        property string kind: "measured"
        property string hint: ""
        property bool last: false
        width: parent ? parent.width : 0
        height: 28
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: fact.label
            font.family: Theme.font
            font.pixelSize: Theme.fontSizeSmall
            color: Qt.alpha(Theme.foreground, Theme.alphaIconSec)
        }
        Text {
            anchors.right: srcSlot.left
            anchors.rightMargin: Theme.spacingMd
            anchors.verticalCenter: parent.verticalCenter
            text: fact.value
            textFormat: Text.PlainText
            font.family: Theme.font
            font.pixelSize: Theme.fontSizeSmall
            font.weight: Font.Medium
            font.features: { "tnum": 1 }
            color: fact.kind === "none" ? Qt.alpha(Theme.foreground, Theme.alphaDisabled) : Theme.foreground
        }
        Item {
            id: srcSlot
            width: 64; height: parent.height
            anchors.right: parent.right
            Source { kind: fact.kind; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter }
        }
        Rectangle {
            visible: !fact.last
            anchors.bottom: parent.bottom
            width: parent.width; height: 1
            color: Qt.alpha(Theme.foreground, Theme.alphaFaint)
        }
        PerfHint { text: fact.hint; enabled: fact.hint.length > 0 }
    }

    Flickable {
        anchors.fill: parent
        contentHeight: stack.height + 2 * page.pad
        boundsBehavior: Flickable.StopAtBounds
        clip: true

        Column {
            id: stack
            x: page.pad
            y: page.pad
            width: parent.width - 2 * page.pad
            spacing: page.gap

            Row {
                spacing: Theme.spacingMd
                Text {
                    text: "Azog"
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSizeHead
                    font.weight: Font.DemiBold
                    color: Theme.foreground
                }
                Text {
                    anchors.baseline: parent.children[0].baseline
                    text: !page.sh ? "" : page.alive
                          ? I18n.tr("PID %1 · activo hace %2").arg(page.sh.pid).arg(Fmt.duration(Date.now() / 1000 - page.sh.started))
                          : I18n.tr("No se encontró el proceso de Azog (PID %1)").arg(page.sh.pid)
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSizeCaption
                    font.features: { "tnum": 1 }
                    color: page.sh && !page.alive ? Theme.error : Qt.alpha(Theme.foreground, Theme.alphaDisabled)
                }
            }

            Row {
                spacing: page.gap
                PerfCard {
                    width: page.colW; height: 168
                    label: I18n.tr("CPU de Azog")
                    icon: "memory"
                    value: Fmt.percent(page.alive ? page.sh.cpu : null, 1)
                    caption: I18n.tr("Porcentaje de toda la máquina · con ayudantes %1").arg(Fmt.percent(page.alive ? page.sh.treeCpu : null, 1))
                    hint: I18n.tr("Tiempo de CPU del proceso quickshell entre dos muestras, dividido entre todos los núcleos. «Con ayudantes» suma sus procesos hijos.")
                    PerfGraph {
                        anchors.fill: parent
                        values: page.sampler ? page.sampler.shellCpuHistory : []
                        maxValue: Math.max(5, Fmt.niceMax(values, 5))
                        color: Theme.accent
                    }
                }
                PerfCard {
                    width: page.colW; height: 168
                    readonly property bool pss: page.alive && !Fmt.missing(page.sh.pss)
                    label: pss ? I18n.tr("Memoria de Azog (PSS)") : I18n.tr("Memoria de Azog (RSS)")
                    icon: "memory_alt"
                    tint: Theme.accentAlt
                    value: Fmt.bytes(page.alive ? (pss ? page.sh.pss : page.sh.mem) : null)
                    caption: I18n.tr("Residente %1 · con ayudantes %2").arg(Fmt.bytes(page.alive ? page.sh.mem : null)).arg(Fmt.bytes(page.alive ? page.sh.treeMem : null))
                    hint: I18n.tr("PSS reparte las páginas compartidas entre los procesos que las usan; es la mejor medida de lo que Azog añade. Si no se puede leer se muestra RSS, que cuenta también las bibliotecas compartidas.")
                    PerfGraph {
                        anchors.fill: parent
                        values: page.sampler ? page.sampler.shellMemHistory : []
                        maxValue: 0
                        autoFloor: 64 * 1024 * 1024
                        color: Theme.accentAlt
                    }
                }
            }

            Row {
                spacing: page.gap
                PerfCard {
                    id: procCard
                    width: page.colW
                    height: procFacts.height + headerHeight + 3 * Theme.spacingMd
                    label: I18n.tr("Proceso")
                    icon: "deployed_code"
                    Column {
                        id: procFacts
                        width: parent.width
                        Fact { label: I18n.tr("Hilos"); value: page.alive ? String(page.sh.threads) : "—" }
                        Fact {
                            label: I18n.tr("Archivos abiertos")
                            value: page.alive && !Fmt.missing(page.sh.fds) ? String(page.sh.fds) : "—"
                            kind: page.alive && Fmt.missing(page.sh.fds) ? "none" : "measured"
                        }
                        Fact {
                            label: I18n.tr("Leído de disco")
                            value: page.alive && page.sh.io ? Fmt.bytes(page.sh.io.read_bytes) : "—"
                            kind: page.alive && !page.sh.io ? "none" : "measured"
                            hint: I18n.tr("Bytes que el proceso hizo leer al almacenamiento desde que arrancó (/proc/PID/io). Lo servido desde caché no cuenta.")
                        }
                        Fact {
                            label: I18n.tr("Escrito a disco")
                            value: page.alive && page.sh.io ? Fmt.bytes(page.sh.io.write_bytes) : "—"
                            kind: page.alive && !page.sh.io ? "none" : "measured"
                        }
                        Fact {
                            label: I18n.tr("Tiempo activo")
                            value: page.alive ? Fmt.duration(Date.now() / 1000 - page.sh.started) : "—"
                            kind: "derived"
                            hint: I18n.tr("Calculado a partir de la hora de inicio del proceso.")
                        }
                        Fact {
                            label: I18n.tr("Tiempo por fotograma")
                            value: "—"
                            kind: "none"
                            last: true
                            hint: I18n.tr("El muestreador lee /proc y no puede ver el render de Qt. Para medirlo usa qmlprofiler o QSG_RENDER_TIMING=1.")
                        }
                    }
                }
                PerfCard {
                    width: page.colW
                    height: procCard.height
                    label: I18n.tr("Coste de medir")
                    icon: "speed"
                    tint: Theme.accentStrong
                    value: Fmt.percent(page.mon ? page.mon.cpu : null, 2)
                    valuePixelSize: Theme.fontSizeTitle
                    caption: I18n.tr("CPU del muestreador · %1 de memoria").arg(Fmt.bytes(page.mon ? page.mon.rss : null))
                    hint: I18n.tr("Lo que cuesta medir. El muestreador es un proceso aparte que sólo vive mientras esta ventana está abierta; su CPU es el porcentaje de toda la máquina entre dos muestras.")
                    Column {
                        width: parent.width
                        Fact {
                            label: I18n.tr("Tiempo de una muestra")
                            value: page.mon && !Fmt.missing(page.mon.ms) ? page.mon.ms.toFixed(1) + " ms" : "—"
                            hint: I18n.tr("Lo que tarda el muestreador en leer /proc, /sys y la GPU para una muestra.")
                        }
                        Fact {
                            label: I18n.tr("Latencia hasta la interfaz")
                            value: page.sampler && page.sampler.lastLatencyMs >= 0 ? page.sampler.lastLatencyMs.toFixed(0) + " ms" : "—"
                            hint: I18n.tr("Desde que la interfaz pide una muestra hasta que la recibe. Incluye el tiempo de la muestra.")
                        }
                        Fact {
                            label: I18n.tr("Muestras recibidas")
                            value: page.sampler ? String(page.sampler.samples) : "—"
                            last: true
                        }
                    }
                }
            }

            PerfCard {
                id: helperCard
                width: stack.width
                height: helperList.height + headerHeight + 3 * Theme.spacingMd
                readonly property var helpers: page.alive ? page.sh.helpers || [] : []
                label: I18n.tr("Ayudantes")
                icon: "account_tree"
                caption: helpers.length ? I18n.tr("%1 procesos hijos de Azog").arg(helpers.length) : I18n.tr("Azog no tiene procesos hijos ahora mismo")
                hint: I18n.tr("Procesos que Azog ha lanzado (scripts, reproductores, el muestreador…). Se descubren recorriendo el árbol de procesos, no con una lista fija.")
                Column {
                    id: helperList
                    width: parent.width
                    readonly property real colW: 70
                    readonly property real maxCpu: {
                        let m = 1
                        for (const h of helperCard.helpers) if (!Fmt.missing(h.cpu)) m = Math.max(m, h.cpu)
                        return m
                    }
                    Item {
                        visible: helperCard.helpers.length > 0
                        width: parent.width; height: 22
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: I18n.tr("Proceso")
                            font.family: Theme.font
                            font.pixelSize: Theme.fontSizeCaption
                            color: Qt.alpha(Theme.foreground, Theme.alphaDisabled)
                        }
                        Row {
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            Repeater {
                                model: ["PID", "CPU", "", I18n.tr("Memoria")]
                                delegate: Text {
                                    required property string modelData
                                    required property int index
                                    width: index === 2 ? 60 : helperList.colW
                                    horizontalAlignment: Text.AlignRight
                                    text: modelData
                                    font.family: Theme.font
                                    font.pixelSize: Theme.fontSizeCaption
                                    color: Qt.alpha(Theme.foreground, Theme.alphaDisabled)
                                }
                            }
                        }
                        Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Qt.alpha(Theme.foreground, Theme.alphaHair) }
                    }
                    Repeater {
                        // A count, not the array: every sample brings a new array, which would rebuild
                        // the rows each second (closing their hints and cutting the bar animation).
                        model: helperCard.helpers.length
                        delegate: Item {
                            id: hrow
                            required property int index
                            readonly property var info: helperCard.helpers[index] || {}
                            readonly property bool isSampler: /perf_sampler\.py|azog-perf-sampler/.test(info.cmd || "")
                            width: helperList.width
                            height: 30
                            Row {
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: Theme.spacingMd
                                width: parent.width - 3 * helperList.colW - 60 - Theme.spacingMd
                                Text {
                                    id: hname
                                    width: Math.min(implicitWidth, parent.width - (tag.visible ? tag.width + Theme.spacingMd : 0))
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: hrow.info.name
                                    textFormat: Text.PlainText
                                    elide: Text.ElideRight
                                    font.family: Theme.font
                                    font.pixelSize: Theme.fontSizeSmall
                                    color: Theme.foreground
                                    PerfHint { text: hrow.info.cmd }
                                }
                                Rectangle {
                                    id: tag
                                    visible: hrow.isSampler
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: tagText.implicitWidth + 2 * Theme.spacingMd
                                    height: 18
                                    radius: height / 2
                                    color: Qt.alpha(Theme.accent, Theme.alphaSoft)
                                    Text {
                                        id: tagText
                                        anchors.centerIn: parent
                                        text: I18n.tr("este panel")
                                        font.family: Theme.font
                                        font.pixelSize: Theme.fontSizeCaption - 1
                                        font.weight: Font.Medium
                                        color: Theme.accent
                                    }
                                }
                            }
                            Row {
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                Text {
                                    width: helperList.colW
                                    horizontalAlignment: Text.AlignRight
                                    text: String(hrow.info.pid)
                                    font.family: Theme.font
                                    font.pixelSize: Theme.fontSizeCaption
                                    font.features: { "tnum": 1 }
                                    color: Qt.alpha(Theme.foreground, Theme.alphaDisabled)
                                }
                                Text {
                                    width: helperList.colW
                                    horizontalAlignment: Text.AlignRight
                                    text: Fmt.percent(hrow.info.cpu, 1)
                                    font.family: Theme.font
                                    font.pixelSize: Theme.fontSizeCaption
                                    font.features: { "tnum": 1 }
                                    color: Theme.foreground
                                }
                                Item {
                                    width: 60; height: 4
                                    anchors.verticalCenter: parent.verticalCenter
                                    Rectangle {
                                        x: Theme.spacingMd
                                        width: parent.width - Theme.spacingMd; height: 4; radius: 2
                                        color: Qt.alpha(Theme.foreground, Theme.alphaSoft)
                                        Rectangle {
                                            height: parent.height; radius: 2
                                            width: Fmt.missing(hrow.info.cpu) ? 0
                                                   : Math.max(hrow.info.cpu > 0 ? 2 : 0, parent.width * hrow.info.cpu / helperList.maxCpu)
                                            color: hrow.isSampler ? Theme.accentStrong : Theme.accent
                                            Behavior on width { enabled: !Flags.reduceMotion; NumberAnimation { duration: Motion.standard; easing.type: Easing.OutCubic } }
                                        }
                                    }
                                }
                                Text {
                                    width: helperList.colW
                                    horizontalAlignment: Text.AlignRight
                                    text: Fmt.bytes(hrow.info.mem)
                                    font.family: Theme.font
                                    font.pixelSize: Theme.fontSizeCaption
                                    font.features: { "tnum": 1 }
                                    color: Qt.alpha(Theme.foreground, Theme.alphaIconSec)
                                }
                            }
                            Rectangle {
                                visible: hrow.index < helperCard.helpers.length - 1
                                anchors.bottom: parent.bottom
                                width: parent.width; height: 1
                                color: Qt.alpha(Theme.foreground, Theme.alphaFaint)
                            }
                        }
                    }
                }
            }

            Row {
                spacing: Theme.spacingLg
                topPadding: Theme.spacingSm
                Repeater {
                    model: [["measured", I18n.tr("leído del sistema en cada muestra")],
                            ["derived", I18n.tr("calculado a partir de medidas")],
                            ["none", I18n.tr("sin fuente fiable; no se estima")]]
                    delegate: Row {
                        required property var modelData
                        spacing: Theme.spacingSm
                        Source { kind: parent.modelData[0]; anchors.verticalCenter: parent.verticalCenter }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: parent.modelData[1]
                            font.family: Theme.font
                            font.pixelSize: Theme.fontSizeCaption
                            color: Qt.alpha(Theme.foreground, Theme.alphaDisabled)
                        }
                    }
                }
            }
        }
    }
}
