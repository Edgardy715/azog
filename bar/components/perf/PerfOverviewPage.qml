pragma ComponentBehavior: Bound
import QtQuick
import "../../Singletons"
import "PerfFormat.js" as Fmt

// Overview: CPU, memory, GPU, network and disk with their histories. Every value comes from the
// latest sample; a missing reading shows "—" (never 0) and graphs draw it as a gap.
PerfPage {
    id: page

    readonly property var s: sampler ? sampler.latest : null
    readonly property var cpu: s ? s.cpu : null
    readonly property var mem: s ? s.mem : null
    readonly property var gpu: {
        const list = s ? s.gpus || [] : []
        return list.find(g => g.util !== null && g.util !== undefined) || list.find(g => g.power !== "suspended") || list[0] || null
    }
    readonly property var sys: s ? s.system : null
    readonly property real gap: Theme.spacingXl
    readonly property real half: (grid.width - gap) / 2

    // Small tonal chip for a fact about the machine; hidden when it has nothing to say.
    component Chip: Rectangle {
        id: chip
        property string icon: ""
        property string text: ""
        property string tip: ""
        visible: text.length > 0
        width: chipRow.implicitWidth + 2 * Theme.spacingMd
        height: 24
        radius: height / 2
        color: Theme.tonalFill
        Row {
            id: chipRow
            anchors.centerIn: parent
            spacing: Theme.spacingSm
            Text { text: chip.icon; font.family: "Material Symbols Rounded"; font.pixelSize: 14; color: Qt.alpha(Theme.foreground, Theme.alphaIconSec); anchors.verticalCenter: parent.verticalCenter }
            Text { text: chip.text; textFormat: Text.PlainText; font.family: Theme.font; font.pixelSize: Theme.fontSizeCaption; color: Qt.alpha(Theme.foreground, Theme.alphaIconSec); anchors.verticalCenter: parent.verticalCenter }
        }
        PerfHint { text: chip.tip; enabled: chip.tip.length > 0 }
    }
    // Series key: coloured swatch matching a graph line, its name, its value and an optional sub-line.
    component Series: Column {
        id: series
        property color tint: Theme.accent
        property string label: ""
        property string value: "—"
        property string sub: ""
        spacing: 1
        Row {
            spacing: Theme.spacingSm
            Rectangle { width: 8; height: 8; radius: 4; color: series.tint; anchors.verticalCenter: parent.verticalCenter }
            Text { text: series.label; font.family: Theme.font; font.pixelSize: Theme.fontSizeCaption; color: Qt.alpha(Theme.foreground, Theme.alphaIconSec) }
        }
        Text { text: series.value; font.family: Theme.font; font.pixelSize: Theme.fontSizeTitle; font.weight: Font.DemiBold; font.features: { "tnum": 1 }; color: Theme.foreground }
        Text { visible: series.sub.length > 0; text: series.sub; font.family: Theme.font; font.pixelSize: Theme.fontSizeCaption; font.features: { "tnum": 1 }; color: Qt.alpha(Theme.foreground, Theme.alphaDisabled) }
    }
    // Tiny secondary metric: icon + value, used for GPU readings that exist on this machine.
    component Metric: Row {
        id: metric
        property string icon: ""
        property string text: ""
        visible: text.length > 0
        spacing: 3
        Text { text: metric.icon; font.family: "Material Symbols Rounded"; font.pixelSize: 14; color: Qt.alpha(Theme.foreground, Theme.alphaDisabled); anchors.verticalCenter: parent.verticalCenter }
        Text { text: metric.text; font.family: Theme.font; font.pixelSize: Theme.fontSizeCaption; font.features: { "tnum": 1 }; color: Qt.alpha(Theme.foreground, Theme.alphaIconSec); anchors.verticalCenter: parent.verticalCenter }
    }

    Flickable {
        id: flick
        anchors.fill: parent
        anchors.margins: page.gap + 4
        contentHeight: grid.height
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: grid
            width: flick.width
            spacing: page.gap

            Item {
                width: parent.width
                height: Math.max(title.implicitHeight, chips.height)
                Text {
                    id: title
                    anchors.verticalCenter: parent.verticalCenter
                    text: I18n.tr("Resumen")
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSizeHead
                    font.weight: Font.DemiBold
                    color: Theme.foreground
                }
                // System identity, read from /proc/cpuinfo, uname and /proc/uptime.
                Row {
                    id: chips
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Theme.spacingSm
                    Chip { icon: "memory"; text: page.sys ? Fmt.cpuName(page.sys.cpuModel) : ""; tip: page.sys ? page.sys.cpuModel || "" : "" }
                    Chip { icon: "terminal"; text: page.sys && page.sys.kernel ? "Linux " + page.sys.kernel : "" }
                    Chip { icon: "schedule"; text: page.sys && !Fmt.missing(page.sys.uptime) ? I18n.tr("Encendido %1").arg(Fmt.duration(page.sys.uptime)) : "" }
                }
            }
            Text {
                visible: !page.s
                text: page.sampler && page.sampler.error.length ? page.sampler.error : I18n.tr("Leyendo el sistema…")
                font.family: Theme.font
                font.pixelSize: Theme.fontSizeSmall
                color: Qt.alpha(Theme.foreground, Theme.alphaIconSec)
            }

            // ---- CPU -------------------------------------------------------------
            PerfCard {
                id: cpuCard
                width: parent.width
                height: 224
                // Temperature state uses the limits the sensor itself reports (hwmon tempN_max /
                // tempN_crit); without them there is no badge, only the reading.
                readonly property string heat: !page.cpu || Fmt.missing(page.cpu.temp) ? ""
                    : !Fmt.missing(page.cpu.tempCrit) && page.cpu.temp >= page.cpu.tempCrit ? "crit"
                    : !Fmt.missing(page.cpu.tempHigh) && page.cpu.temp >= page.cpu.tempHigh ? "high" : ""
                icon: "memory"
                label: I18n.tr("Procesador")
                value: Fmt.percent(page.cpu ? page.cpu.total : null)
                valuePixelSize: Theme.fontSizeHero
                badgeText: heat === "crit" ? I18n.tr("Temperatura crítica") : heat === "high" ? I18n.tr("Temperatura alta") : ""
                caption: page.cpu ? I18n.tr("%1 hilos · %2 de %3").arg(page.cpu.threads).arg(Fmt.mhz(page.cpu.freq)).arg(Fmt.mhz(page.cpu.freqMax)) : ""
                hint: I18n.tr("Uso de todos los núcleos respecto al intervalo anterior (/proc/stat). La frecuencia es la media actual; la temperatura, el sensor del paquete.")

                PerfGraph {
                    width: parent.width * 0.58 - page.gap
                    height: parent.height
                    values: page.sampler ? page.sampler.cpuHistory : []
                    maxValue: 100
                    color: Theme.accent
                    PerfHint { text: I18n.tr("Últimos %1 muestreos, escala 0–100 %").arg(page.sampler ? page.sampler.historyLength : 0) }
                }
                Rectangle {
                    x: parent.width * 0.58 - page.gap / 2
                    y: -cpuCard.headerHeight + Theme.spacingSm
                    width: 1
                    height: parent.height - y
                    color: Qt.alpha(Theme.foreground, Theme.alphaHair)
                }
                // Right column: temperature, per-core bars, load average.
                Item {
                    id: coresBox
                    x: parent.width * 0.58
                    y: -cpuCard.headerHeight + Theme.spacingSm
                    width: parent.width * 0.42
                    height: parent.height - y
                    readonly property var cores: page.cpu ? page.cpu.cores : []
                    Row {
                        id: tempRow
                        spacing: Theme.spacingMd
                        Text {
                            text: "thermostat"
                            font.family: "Material Symbols Rounded"
                            font.pixelSize: 18
                            color: cpuCard.heat ? Theme.error : Qt.alpha(Theme.foreground, Theme.alphaIconSec)
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Text {
                            text: Fmt.temp(page.cpu ? page.cpu.temp : null)
                            font.family: Theme.font
                            font.pixelSize: Theme.fontSizeTitle
                            font.weight: Font.DemiBold
                            font.features: { "tnum": 1 }
                            color: cpuCard.heat ? Theme.error : Theme.foreground
                            anchors.verticalCenter: parent.verticalCenter
                            PerfHint { text: I18n.tr("Sensor del paquete (hwmon). El estado sólo cambia al alcanzar los límites que publica el propio sensor; sin ellos no se clasifica.") }
                        }
                        Text {
                            visible: !!page.cpu && !Fmt.missing(page.cpu.tempHigh)
                            text: page.cpu ? I18n.tr("límite del sensor %1").arg(Fmt.temp(page.cpu.tempHigh)) : ""
                            font.family: Theme.font
                            font.pixelSize: Theme.fontSizeCaption
                            color: Qt.alpha(Theme.foreground, Theme.alphaDisabled)
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }
                    Text {
                        id: coreLabel
                        y: tempRow.height + Theme.spacingLg
                        text: I18n.tr("Uso por núcleo")
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSizeCaption
                        color: Qt.alpha(Theme.foreground, Theme.alphaDisabled)
                    }
                    Row {
                        id: coreRow
                        y: coreLabel.y + coreLabel.height + Theme.spacingSm
                        width: parent.width
                        height: parent.height - y - loadText.height - Theme.spacingMd
                        spacing: 3
                        Repeater {
                            model: coresBox.cores.length
                            delegate: Item {
                                id: core
                                required property int index
                                readonly property var v: page.cpu ? page.cpu.cores[index] : null
                                width: (coreRow.width - (coresBox.cores.length - 1) * 3) / Math.max(1, coresBox.cores.length)
                                height: coreRow.height
                                Rectangle {
                                    anchors.fill: parent
                                    radius: 3
                                    color: Qt.alpha(Theme.foreground, Theme.alphaSoft)
                                }
                                Rectangle {
                                    width: parent.width
                                    anchors.bottom: parent.bottom
                                    radius: 3
                                    height: Fmt.missing(core.v) ? 0 : Math.max(2, parent.height * core.v / 100)
                                    color: Qt.alpha(Theme.accent, 0.35 + 0.65 * (Fmt.missing(core.v) ? 0 : core.v / 100))
                                    Behavior on height { enabled: !Flags.reduceMotion; NumberAnimation { duration: Motion.standard; easing.type: Easing.OutCubic } }
                                }
                                PerfHint { text: I18n.tr("Núcleo %1: %2").arg(core.index).arg(Fmt.percent(core.v)) }
                            }
                        }
                    }
                    Text {
                        id: loadText
                        anchors.bottom: parent.bottom
                        width: parent.width
                        elide: Text.ElideRight
                        text: page.cpu && page.cpu.load ? I18n.tr("Carga %1 · %2 · %3").arg(page.cpu.load[0].toFixed(2))
                                                          .arg(page.cpu.load[1].toFixed(2)).arg(page.cpu.load[2].toFixed(2)) : "—"
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSizeCaption
                        font.features: { "tnum": 1 }
                        color: Qt.alpha(Theme.foreground, Theme.alphaIconSec)
                        PerfHint { text: I18n.tr("Media de carga a 1, 5 y 15 min: tareas ejecutándose o esperando (incluida E/S). No es un porcentaje de uso; con %1 hilos, %1 significa saturación.").arg(page.cpu ? page.cpu.threads : "?") }
                    }
                }
            }

            // ---- memory + GPU ------------------------------------------------------
            Row {
                width: parent.width
                spacing: page.gap

                PerfCard {
                    id: memCard
                    width: page.half
                    height: 214
                    icon: "memory_alt"
                    label: I18n.tr("Memoria")
                    tint: Theme.accentAlt
                    value: page.mem ? Fmt.bytes(page.mem.used) : "—"
                    caption: page.mem ? I18n.tr("de %1 · %2 · swap %3 de %4").arg(Fmt.bytes(page.mem.total))
                                        .arg(Fmt.percent(page.mem.total > 0 ? 100 * page.mem.used / page.mem.total : null, 0))
                                        .arg(Fmt.bytes(page.mem.swapUsed)).arg(Fmt.bytes(page.mem.swapTotal)) : ""
                    hint: I18n.tr("En uso = total − disponible (MemAvailable). La caché se libera cuando hace falta y no cuenta como uso.")

                    // Composition bar: used | cache | free, with its key.
                    Item {
                        id: memBar
                        width: parent.width
                        height: 8
                        readonly property real total: page.mem ? page.mem.total : 1
                        Rectangle { anchors.fill: parent; radius: 4; color: Qt.alpha(Theme.foreground, Theme.alphaSoft) }
                        // Cache runs from the start, under "used": two rounded ends meeting would pinch.
                        Rectangle {
                            height: parent.height; radius: 4
                            width: page.mem ? Math.min(parent.width, parent.width * (page.mem.used + page.mem.cache) / parent.total) : 0
                            color: Qt.alpha(Theme.accentAlt, Theme.alphaSelected)
                            Behavior on width { enabled: !Flags.reduceMotion; NumberAnimation { duration: Motion.standard; easing.type: Easing.OutCubic } }
                        }
                        Rectangle {
                            id: usedBar
                            height: parent.height; radius: 4
                            width: page.mem ? parent.width * page.mem.used / parent.total : 0
                            color: Theme.accentAlt
                            Behavior on width { enabled: !Flags.reduceMotion; NumberAnimation { duration: Motion.standard; easing.type: Easing.OutCubic } }
                        }
                    }
                    Row {
                        id: memKey
                        y: memBar.height + Theme.spacingSm
                        spacing: Theme.spacingLg
                        Repeater {
                            model: page.mem ? [[Theme.accentAlt, I18n.tr("En uso"), page.mem.used],
                                               [Qt.alpha(Theme.accentAlt, Theme.alphaSelected), I18n.tr("Caché"), page.mem.cache],
                                               [Qt.alpha(Theme.foreground, Theme.alphaSoft), I18n.tr("Libre"), page.mem.free]] : []
                            delegate: Row {
                                required property var modelData
                                spacing: Theme.spacingSm
                                Rectangle { width: 8; height: 8; radius: 4; color: modelData[0]; anchors.verticalCenter: parent.verticalCenter }
                                Text {
                                    text: modelData[1] + " " + Fmt.bytes(modelData[2])
                                    font.family: Theme.font
                                    font.pixelSize: Theme.fontSizeCaption
                                    font.features: { "tnum": 1 }
                                    color: Qt.alpha(Theme.foreground, Theme.alphaIconSec)
                                }
                            }
                        }
                    }
                    PerfGraph {
                        y: memKey.y + memKey.height + Theme.spacingMd
                        width: parent.width
                        height: parent.height - y
                        values: page.sampler ? page.sampler.memHistory : []
                        maxValue: 100
                        color: Theme.accentAlt
                    }
                }

                PerfCard {
                    id: gpuCard
                    width: page.half
                    height: memCard.height
                    readonly property var g: page.gpu
                    readonly property bool asleep: g !== null && g.note === "asleep"
                    readonly property var others: (page.s ? page.s.gpus || [] : []).filter(x => x !== g)
                    icon: "developer_board"
                    label: g && g.name ? g.name : (g ? I18n.tr("Gráfica %1").arg(g.vendor) : I18n.tr("Gráfica"))
                    tint: Theme.accentStrong
                    value: !g ? "—" : asleep ? I18n.tr("En reposo") : Fmt.percent(g.util)
                    caption: !g ? I18n.tr("No se encontró ninguna gráfica")
                           : asleep ? I18n.tr("No se consulta para no despertarla")
                           : g.vramTotal ? I18n.tr("VRAM %1 de %2").arg(Fmt.bytes(g.vramUsed)).arg(Fmt.bytes(g.vramTotal)) : ""
                    hint: I18n.tr("NVIDIA: nvidia-smi cada 3 s como máximo. Intel: sólo frecuencia (el uso no está disponible sin privilegios). Una gráfica en suspensión no se consulta.")

                    // Only readings this GPU actually reports.
                    Row {
                        id: gpuMetrics
                        spacing: Theme.spacingLg
                        height: gpuCard.g && !gpuCard.asleep ? implicitHeight : 0
                        visible: height > 0
                        Metric { icon: "thermostat"; text: gpuCard.g && !Fmt.missing(gpuCard.g.temp) ? Fmt.temp(gpuCard.g.temp) : "" }
                        Metric { icon: "bolt"; text: gpuCard.g && !Fmt.missing(gpuCard.g.watts) ? gpuCard.g.watts.toFixed(1) + " W" : "" }
                        Metric { icon: "speed"; text: gpuCard.g && !Fmt.missing(gpuCard.g.freq) ? Fmt.mhz(gpuCard.g.freq) : "" }
                    }
                    Item {
                        id: vramBar
                        y: gpuMetrics.height + (gpuMetrics.height > 0 ? Theme.spacingSm : 0)
                        width: parent.width
                        height: gpuCard.g && gpuCard.g.vramTotal && !gpuCard.asleep ? 6 : 0
                        visible: height > 0
                        Rectangle { anchors.fill: parent; radius: 3; color: Qt.alpha(Theme.foreground, Theme.alphaSoft) }
                        Rectangle {
                            height: parent.height; radius: 3
                            width: gpuCard.g && gpuCard.g.vramTotal ? parent.width * Math.min(1, (gpuCard.g.vramUsed || 0) / gpuCard.g.vramTotal) : 0
                            color: Theme.accentStrong
                            Behavior on width { enabled: !Flags.reduceMotion; NumberAnimation { duration: Motion.standard; easing.type: Easing.OutCubic } }
                        }
                        PerfHint { text: I18n.tr("Memoria de vídeo en uso") }
                    }
                    PerfGraph {
                        y: vramBar.y + vramBar.height + Theme.spacingMd
                        width: parent.width
                        height: parent.height - y - (othersText.visible ? othersText.height + Theme.spacingSm : 0)
                        visible: page.sampler && page.sampler.gpuHistory.some(v => !Fmt.missing(v))
                        values: page.sampler ? page.sampler.gpuHistory : []
                        maxValue: 100
                        color: Theme.accentStrong
                    }
                    Text {
                        id: othersText
                        anchors.bottom: parent.bottom
                        width: parent.width
                        visible: gpuCard.others.length > 0
                        elide: Text.ElideRight
                        text: I18n.tr("También: %1").arg(gpuCard.others.map(o => o.vendor + " (" + o.card + ") "
                                  + (o.note === "asleep" ? I18n.tr("en reposo")
                                     : !Fmt.missing(o.util) ? Fmt.percent(o.util)
                                     : !Fmt.missing(o.freq) ? Fmt.mhz(o.freq) + ", " + I18n.tr("uso no disponible")
                                     : o.note || I18n.tr("sin datos"))).join(" · "))
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSizeCaption
                        font.features: { "tnum": 1 }
                        color: Qt.alpha(Theme.foreground, Theme.alphaDisabled)
                    }
                }
            }

            // ---- network + disk ----------------------------------------------------
            Row {
                width: parent.width
                spacing: page.gap

                PerfCard {
                    id: netCard
                    width: page.half
                    height: 200
                    icon: "swap_vert"
                    label: I18n.tr("Red")
                    caption: page.s ? (page.s.net.interfaces || []).filter(i => i.up).map(i => i.name).join(", ") || I18n.tr("Sin conexión") : ""
                    hint: I18n.tr("Suma de interfaces físicas (con dispositivo en /sys/class/net). Excluye loopback, puentes y VPN. Unidades binarias por segundo.")
                    Row {
                        id: netKey
                        spacing: Theme.spacingXxl * 2
                        Series {
                            tint: Theme.accent
                            label: I18n.tr("Descarga")
                            value: Fmt.rate(page.s ? page.s.net.rx : null)
                            sub: page.s && !Fmt.missing(page.s.net.rxTotal) ? I18n.tr("%1 desde el arranque").arg(Fmt.bytes(page.s.net.rxTotal)) : ""
                        }
                        Series {
                            tint: Theme.accentAlt
                            label: I18n.tr("Subida")
                            value: Fmt.rate(page.s ? page.s.net.tx : null)
                            sub: page.s && !Fmt.missing(page.s.net.txTotal) ? I18n.tr("%1 desde el arranque").arg(Fmt.bytes(page.s.net.txTotal)) : ""
                        }
                    }
                    Item {
                        y: netKey.height + Theme.spacingMd
                        width: parent.width; height: parent.height - y
                        PerfGraph { anchors.fill: parent; maxValue: rateMax.value; values: page.sampler ? page.sampler.rxHistory : []; color: Theme.accent }
                        PerfGraph { anchors.fill: parent; maxValue: rateMax.value; values: page.sampler ? page.sampler.txHistory : []; color: Theme.accentAlt; filled: false; showGrid: false }
                        // Shared scale so download and upload are comparable.
                        QtObject { id: rateMax; readonly property real value: Fmt.niceMax((page.sampler ? page.sampler.rxHistory : []).concat(page.sampler ? page.sampler.txHistory : []), 64 * 1024) }
                    }
                }
                PerfCard {
                    width: page.half
                    height: netCard.height
                    icon: "hard_drive"
                    label: I18n.tr("Disco")
                    tint: Theme.accentAlt
                    caption: page.s ? (page.s.disk.devices || []).map(d => I18n.tr("%1 ocupado %2").arg(d.name).arg(Fmt.percent(d.busy, 0))).join(" · ")
                                      + (Fmt.missing(page.s.disk.temp) ? "" : " · " + Fmt.temp(page.s.disk.temp)) : ""
                    hint: I18n.tr("Lectura y escritura de los discos físicos (/proc/diskstats). El porcentaje es el tiempo con E/S en curso, no el ancho de banda.")
                    Row {
                        id: diskKey
                        spacing: Theme.spacingXxl * 2
                        Series {
                            tint: Theme.accent
                            label: I18n.tr("Lectura")
                            value: Fmt.rate(page.s ? page.s.disk.read : null)
                            sub: page.s && !Fmt.missing(page.s.disk.readTotal) ? I18n.tr("%1 desde el arranque").arg(Fmt.bytes(page.s.disk.readTotal)) : ""
                        }
                        Series {
                            tint: Theme.accentAlt
                            label: I18n.tr("Escritura")
                            value: Fmt.rate(page.s ? page.s.disk.write : null)
                            sub: page.s && !Fmt.missing(page.s.disk.writeTotal) ? I18n.tr("%1 desde el arranque").arg(Fmt.bytes(page.s.disk.writeTotal)) : ""
                        }
                    }
                    Item {
                        y: diskKey.height + Theme.spacingMd
                        width: parent.width; height: parent.height - y
                        PerfGraph { anchors.fill: parent; maxValue: ioMax.value; values: page.sampler ? page.sampler.readHistory : []; color: Theme.accent }
                        PerfGraph { anchors.fill: parent; maxValue: ioMax.value; values: page.sampler ? page.sampler.writeHistory : []; color: Theme.accentAlt; filled: false; showGrid: false }
                        QtObject { id: ioMax; readonly property real value: Fmt.niceMax((page.sampler ? page.sampler.readHistory : []).concat(page.sampler ? page.sampler.writeHistory : []), 1024 * 1024) }
                    }
                }
            }

            // ---- filesystems -------------------------------------------------------
            PerfCard {
                width: parent.width
                height: headerHeight + fsColumn.implicitHeight + 3 * Theme.spacingMd
                icon: "storage"
                label: I18n.tr("Almacenamiento")
                hint: I18n.tr("Sistemas de archivos montados, uno por dispositivo (los subvolúmenes btrfs comparten espacio). Disponible = lo que puede usar tu usuario.")
                Column {
                    id: fsColumn
                    width: parent.width
                    spacing: Theme.spacingMd
                    Repeater {
                        id: fsRepeater
                        // A count, not the array: every sample brings a new array, which would rebuild
                        // the rows each second (and cut their bar animation short).
                        readonly property var list: page.s ? page.s.disk.filesystems || [] : []
                        model: list.length
                        delegate: Column {
                            id: fs
                            required property int index
                            readonly property var info: fsRepeater.list[index] || {}
                            readonly property real frac: info.total > 0 ? info.used / info.total : 0
                            width: fsColumn.width
                            spacing: 4
                            Item {
                                width: parent.width
                                height: fsName.height
                                Text {
                                    id: fsName
                                    text: fs.info.mount + "  "
                                    font.family: Theme.font
                                    font.pixelSize: Theme.fontSizeSmall
                                    color: Theme.foreground
                                    Text {
                                        x: parent.implicitWidth
                                        text: fs.info.device + " · " + fs.info.fs
                                        font.family: Theme.font
                                        font.pixelSize: Theme.fontSizeCaption
                                        color: Qt.alpha(Theme.foreground, Theme.alphaDisabled)
                                        anchors.baseline: parent.baseline
                                    }
                                }
                                Text {
                                    anchors.right: parent.right
                                    text: I18n.tr("%1 libres de %2").arg(Fmt.bytes(fs.info.available)).arg(Fmt.bytes(fs.info.total))
                                    font.family: Theme.font
                                    font.pixelSize: Theme.fontSizeCaption
                                    font.features: { "tnum": 1 }
                                    color: Qt.alpha(Theme.foreground, Theme.alphaIconSec)
                                }
                            }
                            Item {
                                width: parent.width
                                height: 6
                                Rectangle { anchors.fill: parent; radius: 3; color: Qt.alpha(Theme.foreground, Theme.alphaSoft) }
                                Rectangle {
                                    height: parent.height; radius: 3
                                    width: parent.width * fs.frac
                                    color: fs.frac > 0.9 ? Theme.error : Theme.accent
                                    Behavior on width { enabled: !Flags.reduceMotion; NumberAnimation { duration: Motion.standard; easing.type: Easing.OutCubic } }
                                }
                            }
                        }
                    }
                }
            }
            Item { width: 1; height: 1 }
        }
    }
}
