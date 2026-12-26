import QtQuick
import QtQuick.Layouts
import Quickshell
import "shared"

Item {
    id: popup

    readonly property string actionKey: "brightness"
    property var bar
    property var host
    property Item target
    property alias popupSurface: surface
    visible: false

    readonly property int percent: Brightness.percent
    readonly property bool available: Brightness.available
    readonly property var displays: Brightness.displays

    property int lastPrepareRefresh: 0

    // A full refresh re-runs display detection (ddcutil), which is far too
    // expensive to repeat on every SUPER+A cycle. Reuse the loaded display
    // list and only re-detect occasionally or when nothing was found.
    function prepare() {
        const now = Date.now();
        if (!Brightness.available || now - lastPrepareRefresh > 10000) {
            Brightness.refresh();
            lastPrepareRefresh = now;
        }
    }
    function cleanup() {}
    function open() { if (popup.host) popup.host.openPopup(popup); }
    function close() { if (popup.host) popup.host.closePopup(popup); }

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
                glyph: "󰃠"
                kinds: ["sun8", "daisy", "star4", "scallop"]
                cycleInterval: 4200
                animate: Theme.m3Expressive && surface.reveal > 0.01
                    && !Theme.motionOff
                spinDuration: 42000
                color: Theme.withAlpha(Theme.yellow, 0.21)
                line: Theme.withAlpha(Theme.yellow, 0.45)
                lineWidth: 1.1
                iconColor: Theme.yellow
                iconSize: 17
                fontFamily: Theme.font
                iconFont: Theme.iconFont
                pixelArt: Theme.pixelIcons
            }

            PixelGlyph {
                visible: !Theme.m3Expressive
                glyph: "󰃠"
                fontFamily: Theme.iconFont
                pixelSize: 18
                pixelIconSize: 22
                pixelArt: Theme.pixelIcons
                color: Theme.yellow
            }

            Text {
                text: "Brightness"
                font.family: Theme.mono
                font.pixelSize: 14
                font.weight: Font.DemiBold
                color: Theme.text
            }

            Item { Layout.fillWidth: true }

            Text {
                text: popup.available ? popup.percent + "%" : "Unavailable"
                font.family: Theme.mono
                font.pixelSize: 12
                color: popup.available ? Theme.text : Theme.red
            }
        }

        Text {
            Layout.fillWidth: true
            visible: popup.displays.count === 0
            text: "No controllable displays found"
            font.family: Theme.mono
            font.pixelSize: 11
            color: Theme.dim
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 10
            visible: popup.displays.count > 0

            Repeater {
                model: Brightness.displays

                SliderRow {
                    Layout.fillWidth: true
                    icon: model.mode === "software" ? "󰗼" : "󰃠"
                    label: (Brightness.displays.count === 1 ? "Display" : model.label)
                        + (model.mode === "software" ? " (software)" : "")
                    accent: Theme.yellow
                    showMute: false
                    value: model.percent / 100

                    onMoved: function (value) {
                        Brightness.previewPercent(model.uid, value * 100);
                    }
                    onCommitted: function (value) {
                        Brightness.applyPercent(model.uid, value * 100);
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            visible: popup.displays.count > 0
            spacing: 8

            Repeater {
                model: [25, 50, 75, 100]

                PillButton {
                    required property int modelData
                    Layout.fillWidth: true
                    label: modelData + "%"
                    onClicked: Brightness.applyAll(modelData)
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: Theme.border
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            PixelGlyph {
                glyph: "󱩌"
                fontFamily: Theme.iconFont
                pixelSize: Theme.iconSize + 1
                pixelIconSize: 20
                pixelArt: Theme.pixelIcons
                color: NightLight.enabled ? Theme.yellow : Theme.dim
            }

            Text {
                text: "Night light"
                font.family: Theme.mono
                font.pixelSize: 12
                color: Theme.subtext
            }

            Item { Layout.fillWidth: true }

            Text {
                text: !NightLight.available
                    ? "Unavailable"
                    : (NightLight.enabled
                        ? NightLight.intensity + "% · " + NightLight.temperature + " K"
                        : "Off")
                font.family: Theme.mono
                font.pixelSize: 11
                color: !NightLight.available
                    ? Theme.red
                    : (NightLight.enabled ? Theme.text : Theme.dim)
            }

            ToggleSwitch {
                checked: NightLight.enabled
                onToggled: function (checked) { NightLight.setEnabled(checked); }
            }
        }

        SliderRow {
            Layout.fillWidth: true
            visible: NightLight.enabled
            icon: "󰃚"
            label: "Intensity"
            accent: Theme.yellow
            showMute: false
            value: NightLight.intensity / 100

            onMoved: function (value) {
                NightLight.previewIntensity(value * 100);
            }
            onCommitted: function (value) {
                NightLight.setIntensity(value * 100);
            }
        }
    }
}
