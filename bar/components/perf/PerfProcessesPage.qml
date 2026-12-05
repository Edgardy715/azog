pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import Quickshell
import "../../Singletons"
import "../../kit"
import ".."
import "PerfFormat.js" as Fmt

// Process manager. Rows come from sampler.processes (mirrored in place, so selection and scroll
// survive refreshes); selection is by process key (pid:starttime), never by row index. Signals go
// through the helper, which re-checks the start time before sending, so a reused PID is never hit.
// No privilege escalation: other users' processes and kernel threads cannot be signalled here.
PerfPage {
    id: page

    signal closeRequested()
    property string selectedKey: ""
    property var selectedRow: null           // last known row of the selection (kept if it vanishes)
    property var details: null               // inspect() answer for selectedKey
    property string confirmSig: ""           // "" | TERM | KILL: confirmation sheet open
    property string shownSig: "TERM"         // what the sheet shows; kept while it fades out
    property string notice: ""
    property bool noticeError: false

    readonly property var shell: sampler ? sampler.shellDetails : null
    // The sampler reports the selection on its own (`_selectedIn`), so a process hidden by the
    // search, the scope or the row cap is not mistaken for one that exited. Without that answer,
    // absence from the list decides. The selection snapshot follows the process model sync.
    readonly property var _selectedNow: sampler ? sampler._selectedIn(sampler.processSelection) : undefined
    readonly property bool selectionGone: selectedKey.length > 0 && !!sampler && !!sampler.processSelection
                                          && (_selectedNow !== undefined ? _selectedNow === null
                                              : sampler.processes.count > 0 && _indexOf(selectedKey) < 0)

    function focusSearch() { search.forceActiveFocus(); search.selectAll() }
    function focusList() { if (!confirmSig.length) list.forceActiveFocus() }
    function _indexOf(key) { return sampler ? sampler._keys.indexOf(key) : -1 }
    // Plain copy: a ListModel proxy dies with its row, and the inspector keeps the last known row.
    function _rowAt(i) {
        const m = sampler.processes.get(i), out = {}
        for (const k of ["key", "pid", "ppid", "name", "cmd", "user", "mine", "kthread", "pstate", "cpu", "mem", "threads", "started"])
            out[k] = m[k]
        return out
    }

    function select(key) {
        if (key === selectedKey) return
        selectedKey = key
        details = null
        const i = _indexOf(key)
        selectedRow = i >= 0 ? _rowAt(i) : null
        if (sampler) { sampler.selectedKey = key; if (key.length) sampler.inspect(key) }
        if (i >= 0) list.currentIndex = i
    }

    // Why a process is sensitive, derived from the live process tree (no hardcoded names).
    function risk(row) {
        if (!row) return { blocked: true, level: "", text: "" }
        if (row.kthread) return { blocked: true, level: "blocked", text: I18n.tr("Es un hilo del kernel: no se puede terminar desde aquí.") }
        if (!row.mine) return { blocked: true, level: "blocked", text: I18n.tr("Pertenece a otro usuario (%1). Azog no eleva privilegios; usa una terminal con los permisos adecuados si de verdad hace falta.").arg(row.user) }
        if (!shell) return { blocked: false, level: "", text: "" }
        if (row.key === shell.key)
            return { blocked: false, level: "shell", text: I18n.tr("Es Azog: se cerrarán la barra, la isla y este panel.") }
        if ((shell.ancestors || []).indexOf(row.key) >= 0)
            return { blocked: false, level: "session", text: I18n.tr("Azog depende de este proceso (lo inició o forma parte de la cadena que lo inició). Terminarlo puede cerrar Azog o tu sesión gráfica.") }
        const helper = (shell.helpers || []).find(h => h.key === row.key)
        if (helper) {
            if (/perf_sampler\.py|azog-perf-sampler/.test(helper.cmd || ""))
                return { blocked: false, level: "helper", text: I18n.tr("Es el muestreador de este panel; se reiniciará solo.") }
            return { blocked: false, level: "helper", text: I18n.tr("Es un ayudante de Azog; la función que lo usa puede dejar de responder.") }
        }
        return { blocked: false, level: "", text: "" }
    }
    readonly property var selectedRisk: risk(selectedRow)

    // App icon for a process name: desktop entry first, then an icon named like the process.
    // Memoised in Fmt, so each name is looked up once per shell lifetime.
    function iconFor(name) {
        return Fmt.iconFor(name, n => {
            const e = DesktopEntries.heuristicLookup(n)
            return (e && e.icon ? Quickshell.iconPath(e.icon, true) : "") || Quickshell.iconPath(n.toLowerCase(), true)
        })
    }

    // Square icon tile: the app icon when the theme has one, otherwise a monogram on a tonal tile.
    component AppTile: Rectangle {
        id: tile
        property string name: ""
        property bool kernel: false
        readonly property string src: kernel ? "" : page.iconFor(name)
        radius: Math.round(width * 0.28)
        color: src.length ? "transparent" : Qt.alpha(kernel ? Theme.foreground : Theme.accent, kernel ? Theme.alphaFaint : Theme.alphaSoft)
        Image {
            anchors.fill: parent
            visible: tile.src.length > 0
            source: tile.src
            sourceSize: Qt.size(tile.width * 2, tile.height * 2)
            asynchronous: true
            fillMode: Image.PreserveAspectFit
        }
        Text {
            anchors.centerIn: parent
            visible: !tile.src.length
            text: tile.kernel ? "settings" : (tile.name.replace(/^[^A-Za-z0-9]+/, "").charAt(0) || "?").toUpperCase()
            font.family: tile.kernel ? "Material Symbols Rounded" : Theme.font
            font.pixelSize: Math.round(tile.height * (tile.kernel ? 0.62 : 0.5))
            font.weight: Font.DemiBold
            color: tile.kernel ? Qt.alpha(Theme.foreground, Theme.alphaDisabled) : Theme.accent
        }
    }

    // Inspector action. `danger` marks the destructive variant (force), drawn in the error colour.
    component ActionButton: AbstractButton {
        id: btn
        property string iconName: ""
        property bool danger: false
        property bool filled: false
        property string helpText: ""
        implicitHeight: 34
        hoverEnabled: true
        activeFocusOnTab: true
        opacity: enabled ? 1 : Theme.alphaDisabled
        Keys.onReturnPressed: if (enabled) clicked()
        ToolTip.text: helpText
        ToolTip.visible: helpText.length > 0 && (hovered || activeFocus)
        ToolTip.delay: 450
        Accessible.name: text
        readonly property color tone: danger ? Theme.error : Theme.foreground
        background: Rectangle {
            radius: Theme.radiusSm
            color: btn.filled ? (btn.danger ? Theme.error : Theme.accent)
                 : Qt.alpha(btn.tone, btn.down ? Theme.alphaSubtle : btn.hovered || btn.activeFocus ? Theme.alphaSoft : Theme.alphaFaint)
            border.width: btn.danger && !btn.filled ? 1 : (btn.activeFocus ? Theme.borderHairline : 0)
            border.color: btn.danger ? Qt.alpha(Theme.error, btn.hovered ? 0.7 : 0.45) : Theme.accent
            Behavior on color { ColorAnimation { duration: Flags.reduceMotion ? 0 : Motion.hover } }
        }
        contentItem: Item {
          implicitWidth: btnRow.implicitWidth
          implicitHeight: btnRow.implicitHeight
          Row {
            id: btnRow
            anchors.centerIn: parent
            spacing: Theme.spacingSm
            Text {
                visible: btn.iconName.length > 0
                text: btn.iconName
                font.family: "Material Symbols Rounded"
                font.pixelSize: 16
                color: btn.filled ? Theme.primaryContent : btn.tone
                anchors.verticalCenter: parent.verticalCenter
            }
            Text {
                text: btn.text
                font.family: Theme.font
                font.pixelSize: Theme.fontSizeSmall
                font.weight: Font.Medium
                color: btn.filled ? Theme.primaryContent : btn.tone
                anchors.verticalCenter: parent.verticalCenter
            }
          }
        }
    }

    function askSignal(sig) {
        if (!selectedRow || selectionGone || selectedRisk.blocked) return
        confirmSig = sig
    }
    function confirm() {
        if (!confirmSig.length || !selectedRow) return
        sampler.sendSignal(selectedRow.key, confirmSig)
        confirmSig = ""
        list.forceActiveFocus()
    }
    function cancelConfirm() { confirmSig = ""; list.forceActiveFocus() }

    Connections {
        target: page.sampler
        function onInspected(info) { if (info.key === page.selectedKey) page.details = info }
        function onSignalled(r) {
            page.noticeError = !r.ok
            const name = page.selectedRow && page.selectedRow.key === r.key ? page.selectedRow.name : r.key
            page.notice = r.ok ? (r.sig === "KILL" ? I18n.tr("Se forzó el cierre de %1.") : I18n.tr("Se pidió a %1 que termine.")).arg(name)
                       : r.error === "gone" ? I18n.tr("%1 ya no existe (o su PID se reutilizó); no se envió nada.").arg(name)
                       : r.error === "permission" ? I18n.tr("Sin permiso para enviar señales a %1.").arg(name)
                       : I18n.tr("Petición rechazada para %1.").arg(name)
            noticeTimer.restart()
            page.sampler.refresh()
        }
        // Keep the visible selection on the row with that key after every re-sort.
        function onProcessSelectionChanged() {
            if (!page.selectedKey.length) return
            const i = page._indexOf(page.selectedKey)
            if (i >= 0) {
                page.selectedRow = page._rowAt(i)
                if (list.currentIndex !== i) list.currentIndex = i
            } else if (page._selectedNow) page.selectedRow = page.sampler._row(page._selectedNow)
        }
    }
    Timer { id: noticeTimer; interval: 6000; onTriggered: page.notice = "" }

    // The overlay's window-wide Escape shortcut would close the whole panel; claim Escape while
    // there is something local to dismiss (the confirmation, a search) so it reaches onPressed.
    Keys.onShortcutOverride: e => {
        if (e.key === Qt.Key_Escape && (confirmSig.length || search.text.length || search.activeFocus))
            e.accepted = true
    }
    Keys.onPressed: e => {
        if (confirmSig.length) {
            if (e.key === Qt.Key_Escape) { cancelConfirm(); e.accepted = true }
            return
        }
        const shift = (e.modifiers & Qt.ShiftModifier) !== 0
        if (e.key === Qt.Key_Delete) { askSignal(shift ? "KILL" : "TERM"); e.accepted = true }
        else if (e.key === Qt.Key_Escape) {
            if (search.text.length) { search.text = ""; list.forceActiveFocus() }
            else if (search.activeFocus) list.forceActiveFocus()
            else page.closeRequested()
            e.accepted = true
        }
    }

    readonly property real pad: Theme.spacingXl + 4
    readonly property real inspectorWidth: Math.round(Math.max(240, Math.min(300, width * 0.34)))
    // Narrow (tiled) window: controls go under the title and the user column is dropped.
    readonly property bool narrow: width < 860

    // ---- toolbar -----------------------------------------------------------------
    Item {
        id: toolbar
        x: page.pad
        y: page.pad
        width: page.width - 2 * page.pad
        height: 40 + Theme.spacingMd + 36

        Text {
            id: title
            y: (40 - height) / 2
            text: I18n.tr("Procesos")
            font.family: Theme.font
            font.pixelSize: Theme.fontSizeHead
            font.weight: Font.DemiBold
            color: Theme.foreground
        }
        Text {
            anchors.left: title.right
            anchors.leftMargin: Theme.spacingMd
            anchors.baseline: title.baseline
            readonly property var c: page.sampler && page.sampler.latest ? page.sampler.latest.counts : null
            text: c ? I18n.tr("%1 visibles · %2 en total · %3 hilos").arg(page.sampler.processes.count).arg(c.processes).arg(c.threads) : ""
            font.family: Theme.font
            font.pixelSize: Theme.fontSizeCaption
            font.features: { "tnum": 1 }
            color: Qt.alpha(Theme.foreground, Theme.alphaDisabled)
        }
        // Row 1, right: how often the list refreshes.
        Row {
            anchors.right: parent.right
            y: (40 - height) / 2
            spacing: Theme.spacingMd
            IslaSegmented {
                inline: true
                anchors.verticalCenter: parent.verticalCenter
                options: [1000, 2000, 5000]
                optionLabels: ["1 s", "2 s", "5 s"]
                current: page.sampler ? page.sampler.interval : 1000
                onChosen: v => { if (page.sampler) page.sampler.interval = v }
            }
            ClipboardChip {
                anchors.verticalCenter: parent.verticalCenter
                iconName: page.sampler && page.sampler.paused ? "play_arrow" : "pause"
                selected: page.sampler ? page.sampler.paused : false
                helpText: page.sampler && page.sampler.paused ? I18n.tr("Reanudar (Ctrl+P)") : I18n.tr("Pausar actualización (Ctrl+P)")
                onClicked: if (page.sampler) page.sampler.paused = !page.sampler.paused
            }
        }
        // Row 2: what is listed — search across the table width, scope on the right.
        Row {
            anchors.bottom: parent.bottom
            width: parent.width
            spacing: Theme.spacingMd

            IslaTextField {
                id: search
                width: table.width - scopeSeg.width - Theme.spacingMd
                height: 36
                floating: false
                placeholderText: I18n.tr("Buscar nombre, orden, usuario o PID")
                Accessible.name: I18n.tr("Buscar procesos")
                onTextChanged: queryDelay.restart()
                Keys.onDownPressed: list.forceActiveFocus()
                Keys.onReturnPressed: list.forceActiveFocus()
                Timer { id: queryDelay; interval: 180; onTriggered: if (page.sampler) page.sampler.query = search.text.trim() }
            }
            IslaSegmented {
                id: scopeSeg
                inline: true
                anchors.verticalCenter: parent.verticalCenter
                options: ["mine", "all", "kernel"]
                optionLabels: [I18n.tr("Míos"), I18n.tr("Todos"), I18n.tr("Kernel")]
                current: page.sampler ? page.sampler.scope : "mine"
                onChosen: v => { if (page.sampler) page.sampler.scope = v }
            }
        }
    }

    // ---- table -------------------------------------------------------------------
    readonly property var columns: [
        { key: "name", label: I18n.tr("Nombre"), width: -1, align: Text.AlignLeft },
        { key: "pid", label: "PID", width: 64, align: Text.AlignRight },
        { key: "user", label: I18n.tr("Usuario"), width: narrow || !sampler || sampler.scope === "mine" ? 0 : 84, align: Text.AlignLeft },
        { key: "cpu", label: "CPU", width: 118, align: Text.AlignRight },
        { key: "mem", label: I18n.tr("Memoria"), width: 86, align: Text.AlignRight }
    ]
    function colWidth(c, total) {
        if (c.width >= 0) return c.width
        let fixed = 0
        for (const x of columns) if (x.width > 0) fixed += x.width
        return Math.max(120, total - fixed)
    }

    Item {
        id: table
        x: page.pad
        y: toolbar.y + toolbar.height + Theme.spacingXl
        width: page.width - 2 * page.pad - page.inspectorWidth - Theme.spacingXl
        height: page.height - y - page.pad - (noticeBar.visible ? noticeBar.height + Theme.spacingMd : 0)
        readonly property real rowWidth: width - 2 * Theme.spacingMd

        Row {
            id: headerRow
            x: Theme.spacingMd
            height: 28
            Repeater {
                model: page.columns
                delegate: Item {
                    id: col
                    required property var modelData
                    readonly property bool sorted: page.sampler && page.sampler.sortKey === modelData.key
                    width: page.colWidth(modelData, table.rowWidth)
                    visible: width > 0
                    height: headerRow.height
                    Accessible.role: Accessible.ColumnHeader
                    Accessible.name: modelData.label
                    Row {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.right: col.modelData.align === Text.AlignRight ? parent.right : undefined
                        anchors.rightMargin: Theme.spacingMd
                        layoutDirection: col.modelData.align === Text.AlignRight ? Qt.RightToLeft : Qt.LeftToRight
                        spacing: 2
                        Text {
                            text: col.modelData.label
                            font.family: Theme.font
                            font.pixelSize: Theme.fontSizeCaption
                            font.weight: col.sorted ? Font.DemiBold : Font.Medium
                            color: col.sorted ? Theme.foreground : Qt.alpha(Theme.foreground, headerArea.containsMouse ? Theme.alphaIconSec : Theme.alphaDisabled)
                        }
                        Text {
                            visible: col.sorted
                            text: page.sampler && page.sampler.sortDesc ? "arrow_downward" : "arrow_upward"
                            font.family: "Material Symbols Rounded"
                            font.pixelSize: 13
                            color: Theme.accent
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }
                    PerfHint {
                        text: col.modelData.key === "cpu" ? I18n.tr("Porcentaje de toda la máquina. Se ordena en tramos de 0,5 % para que las filas no salten con el ruido.") : ""
                    }
                    MouseArea {
                        id: headerArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (!page.sampler) return
                            if (col.sorted) page.sampler.sortDesc = !page.sampler.sortDesc
                            else {
                                page.sampler.sortKey = col.modelData.key
                                page.sampler.sortDesc = col.modelData.key === "cpu" || col.modelData.key === "mem"
                            }
                        }
                    }
                }
            }
        }
        Rectangle { y: headerRow.height; width: parent.width; height: 1; color: Qt.alpha(Theme.foreground, Theme.alphaHair) }

        ListView {
            id: list
            objectName: "processList"
            y: headerRow.height + 1
            width: parent.width
            height: parent.height - y
            clip: true
            focus: true
            model: page.sampler ? page.sampler.processes : null
            boundsBehavior: Flickable.StopAtBounds
            // Arrow keys select explicitly. Reacting to currentIndex instead would also fire when the
            // model removes the selected row, silently moving the selection (and Delete) to another
            // process.
            keyNavigationEnabled: false
            highlightMoveDuration: 0
            currentIndex: -1
            reuseItems: true
            cacheBuffer: 200
            Accessible.role: Accessible.Table
            Accessible.name: I18n.tr("Lista de procesos")
            function step(d) {
                const n = page.sampler ? page.sampler.processes.count : 0
                if (n > 0) page.select(page.sampler.processes.get(Math.max(0, Math.min(n - 1, currentIndex + d))).key)
            }
            Keys.onUpPressed: step(-1)
            Keys.onDownPressed: step(1)

            // Rows move when the sort order changes; a short glide keeps the eye on them. The moved
            // row glides too (without `move` it jumps and overlaps the gliding neighbours), and a new
            // row fades into the gap that opens for it.
            displaced: Transition {
                enabled: !Flags.reduceMotion
                NumberAnimation { properties: "y"; duration: Motion.standard; easing.type: Easing.OutCubic }
            }
            move: Transition {
                enabled: !Flags.reduceMotion
                NumberAnimation { properties: "y"; duration: Motion.standard; easing.type: Easing.OutCubic }
            }
            add: Transition {
                enabled: !Flags.reduceMotion
                NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Motion.standard; easing.type: Easing.OutCubic }
            }

            delegate: Rectangle {
                id: row
                required property int index
                required property string key
                required property int pid
                required property string name
                required property string cmd
                required property string user
                required property bool mine
                required property bool kthread
                required property string pstate
                required property real cpu
                required property real mem
                required property int threads
                readonly property bool selected: key === page.selectedKey
                x: Theme.spacingXs
                width: list.width - 2 * Theme.spacingXs
                height: 34
                radius: Theme.radiusSm
                color: selected ? Qt.alpha(Theme.accent, list.activeFocus ? Theme.alphaSoft * 1.6 : Theme.alphaSoft)
                     : rowArea.containsMouse ? Qt.alpha(Theme.foreground, Theme.alphaFaint) : "transparent"
                Behavior on color { enabled: !Flags.reduceMotion; ColorAnimation { duration: Motion.fast } }
                Accessible.role: Accessible.Row
                Accessible.name: name + ", PID " + pid + ", CPU " + Fmt.percent(cpu < 0 ? null : cpu) + ", " + Fmt.bytes(mem)

                // Selection marker: a short accent bar that grows in from the row's centre.
                Rectangle {
                    x: 0
                    width: 3
                    radius: 1.5
                    height: row.selected ? parent.height - 14 : 0
                    anchors.verticalCenter: parent.verticalCenter
                    color: Theme.accent
                    Behavior on height { enabled: !Flags.reduceMotion; NumberAnimation { duration: Motion.standard; easing.type: Easing.OutCubic } }
                }

                Row {
                    x: Theme.spacingMd - Theme.spacingXs
                    height: parent.height
                    opacity: row.mine || row.kthread ? 1 : 0.78
                    // name + state glyph
                    Item {
                        width: page.colWidth(page.columns[0], table.rowWidth)
                        height: parent.height
                        AppTile {
                            id: rowIcon
                            x: Theme.spacingXs
                            width: 20; height: 20
                            anchors.verticalCenter: parent.verticalCenter
                            name: row.name
                            kernel: row.kthread
                            // State badge: only the states worth noticing (running, waiting on I/O, zombie).
                            Rectangle {
                                visible: row.pstate === "R" || row.pstate === "D" || row.pstate === "Z"
                                width: 8; height: 8; radius: 4
                                x: parent.width - 6; y: parent.height - 6
                                border.width: 1.5
                                border.color: Theme.tonalFill
                                color: row.pstate === "R" ? Theme.accent : row.pstate === "D" ? Theme.accentAlt : Theme.error
                            }
                            PerfHint { anchors.margins: -4; text: Fmt.stateName(row.pstate, I18n.tr) }
                        }
                        Text {
                            x: rowIcon.x + rowIcon.width + Theme.spacingMd
                            width: parent.width - x - Theme.spacingMd
                            anchors.verticalCenter: parent.verticalCenter
                            text: row.name
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            font.family: Theme.font
                            font.pixelSize: Theme.fontSizeSmall
                            font.weight: row.selected ? Font.Medium : Font.Normal
                            color: Theme.foreground
                        }
                    }
                    Text {
                        width: page.columns[1].width
                        anchors.verticalCenter: parent.verticalCenter
                        rightPadding: Theme.spacingMd
                        horizontalAlignment: Text.AlignRight
                        text: row.pid
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSizeCaption
                        font.features: { "tnum": 1 }
                        color: Qt.alpha(Theme.foreground, Theme.alphaIconSec)
                    }
                    Text {
                        width: page.columns[2].width
                        visible: width > 0
                        anchors.verticalCenter: parent.verticalCenter
                        leftPadding: Theme.spacingSm
                        text: row.user
                        elide: Text.ElideRight
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSizeCaption
                        color: Qt.alpha(Theme.foreground, row.mine ? Theme.alphaIconSec : Theme.alphaDisabled)
                    }
                    // CPU: a slim bar under the figure (0-100 % of the whole machine).
                    Item {
                        width: page.columns[3].width
                        height: parent.height
                        Rectangle {
                            anchors.right: parent.right
                            anchors.rightMargin: Theme.spacingMd
                            anchors.verticalCenter: parent.verticalCenter
                            width: 52; height: 4; radius: 2
                            color: Qt.alpha(Theme.foreground, Theme.alphaFaint)
                            Rectangle {
                                height: parent.height; radius: 2
                                width: row.cpu < 0 ? 0 : Math.max(row.cpu > 0 ? 2 : 0, parent.width * Math.min(1, row.cpu / 100))
                                color: Theme.accent
                                Behavior on width { enabled: !Flags.reduceMotion; NumberAnimation { duration: Motion.standard; easing.type: Easing.OutCubic } }
                            }
                        }
                        Text {
                            anchors.right: parent.right
                            anchors.rightMargin: Theme.spacingMd + 52 + Theme.spacingMd
                            anchors.verticalCenter: parent.verticalCenter
                            text: row.cpu < 0 ? "—" : row.cpu.toFixed(1)
                            font.family: Theme.font
                            font.pixelSize: Theme.fontSizeCaption
                            font.features: { "tnum": 1 }
                            color: row.cpu >= 1 ? Theme.foreground : Qt.alpha(Theme.foreground, Theme.alphaIconSec)
                        }
                    }
                    Text {
                        width: page.columns[4].width
                        anchors.verticalCenter: parent.verticalCenter
                        rightPadding: Theme.spacingMd
                        horizontalAlignment: Text.AlignRight
                        text: Fmt.bytes(row.mem)
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSizeCaption
                        font.features: { "tnum": 1 }
                        color: Qt.alpha(Theme.foreground, Theme.alphaIconSec)
                    }
                }
                MouseArea {
                    id: rowArea
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton
                    onClicked: { list.forceActiveFocus(); list.currentIndex = row.index; page.select(row.key) }
                }
            }

            Text {
                anchors.centerIn: parent
                // Only once a sample with processes has arrived (the first one may have none).
                visible: list.count === 0 && !!page.sampler && !!page.sampler.latest && page.sampler.latest.procs !== undefined
                text: page.sampler && page.sampler.query.length ? I18n.tr("Ningún proceso coincide con «%1»").arg(page.sampler.query)
                                                                : I18n.tr("No hay procesos en esta vista")
                font.family: Theme.font
                font.pixelSize: Theme.fontSizeSmall
                color: Qt.alpha(Theme.foreground, Theme.alphaDisabled)
            }
        }
    }

    // ---- notice --------------------------------------------------------------------
    Rectangle {
        id: noticeBar
        x: table.x
        width: table.width
        height: 34
        anchors.bottom: parent.bottom
        anchors.bottomMargin: page.pad
        radius: Theme.radiusSm
        visible: page.notice.length > 0
        color: page.noticeError ? Qt.alpha(Theme.error, 0.14) : Theme.tonalFill
        Text {
            x: Theme.spacingXl
            width: parent.width - 2 * Theme.spacingXl
            anchors.verticalCenter: parent.verticalCenter
            text: page.notice
            elide: Text.ElideRight
            font.family: Theme.font
            font.pixelSize: Theme.fontSizeSmall
            color: page.noticeError ? Theme.error : Theme.foreground
        }
        Accessible.role: Accessible.AlertMessage
        Accessible.name: page.notice
    }

    // ---- inspector -------------------------------------------------------------------
    PerfCard {
        id: inspector
        x: page.width - page.pad - page.inspectorWidth
        y: table.y
        width: page.inspectorWidth
        height: page.height - y - page.pad
        readonly property var r: page.selectedRow
        readonly property var d: page.details
        label: I18n.tr("Detalles")
        icon: "info"
        tint: page.selectionGone ? Theme.error : Theme.accent

        // Re-enter the content when the selection changes, so a new process reads as new.
        property real enter: 1
        NumberAnimation {
            id: enterAnim
            target: inspector; property: "enter"
            from: 0; to: 1
            duration: Motion.standard
            easing.type: Easing.OutCubic
        }
        Connections {
            target: page
            function onSelectedKeyChanged() {
                if (Flags.reduceMotion || !page.visible) inspector.enter = 1
                else enterAnim.restart()
            }
        }

        // Empty state.
        Column {
            visible: !inspector.r
            width: parent.width
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: -Theme.spacingXxl
            spacing: Theme.spacingMd
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 48; height: 48; radius: 14
                color: Qt.alpha(Theme.accent, Theme.alphaSoft)
                Text {
                    anchors.centerIn: parent
                    text: "ads_click"
                    font.family: "Material Symbols Rounded"
                    font.pixelSize: 24
                    color: Theme.accent
                }
            }
            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: I18n.tr("Ningún proceso seleccionado")
                font.family: Theme.font
                font.pixelSize: Theme.fontSizeBody
                font.weight: Font.DemiBold
                color: Theme.foreground
            }
            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                text: I18n.tr("Elige uno de la lista para ver su uso, su orden y sus acciones.")
                font.family: Theme.font
                font.pixelSize: Theme.fontSizeCaption
                color: Qt.alpha(Theme.foreground, Theme.alphaDisabled)
            }
            Item { width: 1; height: Theme.spacingSm }
            Repeater {
                model: [["↑ ↓", I18n.tr("moverse")], ["Ctrl+F", I18n.tr("buscar")], [I18n.tr("Supr"), I18n.tr("terminar")], [I18n.tr("Mayús+Supr"), I18n.tr("forzar")]]
                delegate: Row {
                    required property var modelData
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: Theme.spacingMd
                    Item {
                      width: 86; height: 22
                      Rectangle {
                        anchors.right: parent.right
                        width: Math.max(28, keyText.implicitWidth + 2 * Theme.spacingMd)
                        height: 22
                        radius: 6
                        color: Qt.alpha(Theme.foreground, Theme.alphaFaint)
                        border.width: 1
                        border.color: Qt.alpha(Theme.foreground, Theme.alphaHair)
                        Text {
                            id: keyText
                            anchors.centerIn: parent
                            text: modelData[0]
                            font.family: Theme.font
                            font.pixelSize: Theme.fontSizeCaption
                            color: Qt.alpha(Theme.foreground, Theme.alphaIconSec)
                        }
                      }
                    }
                    Text {
                        width: 70
                        anchors.verticalCenter: parent.verticalCenter
                        text: modelData[1]
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSizeCaption
                        color: Qt.alpha(Theme.foreground, Theme.alphaDisabled)
                    }
                }
            }
        }

        Flickable {
            visible: !!inspector.r
            width: parent.width
            height: parent.height - actions.height - Theme.spacingMd
            contentHeight: info.height
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            Column {
                id: info
                width: parent.width
                spacing: Theme.spacingLg
                opacity: inspector.enter
                transform: Translate { y: (1 - inspector.enter) * 8 }

                // Identity: icon, name, PID / user / parent, state.
                Row {
                    width: parent.width
                    spacing: Theme.spacingLg
                    AppTile {
                        id: bigTile
                        width: 40; height: 40
                        name: inspector.r ? inspector.r.name : ""
                        kernel: !!inspector.r && inspector.r.kthread
                    }
                    Column {
                        width: parent.width - bigTile.width - Theme.spacingLg
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2
                        Text {
                            width: parent.width
                            text: inspector.r ? inspector.r.name : ""
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            font.family: Theme.font
                            font.pixelSize: Theme.fontSizeTitle
                            font.weight: Font.DemiBold
                            color: Theme.foreground
                        }
                        Text {
                            width: parent.width
                            text: inspector.r ? "PID " + inspector.r.pid + " · " + inspector.r.user
                                                + (inspector.d && inspector.d.parent ? " · " + I18n.tr("hijo de %1").arg(inspector.d.parent) : "") : ""
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            font.family: Theme.font
                            font.pixelSize: Theme.fontSizeCaption
                            font.features: { "tnum": 1 }
                            color: Qt.alpha(Theme.foreground, Theme.alphaDisabled)
                        }
                    }
                }
                Rectangle {
                    readonly property color tone: page.selectionGone ? Theme.error
                        : inspector.r && inspector.r.pstate === "R" ? Theme.accent
                        : inspector.r && inspector.r.pstate === "D" ? Theme.accentAlt
                        : inspector.r && inspector.r.pstate === "Z" ? Theme.error : Qt.alpha(Theme.foreground, Theme.alphaIconSec)
                    width: stateRow.implicitWidth + 2 * Theme.spacingMd
                    height: 22
                    radius: height / 2
                    color: Qt.alpha(tone, Theme.alphaSoft)
                    Row {
                        id: stateRow
                        anchors.centerIn: parent
                        spacing: Theme.spacingSm
                        Rectangle { width: 6; height: 6; radius: 3; color: parent.parent.tone; anchors.verticalCenter: parent.verticalCenter }
                        Text {
                            text: !inspector.r ? "" : page.selectionGone ? I18n.tr("Terminado") : Fmt.stateName(inspector.r.pstate, I18n.tr)
                            font.family: Theme.font
                            font.pixelSize: Theme.fontSizeCaption
                            font.weight: Font.Medium
                            color: parent.parent.tone
                        }
                    }
                }

                // CPU and memory tiles with their own short histories.
                Row {
                    width: parent.width
                    spacing: Theme.spacingMd
                    Repeater {
                        model: 2
                        delegate: Rectangle {
                            id: tile
                            required property int index
                            readonly property bool isCpu: index === 0
                            readonly property var hist: !page.sampler ? [] : isCpu ? page.sampler.selectedCpuHistory : page.sampler.selectedMemHistory
                            readonly property var last: hist.length ? hist[hist.length - 1] : null
                            width: (parent.width - Theme.spacingMd) / 2
                            height: 86
                            radius: Theme.radiusSm
                            color: Qt.alpha(Theme.foreground, Theme.alphaFaint)
                            Column {
                                x: Theme.spacingMd; y: Theme.spacingMd
                                width: parent.width - 2 * x
                                spacing: 1
                                Text {
                                    text: tile.isCpu ? "CPU" : I18n.tr("Memoria")
                                    font.family: Theme.font
                                    font.pixelSize: Theme.fontSizeCaption
                                    color: Qt.alpha(Theme.foreground, Theme.alphaDisabled)
                                }
                                Text {
                                    text: page.selectionGone ? "—" : tile.isCpu ? Fmt.percent(tile.last, 1)
                                          : Fmt.bytes(inspector.r ? inspector.r.mem : null)
                                    font.family: Theme.font
                                    font.pixelSize: Theme.fontSizeTitle
                                    font.weight: Font.DemiBold
                                    font.features: { "tnum": 1 }
                                    color: Theme.foreground
                                }
                            }
                            PerfGraph {
                                x: Theme.spacingMd
                                width: parent.width - 2 * x
                                height: 28
                                anchors.bottom: parent.bottom
                                anchors.bottomMargin: Theme.spacingMd
                                values: tile.hist
                                maxValue: tile.isCpu ? Math.max(5, Fmt.niceMax(values, 5)) : 0
                                autoFloor: 16 * 1024 * 1024
                                showGrid: false
                                color: tile.isCpu ? Theme.accent : Theme.accentAlt
                                PerfHint {
                                    text: tile.isCpu ? I18n.tr("CPU de este proceso desde que lo seleccionaste (porcentaje de toda la máquina)")
                                                     : I18n.tr("Memoria residente (RSS) desde que lo seleccionaste")
                                }
                            }
                        }
                    }
                }

                // Command line.
                Rectangle {
                    width: parent.width
                    height: cmdText.implicitHeight + 2 * Theme.spacingMd
                    radius: Theme.radiusSm
                    color: Qt.alpha(Theme.foreground, Theme.alphaFaint)
                    Text {
                        id: cmdText
                        x: Theme.spacingMd; y: Theme.spacingMd
                        width: parent.width - 2 * x
                        text: inspector.d ? inspector.d.cmd || (inspector.r ? inspector.r.cmd : "") : (inspector.r ? inspector.r.cmd : "")
                        textFormat: Text.PlainText
                        wrapMode: Text.WrapAnywhere
                        maximumLineCount: 4
                        elide: Text.ElideRight
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.fontSizeCaption
                        color: Qt.alpha(Theme.foreground, Theme.alphaIconSec)
                    }
                }

                Grid {
                    id: detailGrid
                    columns: 2
                    columnSpacing: Theme.spacingMd
                    rowSpacing: 3
                    width: parent.width
                    readonly property var d: inspector.d
                    readonly property var rowsData: !inspector.r ? [] : [
                        [I18n.tr("Iniciado"), inspector.r.started > 0 ? Fmt.duration(Date.now() / 1000 - inspector.r.started) + " " + I18n.tr("atrás") : "—"],
                        [I18n.tr("Hilos"), String(inspector.r.threads)],
                        [I18n.tr("Pico de memoria"), d ? Fmt.bytes(d.peak) : "…"],
                        ["Swap", d ? Fmt.bytes(d.swap) : "…"],
                        [I18n.tr("Archivos abiertos"), d ? (Fmt.missing(d.fds) ? I18n.tr("sin permiso") : String(d.fds)) : "…"],
                        [I18n.tr("E/S total"), d ? (d.io ? "R " + Fmt.bytes(d.io.read_bytes) + " · W " + Fmt.bytes(d.io.write_bytes) : I18n.tr("sin permiso")) : "…"],
                        [I18n.tr("Cambios de contexto"), d && !Fmt.missing(d.ctxVoluntary) ? d.ctxVoluntary + " / " + d.ctxInvoluntary : "…"],
                        [I18n.tr("Ejecutable"), d ? d.exe || I18n.tr("sin permiso") : "…"],
                        [I18n.tr("Carpeta"), d ? d.cwd || I18n.tr("sin permiso") : "…"],
                        ["cgroup", d ? d.cgroup || "—" : "…"]
                    ]
                    Repeater {
                        model: detailGrid.rowsData.length * 2
                        delegate: Text {
                            required property int index
                            readonly property bool isLabel: index % 2 === 0
                            width: isLabel ? 104 : info.width - 104 - Theme.spacingMd
                            text: detailGrid.rowsData[Math.floor(index / 2)][isLabel ? 0 : 1]
                            textFormat: Text.PlainText
                            elide: isLabel ? Text.ElideRight : Text.ElideMiddle
                            font.family: Theme.font
                            font.pixelSize: Theme.fontSizeCaption
                            font.features: { "tnum": 1 }
                            color: Qt.alpha(Theme.foreground, isLabel ? Theme.alphaDisabled : Theme.alphaIconSec)
                        }
                    }
                }
                Text {
                    visible: inspector.d && inspector.d.error === "gone"
                    text: I18n.tr("El proceso terminó.")
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSizeCaption
                    color: Theme.error
                }
            }
        }

        Column {
            id: actions
            visible: !!inspector.r
            width: parent.width
            anchors.bottom: parent.bottom
            spacing: Theme.spacingMd
            Row {
                width: parent.width
                visible: page.selectedRisk.text.length > 0
                spacing: Theme.spacingSm
                readonly property color tone: page.selectedRisk.level === "helper" || page.selectedRisk.level === "blocked"
                                              ? Qt.alpha(Theme.foreground, Theme.alphaIconSec) : Theme.error
                Text {
                    text: page.selectedRisk.level === "blocked" ? "lock" : "warning"
                    font.family: "Material Symbols Rounded"
                    font.pixelSize: 15
                    color: parent.tone
                }
                Text {
                    width: parent.width - 15 - Theme.spacingSm
                    text: page.selectedRisk.text
                    wrapMode: Text.WordWrap
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSizeCaption
                    color: parent.tone
                }
            }
            Row {
                width: parent.width
                spacing: Theme.spacingMd
                ActionButton {
                    width: (parent.width - Theme.spacingMd) / 2
                    text: I18n.tr("Terminar")
                    iconName: "close"
                    enabled: !page.selectionGone && !page.selectedRisk.blocked
                    helpText: I18n.tr("Pide al proceso que se cierre (SIGTERM, Supr). Puede guardar su estado antes.")
                    onClicked: page.askSignal("TERM")
                }
                ActionButton {
                    width: (parent.width - Theme.spacingMd) / 2
                    text: I18n.tr("Forzar")
                    iconName: "dangerous"
                    danger: true
                    enabled: !page.selectionGone && !page.selectedRisk.blocked
                    helpText: I18n.tr("Cierra el proceso de inmediato (SIGKILL, Mayús+Supr). Se pierde lo no guardado.")
                    onClicked: page.askSignal("KILL")
                }
            }
        }
    }

    // ---- confirmation sheet ----------------------------------------------------------
    Rectangle {
        anchors.fill: parent
        color: Qt.alpha(Theme.background, 0.55)
        opacity: page.confirmSig.length ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: Motion.fast } }
        MouseArea { anchors.fill: parent; onClicked: page.cancelConfirm() }

        Rectangle {
            id: sheet
            anchors.centerIn: parent
            width: 400
            height: sheetColumn.implicitHeight + 2 * Theme.spacingXl + 8
            radius: Theme.radiusXl
            color: Theme.surfaceContainerHighest
            scale: Flags.reduceMotion || page.confirmSig.length ? 1 : Motion.materializeScale
            Behavior on scale { enabled: !Flags.reduceMotion; NumberAnimation { duration: Motion.standard; easing.type: Easing.OutBack; easing.overshoot: 1.1 } }
            MouseArea { anchors.fill: parent }   // swallow clicks inside the sheet
            Accessible.role: Accessible.Dialog
            Accessible.name: confirmTitle.text

            Column {
                id: sheetColumn
                x: Theme.spacingXl + 4
                y: Theme.spacingXl + 4
                width: parent.width - 2 * x
                spacing: Theme.spacingMd
                Text {
                    id: confirmTitle
                    width: parent.width
                    wrapMode: Text.WordWrap
                    text: page.selectedRow ? (page.shownSig === "KILL" ? I18n.tr("¿Forzar el cierre de %1?") : I18n.tr("¿Terminar %1?")).arg(page.selectedRow.name) : ""
                    textFormat: Text.PlainText
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSizeTitle
                    font.weight: Font.DemiBold
                    color: Theme.foreground
                }
                Text {
                    width: parent.width
                    wrapMode: Text.WordWrap
                    text: page.selectedRow ? "PID " + page.selectedRow.pid + " · " + page.selectedRow.user + "\n"
                          + (page.shownSig === "KILL" ? I18n.tr("Se cerrará al instante, sin ocasión de guardar.")
                                                        : I18n.tr("Se le pedirá que se cierre; puede tardar o negarse.")) : ""
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSizeSmall
                    color: Qt.alpha(Theme.foreground, Theme.alphaIconSec)
                }
                Text {
                    width: parent.width
                    visible: page.selectedRisk.text.length > 0
                    wrapMode: Text.WordWrap
                    text: page.selectedRisk.text
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSizeSmall
                    font.weight: Font.Medium
                    color: Theme.error
                }
                Item { width: 1; height: Theme.spacingSm }
                Row {
                    anchors.right: parent.right
                    spacing: Theme.spacingMd
                    ClipboardChip {
                        id: cancelButton
                        text: I18n.tr("Cancelar")
                        focus: true
                        onClicked: page.cancelConfirm()
                        Keys.onEscapePressed: page.cancelConfirm()
                    }
                    ActionButton {
                        width: implicitContentWidth + 2 * Theme.spacingXl
                        height: cancelButton.height
                        text: page.shownSig === "KILL" ? I18n.tr("Forzar cierre") : I18n.tr("Terminar")
                        iconName: page.shownSig === "KILL" ? "dangerous" : ""
                        danger: page.shownSig === "KILL"
                        filled: true
                        onClicked: page.confirm()
                        Keys.onEscapePressed: page.cancelConfirm()
                    }
                }
            }
        }
    }
    onConfirmSigChanged: if (confirmSig.length) { shownSig = confirmSig; cancelButton.forceActiveFocus() }
}
