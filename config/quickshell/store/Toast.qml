import QtQuick
import "shared"

Item {
    id: root

    property string text: ""
    property string kind: "info"
    property bool shown: false

    readonly property color tone: kind === "success" ? Theme.green
        : (kind === "error" ? Theme.red
            : (kind === "warning" ? Theme.yellow : Theme.accent))

    width: Math.min(360, toastText.implicitWidth + 64)
    height: 42
    opacity: shown ? 1 : 0
    visible: opacity > 0.01
    y: shown ? 0 : -10

    readonly property int duration: kind === "error" ? 4600 : 3200

    Behavior on opacity { NumberAnimation { duration: Theme.motionFast } }
    Behavior on y {
        NumberAnimation {
            duration: Theme.m3Expressive
                ? Theme.motionSpringFast : Theme.motionFast
            easing.type: Theme.m3Expressive
                ? Theme.springEasing : Easing.OutCubic
        }
    }

    Timer {
        interval: root.duration
        running: root.shown
        onTriggered: root.shown = false
    }

    Rectangle {
        anchors.fill: parent
        anchors.topMargin: 4
        radius: Theme.controlRadius
        color: Qt.rgba(0, 0, 0, 0.18)
    }

    Rectangle {
        anchors.fill: parent
        radius: Theme.controlRadius
        color: Theme.mixColor(Theme.surfaceAlt, root.tone, 0.08)
        border.width: 1
        border.color: Theme.withAlpha(root.tone, 0.38)

        Row {
            anchors.fill: parent
            anchors.leftMargin: 13
            anchors.rightMargin: 14
            spacing: 9

            PixelGlyph {
                anchors.verticalCenter: parent.verticalCenter
                glyph: root.kind === "success" ? "󰄬"
                    : (root.kind === "error" ? "󰅚"
                        : (root.kind === "warning" ? "󰀪" : "󰋼"))
                fontFamily: Theme.iconFont
                pixelSize: 13
                pixelIconSize: 18
                pixelArt: !Theme.m3Expressive
                color: root.tone
            }

            Text {
                id: toastText

                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 30
                text: root.text
                elide: Text.ElideRight
                maximumLineCount: 2
                wrapMode: Text.WordWrap
                font.family: Theme.font
                font.pixelSize: 10
                color: Theme.text
            }
        }
    }
}
