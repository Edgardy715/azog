import QtQuick
import "../Singletons"

// First-run welcome. Act one forms the logo (a drop merging into the bead) and
// hands it to the real Bead; act two teaches one shortcut per step and waits
// for the user to press it. The scene lives below the Bead layer, so the
// Bead and the surfaces the user opens stay bright above the dimmed desktop.
Item {
    id: root
    property real s: 1
    property real beadY: 27 * s            // centre of the Bead at rest
    property real beadHeight: 38 * s
    property string openSurface: ""        // router.openSurface
    signal finished()

    property string phase: "idle"          // idle intro tour summary outro
    property int shownIndex: 0
    property string stepState: "invite"    // invite opened
    readonly property bool wantsKeys: phase !== "idle" && phase !== "outro"
    readonly property var step: steps[shownIndex]

    readonly property var steps: [
        { keys: ["Enter"], surface: "", title: I18n.tr("La Bead"),
          body: I18n.tr("Está arriba, en el centro. Muestra la hora, la música y los avisos.") },
        { keys: ["Super", "S"], surface: "launcher", title: I18n.tr("Lanzador"),
          body: I18n.tr("Busca y abre aplicaciones. También resuelve cuentas.") },
        { keys: ["Super", "N"], surface: "notifs", title: I18n.tr("Avisos"),
          body: I18n.tr("Tus notificaciones recientes y el modo No molestar.") },
        { keys: ["Super", "V"], surface: "clipboard", title: I18n.tr("Portapapeles"),
          body: I18n.tr("Lo último que copiaste, con texto e imágenes.") },
        { keys: ["Super", "A"], surface: "mixer", title: I18n.tr("Sonido"),
          body: I18n.tr("El volumen de cada aplicación y la salida de audio.") },
        { keys: ["Super", "C"], surface: "connectivity", title: I18n.tr("Conexiones"),
          body: I18n.tr("Wi-Fi y Bluetooth.") },
        { keys: ["Super", "W"], surface: "wallpaper", title: I18n.tr("Fondos"),
          body: I18n.tr("Elige un fondo y los colores de Azog se adaptan a él.") },
        { keys: ["Super", "I"], surface: "settings", title: I18n.tr("Ajustes"),
          body: I18n.tr("Crucible: apariencia, módulos, atajos y más.") },
        { keys: ["Super", "K"], surface: "shortcuts", title: I18n.tr("Atajos"),
          body: I18n.tr("Todos los atajos sobre un teclado. Ábrelo cuando olvides uno.") }
    ]
    readonly property var summary: [
        ["S", I18n.tr("Lanzador")], ["N", I18n.tr("Avisos")],
        ["V", I18n.tr("Portapapeles")], ["A", I18n.tr("Sonido")],
        ["C", I18n.tr("Conexiones")], ["W", I18n.tr("Fondos")],
        ["I", I18n.tr("Ajustes")], ["K", I18n.tr("Atajos")],
        ["U", I18n.tr("Utilidades")], ["M", I18n.tr("Sesión")],
        ["L", I18n.tr("Bloquear")], ["E", I18n.tr("Archivos")],
        ["Enter", I18n.tr("Terminal")], ["Q", I18n.tr("Cerrar ventana")]
    ]

    // ── Choreography values ────────────────────────────────────────────────
    property real scrim: 0          // background alpha
    property real beadIn: 0
    property real travel: 0
    property real fused: 0
    property real wordReveal: 0
    property real letters: 0
    property real subtitle: 0
    property real lift: 0
    property real cardIn: 0
    property real cardLift: 0
    property real contentShow: 0
    property real keysIn: 0
    property real summaryShow: 0
    property real summaryIn: 0
    property bool collapsed: false
    // While a surface the tour opened is up, the card steps aside as a slim pill.
    readonly property bool compact: phase === "tour" && stepState === "opened"
    property real openMix: compact ? 1 : 0
    Behavior on openMix { enabled: !root.reduced; NumberAnimation { duration: Motion.morph; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.morphCurve } }

    readonly property bool reduced: Flags.reduceMotion
    function mv(v) { return reduced ? 0 : Math.round(v * Flags.motionScale) }   // travel
    function fv(v) { return Math.max(1, Math.round(v * Motion.mult)) }         // fades
    function clamp(v) { return Math.max(0, Math.min(1, v)) }
    function easeOut(t) { t = clamp(t); return 1 - Math.pow(1 - t, 3) }

    function start() {
        for (const a of [introAnim, toTour, swapAnim, toSummary, outroAnim]) a.stop()
        scrim = 0; beadIn = 0; travel = 0; fused = 0; wordReveal = 0; letters = 0
        subtitle = 0; lift = 0; cardIn = 0; cardLift = 0; contentShow = 0; keysIn = 0
        summaryShow = 0; summaryIn = 0; collapsed = false
        shownIndex = 0; stepState = "invite"
        phase = "intro"
        keyTarget.forceActiveFocus()
        introAnim.start()
    }
    function next() {
        if (phase === "intro") { introAnim.stop(); toTour.start() }
        else if (phase === "tour" && stepState === "invite" && !swapAnim.running) advance()
        else if (phase === "summary" && !toSummary.running) outro()
    }
    function advance() {
        if (shownIndex + 1 < steps.length) { swapAnim.target = shownIndex + 1; swapAnim.restart() }
        else { phase = "summary"; toSummary.start() }
    }
    function outro() {
        if (phase === "outro" || phase === "idle") return
        for (const a of [introAnim, toTour, swapAnim, toSummary]) a.stop()
        phase = "outro"
        outroAnim.start()
    }

    onOpenSurfaceChanged: {
        if (phase !== "tour" || !step.surface) return
        if (stepState === "invite" && openSurface === step.surface) stepState = "opened"
        else if (stepState === "opened" && openSurface !== step.surface) advance()
    }

    // Act one: scrim, bead, drop, lockup, greeting; then the logo returns to the Bead.
    SequentialAnimation {
        id: introAnim
        ParallelAnimation {
            NumberAnimation { target: root; property: "scrim"; to: 1; duration: root.fv(700); easing.type: Easing.OutCubic }
            SequentialAnimation {
                PauseAnimation { duration: root.fv(250) }
                NumberAnimation { target: root; property: "beadIn"; to: 1; duration: root.fv(520); easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasizedDecelCurve }
            }
            SequentialAnimation {
                PauseAnimation { duration: root.fv(520) }
                NumberAnimation { target: root; property: "travel"; to: 1; duration: root.mv(1050); easing.type: Easing.BezierSpline; easing.bezierCurve: [0.5, 0, 0.18, 1, 1, 1] }
            }
        }
        NumberAnimation { target: root; property: "fused"; to: 1; duration: root.fv(160) }
        ParallelAnimation {
            NumberAnimation { target: root; property: "wordReveal"; to: 1; duration: root.mv(760); easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasizedDecelCurve }
            SequentialAnimation {
                PauseAnimation { duration: root.fv(380) }
                NumberAnimation { target: root; property: "letters"; to: 1; duration: root.fv(900) }
            }
            SequentialAnimation {
                PauseAnimation { duration: root.fv(1000) }
                NumberAnimation { target: root; property: "subtitle"; to: 1; duration: root.fv(450); easing.type: Easing.OutCubic }
            }
        }
        PauseAnimation { duration: root.reduced ? 900 : 1300 }
        ScriptAction { script: toTour.start() }
    }

    SequentialAnimation {
        id: toTour
        ScriptAction { script: { root.phase = "tour"; root.fused = 1; root.wordReveal = 1; root.travel = 1; root.beadIn = 1 } }
        ParallelAnimation {
            NumberAnimation { target: root; property: "lift"; to: 1; duration: root.mv(820) || root.fv(300); easing.type: Easing.BezierSpline; easing.bezierCurve: [0.55, 0, 0.25, 1, 1, 1] }
            NumberAnimation { target: root; property: "scrim"; to: 0.86; duration: root.fv(820); easing.type: Easing.InOutCubic }
            SequentialAnimation {
                PauseAnimation { duration: root.fv(520) }
                NumberAnimation { target: root; property: "cardIn"; to: 1; duration: root.fv(520); easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.emphasizedDecelCurve }
            }
            SequentialAnimation {
                PauseAnimation { duration: root.fv(700) }
                NumberAnimation { target: root; property: "contentShow"; to: 1; duration: root.fv(260) }
            }
            SequentialAnimation {
                PauseAnimation { duration: root.fv(760) }
                NumberAnimation { target: root; property: "keysIn"; to: 1; duration: root.mv(620) || 1 }
            }
        }
    }

    SequentialAnimation {
        id: swapAnim
        property int target: 0
        NumberAnimation { target: root; property: "contentShow"; to: 0; duration: root.fv(150); easing.type: Easing.InCubic }
        ScriptAction { script: { root.stepState = "invite"; root.keysIn = 0; root.shownIndex = swapAnim.target } }
        ParallelAnimation {
            NumberAnimation { target: root; property: "contentShow"; to: 1; duration: root.fv(240); easing.type: Easing.OutCubic }
            NumberAnimation { target: root; property: "keysIn"; to: 1; duration: root.mv(620) || 1 }
        }
    }

    SequentialAnimation {
        id: toSummary
        NumberAnimation { target: root; property: "contentShow"; to: 0; duration: root.fv(160); easing.type: Easing.InCubic }
        NumberAnimation { target: root; property: "summaryShow"; to: 1; duration: root.fv(260) }
        NumberAnimation { target: root; property: "summaryIn"; to: 1; duration: root.mv(900) || 1 }
    }

    SequentialAnimation {
        id: outroAnim
        ParallelAnimation {
            NumberAnimation { target: root; property: "contentShow"; to: 0; duration: root.fv(140) }
            NumberAnimation { target: root; property: "summaryShow"; to: 0; duration: root.fv(140) }
            NumberAnimation { target: root; property: "subtitle"; to: 0; duration: root.fv(140) }
            NumberAnimation { target: root; property: "letters"; to: 0; duration: root.fv(140) }
        }
        ScriptAction { script: root.collapsed = true }
        PauseAnimation { duration: root.mv(380) }
        ParallelAnimation {
            NumberAnimation { target: root; property: "cardLift"; to: 1; duration: root.mv(700) || 1; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.55, 0, 0.25, 1, 1, 1] }
            NumberAnimation { target: root; property: "lift"; to: 1; duration: root.mv(500) || 1 }
            NumberAnimation { target: root; property: "scrim"; to: 0; duration: root.fv(760); easing.type: Easing.InOutCubic }
        }
        ScriptAction { script: { root.phase = "idle"; root.finished() } }
    }

    // ── Layers ────────────────────────────────────────────────────────────
    Rectangle {
        anchors.fill: parent
        color: Qt.alpha(Theme.background, root.scrim)
    }
    MouseArea { anchors.fill: parent; enabled: root.phase !== "idle"; onClicked: keyTarget.forceActiveFocus() }

    Item {
        id: keyTarget
        focus: true
        Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape) root.outro()
            else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter
                     || event.key === Qt.Key_Space || event.key === Qt.Key_Right) root.next()
            else return
            event.accepted = true
        }
    }

    // Act one stage. Lockup geometry in AzogLogo units (782.25 × 295.41).
    Item {
        id: intro
        readonly property real lw: Math.min(500 * root.s, root.width - 64 * root.s)
        readonly property real k: lw / 782.25
        readonly property real lh: 295.41 * k
        readonly property real centreY: root.height / 2 - 56 * root.s
        readonly property real endScale: root.beadHeight * 0.9 / lh
        visible: root.phase !== "idle" && opacity > 0
        width: lw; height: lh
        x: (root.width - lw) / 2
        y: centreY - lh / 2
        opacity: root.lift < 0.55 ? 1 : 1 - (root.lift - 0.55) / 0.45
        transform: [
            Scale {
                origin.x: intro.lw / 2; origin.y: intro.lh / 2
                xScale: 1 - root.easeOut(root.lift) * (1 - intro.endScale)
                yScale: xScale
            },
            Translate { y: root.lift * (root.beadY - intro.centreY) }
        ]

        Item {
            id: lockup
            width: intro.lw; height: intro.lh
            // Before the name arrives the mark sits in the centre of the screen.
            x: (1 - root.wordReveal) * (intro.lw / 2 - 128.37 * intro.k)
            y: (1 - root.wordReveal) * (intro.lh / 2 - 162.19 * intro.k)

            WelcomeFusion {
                x: 128.37 * intro.k - width / 2; y: 162.19 * intro.k - height / 2
                unit: intro.k
                travel: root.travel
                color: Theme.foreground
                beadScale: 0.86 + 0.14 * root.beadIn
                dropAlpha: root.clamp(root.travel * 3)
                opacity: root.beadIn * (1 - root.fused)
                layer.enabled: opacity < 1
            }
            Item {
                width: 250 * intro.k; height: intro.lh
                clip: true
                opacity: root.fused
                AzogLogo { lockup: true; width: intro.lw; height: intro.lh; color: Theme.foreground }
            }
            Item {
                x: 250 * intro.k
                width: intro.lw - x; height: intro.lh
                clip: true
                opacity: root.wordReveal
                AzogLogo {
                    lockup: true
                    x: -250 * intro.k - (1 - root.wordReveal) * 90 * intro.k
                    width: intro.lw; height: intro.lh
                    color: Theme.foreground
                }
            }
        }

        Row {
            id: greeting
            readonly property var glyphs: I18n.tr("Bienvenido").split("")
            anchors.horizontalCenter: parent.horizontalCenter
            y: intro.lh + 6 * root.s
            opacity: 1 - root.clamp(root.lift * 3)
            Repeater {
                model: greeting.glyphs
                Text {
                    id: glyph
                    required property string modelData
                    required property int index
                    readonly property real t: root.easeOut((root.letters * (greeting.glyphs.length + 2) - index) / 3)
                    text: modelData === " " ? " " : modelData
                    color: Theme.foreground
                    font.family: Theme.fontDisplay
                    font.pixelSize: 36 * root.s
                    font.weight: Font.Medium
                    opacity: t
                    transform: Translate { y: (1 - glyph.t) * 18 * root.s }
                }
            }
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            y: greeting.y + greeting.height + 10 * root.s
            text: I18n.tr("Un minuto para conocer lo esencial.")
            color: Theme.iconSecondary
            font.family: Theme.font
            font.pixelSize: 16 * root.s
            opacity: root.subtitle * (1 - root.clamp(root.lift * 3))
            transform: Translate { y: (1 - root.subtitle) * 8 * root.s }
        }
    }

    // Points at the real Bead during the first step.
    Item {
        id: pointer
        visible: opacity > 0
        opacity: root.phase === "tour" && root.shownIndex === 0 ? root.contentShow : 0
        x: root.width / 2 - 10 * root.s
        y: root.beadY + root.beadHeight / 2 + 14 * root.s + bobOffset
        width: 20 * root.s; height: 12 * root.s
        property real bobOffset: 0
        SequentialAnimation on bobOffset {
            running: pointer.visible && !root.reduced
            loops: Animation.Infinite
            NumberAnimation { to: 6 * root.s; duration: 700; easing.type: Easing.InOutSine }
            NumberAnimation { to: 0; duration: 700; easing.type: Easing.InOutSine }
        }
        Canvas {
            anchors.fill: parent
            onPaint: {
                const g = getContext("2d")
                g.reset()
                g.strokeStyle = Theme.foreground
                g.lineWidth = 2.5 * root.s
                g.lineCap = "round"; g.lineJoin = "round"
                g.beginPath()
                g.moveTo(2 * root.s, height - 2 * root.s)
                g.lineTo(width / 2, 2 * root.s)
                g.lineTo(width - 2 * root.s, height - 2 * root.s)
                g.stroke()
            }
        }
    }

    // ── Act two: the card ──────────────────────────────────────────────────
    Rectangle {
        id: card
        readonly property real pad: 26 * root.s
        readonly property real drop: 30 * root.s
        readonly property bool summarising: root.phase === "summary" || root.summaryShow > 0
        readonly property real fullW: summarising ? 660 * root.s
            : root.compact ? openedRow.implicitWidth + 44 * root.s : 580 * root.s
        readonly property real fullH: summarising ? summaryContent.implicitHeight + pad * 2
            : root.compact ? openedRow.implicitHeight + 24 * root.s : stepContent.implicitHeight + pad * 2
        readonly property real restY: root.height - (64 - 40 * root.openMix) * root.s - height
        visible: root.cardIn > 0 && root.phase !== "idle"
        width: root.collapsed ? drop : Math.min(fullW, root.width - 32 * root.s)
        height: root.collapsed ? drop : fullH
        radius: Math.min(28 * root.s, height / 2)
        x: (root.width - width) / 2
        y: restY + (1 - root.cardIn) * 48 * root.s + root.cardLift * (root.beadY - height / 2 - restY)
        opacity: root.cardIn * (root.cardLift < 0.7 ? 1 : 1 - (root.cardLift - 0.7) / 0.3)
        color: Theme.surfaceContainer
        border.width: Theme.borderHairline
        border.color: Theme.border
        clip: true
        Behavior on width { enabled: !root.reduced; NumberAnimation { duration: Motion.morph; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.morphCurve } }
        Behavior on height { enabled: !root.reduced; NumberAnimation { duration: Motion.morph; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.morphCurve } }

        Column {
            id: stepContent
            x: (card.width - width) / 2
            y: card.pad
            width: Math.min(580 * root.s, root.width - 32 * root.s) - card.pad * 2
            spacing: 0
            visible: opacity > 0
            opacity: root.contentShow * (1 - root.openMix)
            transform: Translate { y: (1 - root.contentShow) * 8 * root.s }

            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 6 * root.s
                Repeater {
                    model: root.steps.length
                    Rectangle {
                        required property int index
                        readonly property bool current: index === root.shownIndex
                        width: current ? 22 * root.s : 6 * root.s
                        height: 6 * root.s
                        radius: height / 2
                        color: index <= root.shownIndex ? Theme.accent : Qt.alpha(Theme.foreground, Theme.alphaSubtle)
                        Behavior on width { enabled: !root.reduced; NumberAnimation { duration: Motion.morph; easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.morphCurve } }
                        Behavior on color { ColorAnimation { duration: Motion.standard } }
                    }
                }
            }
            Item { width: 1; height: 26 * root.s }
            Row {
                id: keyRow
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 12 * root.s
                Repeater {
                    id: keysRepeater
                    model: root.step.keys
                    Row {
                        id: keyCell
                        required property string modelData
                        required property int index
                        property alias cap: cap
                        spacing: 12 * root.s
                        Text {
                            visible: keyCell.index > 0
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.verticalCenterOffset: -3 * root.s
                            text: "+"
                            color: Theme.iconSecondary
                            font.family: Theme.fontDisplay
                            font.pixelSize: 24 * root.s
                            opacity: root.clamp(root.keysIn * 2)
                        }
                        WelcomeKeycap {
                            id: cap
                            s: root.s
                            label: keyCell.modelData
                            held: root.stepState === "opened"
                            arrival: root.keysIn * (1 + 0.3 * (root.step.keys.length - 1)) - 0.3 * keyCell.index
                        }
                    }
                }
            }
            Item { width: 1; height: 22 * root.s }
            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: root.step.title
                color: Theme.foreground
                font.family: Theme.fontDisplay
                font.pixelSize: 24 * root.s
                font.weight: Font.DemiBold
            }
            Item { width: 1; height: 6 * root.s }
            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                text: root.step.body
                color: Theme.iconSecondary
                font.family: Theme.font
                font.pixelSize: 15 * root.s
                lineHeight: 1.15
            }
            Item { width: 1; height: 20 * root.s }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 16 * root.s
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.stepState === "opened"
                        ? I18n.tr("Así se abre. Ciérralo con Esc o con el mismo atajo.")
                        : root.step.surface ? I18n.tr("Pruébalo ahora") : I18n.tr("Pulsa Enter para seguir")
                    color: root.stepState === "opened" ? Theme.accent : Theme.foreground
                    font.family: Theme.font
                    font.pixelSize: 14 * root.s
                    font.weight: Font.Medium
                    Behavior on color { ColorAnimation { duration: Motion.standard } }
                }
                WelcomeHint {
                    visible: root.stepState === "invite" && root.step.surface !== ""
                    glyph: "↵"; label: I18n.tr("saltar"); s: root.s
                    onClicked: root.next()
                }
                WelcomeHint {
                    visible: root.stepState === "invite"
                    glyph: "esc"; label: I18n.tr("salir"); s: root.s
                    onClicked: root.outro()
                }
            }
        }

        Row {
            id: openedRow
            anchors.centerIn: parent
            spacing: 14 * root.s
            visible: opacity > 0
            opacity: root.openMix * root.contentShow
            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6 * root.s
                Repeater {
                    model: root.step.keys
                    WelcomeKeycap {
                        required property string modelData
                        s: root.s * 0.62
                        label: modelData
                        held: true
                    }
                }
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: I18n.tr("Así se abre. Ciérralo con Esc o con el mismo atajo.")
                color: Theme.foreground
                font.family: Theme.font
                font.pixelSize: 14 * root.s
                font.weight: Font.Medium
            }
        }

        Column {
            id: summaryContent
            x: card.pad
            y: card.pad
            width: Math.min(660 * root.s, root.width - 32 * root.s) - card.pad * 2
            visible: root.summaryShow > 0
            opacity: root.summaryShow
            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: I18n.tr("Todo en un vistazo")
                color: Theme.foreground
                font.family: Theme.fontDisplay
                font.pixelSize: 24 * root.s
                font.weight: Font.DemiBold
            }
            Item { width: 1; height: 6 * root.s }
            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: I18n.tr("Super + K los muestra cuando los necesites.")
                color: Theme.iconSecondary
                font.family: Theme.font
                font.pixelSize: 15 * root.s
            }
            Item { width: 1; height: 22 * root.s }
            Grid {
                anchors.horizontalCenter: parent.horizontalCenter
                columns: 2
                columnSpacing: 36 * root.s
                rowSpacing: 12 * root.s
                Repeater {
                    model: root.summary
                    Row {
                        id: entry
                        required property var modelData
                        required property int index
                        readonly property real t: root.easeOut(root.summaryIn * (root.summary.length / 2 + 3) / 3 - Math.floor(index / 2) / 3)
                        width: 260 * root.s
                        spacing: 12 * root.s
                        opacity: t
                        transform: Translate { y: (1 - entry.t) * 10 * root.s }
                        Rectangle {
                            width: Math.max(96 * root.s, chipText.implicitWidth + 20 * root.s); height: 28 * root.s
                            radius: 8 * root.s
                            color: Theme.surfaceContainerHighest
                            border.width: Theme.borderHairline
                            border.color: Qt.alpha(Theme.foreground, Theme.alphaHairline)
                            Text {
                                id: chipText
                                anchors.centerIn: parent
                                text: "Super + " + entry.modelData[0]
                                color: Theme.foreground
                                font.family: Theme.fontMono
                                font.pixelSize: 12 * root.s
                            }
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: entry.modelData[1]
                            color: Theme.foreground
                            font.family: Theme.font
                            font.pixelSize: 15 * root.s
                        }
                    }
                }
            }
            Item { width: 1; height: 24 * root.s }
            WelcomeHint {
                anchors.horizontalCenter: parent.horizontalCenter
                glyph: "↵"; label: I18n.tr("Empezar"); s: root.s * 1.2
                opacity: root.clamp(root.summaryIn * 2 - 1)
                onClicked: root.outro()
            }
        }
    }

    Timer {
        interval: 2600
        repeat: true
        triggeredOnStart: false
        running: root.phase === "tour" && root.stepState === "invite" && root.keysIn >= 1 && !root.reduced
        onTriggered: {
            for (let i = 0; i < keysRepeater.count; i++) {
                const cell = keysRepeater.itemAt(i)
                if (cell) cell.cap.demo(i * 120)
            }
        }
    }
}
