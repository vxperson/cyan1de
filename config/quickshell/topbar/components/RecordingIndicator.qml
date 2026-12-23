import QtQuick
import Quickshell
import "shared"

// Compact status chip used inside the action status cluster before Bluetooth.
// While recording it is red with a timer and click-to-stop; in replay mode it
// uses a brighter shade of the pill fill and shows the replay-buffer length.
Item {
    id: root

    property bool vertical: false
    property bool replayMode: false

    readonly property color chipColor: root.replayMode ? Theme.statusChipFill : Theme.red

    readonly property string timeText: {
        const total = root.replayMode
            ? ReplayState.seconds
            : RecordingState.elapsedSeconds;
        const hours = Math.floor(total / 3600);
        const minutes = Math.floor((total % 3600) / 60);
        const seconds = total % 60;
        const pad = n => (n < 10 ? "0" : "") + n;
        return hours > 0
            ? hours + ":" + pad(minutes) + ":" + pad(seconds)
            : pad(minutes) + ":" + pad(seconds);
    }

    readonly property var timeParts: root.timeText.split(":")

    readonly property string toggleScript: (Quickshell.env("HOME") || "")
        + "/.config/quickshell/recorder/toggle.sh"

    implicitWidth: root.vertical ? 26 : 62
    implicitHeight: root.vertical ? 48 : 26
    opacity: visible ? 1 : 0
    scale: mouse.containsPress && !root.replayMode
        ? Theme.m3ePressScale
        : (visible ? 1 : (Theme.m3Expressive ? 0.86 : 0.92))

    Behavior on opacity {
        NumberAnimation {
            duration: Theme.motionFast
            easing.type: Easing.OutCubic
        }
    }
    Behavior on scale {
        NumberAnimation {
            duration: Theme.m3Expressive ? Theme.m3eSpringFast : Theme.motionFast
            easing.type: Theme.m3Expressive ? Theme.springEasing : Easing.OutCubic
            easing.overshoot: Theme.m3eOvershootBounce
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: Theme.m3Expressive && mouse.containsPress ? 16
            : Theme.controlRadiusFor(width, height)
        color: root.replayMode
            ? root.chipColor
            : (mouse.containsMouse ? "#f06a6a" : root.chipColor)

        Behavior on radius {
            enabled: Theme.m3Expressive && !Theme.motionOff
            NumberAnimation {
                duration: Theme.m3eMorphDuration
                easing.type: Theme.springEasing
                easing.overshoot: Theme.m3eMorphOvershoot
            }
        }
        Behavior on color { ColorAnimation { duration: Theme.motionFast } }
    }

    Row {
        visible: !root.vertical
        anchors.centerIn: parent
        spacing: 6

        Rectangle {
            visible: !root.replayMode
            width: 12
            height: 12
            anchors.verticalCenter: parent.verticalCenter
            radius: 4
            color: "#ffffff"

            Rectangle {
                anchors.centerIn: parent
                width: 5
                height: 5
                radius: 1
                color: root.chipColor
            }
        }

        M3AnimatedText {
            anchors.verticalCenter: parent.verticalCenter
            text: root.timeText
            font.family: Theme.mono
            font.pixelSize: 11
            font.weight: Font.DemiBold
            color: "#ffffff"
            m3Expressive: Theme.m3Expressive
            reducedMotion: Theme.reducedMotion
            performanceMode: Theme.performanceMode
        }
    }

    Column {
        visible: root.vertical
        anchors.centerIn: parent
        spacing: 1

        Rectangle {
            visible: !root.replayMode
            anchors.horizontalCenter: parent.horizontalCenter
            width: 12
            height: 12
            radius: 4
            color: "#ffffff"

            Rectangle {
                anchors.centerIn: parent
                width: 5
                height: 5
                radius: 1
                color: root.chipColor
            }
        }

        Column {
            id: verticalTime

            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 0

            Repeater {
                model: root.timeParts

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: modelData
                    font.family: Theme.mono
                    font.pixelSize: 9
                    font.weight: Font.DemiBold
                    color: "#ffffff"
                }
            }
        }
    }

    MouseArea {
        id: mouse
        visible: !root.replayMode
        enabled: !root.replayMode
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            SoundFX.button();
            Quickshell.execDetached([root.toggleScript]);
        }
    }
}
