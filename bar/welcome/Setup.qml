import QtQuick
import Quickshell
import Quickshell.Io
import "../Singletons"
import "../components"

// First-run setup: language, wallpaper, clock format, then the machine type the
// installer detected. Choices are applied together on Finish: settings saved
// through Config, the wallpaper set through Wallpapers (its transition plays as
// this closes), and the clock format carried to the terminal prompt, Neovim and
// the login screen. Skip leaves everything as it is.
Item {
    id: root
    signal finished()
    focus: true

    Rectangle { anchors.fill: parent; color: Tok.bg }

    // ---- state -----------------------------------------------------------
    property int step: 0
    property int dir: 1
    property bool kbActive: false
    property bool closing: false
    property bool introDone: false
    property string lang: I18n.language === "en" ? "en" : "es"
    property bool h24: !Config.appearance.time12h
    property string device: "laptop"
    property string shell: "fish"
    property string loginShell: ""
    property int wall: 0
    property var walls: []          // file names found in the wallpaper folder
    readonly property int lastStep: 6
    property date now: new Date()
    Timer { interval: 1000; running: true; repeat: true; onTriggered: root.now = Regional.now() }
    Timer { interval: Tok.d(1410); running: true; onTriggered: root.introDone = true }
    Component.onCompleted: { now = Regional.now(); forceActiveFocus() }

    readonly property string wallDir: Config.wallpaperDir
    readonly property var wallChoices: [
        { file: "azog-mercury.jpg", en: "Mercury", es: "Mercurio" },
        { file: "azog-ink.png", en: "Ink", es: "Tinta" },
        { file: "azog-slate.png", en: "Slate", es: "Pizarra" },
        { file: "azog-paper.png", en: "Paper", es: "Papel" }]
    function wallUrl(name) { return "file://" + (wallDir + "/" + name).split("/").map(encodeURIComponent).join("/") }
    function wallName(name) {
        const hit = wallChoices.find(choice => choice.file === name)
        return hit ? hit[lang] : name
    }

    // ---- copy ------------------------------------------------------------
    readonly property var copy: ({
        en: {
            heroTitle: "Welcome to Azog", heroSub: "Let's set up your desktop. It takes about a minute.",
            start: "Get started", next: "Continue", back: "Back", finish: "Start using Azog", skip: "Skip",
            langTitle: "Choose your language", langSub: "You can change it later in Azog Settings.",
            wallTitle: "Pick a wallpaper", wallSub: "Azog takes its colors from it.",
            timeTitle: "How do you read the time?", timeSub: "Used by the bar, the lock screen, the login and the terminal.",
            h24: "24 h", h12: "12 h",
            shellTitle: "Choose your shell", shellSub: "Both suggest as you type, color your commands and use the same prompt.",
            fishDesc: "Friendly, ready to use", zshDesc: "Classic, bash compatible",
            shellNote: "Azog will ask for your password to make it your login shell.",
            devTitle: "Your computer", devScan: "Checking what Azog is running on.",
            devSubLaptop: "It has a battery, so Azog was set up for a laptop.",
            devSubDesktop: "It has no battery, so Azog was set up for a desktop.", detecting: "Detecting",
            laptop: "Laptop", laptopDesc: "Battery, brightness keys and a lid", desktop: "Desktop", desktopDesc: "Always plugged in, no lid",
            fxLaptop: ["Battery level in the bar", "Locks after 5 minutes, suspends after 30", "Closing the lid with a monitor attached turns the panel off"],
            fxDesktop: ["No battery indicator", "Locks after 10 minutes, never suspends on its own", "No lid handling"],
            doneTitle: "You're ready", doneSub: "Your choices are saved. You can change them any time in Azog Settings.",
            kLang: "Language", kWall: "Wallpaper", kTime: "Time", kDev: "Computer", kShell: "Terminal", unchanged: "Unchanged",
            locale: "en_US", dateFmt: "dddd, MMMM d"
        },
        es: {
            heroTitle: "Te damos la bienvenida a Azog", heroSub: "Vamos a preparar tu escritorio. Lleva cerca de un minuto.",
            start: "Empezar", next: "Continuar", back: "Atrás", finish: "Empezar a usar Azog", skip: "Omitir",
            langTitle: "Elige tu idioma", langSub: "Puedes cambiarlo después en Ajustes de Azog.",
            wallTitle: "Elige un fondo", wallSub: "Los colores de Azog se adaptan a él.",
            timeTitle: "¿Cómo lees la hora?", timeSub: "Se usa en la barra, el bloqueo, el inicio de sesión y la terminal.",
            h24: "24 h", h12: "12 h",
            shellTitle: "Elige tu shell", shellSub: "Las dos sugieren mientras escribes, colorean tus comandos y usan el mismo prompt.",
            fishDesc: "Amigable y lista para usar", zshDesc: "Clásica, compatible con bash",
            shellNote: "Azog te pedirá tu contraseña para que sea tu shell de inicio de sesión.",
            devTitle: "Tu equipo", devScan: "Comprobando en qué equipo se ejecuta Azog.",
            devSubLaptop: "Tiene batería, así que Azog quedó preparado para un portátil.",
            devSubDesktop: "No tiene batería, así que Azog quedó preparado para un equipo de sobremesa.", detecting: "Detectando",
            laptop: "Portátil", laptopDesc: "Batería, teclas de brillo y tapa", desktop: "Sobremesa", desktopDesc: "Siempre enchufado, sin tapa",
            fxLaptop: ["Nivel de batería en la barra", "Se bloquea a los 5 minutos y suspende a los 30", "Al cerrar la tapa con un monitor conectado se apaga la pantalla"],
            fxDesktop: ["Sin indicador de batería", "Se bloquea a los 10 minutos y nunca suspende solo", "Sin gestión de tapa"],
            doneTitle: "Todo listo", doneSub: "Tus elecciones quedan guardadas. Puedes cambiarlas cuando quieras en Ajustes de Azog.",
            kLang: "Idioma", kWall: "Fondo", kTime: "Hora", kDev: "Equipo", kShell: "Terminal", unchanged: "Sin cambios",
            locale: "es_ES", dateFmt: "dddd, d 'de' MMMM"
        }
    })
    readonly property var tx: copy[lang]

    // ---- navigation ------------------------------------------------------
    function go(n) {
        if (closing || n < 0 || n > lastStep || n === step) return
        dir = n > step ? 1 : -1
        // No Azog wallpapers in the folder: nothing to pick, so that step is passed over.
        if (n === 2 && !walls.length) n += dir
        step = n
        if (n === 0) hero.replay()
    }
    function forward() {
        if (step < lastStep) go(step + 1)
        else finish(true)
    }
    function pick(delta) {
        if (step === 1) lang = delta > 0 ? "es" : "en"
        else if (step === 2 && walls.length) wall = Math.max(0, Math.min(walls.length - 1, wall + delta))
        else if (step === 3) h24 = delta < 0
        else if (step === 4) shell = delta > 0 ? "zsh" : "fish"
    }
    Keys.onPressed: (e) => {
        if (closing) return
        kbActive = true
        if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) forward()
        else if (e.key === Qt.Key_Backspace || e.key === Qt.Key_Escape) go(step - 1)
        else if (e.key === Qt.Key_Right) pick(1)
        else if (e.key === Qt.Key_Left) pick(-1)
        else return
        e.accepted = true
    }

    // ---- apply -------------------------------------------------------------
    property string pendingWall: ""
    property bool applyClock: false
    property bool applyShell: false
    // AZOG_SETUP_PREVIEW=1 (bar/setup-preview.qml): the whole flow, nothing applied.
    readonly property bool preview: Quickshell.env("AZOG_SETUP_PREVIEW") === "1"
    function finish(apply) {
        if (closing) return
        closing = true
        if (apply && !preview) {
            const result = Config.update({ regional: { language: lang }, appearance: { time12h: !h24 } })
            if (result.ok) Config.save()
            else console.warn("setup: settings rejected", JSON.stringify(result.errors))
            const chosen = walls.length ? wallDir + "/" + walls[wall] : ""
            if (chosen && chosen !== Wallpapers.current) pendingWall = chosen
            applyClock = true
            applyShell = shell !== loginShell
        }
        closer.start()
    }
    // The wallpaper transition plays once this screen is gone, so it is seen.
    function applyWallpaper() { if (pendingWall) Wallpapers.setWallpaper(pendingWall, Qt.point(0.5, 0.5)) }

    // ---- probes ------------------------------------------------------------
    Process {
        running: true
        command: ["sh", "-c", "cd \"$1\" 2>/dev/null && ls -1 -- azog-mercury.jpg azog-ink.png azog-slate.png azog-paper.png 2>/dev/null", "sh", root.wallDir]
        stdout: StdioCollector {
            onStreamFinished: {
                const order = root.wallChoices.map(choice => choice.file)
                const found = text.split("\n").filter(name => name.length).sort((a, b) => order.indexOf(a) - order.indexOf(b))
                const current = String(Wallpapers.current || "")
                root.walls = found
                const at = found.findIndex(name => current.endsWith("/" + name))
                root.wall = Math.max(0, at)
            }
        }
    }
    // The login shell now, so the setup starts on it.
    Process {
        running: true
        command: ["sh", "-c", "getent passwd \"$(id -un)\" | cut -d: -f7"]
        stdout: StdioCollector {
            onStreamFinished: {
                const name = text.trim().split("/").pop()
                root.loginShell = name
                if (name === "zsh" || name === "fish") root.shell = name
            }
        }
    }
    // Same test the installer used to pick its laptop or desktop settings.
    Process {
        running: true
        command: ["sh", "-c", "ls -d /sys/class/power_supply/BAT* >/dev/null 2>&1 && echo laptop || echo desktop"]
        stdout: StdioCollector { onStreamFinished: root.device = text.trim() === "laptop" ? "laptop" : "desktop" }
    }

    // ---- stage -----------------------------------------------------------
    Item {
        id: stage
        anchors.fill: parent

        SequentialAnimation {
            id: closer
            PauseAnimation { duration: Tok.d(260) }
            ParallelAnimation {
                NumberAnimation { target: farewell; property: "opacity"; to: 1; duration: Tok.d(360); easing.type: Easing.OutCubic }
                NumberAnimation { target: farewell; property: "scale"; from: 0.8; to: 1; duration: Tok.d(700); easing.type: Easing.OutBack; easing.overshoot: 1.6 }
            }
            PauseAnimation { duration: Tok.d(160) }
            ScriptAction {
                script: {
                    // By now the settings save has landed. The terminal prompt, Neovim's
                    // statusline and the login screen keep their own clock.
                    if (root.applyClock)
                        Quickshell.execDetached(["bash", Quickshell.shellDir + "/welcome/apply-clock.sh", root.h24 ? "24" : "12"])
                    // Started under the fade, so the wallpaper transition is what the desktop opens on.
                    root.applyWallpaper()
                    // Kitty switches now; the login shell after the password, through polkit.
                    if (root.applyShell)
                        Quickshell.execDetached(["bash", Quickshell.shellDir + "/welcome/apply-shell.sh", root.shell])
                }
            }
            ParallelAnimation {
                NumberAnimation { target: farewell; property: "scale"; to: 1.06; duration: Tok.d(420); easing.type: Easing.InCubic }
                NumberAnimation { target: root; property: "opacity"; to: 0; duration: Tok.d(520); easing.type: Easing.InOutSine }
            }
            ScriptAction { script: root.finished() }
        }
        AzogLogo { id: farewell; width: 96; height: 96; anchors.centerIn: parent; opacity: 0; color: Tok.paper }

        // top: mark, progress, skip
        AzogLogo {
            width: 22; height: 22; x: 36; y: 34; color: Tok.paper
            opacity: root.step > 0 && !root.closing ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Tok.d(400) } }
        }
        Item {
            id: skip
            anchors { right: parent.right; rightMargin: 28; top: parent.top; topMargin: 26 }
            width: skipText.implicitWidth + 20; height: 34
            opacity: root.step < root.lastStep && !root.closing && root.introDone ? 1 : 0
            visible: opacity > 0.01
            Behavior on opacity { NumberAnimation { duration: Tok.d(300) } }
            Rectangle {
                anchors.fill: parent; radius: height / 2; color: Tok.paper
                opacity: skipArea.containsMouse ? 0.07 : 0
                Behavior on opacity { NumberAnimation { duration: Tok.d(160) } }
            }
            FadeText { id: skipText; anchors.centerIn: parent; value: root.tx.skip; font.pixelSize: 14; color: skipArea.containsMouse ? Tok.dim : Tok.faint }
            MouseArea { id: skipArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.finish(false) }
        }
        Row {
            anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 42 }
            spacing: 8
            opacity: root.step >= 1 && root.step <= 5 && !root.closing ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Tok.d(420) } }
            Repeater {
                model: 5
                Rectangle {
                    readonly property bool cur: root.step === index + 1
                    readonly property bool done: root.step > index + 1
                    height: 8; radius: 4
                    width: cur ? 40 : 8
                    color: cur ? Tok.paper : (done ? Qt.rgba(0.933, 0.945, 0.949, 0.55) : Tok.line)
                    Behavior on width { NumberAnimation { duration: Tok.d(620); easing.type: Easing.OutBack; easing.overshoot: 1.3 } }
                    Behavior on color { ColorAnimation { duration: Tok.d(320) } }
                }
            }
        }

        // content area
        Item {
            id: area
            anchors { fill: parent; topMargin: 96; bottomMargin: 128 }

            component Head: Rise {
                property string title
                property string sub
                width: 640; height: col.height
                fromY: root.dir * 22
                Column {
                    id: col; width: parent.width; spacing: 14
                    FadeText { width: parent.width; horizontalAlignment: Text.AlignHCenter; value: title; font.pixelSize: 38; font.weight: Font.DemiBold; font.letterSpacing: -0.6; wrapMode: Text.WordWrap }
                    FadeText { width: parent.width; horizontalAlignment: Text.AlignHCenter; value: sub; font.pixelSize: 17; color: Tok.dim; wrapMode: Text.WordWrap }
                }
            }

            // 0 · welcome
            Item {
                id: hero
                anchors.fill: parent
                readonly property bool on: root.step === 0 && !root.closing
                function replay() { fuse.play() }
                Item {
                    anchors.fill: parent
                    opacity: hero.on ? 1 : 0
                    scale: hero.on ? 1 : 0.94
                    Behavior on opacity { NumberAnimation { duration: Tok.d(hero.on ? 300 : 170); easing.type: Easing.OutCubic } }
                    Behavior on scale { NumberAnimation { duration: Tok.d(hero.on ? 500 : 200); easing.type: Easing.OutCubic } }
                    Fuse {
                        id: fuse
                        width: 300; height: 300
                        anchors { horizontalCenter: parent.horizontalCenter; verticalCenter: parent.verticalCenter; verticalCenterOffset: -80 }
                    }
                }
                Rise {
                    shown: hero.on; order: root.introDone ? 1 : 15; fromY: 18
                    width: 640; height: heroCol.height
                    anchors { horizontalCenter: parent.horizontalCenter; top: parent.verticalCenter; topMargin: 38 }
                    Column {
                        id: heroCol; width: parent.width; spacing: 14
                        FadeText { width: parent.width; horizontalAlignment: Text.AlignHCenter; value: root.tx.heroTitle; font.pixelSize: 44; font.weight: Font.DemiBold; font.letterSpacing: -0.8 }
                        FadeText { width: parent.width; horizontalAlignment: Text.AlignHCenter; value: root.tx.heroSub; font.pixelSize: 18; color: Tok.dim }
                    }
                }
                // start once the window has shown a few frames, so they are not spent on setup
                Timer { interval: 260; running: true; onTriggered: hero.replay() }
            }

            // 1 · language
            Item {
                id: pLang; anchors.fill: parent
                readonly property bool on: root.step === 1 && !root.closing
                Column {
                    anchors.centerIn: parent; spacing: 44
                    Head { anchors.horizontalCenter: parent.horizontalCenter; shown: pLang.on; order: 0; title: root.tx.langTitle; sub: root.tx.langSub }
                    Rise {
                        shown: pLang.on; order: 1; fromY: root.dir * 26
                        width: 520; height: 190; anchors.horizontalCenter: parent.horizontalCenter
                        Row {
                            spacing: 20
                            Repeater {
                                model: [{ code: "en", name: "English", hi: "Hello" }, { code: "es", name: "Español", hi: "Hola" }]
                                Card {
                                    required property var modelData
                                    width: 250; height: 190
                                    selected: root.lang === modelData.code
                                    kbFocus: root.kbActive && selected && pLang.on
                                    onActivated: root.lang = modelData.code
                                    Column {
                                        anchors { left: parent.left; bottom: parent.bottom; margins: 24 }
                                        spacing: 4
                                        Text { text: modelData.hi; font.family: Tok.font; font.pixelSize: 15; color: Tok.faint }
                                        Text { text: modelData.name; font.family: Tok.font; font.pixelSize: 30; font.weight: Font.DemiBold; color: Tok.paper }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // 2 · wallpaper
            Item {
                id: pWall; anchors.fill: parent
                readonly property bool on: root.step === 2 && !root.closing
                Column {
                    anchors.centerIn: parent; spacing: 30
                    Head { anchors.horizontalCenter: parent.horizontalCenter; shown: pWall.on; order: 0; title: root.tx.wallTitle; sub: root.tx.wallSub }
                    Rise {
                        shown: pWall.on; order: 1; fromY: root.dir * 26
                        width: 514; height: 289; anchors.horizontalCenter: parent.horizontalCenter
                        Rectangle { anchors.fill: parent; radius: 20; color: Tok.surface; border.width: 1; border.color: Tok.line }
                        Clip {
                            anchors.fill: parent; anchors.margins: 1; radius: 19
                            Repeater {
                                model: root.walls
                                Image {
                                    required property string modelData
                                    required property int index
                                    anchors.fill: parent
                                    source: root.wallUrl(modelData)
                                    fillMode: Image.PreserveAspectCrop; smooth: true; asynchronous: true
                                    sourceSize.width: 1028
                                    opacity: root.wall === index ? 1 : 0
                                    Behavior on opacity { NumberAnimation { duration: Tok.d(520); easing.type: Easing.InOutCubic } }
                                }
                            }
                        }
                        // the bar, as it will look on this wallpaper
                        Rectangle {
                            width: 118; height: 24; radius: 12
                            color: Qt.rgba(0.043, 0.067, 0.082, 0.9)
                            anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 17 }
                            Row {
                                anchors.centerIn: parent; spacing: 8
                                AzogLogo { width: 12; height: 12; color: Tok.paper; anchors.verticalCenter: parent.verticalCenter }
                                Text { text: Qt.formatTime(root.now, root.h24 ? "HH:mm" : "h:mm AP"); font.family: Tok.font; font.pixelSize: 12; font.weight: Font.Medium; color: Tok.paper; anchors.verticalCenter: parent.verticalCenter }
                            }
                        }
                    }
                    Rise {
                        shown: pWall.on; order: 2; fromY: root.dir * 26
                        width: 514; height: 96; anchors.horizontalCenter: parent.horizontalCenter
                        Row {
                            anchors.horizontalCenter: parent.horizontalCenter
                            spacing: 14
                            Repeater {
                                model: root.walls
                                Item {
                                    id: thumbItem
                                    required property string modelData
                                    required property int index
                                    readonly property bool sel: root.wall === index
                                    width: 118; height: 96
                                    Rectangle {
                                        id: thumb
                                        width: 118; height: 66; radius: 14
                                        color: Tok.surface
                                        border.width: thumbItem.sel ? 2 : 1
                                        border.color: thumbItem.sel ? Tok.paper : (tma.containsMouse ? Tok.lineStrong : Tok.line)
                                        scale: tma.pressed ? 0.96 : (thumbItem.sel ? 1 : 0.96)
                                        Behavior on scale { NumberAnimation { duration: tma.pressed ? Tok.d(90) : Tok.d(480); easing.type: Easing.OutBack; easing.overshoot: 1.8 } }
                                        Behavior on border.color { ColorAnimation { duration: Tok.d(200) } }
                                        Clip {
                                            anchors { fill: parent; margins: 2 } radius: 12
                                            Image { anchors.fill: parent; source: root.wallUrl(thumbItem.modelData); fillMode: Image.PreserveAspectCrop; sourceSize.width: 240; asynchronous: true }
                                        }
                                        MouseArea { id: tma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.wall = thumbItem.index }
                                    }
                                    FadeText {
                                        anchors { top: thumb.bottom; topMargin: 8; horizontalCenter: parent.horizontalCenter }
                                        value: root.wallName(thumbItem.modelData); font.pixelSize: 13
                                        color: thumbItem.sel ? Tok.paper : Tok.faint
                                        Behavior on color { ColorAnimation { duration: Tok.d(240) } }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // 3 · time
            Item {
                id: pTime; anchors.fill: parent
                readonly property bool on: root.step === 3 && !root.closing
                readonly property int hr: root.h24 ? root.now.getHours() : ((root.now.getHours() + 11) % 12 + 1)
                Column {
                    anchors.centerIn: parent; spacing: 38
                    Head { anchors.horizontalCenter: parent.horizontalCenter; shown: pTime.on; order: 0; title: root.tx.timeTitle; sub: root.tx.timeSub }
                    Rise {
                        shown: pTime.on; order: 1; fromY: root.dir * 26
                        width: 600; height: 150; anchors.horizontalCenter: parent.horizontalCenter
                        Column {
                            anchors.horizontalCenter: parent.horizontalCenter; spacing: 6
                            Row {
                                anchors.horizontalCenter: parent.horizontalCenter
                                Roll { value: root.h24 ? Qt.formatTime(root.now, "HH") : String(pTime.hr); size: 112 }
                                Text {
                                    text: ":"; font.family: Tok.font; font.pixelSize: 112; font.weight: Font.Light; color: Tok.faint; topPadding: -6; bottomPadding: 6
                                    opacity: root.now.getSeconds() % 2 === 0 ? 1 : 0.45
                                    Behavior on opacity { NumberAnimation { duration: Tok.d(600) } }
                                }
                                Roll { value: Qt.formatTime(root.now, "mm"); size: 112 }
                                Item {
                                    height: 112
                                    width: root.h24 ? 0 : sfx.implicitWidth + 14
                                    clip: true
                                    Behavior on width { NumberAnimation { duration: Tok.d(620); easing.type: Easing.OutBack; easing.overshoot: 0.8 } }
                                    Text {
                                        id: sfx
                                        x: 14; anchors.baseline: parent.top; anchors.baselineOffset: 98
                                        text: Qt.formatTime(root.now, "AP"); font.family: Tok.font; font.pixelSize: 30; font.weight: Font.Medium; color: Tok.dim
                                        opacity: root.h24 ? 0 : 1
                                        Behavior on opacity { NumberAnimation { duration: Tok.d(360) } }
                                    }
                                }
                            }
                            FadeText {
                                anchors.horizontalCenter: parent.horizontalCenter
                                value: Qt.locale(root.tx.locale).toString(root.now, root.tx.dateFmt)
                                font.pixelSize: 17; color: Tok.dim
                            }
                        }
                    }
                    Rise {
                        shown: pTime.on; order: 2; fromY: root.dir * 26
                        width: 300; height: 52; anchors.horizontalCenter: parent.horizontalCenter
                        Seg { anchors.fill: parent; labels: [root.tx.h24, root.tx.h12]; index: root.h24 ? 0 : 1; onPicked: (i) => root.h24 = (i === 0) }
                    }
                }
            }

            // 4 · shell
            Item {
                id: pShell; anchors.fill: parent
                readonly property bool on: root.step === 4 && !root.closing
                Column {
                    anchors.centerIn: parent; spacing: 36
                    Head { anchors.horizontalCenter: parent.horizontalCenter; shown: pShell.on; order: 0; title: root.tx.shellTitle; sub: root.tx.shellSub }
                    Rise {
                        shown: pShell.on; order: 1; fromY: root.dir * 26
                        width: 520; height: 150; anchors.horizontalCenter: parent.horizontalCenter
                        Row {
                            spacing: 20
                            Repeater {
                                model: [{ id: "fish", name: "Fish" }, { id: "zsh", name: "Zsh" }]
                                Card {
                                    required property var modelData
                                    width: 250; height: 150
                                    selected: root.shell === modelData.id
                                    kbFocus: root.kbActive && selected && pShell.on
                                    onActivated: root.shell = modelData.id
                                    Column {
                                        anchors { left: parent.left; bottom: parent.bottom; margins: 24 }
                                        spacing: 4
                                        Text { text: modelData.name; font.family: Tok.font; font.pixelSize: 30; font.weight: Font.DemiBold; color: Tok.paper }
                                        FadeText { value: modelData.id === "fish" ? root.tx.fishDesc : root.tx.zshDesc; font.pixelSize: 14; color: Tok.dim }
                                    }
                                }
                            }
                        }
                    }
                    // a terminal line typing itself, with the grey suggestion both shells show
                    Rise {
                        shown: pShell.on; order: 2; fromY: root.dir * 26
                        width: 520; height: 96; anchors.horizontalCenter: parent.horizontalCenter
                        Rectangle {
                            anchors.fill: parent; radius: 18; color: Tok.surface; border.width: 1; border.color: Tok.line
                            FadeText {
                                x: 20; y: 14; value: root.shell; font.pixelSize: 12; font.family: "JetBrainsMono Nerd Font"; color: Tok.faint
                            }
                            Row {
                                x: 20; y: 46
                                readonly property string full: "git status --short"
                                property int typed: 0
                                Text { text: "~/azog "; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 16; color: Tok.dim }
                                Text { text: "❯ "; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 16; color: Tok.accent }
                                Text { text: parent.full.slice(0, parent.typed); font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 16; color: Tok.paper }
                                Rectangle {
                                    width: 2; height: 20; color: Tok.paper; anchors.verticalCenter: parent.verticalCenter
                                    SequentialAnimation on opacity { running: pShell.on; loops: Animation.Infinite
                                        NumberAnimation { to: 0; duration: 530; easing.type: Easing.InOutSine }
                                        NumberAnimation { to: 1; duration: 530; easing.type: Easing.InOutSine } }
                                }
                                Text { text: parent.typed >= 3 ? parent.full.slice(parent.typed) : ""; font.family: "JetBrainsMono Nerd Font"; font.pixelSize: 16; color: Tok.faint }
                                Timer {
                                    interval: parent.typed >= parent.full.length ? 1600 : 95
                                    running: pShell.on; repeat: true
                                    onTriggered: parent.typed = parent.typed >= parent.full.length ? 0 : parent.typed + 1
                                }
                            }
                        }
                    }
                }
            }

            // 5 · computer (detected, not chosen)
            Item {
                id: pDev; anchors.fill: parent
                readonly property bool on: root.step === 5 && !root.closing
                property bool scanning: true
                onOnChanged: if (on && scanning) scanTimer.restart()
                Timer { id: scanTimer; interval: Tok.d(1100); onTriggered: pDev.scanning = false }
                readonly property bool laptop: root.device === "laptop"
                Column {
                    anchors.centerIn: parent; spacing: 36
                    Head { anchors.horizontalCenter: parent.horizontalCenter; shown: pDev.on; order: 0; title: root.tx.devTitle; sub: pDev.scanning ? root.tx.devScan : (pDev.laptop ? root.tx.devSubLaptop : root.tx.devSubDesktop) }
                    Rise {
                        shown: pDev.on; order: 1; fromY: root.dir * 26
                        width: 380; height: 190; anchors.horizontalCenter: parent.horizontalCenter
                        Rectangle {
                            anchors.fill: parent; radius: 22
                            color: pDev.scanning ? Tok.surface : Tok.surface2
                            border.width: 1; border.color: pDev.scanning ? Tok.line : Tok.lineStrong
                            Behavior on color { ColorAnimation { duration: Tok.d(400) } }
                            Behavior on border.color { ColorAnimation { duration: Tok.d(400) } }
                            Text {
                                x: 24; y: 22
                                text: pDev.laptop ? "laptop_mac" : "desktop_windows"
                                font.family: Tok.icons; font.pixelSize: 52
                                color: pDev.scanning ? Tok.faint : Tok.paper
                                Behavior on color { ColorAnimation { duration: Tok.d(400) } }
                                SequentialAnimation on opacity {
                                    running: pDev.scanning && pDev.on; loops: Animation.Infinite
                                    NumberAnimation { to: 0.45; duration: Tok.d(520); easing.type: Easing.InOutSine }
                                    NumberAnimation { to: 1; duration: Tok.d(520); easing.type: Easing.InOutSine }
                                }
                                Binding on opacity { when: !pDev.scanning; value: 1 }
                            }
                            // status: three dots while detecting, then a check
                            Item {
                                width: 26; height: 26
                                anchors { top: parent.top; right: parent.right; margins: 14 }
                                Row {
                                    anchors.centerIn: parent; spacing: 4
                                    opacity: pDev.scanning ? 1 : 0
                                    Behavior on opacity { NumberAnimation { duration: Tok.d(160) } }
                                    Repeater {
                                        model: 3
                                        Rectangle {
                                            required property int index
                                            width: 4; height: 4; radius: 2; color: Tok.faint
                                            SequentialAnimation on opacity {
                                                running: pDev.scanning && pDev.on; loops: Animation.Infinite
                                                PauseAnimation { duration: Tok.d(index * 140) }
                                                NumberAnimation { to: 0.25; duration: Tok.d(280) }
                                                NumberAnimation { to: 1; duration: Tok.d(280) }
                                                PauseAnimation { duration: Tok.d((2 - index) * 140) }
                                            }
                                        }
                                    }
                                }
                                Item {
                                    anchors.fill: parent
                                    scale: pDev.scanning ? 0 : 1
                                    opacity: pDev.scanning ? 0 : 1
                                    Behavior on scale { NumberAnimation { duration: Tok.d(460); easing.type: Easing.OutBack; easing.overshoot: 2.6 } }
                                    Behavior on opacity { NumberAnimation { duration: Tok.d(160) } }
                                    Rectangle { anchors.fill: parent; radius: 13; color: Tok.paper }
                                    Text { anchors.centerIn: parent; text: "check"; font.family: Tok.icons; font.pixelSize: 18; color: Tok.bg }
                                }
                            }
                            Column {
                                anchors { left: parent.left; bottom: parent.bottom; margins: 24 }
                                spacing: 4
                                FadeText { value: pDev.scanning ? root.tx.detecting : (pDev.laptop ? root.tx.laptop : root.tx.desktop); font.pixelSize: 26; font.weight: Font.DemiBold; color: pDev.scanning ? Tok.dim : Tok.paper }
                                FadeText { value: pDev.scanning ? " " : (pDev.laptop ? root.tx.laptopDesc : root.tx.desktopDesc); font.pixelSize: 14; color: Tok.dim }
                            }
                        }
                    }
                    Item {
                        width: 460; height: 96; anchors.horizontalCenter: parent.horizontalCenter
                        Column {
                            spacing: 12
                            Repeater {
                                model: 3
                                Rise {
                                    required property int index
                                    shown: pDev.on && !pDev.scanning; order: index; fromY: 10
                                    width: 460; height: 24
                                    Row {
                                        spacing: 12
                                        Text { text: "check"; font.family: Tok.icons; font.pixelSize: 18; color: Tok.accent; anchors.verticalCenter: parent.verticalCenter }
                                        FadeText { value: (pDev.laptop ? root.tx.fxLaptop : root.tx.fxDesktop)[index]; font.pixelSize: 15; color: Tok.dim; anchors.verticalCenter: parent.verticalCenter }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // 6 · done
            Item {
                id: pDone; anchors.fill: parent
                readonly property bool on: root.step === 6 && !root.closing
                Column {
                    anchors.centerIn: parent; spacing: 34
                    Rise {
                        shown: pDone.on; order: 0; fromY: root.dir * 18
                        width: 72; height: 72; anchors.horizontalCenter: parent.horizontalCenter
                        AzogLogo { anchors.fill: parent; color: Tok.paper }
                    }
                    Head { anchors.horizontalCenter: parent.horizontalCenter; shown: pDone.on; order: 1; title: root.tx.doneTitle; sub: root.tx.doneSub + (root.loginShell && root.shell !== root.loginShell ? " " + root.tx.shellNote : "") }
                    Rise {
                        shown: pDone.on; order: 2; fromY: root.dir * 26
                        width: 440; height: 5 * 52 + 2 * 8; anchors.horizontalCenter: parent.horizontalCenter
                        Rectangle {
                            anchors.fill: parent; radius: 22; color: Tok.surface; border.width: 1; border.color: Tok.line
                            Column {
                                anchors { fill: parent; margins: 8 }
                                Repeater {
                                    model: 5
                                    Item {
                                        required property int index
                                        width: parent.width; height: 52
                                        FadeText {
                                            x: 18; anchors.verticalCenter: parent.verticalCenter; font.pixelSize: 15; color: Tok.faint
                                            value: [root.tx.kLang, root.tx.kWall, root.tx.kTime, root.tx.kShell, root.tx.kDev][index]
                                        }
                                        FadeText {
                                            anchors { right: parent.right; rightMargin: 18; verticalCenter: parent.verticalCenter }
                                            font.pixelSize: 16; font.weight: Font.Medium
                                            value: [root.lang === "es" ? "Español" : "English",
                                                    root.walls.length ? root.wallName(root.walls[root.wall]) : root.tx.unchanged,
                                                    root.h24 ? root.tx.h24 : root.tx.h12,
                                                    root.shell === "zsh" ? "Zsh" : "Fish",
                                                    root.device === "laptop" ? root.tx.laptop : root.tx.desktop][index]
                                        }
                                        Rectangle { visible: index < 4; anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 18; rightMargin: 18 } height: 1; color: Tok.line }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // bottom navigation
        Row {
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 56 }
            spacing: 8
            opacity: root.introDone && !root.closing ? 1 : 0
            transform: Translate { y: root.introDone ? 0 : 14; Behavior on y { NumberAnimation { duration: Tok.d(760); easing.type: Easing.BezierSpline; easing.bezierCurve: Tok.outQuint } } }
            Behavior on opacity { NumberAnimation { duration: Tok.d(520); easing.type: Easing.OutCubic } }
            Btn {
                primary: false; showArrow: false
                label: root.tx.back
                enabledBtn: root.step > 0
                visible: opacity > 0.01
                opacity: root.step > 0 ? 1 : 0
                width: root.step > 0 ? implicitWidth : 0
                onClicked: root.go(root.step - 1)
            }
            Btn {
                label: root.step === 0 ? root.tx.start : (root.step === root.lastStep ? root.tx.finish : root.tx.next)
                kbFocus: root.kbActive && (root.step === 0 || root.step === root.lastStep)
                onClicked: root.forward()
            }
        }
    }

    // digits that roll vertically when they change
    component Roll: Item {
        id: r
        property string value: ""
        property real size: 100
        height: size * 1.12
        width: cur.implicitWidth
        Behavior on width { NumberAnimation { duration: Tok.d(420); easing.type: Easing.OutCubic } }
        clip: true
        property string shownValue: value
        property string prevValue: value
        onValueChanged: { if (value === shownValue) return; prevValue = shownValue; shownValue = value; roll.restart() }
        Text { id: old; text: r.prevValue; font.family: Tok.font; font.pixelSize: r.size; font.weight: Font.Light; color: Tok.paper; opacity: 0 }
        Text { id: cur; text: r.shownValue; font.family: Tok.font; font.pixelSize: r.size; font.weight: Font.Light; color: Tok.paper }
        ParallelAnimation {
            id: roll
            NumberAnimation { target: old; property: "y"; from: 0; to: -r.size * 0.5; duration: Tok.d(420); easing.type: Easing.OutCubic }
            NumberAnimation { target: old; property: "opacity"; from: 1; to: 0; duration: Tok.d(300); easing.type: Easing.OutCubic }
            NumberAnimation { target: cur; property: "y"; from: r.size * 0.5; to: 0; duration: Tok.d(620); easing.type: Easing.BezierSpline; easing.bezierCurve: Tok.outQuint }
            NumberAnimation { target: cur; property: "opacity"; from: 0; to: 1; duration: Tok.d(360); easing.type: Easing.OutCubic }
        }
    }
}
