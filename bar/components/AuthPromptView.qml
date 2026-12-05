pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import "../"
import "../Singletons"

// Authorization data is injected; actions leave the view through signals.
PillSurface {
    id: root
    property var authState: ({ flow: null, active: false, sudoActive: false, sudoCanRespond: false, sudoSubmitting: false, sudoSuccess: false, sudoError: false, sudoPrompt: "", polkitSubmitting: false, polkitSuccess: false, polkitError: false, polkitMessage: "" })
    signal responseRequested(string secret, bool sudo, var reply)
    signal cancelRequested(bool sudo)
    signal identityRequested(int index)
    signal retryRequested()
    property bool capsLockOn: false
    property real contextWidth: 170 * s
    readonly property real fieldHeight: Math.max(44, Theme.fontSizeBodyLg + Flags.fontScale + 20) * s
    readonly property real detailHeight: Math.max(18, Theme.fontSizeLabel + 6) * s
    property bool editing: false
    property bool sendRejected: false
    readonly property real errorOffset: rejection.offset
    readonly property bool errorAnimating: rejection.running
    readonly property var flow: authState.flow
    readonly property bool sudoMode: authState.sudoActive && !authState.active && !authState.polkitSuccess
    readonly property bool successState: sudoMode ? authState.sudoSuccess : authState.polkitSuccess
    readonly property bool hasError: !editing && !successState && !verifying && (sudoMode ? authState.sudoError : authState.polkitError)
    readonly property bool verifying: !successState && (sudoMode ? authState.sudoSubmitting
        : authState.polkitSubmitting || (authState.active && flow && !flow.isResponseRequired && !flow.isCompleted))
    readonly property bool canRespond: root.active && !verifying && !successState && (sudoMode
        ? authState.sudoCanRespond : authState.active && !!flow && flow.isResponseRequired && !flow.isCompleted)
    readonly property bool responseVisible: !sudoMode && !!flow && flow.responseVisible
    readonly property string response: password.text
    readonly property var identities: !sudoMode && flow ? flow.identities : []
    readonly property string prompt: sudoMode && authState.sudoPrompt ? authState.sudoPrompt : !sudoMode && flow && flow.inputPrompt ? flow.inputPrompt
        : I18n.tr("Contraseña")
    readonly property string requestMessage: sudoMode ? I18n.tr("Autorización de sudo")
        : flow && flow.message ? flow.message : I18n.tr("Autorización del sistema")
    readonly property string detail: successState ? I18n.tr("Acceso concedido")
        : sendRejected ? I18n.tr("No se pudo enviar la respuesta. Revisa el campo.")
        : hasError ? (sudoMode ? (authState.sudoCanRespond ? I18n.tr("Contraseña incorrecta. Inténtalo de nuevo.") : I18n.tr("No se pudo autorizar"))
            : authState.polkitMessage || I18n.tr("No se pudo autenticar. Inténtalo de nuevo."))
        : verifying ? I18n.tr("Verificando…")
        : capsLockOn && !responseVisible ? I18n.tr("Bloq Mayús activado")
        : !sudoMode && flow && flow.supplementaryMessage && !flow.supplementaryIsError
            ? flow.supplementaryMessage : requestMessage
    readonly property bool lightMaterial: Theme.background.r * 0.2126 + Theme.background.g * 0.7152 + Theme.background.b * 0.0722 > 0.5
    readonly property bool errorState: hasError || sendRejected
    readonly property color stateColor: errorState ? (lightMaterial ? "#b83249" : "#ff8896")
        : successState ? (lightMaterial ? "#1b7852" : "#8ce5b6")
        : capsLockOn && !responseVisible ? (lightMaterial ? "#875a12" : "#f3ce80") : Theme.accent
    readonly property real exposure: Math.max(0, Math.min(1,
        (morphCloseness - 0.72) / 0.28,
        (width - contextWidth - 376 * s) / (24 * s)))
    readonly property bool fieldFocused: password.activeFocus
    readonly property int identityIndex: selectedIdentityIndex()

    function selectedIdentityIndex() {
        for (let i = 0; i < identities.length; i++) if (flow && identities[i] === flow.selectedIdentity) return i
        return 0
    }
    function resetInput() {
        password.clear()
        editing = false
        sendRejected = false
        rejection.stop()
        accounts.popup.close()
    }
    function responseRequirementChanged() {
        password.clear()
        editing = false
        sendRejected = false
        Qt.callLater(root.focusInput)
    }
    function focusInput() {
        if (canRespond && visible) password.forceActiveFocus(Qt.OtherFocusReason)
    }
    function submitResponse() {
        if (!canRespond || !response.length || password.inputMethodComposing) return
        const secret = response
        password.clear()
        responseRequested(secret, sudoMode, accepted => {
            if (!accepted) {
                sendRejected = true
                if (root.active && root.visible) rejection.trigger()
                if (canRespond) password.text = secret
                Qt.callLater(root.focusInput)
                return
            }
            sendRejected = false
            editing = false
        })
    }

    function cancel() {
        resetInput()
        cancelRequested(sudoMode)
        requestClose()
    }
    function reject() {
        password.clear()
        if (root.active && root.visible) rejection.trigger()
        Qt.callLater(root.focusInput)
    }
    function selectIdentity(index) {
        if (!canRespond || !flow || index < 0 || index >= identities.length) return
        resetInput()
        identityRequested(index)
        Qt.callLater(root.focusInput)
    }
    onActiveChanged: {
        resetInput()
        if (active) Qt.callLater(root.focusInput)
    }
    onVisibleChanged: {
        if (visible) Qt.callLater(root.focusInput)
        else { password.clear(); rejection.stop(); fieldColor.complete(); fieldBorder.complete() }
    }
    onFlowChanged: { resetInput(); Qt.callLater(root.focusInput) }
    onSudoModeChanged: { resetInput(); Qt.callLater(root.focusInput) }
    onCanRespondChanged: if (canRespond) Qt.callLater(root.focusInput)
    onHasErrorChanged: if (hasError) reject()
    onSuccessStateChanged: if (successState) resetInput()
    Component.onCompleted: Qt.callLater(root.focusInput)
    Component.onDestruction: password.clear()
    Keys.onEscapePressed: event => { event.accepted = true; root.cancel() }
    ErrorShake { id: rejection; amplitude: -5 * root.s }
    Item {
        id: slot
        anchors.right: parent.right
        anchors.rightMargin: 12 * root.s
        anchors.verticalCenter: parent.verticalCenter
        width: Math.min(parent.width, 400 * root.s)
        height: root.fieldHeight + 3 * root.s + root.detailHeight
        opacity: root.exposure
        enabled: root.active && root.exposure > 0.95
        onEnabledChanged: if (enabled) Qt.callLater(root.focusInput)
        transform: Translate { y: Flags.reduceMotion ? 0 : (1 - root.exposure) * 3 * root.s }
        Rectangle {
            x: -12 * root.s; y: 8 * root.s
            width: Theme.borderHairline; height: parent.height - 16 * root.s
            color: Qt.alpha(Theme.foreground, Theme.alphaHair)
        }
        Item {
            id: field
            width: Math.max(1, parent.width - 36 * root.s); height: root.fieldHeight
            transform: Translate { x: root.errorOffset }
            Rectangle {
                anchors.fill: parent; radius: 16 * root.s
                color: Qt.alpha(root.stateColor, root.errorState || root.successState ? 0.09 : password.activeFocus ? 0.065 : 0.035)
                border.width: Theme.borderHairline
                border.color: Qt.alpha(root.stateColor, root.errorState || root.successState ? 0.45 : password.activeFocus ? 0.55 : 0.14)
                Behavior on color { enabled: root.active && root.visible && root.exposure > 0 && !Flags.reduceMotion; ColorAnimation { id: fieldColor; duration: Motion.fast } }
                Behavior on border.color { enabled: root.active && root.visible && root.exposure > 0 && !Flags.reduceMotion; ColorAnimation { id: fieldBorder; duration: Motion.fast } }
            }
            MaterialIcon {
                x: 12 * root.s; anchors.verticalCenter: parent.verticalCenter
                iconName: root.successState ? "lock_open" : "lock"
                font.pixelSize: 19 * root.s; color: root.stateColor
                Accessible.ignored: true
            }
            TextField {
                id: password
                objectName: "authPassword"
                cursorDelegate: InputCaret { input: password; color: root.stateColor; motionActive: root.active && root.exposure > 0 }
                x: 40 * root.s; width: Math.max(1, parent.width - 92 * root.s); height: parent.height
                leftPadding: 0; rightPadding: 0; topPadding: 0; bottomPadding: 0
                echoMode: root.responseVisible ? TextInput.Normal : TextInput.Password
                passwordCharacter: "•"; passwordMaskDelay: 0
                placeholderText: root.successState ? I18n.tr("Autorizado") : root.verifying ? I18n.tr("Verificando…") : root.prompt
                placeholderTextColor: "transparent"
                InputPlaceholder { input: password; color: root.successState ? root.stateColor : Theme.iconSecondary; motionActive: root.active && root.exposure > 0 }
                color: Theme.foreground; font.family: Theme.font; font.pixelSize: (Theme.fontSizeBodyLg + Flags.fontScale) * root.s
                selectionColor: Qt.alpha(Theme.accent, 0.3)
                selectedTextColor: Theme.foreground
                selectByMouse: true
                readOnly: !root.canRespond
                activeFocusOnTab: true
                inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText | (root.responseVisible ? Qt.ImhNone : Qt.ImhHiddenText)
                Accessible.name: root.prompt
                Accessible.description: root.detail
                background: Item {}
                onTextEdited: {
                    root.editing = true
                    root.sendRejected = false
                    if (root.sudoMode) root.retryRequested()
                }
                onAccepted: root.submitResponse()
                Keys.onEscapePressed: event => { event.accepted = true; root.cancel() }
                KeyNavigation.tab: submit.enabled ? submit : accounts.visible && accounts.enabled ? accounts : dismiss
                KeyNavigation.backtab: dismiss
            }
            MotionButton {
                id: submit
                objectName: "authSubmit"
                x: parent.width - width - 5 * root.s; y: (parent.height - height) / 2
                width: 34 * root.s; height: width
                enabled: root.canRespond && root.response.length > 0
                Accessible.name: I18n.tr("Autorizar")
                ToolTip.visible: hovered
                ToolTip.text: root.verifying ? I18n.tr("Verificando…") : I18n.tr("Autorizar · Enter")
                background: Rectangle {
                    radius: 12 * root.s
                    color: root.successState ? Qt.alpha(root.stateColor, 0.13) : submit.enabled ? Qt.alpha(Theme.accent, 0.22 + 0.12 * submit.interaction.presence) : "transparent"
                }
                contentItem: Item {
                    MaterialIcon {
                        anchors.centerIn: parent
                        interaction: submit.interaction
                        iconName: "arrow_forward"
                        visible: !root.verifying && !root.successState && !root.errorState
                        font.pixelSize: 20 * root.s
                        color: root.stateColor
                        opacity: submit.enabled ? 1 : 0.4
                    }
                    ConfirmationIndicator {
                        anchors.centerIn: parent
                        width: 24 * root.s; height: width; s: root.s
                        status: root.successState ? "success" : root.errorState ? "error" : root.verifying ? "busy" : ""
                    }
                }
                onClicked: root.submitResponse()
                KeyNavigation.tab: accounts.visible && accounts.enabled ? accounts : dismiss
                KeyNavigation.backtab: password
            }
        }
        MotionButton {
            id: dismiss
            objectName: "authCancel"
            x: parent.width - width; y: (root.fieldHeight - height) / 2
            width: 30 * root.s; height: width
            enabled: root.active
            Accessible.name: I18n.tr("Cancelar autorización")
            background: Rectangle { radius: 12 * root.s; color: Qt.alpha(Theme.foreground, 0.09 * dismiss.interaction.presence) }
            contentItem: MaterialIcon { iconName: "close"; interaction: dismiss.interaction; color: Theme.iconSecondary; font.pixelSize: 17 * root.s }
            onClicked: root.cancel()
            KeyNavigation.tab: password
            KeyNavigation.backtab: accounts.visible && accounts.enabled ? accounts : submit.enabled ? submit : password
        }
        RowLayout {
            x: 12 * root.s; y: root.fieldHeight + 3 * root.s
            width: parent.width - x; height: root.detailHeight
            spacing: 8 * root.s
            ComboBox {
                id: accounts
                objectName: "authAccounts"
                Layout.maximumWidth: 120 * root.s; Layout.preferredHeight: root.detailHeight
                visible: root.identities.length > 1 && !root.successState
                enabled: root.canRespond
                font.family: Theme.font; font.pixelSize: Theme.fontSizeBody * root.s
                palette.window: Theme.cardTop
                palette.base: Theme.background
                palette.text: Theme.foreground
                palette.buttonText: Theme.foreground
                palette.highlight: Qt.alpha(Theme.foreground, 0.14)
                palette.highlightedText: Theme.foreground
                model: root.identities; textRole: "displayName"; currentIndex: root.identityIndex
                Accessible.name: I18n.tr("Cuenta para autorizar")
                contentItem: Text { text: accounts.displayText; color: Theme.foreground; font.family: Theme.font; font.pixelSize: Theme.fontSizeLabel * root.s; elide: Text.ElideRight; rightPadding: 15 * root.s }
                background: Item {}
                indicator: MaterialIcon { x: accounts.width - width; anchors.verticalCenter: parent.verticalCenter; iconName: "expand_more"; font.pixelSize: 13 * root.s; color: Theme.iconSecondary }
                KeyNavigation.tab: dismiss
                KeyNavigation.backtab: submit.enabled ? submit : password
                onActivated: index => root.selectIdentity(index)
            }
            Item {
                Layout.preferredWidth: 14 * root.s
                Layout.preferredHeight: 14 * root.s
                MaterialIcon {
                    anchors.centerIn: parent
                    visible: !root.errorState && !root.successState && !root.verifying
                    iconName: root.capsLockOn && !root.responseVisible ? "keyboard_capslock" : "shield"
                    font.pixelSize: 14 * root.s
                    color: root.stateColor
                    Accessible.ignored: true
                }
                ConfirmationIndicator {
                    anchors.centerIn: parent
                    width: 14 * root.s; height: width; s: root.s
                    status: root.successState ? "success" : root.errorState ? "error" : root.verifying ? "busy" : ""
                }
            }
            CrossfadeLabel {
                objectName: "authDetail"
                Layout.fillWidth: true
                Layout.fillHeight: true
                value: root.detail; elide: Text.ElideRight
                verticalAlignment: Text.AlignVCenter
                swapTravel: 2
                color: root.errorState || root.successState || root.capsLockOn && !root.responseVisible ? root.stateColor : Theme.iconSecondary
                font.family: Theme.font; font.pixelSize: Theme.fontSizeLabel * root.s
                textFormat: Text.PlainText
                Accessible.name: root.detail
                ToolTip.visible: detailHover.hovered
                ToolTip.text: root.detail
                HoverHandler { id: detailHover }
            }
        }
    }
}
