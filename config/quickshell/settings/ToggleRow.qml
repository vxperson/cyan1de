import QtQuick
import QtQuick.Layouts

// Labelled on/off switch used across the Hyprland config pages.
RowLayout {
    id: root

    property string label: ""
    property bool checked: false
    property int labelWidth: 150
    property string hint: ""
    property string tooltip: ""

    signal toggled(bool value)

    spacing: 10

    ColumnLayout {
        Layout.preferredWidth: root.labelWidth
        spacing: 0

        SettingLabel {
            Layout.fillWidth: true
            text: root.label
            tooltipText: root.tooltip
            wrapMode: Text.WordWrap
        }

        Text {
            Layout.fillWidth: true
            visible: root.hint !== ""
            text: root.hint
            font.family: Theme.mono
            font.pixelSize: 9
            color: Theme.dim
            wrapMode: Text.WordWrap
        }
    }

    Rectangle {
        id: toggleTrack

        Layout.preferredWidth: 44
        Layout.preferredHeight: 24
        radius: 999
        color: root.checked
            ? (Theme.m3Expressive ? Theme.primary : Theme.accent)
            : (Theme.m3Expressive ? Theme.surfaceContainerHighest : Theme.bg)
        border.width: 1
        border.color: root.checked
            ? (Theme.m3Expressive ? Theme.primary : Theme.accent)
            : (Theme.m3Expressive ? Theme.outlineVariant : Theme.border)
        scale: 1 - 0.05 * (toggleMouse.containsPress ? 1 : 0)

        Behavior on color { ColorAnimation { duration: Theme.motionFast } }
        Behavior on border.color { ColorAnimation { duration: Theme.motionFast } }
        Behavior on scale {
            NumberAnimation {
                duration: Theme.m3Expressive
                    ? Theme.motionSpringFast : Theme.motionFast
                easing.type: Theme.m3Expressive
                    ? Theme.springEasing : Easing.OutCubic
            }
        }

        Rectangle {
            x: root.checked ? parent.width - width - 3 : 3
            y: (parent.height - height) / 2
            width: Theme.m3Expressive
                ? (root.checked ? 20 : 16) : 18
            height: width
            radius: width / 2
            color: root.checked
                ? (Theme.m3Expressive ? Theme.onPrimary : Theme.bg)
                : (Theme.m3Expressive ? Theme.onSurfaceVariant : Theme.subtext)

            Behavior on x {
                NumberAnimation {
                    duration: Theme.m3Expressive
                        ? Theme.motionSpringFast : Theme.motionFast
                    easing.type: Theme.m3Expressive
                        ? Theme.springEasing : Easing.OutCubic
                }
            }
            Behavior on width { NumberAnimation { duration: Theme.motionFast } }
            Behavior on color { ColorAnimation { duration: Theme.motionFast } }

            Text {
                anchors.centerIn: parent
                text: "✓"
                font.family: Theme.iconFont
                font.pixelSize: 10
                color: Theme.m3Expressive ? Theme.primary : Theme.accent
                opacity: root.checked ? 1 : 0
                scale: root.checked ? 1 : 0.5

                Behavior on opacity { NumberAnimation { duration: Theme.motionFast } }
                Behavior on scale {
                    NumberAnimation {
                        duration: Theme.m3Expressive ? Theme.motionSpringFast : Theme.motionFast
                        easing.type: Theme.m3Expressive ? Theme.springEasing : Easing.OutCubic
                        easing.overshoot: Theme.m3Expressive ? 1.35 : 1.0
                    }
                }
            }
        }

        MouseArea {
            id: toggleMouse
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.toggled(!root.checked)
        }
    }

    Item { Layout.fillWidth: true }
}
