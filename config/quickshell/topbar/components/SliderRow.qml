import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import "shared"

ColumnLayout {
    id: root

    property string icon: ""
    property string label: ""
    property real value: 0
    property bool muted: false
    property bool showMute: true
    property color accent: Theme.accent

    signal moved(real value)
    signal committed(real value)
    signal muteToggled()

    spacing: 6

    RowLayout {
        Layout.fillWidth: true
        spacing: 8

        Text {
            text: root.icon
            font.family: Theme.font
            font.pixelSize: Theme.iconSize + 1
            color: root.muted ? Theme.dim : Theme.text

            Behavior on color { ColorAnimation { duration: Theme.motionFast } }
        }

        Text {
            text: root.label
            font.family: Theme.mono
            font.pixelSize: 12
            color: Theme.subtext
        }

        Item { Layout.fillWidth: true }

        Text {
            text: root.muted ? "muted" : Math.round(root.value * 100) + "%"
            font.family: Theme.mono
            font.pixelSize: 12
            color: root.muted ? Theme.red : Theme.text

            Behavior on color { ColorAnimation { duration: Theme.motionFast } }
        }

        Item {
            implicitWidth: 24
            implicitHeight: 24
            visible: root.showMute
            property bool keyboardFocused: false
            activeFocusOnTab: root.showMute

            Rectangle {
                anchors.fill: parent
                radius: 6
                color: muteMouse.containsMouse || parent.activeFocus
                    || parent.keyboardFocused ? Theme.hover : "transparent"
                border.width: parent.activeFocus || parent.keyboardFocused ? 1 : 0
                border.color: Theme.accentSoft

                Behavior on color { ColorAnimation { duration: Theme.motionFast } }
            }

            Text {
                anchors.centerIn: parent
                text: root.muted ? "󰖁" : "󰕾"
                font.family: Theme.font
                font.pixelSize: Theme.iconSize
                color: root.muted ? Theme.red : Theme.subtext

                Behavior on color { ColorAnimation { duration: Theme.motionFast } }
            }

            MouseArea {
                id: muteMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.muteToggled()
            }

            function keyboardActivate() { root.muteToggled(); }

            Keys.onReturnPressed: {
                event.accepted = true;
                root.muteToggled();
            }

            Keys.onSpacePressed: {
                event.accepted = true;
                root.muteToggled();
            }
        }
    }

    Slider {
        id: slider
        Layout.fillWidth: true
        Layout.preferredHeight: 24
        property bool keyboardFocused: false
        activeFocusOnTab: true

        from: 0
        to: 1
        value: root.value

        onMoved: root.moved(value)
        onPressedChanged: {
            if (!pressed)
                root.committed(value);
        }

        hoverEnabled: true

        background: Item {
            x: slider.leftPadding
            y: slider.topPadding + slider.availableHeight / 2 - height / 2
            width: slider.availableWidth
            height: Theme.m3Expressive ? 16 : 5

            WavyProgress {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width
                height: Theme.m3Expressive ? 14 : 5
                value: slider.visualPosition
                active: slider.pressed || slider.hovered
                wave: Theme.m3Expressive
                reducedMotion: Theme.reducedMotion
                performanceMode: Theme.performanceMode
                settleDuration: Theme.motionBase
                trackThickness: Theme.m3Expressive ? 4 : 5
                amplitude: 2.8
                wavelength: 16
                activeColor: root.muted
                    ? Theme.dim : (Theme.m3Expressive ? Theme.primary : root.accent)
                trackColor: Theme.m3Expressive
                    ? Theme.surfaceContainerHighest : Theme.surfaceAlt
                showEdge: Theme.m3Expressive
                edgeColor: Theme.outlineVariant
            }
        }

        handle: Rectangle {
            x: slider.leftPadding + slider.visualPosition * (slider.availableWidth - width)
            y: slider.topPadding + slider.availableHeight / 2 - height / 2
            width: Theme.m3Expressive ? 20 : 14
            height: Theme.m3Expressive ? 20 : 14
            radius: width / 2
            color: root.muted ? Theme.subtext
                : (Theme.m3Expressive ? Theme.primary : Theme.accentSoft)
            border.width: 2
            border.color: slider.activeFocus || slider.keyboardFocused
                ? (Theme.m3Expressive ? Theme.onPrimary : Theme.accentSoft)
                : (Theme.m3Expressive ? Theme.onPrimary : Theme.surface)
            scale: slider.pressed ? 1.15 : 1

            Behavior on color { ColorAnimation { duration: Theme.motionFast } }
            Behavior on scale {
                NumberAnimation {
                    duration: Theme.m3Expressive
                        ? Theme.motionSpringFast : Theme.motionFast
                    easing.type: Theme.m3Expressive
                        ? Theme.springEasing : Easing.OutCubic
                }
            }
        }

        function keyboardActivate() { root.committed(slider.value); }
    }
}
