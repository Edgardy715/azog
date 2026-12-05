pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import "../Singletons"

Item {
    id: root
    property var previewPalette: Theme
    property int activeId: 1
    property int count: 5
    property var occupied: ({})
    property real s: 1
    property bool integrated: false
    property real integration: integrated ? 1 : 0
    property bool docking: false
    property bool animateChanges: true
    property bool miniature: false
    property string style: "numbers"
    property real availableWidth: 320
    property int hoverId: 0
    property bool presented: true
    readonly property bool resizeAnimated: visible && animateChanges && !Flags.reduceMotion
        && (integration === 0 || integration === 1)
    readonly property bool lensAnimating: lensMotion.running
    onVisibleChanged: if (!visible) {
        hoverId = 0
        root.finishResize()
        lens.lensX = lens.targetX
        lens.velocityX = 0
    }
    function finishResize() {
        resizeBehavior.enabled = false
        root.width = root.targetWidth
        root.width = Qt.binding(() => root.targetWidth)
        resizeBehavior.enabled = Qt.binding(() => root.resizeAnimated)
    }
    signal requestWorkspaces()
    signal workspaceRequested(int id)
    // Styles drawn here; the rest are Rail*.qml art over the same lens physics.
    readonly property bool builtinMarks: ["dots", "bars", "capsules", "pacman"].includes(style)
    readonly property var artStyles: ({ mercury: mercuryArt, pokeball: pokeballArt, snake: snakeArt,
        mario: marioArt, hearts: heartsArt, sharingan: sharinganArt, constellation: constellationArt })
    function cellCenter(id) { return navWidth + inset + (id - 0.5) * slot }
    function cellExposure(id) {
        return Math.max(0, Math.min(1, (width - navWidth - inset - (id - 1) * slot - slot * 0.75) / (slot * 0.25)))
    }
    function cellState(id) { return occupied[id] || ({ occupied: false, urgent: false }) }
    onActiveIdChanged: hoverId = 0
    readonly property real navWidth: ((miniature ? 46 : 60) - 20 * integration) * s
    readonly property real slot: Math.min((style === "numbers" ? 38 - 10 * integration : 24 - 2 * integration) * s,
        Math.max(19 * s, (availableWidth - navWidth - 8 * s) / count))
    readonly property real lateralGlass: Math.min(1, (1 - integration) * 3)
    readonly property real inset: 4 * s
    readonly property real targetWidth: navWidth + count * slot + inset * 2
    readonly property bool fits: count > 0 && targetWidth <= availableWidth
    width: targetWidth
    Behavior on width {
        id: resizeBehavior
        enabled: root.resizeAnimated
        SmoothedAnimation { velocity: -1; duration: Motion.morph }
    }
    onAnimateChangesChanged: if (!animateChanges) root.finishResize()
    height: 48 * s
    visible: fits

    Item {
        x: root.navWidth
        y: 5 * root.s
        width: root.width - x
        height: 38 * root.s
        PillMaterial { previewPalette: root.previewPalette; opacity: root.lateralGlass; visible: opacity > 0; s: root.s; morphRadius: parent.height / 2; mode: "lateral" }
    }

    Item {
        id: navButton
        x: 0
        anchors.verticalCenter: parent.verticalCenter
        width: (38 - 2 * root.integration) * root.s
        height: width
        PillMaterial { previewPalette: root.previewPalette; opacity: root.lateralGlass; visible: opacity > 0; s: root.s; morphRadius: parent.height / 2; mode: "lateral" }
        // Same lateral glass as the rail at rest; the accent wash only answers hover/focus.
        Rectangle {
            anchors.fill: parent
            visible: opacity > 0.005
            opacity: navHit.motion.presence
            radius: height / 2
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.alpha(root.previewPalette.accent, 0.05) }
                GradientStop { position: 1; color: Qt.alpha(root.previewPalette.accent, 0.34) }
            }
            border.width: Theme.borderHairline
            border.color: Qt.alpha(root.previewPalette.accent, 0.19)
        }
        MaterialIcon {
            anchors.centerIn: parent
            iconName: "dashboard"
            font.pixelSize: 20 * root.s
            width: 20 * root.s; height: width
            color: Qt.tint(root.previewPalette.foreground, Qt.alpha(root.previewPalette.accent, navHit.motion.presence))
            scale: navHit.motion.visualScale
            Accessible.ignored: true
        }
        MotionArea {
            id: navHit
            objectName: "workspaceNavigationHit"
            anchors.fill: parent
            feedbackEnabled: false
            accessibleName: I18n.tr("Abrir espacios de trabajo")
            onClicked: root.requestWorkspaces()
        }
    }
    Rectangle {
        id: lens
        visible: root.style === "numbers"
        objectName: "workspaceLens"
        readonly property int destination: root.hoverId > 0 ? root.hoverId : Math.max(1, root.activeId)
        // Always inside the pill, even if the lens is wider than the cell.
        readonly property real targetX: Math.max(root.navWidth, Math.min(root.width - lens.width,
            root.navWidth + root.inset + (destination - 1) * root.slot + (root.slot - lens.width) / 2))
        property real lensX: targetX
        property real velocityX: 0
        readonly property real distance: Math.abs(targetX - lensX)
        readonly property real stretch: Math.min(7 * root.s, Math.abs(velocityX) * 0.025)
        readonly property real travel: Math.min(1, Math.abs(velocityX) / 320)
        Component.onCompleted: lensX = targetX
        onTargetXChanged: if (root.docking || Flags.reduceMotion || !root.visible) {
            lensX = targetX
            velocityX = 0
        }
        x: lensX
        y: (root.height - height) / 2
        // The lens never exceeds its cell plus a margin: with narrow cells
        // (previews, many desktops) it doesn't cover neighbours or the clock.
        width: root.miniature ? Math.min(26 * root.s, root.slot * 0.8) : Math.min(root.slot + 8 * root.s,
            (root.style === "numbers" ? 46 + (Math.min(28, root.slot / root.s) - 46) * root.integration : 20) * root.s)
        height: width
        radius: height / 2
        color: Qt.tint(root.previewPalette.cardTop, Qt.alpha(root.previewPalette.accent, 0.26))
        // Pinned at the trailing edge: the leading edge reaches ahead and the
        // tail follows, so travel reads as liquid rather than a centred squash.
        // Stretch is proportional to |velocity|, so the origin flip is invisible.
        transform: Scale {
            origin.x: lens.velocityX >= 0 ? 0 : lens.width; origin.y: lens.height / 2
            xScale: 1 + lens.stretch / lens.width
            yScale: 1 - lens.stretch / (lens.height * 4)
        }
        layer.enabled: !root.miniature && root.integration < 0.75
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: Qt.alpha(root.previewPalette.accent, 0.60 * Math.max(0, 1 - root.integration / 0.75))
            shadowBlur: 0.75
            shadowVerticalOffset: 2 * root.s
        }
        gradient: root.miniature ? null : lensGradient
        property Gradient lensGradient: Gradient {
            GradientStop { position: 0; color: Qt.alpha(root.previewPalette.cardTop, 0.92 - 0.57 * root.integration) }
            GradientStop { position: 0.28; color: Qt.alpha(root.previewPalette.accent, 0.40 - 0.22 * root.integration) }
            GradientStop { position: 0.76; color: Qt.alpha(root.previewPalette.accent, 0.85 - 0.51 * root.integration) }
            GradientStop { position: 1; color: Qt.alpha(root.previewPalette.accent, 0.36 - 0.18 * root.integration) }
        }
        border.width: Theme.borderHairline
        border.color: Qt.alpha(root.previewPalette.accent, 0.70 - 0.44 * root.integration)
        FrameAnimation {
            id: lensMotion
            running: root.visible && !root.docking && !Flags.reduceMotion
                && (lens.distance > 0.5 || Math.abs(lens.velocityX) > 10)
            onTriggered: {
                const dt = Math.min(0.05, frameTime)
                const omega = root.hoverId > 0 ? 28 : 23
                const damping = 0.94
                const offset = lens.lensX - lens.targetX
                const speed = lens.velocityX
                const damped = omega * Math.sqrt(1 - damping * damping)
                const phase = damped * dt
                const decay = Math.exp(-damping * omega * dt)
                lens.lensX = lens.targetX + decay * (offset * Math.cos(phase)
                    + (speed + damping * omega * offset) / damped * Math.sin(phase))
                lens.velocityX = decay * (speed * Math.cos(phase)
                    - (omega * omega * offset + damping * omega * speed) / damped * Math.sin(phase))
                if (root.style === "pacman") {
                    pacman.chewPhase = (pacman.chewPhase + dt / 0.24) % 1
                    if (Math.abs(lens.velocityX) > 10) pacman.facingLeft = lens.velocityX < 0
                }
                if (lens.distance < 0.5 && Math.abs(lens.velocityX) < 10) {
                    lens.lensX = lens.targetX
                    lens.velocityX = 0
                }
            }
        }
        Connections {
            target: Flags
            function onReduceMotionChanged() {
                if (Flags.reduceMotion) {
                    root.finishResize()
                    lens.lensX = lens.targetX
                    lens.velocityX = 0
                }
            }
        }
    }

    Shape {
        id: pacman
        objectName: "workspacePacman"
        property real chewPhase: 0
        property bool facingLeft: false
        readonly property bool chewing: visible && lensMotion.running
        property real mouthAngle: chewing ? 4 + 40 * (0.5 + 0.5 * Math.cos(chewPhase * 2 * Math.PI)) : 18
        Behavior on mouthAngle {
            enabled: !pacman.chewing && pacman.visible && !Flags.reduceMotion
            NumberAnimation { duration: Motion.hover; easing.type: Motion.easeStandard }
        }
        transform: Scale { origin.x: pacman.width / 2; xScale: pacman.facingLeft ? -1 : 1 }
        visible: root.style === "pacman"
        x: lens.x + (lens.width - width) / 2
        y: (root.height - height) / 2
        width: 20 * root.s; height: width
        preferredRendererType: Shape.CurveRenderer
        layer.enabled: visible
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: Qt.alpha(root.previewPalette.accent, 0.50)
            shadowBlur: 0.8
            blurMax: 16
        }
        ShapePath {
            strokeWidth: 0
            fillColor: root.previewPalette.accent
            PathAngleArc { centerX: 10 * root.s; centerY: 10 * root.s; radiusX: 9 * root.s; radiusY: 9 * root.s; startAngle: pacman.mouthAngle; sweepAngle: 360 - 2 * pacman.mouthAngle; moveToStart: true }
            PathLine { x: 10 * root.s; y: 10 * root.s }
            PathLine { x: (10 + 9 * Math.cos(pacman.mouthAngle * Math.PI / 180)) * root.s; y: (10 + 9 * Math.sin(pacman.mouthAngle * Math.PI / 180)) * root.s }
        }
    }

    Loader {
        objectName: "workspaceArt"
        anchors.fill: parent
        active: root.artStyles[root.style] !== undefined
        sourceComponent: root.artStyles[root.style] ?? null
    }
    Component { id: mercuryArt; RailMercury { rail: root; lens: lens } }
    Component { id: pokeballArt; RailPokeball { rail: root; lens: lens } }
    Component { id: snakeArt; RailSnake { rail: root; lens: lens } }
    Component { id: marioArt; RailMario { rail: root; lens: lens } }
    Component { id: heartsArt; RailHearts { rail: root; lens: lens } }
    Component { id: sharinganArt; RailSharingan { rail: root; lens: lens } }
    Component { id: constellationArt; RailConstellation { rail: root; lens: lens } }

    Row {
        x: root.navWidth + root.inset
        anchors.verticalCenter: parent.verticalCenter
        Repeater {
            model: root.count
            delegate: Item {
                id: cell
                required property int index
                readonly property int wsId: index + 1
                readonly property real exposure: Math.max(0, Math.min(1,
                    (root.width - root.navWidth - root.inset - x - root.slot * 0.75) / (root.slot * 0.25)))
                opacity: exposure
                enabled: exposure > 0.99
                readonly property var workspaceState: root.occupied[wsId] || ({ occupied: false, urgent: false })
                readonly property real centerDistance: Math.abs(lens.x + lens.width / 2
                    - (root.navWidth + root.inset + x + width / 2))
                readonly property real highlight: Math.max(0, 1 - centerDistance / root.slot)
                readonly property real coverage: Math.max(0, Math.min(1,
                    (lens.width / 2 + 6 * root.s - centerDistance) / (10 * root.s)))
                // Discrete state eases in; lens proximity (highlight) stays continuous.
                property real occupiedLevel: workspaceState.occupied ? 1 : 0
                property real hoverLevel: hit.containsMouse ? 1 : 0
                property real urgentLevel: workspaceState.urgent ? 1 : 0
                property real accentLevel: (workspaceState.urgent && highlight < 0.5 && !hit.containsMouse)
                    || (root.hoverId > 0 && wsId === root.activeId && root.hoverId !== root.activeId) ? 1 : 0
                Behavior on occupiedLevel { SmoothedAnimation { velocity: -1; duration: Motion.standardSmall } }
                Behavior on hoverLevel { SmoothedAnimation { velocity: -1; duration: Motion.hover } }
                Behavior on urgentLevel { SmoothedAnimation { velocity: -1; duration: Motion.standardSmall } }
                Behavior on accentLevel { SmoothedAnimation { velocity: -1; duration: Motion.hover } }
                function mix(a, b, t) {
                    return Qt.rgba(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t,
                        a.b + (b.b - a.b) * t, a.a + (b.a - a.a) * t)
                }
                width: root.slot
                height: root.height

                Text {
                    visible: root.style === "numbers"
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.verticalCenter: parent.verticalCenter
                    text: cell.wsId
                    readonly property real restAlpha: 0.36 + 0.34 * cell.occupiedLevel
                    color: cell.mix(Qt.alpha(root.previewPalette.foreground,
                            Math.max(restAlpha + (1 - restAlpha) * cell.hoverLevel, cell.highlight)),
                        root.previewPalette.accent, cell.accentLevel)
                    font.family: Theme.fontDisplay
                    font.pixelSize: Theme.fontSizeBodyLg * root.s
                    font.weight: Font.DemiBold
                    opacity: 1 - lens.travel * cell.coverage
                    scale: hit.motion.visualScale
                }
                Rectangle {
                    id: workspaceMark
                    objectName: "workspaceMark-" + cell.wsId
                    layer.enabled: visible && root.style !== "pacman"
                        && (cell.highlight > 0.01 || cell.workspaceState.urgent || hit.containsMouse)
                    layer.effect: MultiEffect {
                        shadowEnabled: true
                        shadowColor: Qt.alpha(root.previewPalette.accent, 0.85)
                        shadowBlur: 0.8
                        blurMax: 12
                    }
                    visible: root.builtinMarks
                    anchors.centerIn: parent
                    width: (root.style === "bars" ? 4 : root.style === "capsules" ? 6 + 14 * cell.highlight : root.style === "pacman" ? 4 : 6 + 4 * cell.highlight) * root.s
                    height: (root.style === "bars" ? 7 + 13 * cell.highlight : root.style === "capsules" ? 6 : root.style === "pacman" ? 4 : 6 + 4 * cell.highlight) * root.s
                    radius: Math.min(width, height) / 2
                    color: cell.workspaceState.urgent || cell.highlight > 0.5 ? root.previewPalette.accent : root.previewPalette.foreground
                    readonly property real restAlpha: 0.25 + 0.4 * cell.occupiedLevel
                    opacity: root.style === "pacman" ? (1 - cell.highlight) * (0.35 + 0.45 * cell.occupiedLevel)
                        : Math.max(restAlpha + (1 - restAlpha) * Math.max(cell.hoverLevel, cell.urgentLevel), cell.highlight)
                }
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: root.style === "numbers"
                    y: 33 * root.s
                    width: 3 * root.s
                    height: width
                    radius: width / 2
                    color: root.previewPalette.accent
                    opacity: cell.occupiedLevel * (1 - cell.coverage)
                    scale: Flags.reduceMotion ? 1 : 0.4 + 0.6 * cell.occupiedLevel
                }
                MotionArea {
                    id: hit
                    anchors.fill: parent
                    feedbackEnabled: false
                    accessibleName: I18n.tr("Ir al escritorio %1").arg(cell.wsId)
                    onActiveFocusChanged: { if (activeFocus) root.hoverId = cell.wsId; else if (root.hoverId === cell.wsId) root.hoverId = 0 }
                    onEntered: root.hoverId = cell.wsId
                    onExited: if (root.hoverId === cell.wsId) root.hoverId = 0
                    onClicked: root.workspaceRequested(cell.wsId)
                }
            }
        }
    }
}
