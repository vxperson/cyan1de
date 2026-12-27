import QtQuick
import Quickshell
import Quickshell.Services.Polkit
import Quickshell.Wayland
import "shared"

// cyan1de's polkit authentication agent: the password prompt for actions that
// need root, in the Default and Material 3 Expressive styles.
ShellRoot {
    id: root

    readonly property bool m3: Theme.m3Expressive

    PolkitAgent {
        id: agent
    }

    // If the session cannot be claimed, hand it back to the stock agent rather
    // than leave the desktop with no prompt at all.
    Timer {
        interval: 3000
        running: true
        onTriggered: {
            if (agent.isRegistered)
                return;
            console.warn("polkit: could not register, starting hyprpolkitagent");
            Quickshell.execDetached(["sh", "-c",
                "systemctl --user unmask --runtime hyprpolkitagent; "
                + "systemctl --user start hyprpolkitagent"]);
            Qt.quit();
        }
    }

    LazyLoader {
        active: agent.isActive

        PanelWindow {
            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }
            exclusionMode: ExclusionMode.Ignore
            color: Qt.rgba(0, 0, 0, 0.5)
            focusable: true
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell-polkit-surface"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

            AuthCard {
                anchors.centerIn: parent
                flow: agent.flow
            }
        }
    }

    component AuthButton: Rectangle {
        id: button

        property string label: ""
        property bool primary: false

        signal clicked()

        width: Math.max(root.m3 ? 104 : 92, caption.implicitWidth + 32)
        height: root.m3 ? 40 : 32
        radius: root.m3 ? height / 2 : Theme.controlRadius
        activeFocusOnTab: true
        color: button.primary && enabled
            ? (area.containsMouse ? Theme.accentAlt : Theme.accent)
            : (area.containsMouse ? Theme.hover
                : (root.m3 ? Theme.surfaceContainerHighest : "transparent"))
        border.width: activeFocus ? 2 : (root.m3 || button.primary ? 0 : 1)
        border.color: activeFocus ? Theme.text : Theme.border

        Text {
            id: caption
            anchors.centerIn: parent
            text: button.label
            font.family: Theme.font
            font.pixelSize: root.m3 ? 13 : 11
            font.weight: Font.DemiBold
            color: !button.enabled ? Theme.dim
                : (button.primary ? Theme.accentInk : Theme.text)
        }

        MouseArea {
            id: area
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: button.clicked()
        }

        Keys.onReturnPressed: button.clicked()
        Keys.onEnterPressed: button.clicked()
        Keys.onSpacePressed: button.clicked()
    }

    component AuthCard: Rectangle {
        id: card

        property var flow: null
        Component.onCompleted: SoundFX.passwordPrompt()
        readonly property bool waiting: !!flow && !flow.isResponseRequired

        function submit() {
            if (!card.flow || !card.flow.isResponseRequired || input.text.length === 0)
                return;
            const value = input.text;
            input.text = "";
            card.flow.submit(value);
        }

        function cancel() {
            input.text = "";
            if (card.flow)
                card.flow.cancelAuthenticationRequest();
        }

        function nextIdentity() {
            const list = card.flow.identities;
            for (let i = 0; i < list.length; i++) {
                if (list[i] === card.flow.selectedIdentity) {
                    card.flow.selectedIdentity = list[(i + 1) % list.length];
                    return;
                }
            }
        }

        // A second request must never inherit what was typed for the first.
        onFlowChanged: {
            input.text = "";
            input.forceActiveFocus();
        }

        width: root.m3 ? 420 : 400
        height: column.implicitHeight + (root.m3 ? 48 : 36)
        radius: root.m3 ? Theme.cardRadius : Theme.panelRadius
        color: Theme.surface
        border.width: root.m3 ? 0 : 1
        border.color: Theme.border

        Keys.onEscapePressed: card.cancel()

        M3AnimatedShape {
            visible: root.m3
            width: 110
            height: 110
            x: parent.width - width - 6
            y: 6
            kinds: ["cookie", "daisy", "scallop", "clover"]
            cycleInterval: 5200
            animate: root.m3 && !Theme.motionOff
            spinning: animate
            spinDuration: 70000
            color: Theme.withAlpha(Theme.primary, 0.07)
            line: Theme.withAlpha(Theme.primary, 0.12)
            lineWidth: 1
        }

        M3AnimatedShape {
            visible: root.m3
            width: 80
            height: 80
            x: 8
            y: parent.height - height - 8
            kinds: ["clover", "blob", "cookie"]
            cycleInterval: 6100
            animate: root.m3 && !Theme.motionOff
            spinning: animate
            spinDuration: 60000
            color: Theme.withAlpha(Theme.primary, 0.06)
            line: Theme.withAlpha(Theme.primary, 0.10)
            lineWidth: 1
        }

        Column {
            id: column
            x: root.m3 ? 24 : 18
            y: x
            width: parent.width - 2 * x
            spacing: root.m3 ? 14 : 10

            M3IconBadge {
                visible: root.m3
                anchors.horizontalCenter: parent.horizontalCenter
                width: 64
                height: 64
                glyph: "󰌾"
                kinds: ["cookie", "flower", "clover", "daisy", "blob"]
                cycleInterval: 4200
                animate: root.m3 && !Theme.motionOff
                spinDuration: 36000
                color: Theme.primaryContainer
                line: Theme.withAlpha(Theme.primary, 0.35)
                lineWidth: 1
                iconColor: Theme.primary
                iconSize: 24
                fontFamily: Theme.font
                iconFont: Theme.iconFont
                pixelArt: Theme.pixelIcons
            }

            Row {
                width: parent.width
                spacing: 10

                PixelGlyph {
                    visible: !root.m3
                    anchors.verticalCenter: parent.verticalCenter
                    glyph: "󰌾"
                    fontFamily: Theme.iconFont
                    pixelSize: 16
                    pixelArt: Theme.pixelIcons
                    color: Theme.accent
                }

                Text {
                    width: root.m3 ? parent.width : parent.width - 40
                    horizontalAlignment: root.m3 ? Text.AlignHCenter : Text.AlignLeft
                    text: "Authentication required"
                    font.family: Theme.font
                    font.pixelSize: root.m3 ? 20 : 14
                    font.weight: Font.Bold
                    color: Theme.text
                }
            }

            Rectangle {
                visible: !root.m3
                width: parent.width
                height: 1
                color: Theme.border
            }

            Text {
                width: parent.width
                horizontalAlignment: root.m3 ? Text.AlignHCenter : Text.AlignLeft
                wrapMode: Text.Wrap
                textFormat: Text.PlainText
                text: card.flow ? card.flow.message : ""
                font.family: Theme.font
                font.pixelSize: root.m3 ? 13 : 11
                color: Theme.subtext
            }

            // Who is being authenticated; click to switch when there is a choice.
            Text {
                readonly property bool choice: !!card.flow && card.flow.identities.length > 1
                width: parent.width
                horizontalAlignment: root.m3 ? Text.AlignHCenter : Text.AlignLeft
                elide: Text.ElideRight
                textFormat: Text.PlainText
                text: card.flow && card.flow.selectedIdentity
                    ? "as " + card.flow.selectedIdentity.displayName
                        + (choice ? "  ⇄" : "") : ""
                font.family: Theme.mono
                font.pixelSize: root.m3 ? 11 : 9
                color: choice ? Theme.accent : Theme.dim

                MouseArea {
                    anchors.fill: parent
                    enabled: parent.choice
                    cursorShape: Qt.PointingHandCursor
                    onClicked: card.nextIdentity()
                }
            }

            Rectangle {
                width: parent.width
                height: root.m3 ? 48 : 36
                radius: root.m3 ? height / 2 : Theme.controlRadius
                color: root.m3 ? Theme.surfaceContainerHighest : Theme.bg
                border.width: root.m3 ? 0 : 1
                border.color: input.activeFocus ? Theme.accent : Theme.border

                TextInput {
                    id: input
                    anchors.fill: parent
                    leftPadding: root.m3 ? 20 : 12
                    rightPadding: leftPadding
                    verticalAlignment: TextInput.AlignVCenter
                    clip: true
                    focus: true
                    activeFocusOnTab: true
                    readOnly: card.waiting
                    echoMode: card.flow && card.flow.responseVisible
                        ? TextInput.Normal : TextInput.Password
                    passwordCharacter: "•"
                    inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
                    font.family: Theme.mono
                    font.pixelSize: root.m3 ? 14 : 12
                    color: Theme.text
                    selectionColor: Theme.withAlpha(Theme.accent, 0.4)
                    onAccepted: card.submit()
                }

                Text {
                    x: input.leftPadding + 4
                    anchors.verticalCenter: parent.verticalCenter
                    visible: input.text.length === 0
                    textFormat: Text.PlainText
                    text: card.waiting ? "Checking…"
                        : (card.flow && card.flow.inputPrompt
                            ? card.flow.inputPrompt.replace(/:\s*$/, "") : "Password")
                    font.family: Theme.font
                    font.pixelSize: root.m3 ? 13 : 11
                    color: Theme.dim
                }
            }

            Text {
                width: parent.width
                visible: text.length > 0
                horizontalAlignment: root.m3 ? Text.AlignHCenter : Text.AlignLeft
                wrapMode: Text.Wrap
                textFormat: Text.PlainText
                text: {
                    if (!card.flow)
                        return "";
                    if (card.flow.supplementaryMessage)
                        return card.flow.supplementaryMessage;
                    return card.flow.failed ? "That did not work. Try again." : "";
                }
                font.family: Theme.font
                font.pixelSize: root.m3 ? 12 : 10
                color: card.flow && (card.flow.failed || card.flow.supplementaryIsError)
                    ? Theme.red : Theme.subtext
            }

            Row {
                anchors.right: parent.right
                spacing: 8

                AuthButton {
                    label: "Cancel"
                    onClicked: card.cancel()
                }

                AuthButton {
                    label: "Authenticate"
                    primary: true
                    enabled: !card.waiting && input.text.length > 0
                    onClicked: card.submit()
                }
            }

            Text {
                width: parent.width
                horizontalAlignment: root.m3 ? Text.AlignHCenter : Text.AlignLeft
                elide: Text.ElideMiddle
                textFormat: Text.PlainText
                text: card.flow ? card.flow.actionId : ""
                font.family: Theme.mono
                font.pixelSize: 8
                color: Theme.dim
            }
        }
    }
}
