import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Pipewire
import "shared"

Item {
    id: popup

    readonly property string actionKey: "volume"
    property var bar
    property var host
    property Item target
    property alias popupSurface: surface
    visible: false

    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var source: Pipewire.defaultAudioSource
    readonly property var sinkAudio: sink ? sink.audio : null
    readonly property var sourceAudio: source ? source.audio : null

    function prepare() {}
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
                glyph: "󰕾"
                kinds: ["cookie", "scallop", "blob", "flower"]
                cycleInterval: 4600
                animate: Theme.m3Expressive && surface.reveal > 0.01
                    && !Theme.motionOff
                spinDuration: 42000
                color: Theme.withAlpha(Theme.accent, 0.21)
                line: Theme.withAlpha(Theme.accent, 0.45)
                lineWidth: 1.1
                iconColor: Theme.accent
                iconSize: 17
                fontFamily: Theme.font
                iconFont: Theme.iconFont
                pixelArt: Theme.pixelIcons
            }

            PixelGlyph {
                visible: !Theme.m3Expressive
                glyph: "󰕾"
                fontFamily: Theme.iconFont
                pixelSize: 18
                pixelIconSize: 22
                pixelArt: Theme.pixelIcons
                color: Theme.accent
            }

            Text {
                text: "Sound"
                font.family: Theme.mono
                font.pixelSize: 14
                font.weight: Font.DemiBold
                color: Theme.text
            }

            Item { Layout.fillWidth: true }

            Text {
                text: popup.sink ? (popup.sink.description || popup.sink.nickname || "Output") : "No output"
                font.family: Theme.mono
                font.pixelSize: 10
                color: Theme.subtext
                elide: Text.ElideRight
                Layout.maximumWidth: 150
            }
        }

        SliderRow {
            Layout.fillWidth: true
            icon: "󰓃"
            label: "Output"
            value: popup.sinkAudio ? popup.sinkAudio.volume : 0
            muted: popup.sinkAudio ? popup.sinkAudio.muted : false

            onMoved: function (value) {
                if (popup.sinkAudio)
                    popup.sinkAudio.volume = value;
            }
            onMuteToggled: {
                if (popup.sinkAudio)
                    popup.sinkAudio.muted = !popup.sinkAudio.muted;
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: Theme.border
        }

        SliderRow {
            Layout.fillWidth: true
            icon: "󰍬"
            label: "Microphone"
            value: popup.sourceAudio ? popup.sourceAudio.volume : 0
            muted: popup.sourceAudio ? popup.sourceAudio.muted : false
            accent: Theme.accentAlt

            onMoved: function (value) {
                if (popup.sourceAudio)
                    popup.sourceAudio.volume = value;
            }
            onMuteToggled: {
                if (popup.sourceAudio)
                    popup.sourceAudio.muted = !popup.sourceAudio.muted;
            }
        }

        Item { Layout.preferredHeight: 2 }

        PillButton {
            Layout.fillWidth: true
            icon: "󰒓"
            label: "Open audio mixer"
            onClicked: {
                Quickshell.execDetached(["pavucontrol"]);
                popup.close();
            }
        }
    }
}
