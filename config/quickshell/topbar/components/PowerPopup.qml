import QtQuick
import QtQuick.Layouts
import Quickshell
import "shared"

Item {
    id: popup

    readonly property string actionKey: "power"
    property var bar
    property var host
    property Item target
    property alias popupSurface: surface
    property string holdingAction: ""
    property bool interactionActive: false
    visible: false

    readonly property bool holdActive: popup.holdingAction !== ""

    function prepare() {
        popup.holdingAction = "";
        popup.interactionActive = true;
    }
    function cleanup() {
        popup.holdingAction = "";
        popup.interactionActive = false;
    }
    function open() { if (popup.host) popup.host.openPopup(popup); }
    function close() { if (popup.host) popup.host.closePopup(popup); }

    function runNow(command) {
        Quickshell.execDetached(command);
        close();
    }

    function beginHold(key) {
        popup.holdingAction = key;
    }

    function endHold(key) {
        if (popup.holdingAction === key)
            popup.holdingAction = "";
    }

    PopupSurface {
        id: surface
        window: popup.host
        controller: popup.host
        owner: popup
        manageWindow: false
        anchors.fill: parent

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            M3IconBadge {
                visible: Theme.m3Expressive
                Layout.preferredWidth: 34
                Layout.preferredHeight: 34
                Layout.alignment: Qt.AlignVCenter
                glyph: "󰐥"
                kinds: ["burst", "softburst", "star4", "blob"]
                cycleInterval: 4200
                animate: Theme.m3Expressive && surface.reveal > 0.01
                    && !Theme.motionOff
                spinDuration: 36000
                color: Theme.withAlpha(Theme.red, 0.20)
                line: Theme.withAlpha(Theme.red, 0.45)
                lineWidth: 1.1
                iconColor: Theme.red
                iconSize: 17
                fontFamily: Theme.font
                iconFont: Theme.iconFont
                pixelArt: Theme.pixelIcons
            }

            PixelGlyph {
                visible: !Theme.m3Expressive
                glyph: "⏻"
                fontFamily: Theme.iconFont
                pixelSize: 18
                pixelIconSize: 22
                pixelArt: Theme.pixelIcons
                color: Theme.red
            }

            Text {
                text: "Power"
                font.family: Theme.mono
                font.pixelSize: 14
                font.weight: Font.DemiBold
                color: Theme.text
            }

            Item { Layout.fillWidth: true }

            Text {
                text: popup.holdActive ? "Hold to confirm…" : "Hold to confirm"
                font.family: Theme.mono
                font.pixelSize: 9
                color: popup.holdActive ? Theme.yellow : Theme.subtext

                Behavior on color { ColorAnimation { duration: Theme.motionFast } }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: Theme.border
        }

        GridLayout {
            Layout.fillWidth: true
            columns: 2
            rowSpacing: 8
            columnSpacing: 8

            ActionButton {
                entranceEnabled: true
                entranceIndex: 0
                Layout.fillWidth: true
                icon: "󰌾"
                label: "Lock"
                accent: Theme.accent
                holdToConfirm: true
                holdEnabled: popup.interactionActive
                onHoldStarted: popup.beginHold("lock")
                onHoldEnded: popup.endHold("lock")
                onHoldCompleted: popup.runNow([
                    Quickshell.env("HOME") + "/.config/quickshell/lockscreen/lock.sh"
                ])
            }

            ActionButton {
                entranceEnabled: true
                entranceIndex: 1
                Layout.fillWidth: true
                icon: "󰒲"
                label: "Suspend"
                accent: Theme.mauve
                holdToConfirm: true
                holdEnabled: popup.interactionActive
                onHoldStarted: popup.beginHold("suspend")
                onHoldEnded: popup.endHold("suspend")
                onHoldCompleted: popup.runNow(["systemctl", "suspend"])
            }

            ActionButton {
                id: logoutBtn
                entranceEnabled: true
                entranceIndex: 2
                Layout.fillWidth: true
                icon: "󰍃"
                label: "Log out"
                accent: popup.holdingAction === "logout" ? Theme.red : Theme.yellow
                danger: popup.holdingAction === "logout"
                holdToConfirm: true
                holdEnabled: popup.interactionActive
                onHoldStarted: popup.beginHold("logout")
                onHoldEnded: popup.endHold("logout")
                onHoldCompleted: popup.runNow(["hyprctl", "dispatch", "exit"])
            }

            ActionButton {
                id: rebootBtn
                entranceEnabled: true
                entranceIndex: 3
                Layout.fillWidth: true
                icon: "󰜉"
                label: "Reboot"
                accent: popup.holdingAction === "reboot" ? Theme.red : Theme.yellow
                danger: popup.holdingAction === "reboot"
                holdToConfirm: true
                holdEnabled: popup.interactionActive
                onHoldStarted: popup.beginHold("reboot")
                onHoldEnded: popup.endHold("reboot")
                onHoldCompleted: popup.runNow(["systemctl", "reboot"])
            }

            ActionButton {
                entranceEnabled: true
                entranceIndex: 4
                Layout.fillWidth: true
                Layout.columnSpan: 2
                icon: "󰐥"
                label: "Shut down"
                accent: Theme.red
                danger: true
                holdToConfirm: true
                holdEnabled: popup.interactionActive
                onHoldStarted: popup.beginHold("shutdown")
                onHoldEnded: popup.endHold("shutdown")
                onHoldCompleted: popup.runNow(["systemctl", "poweroff"])
            }
        }
    }
}
