import QtQuick
import QtQuick.Layouts
import "shared"

// Labelled on/off switch used across the Hyprland config pages.
RowLayout {
    id: root

    property string label: ""
    property bool checked: false
    property int labelWidth: 150
    property string hint: ""
    property string tooltip: ""

    signal toggled(bool value)

    spacing: root.label.length > 0 || root.hint.length > 0 ? 10 : 0

    ColumnLayout {
        visible: root.label.length > 0 || root.hint.length > 0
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
        activeFocusOnTab: root.enabled
        enabled: root.enabled

        function toggle() {
            if (!root.enabled)
                return;
            const next = !root.checked;
            SoundFX.toggle(next);
            root.toggled(next);
        }

        Keys.onPressed: function (event) {
            if (event.key === Qt.Key_Space || event.key === Qt.Key_Return
                    || event.key === Qt.Key_Enter) {
                toggle();
                event.accepted = true;
            }
        }
        color: root.checked
            ? (Theme.m3Expressive ? Theme.primary : Theme.accent)
            : (Theme.m3Expressive ? Theme.surfaceContainerHighest : Theme.bg)
        border.width: 1
        border.color: root.checked
            ? (Theme.m3Expressive ? Theme.primary : Theme.accent)
            : (Theme.m3Expressive ? Theme.outlineVariant : Theme.border)
        scale: toggleMouse.containsPress
            ? Theme.m3ePressScale
            : (Theme.m3Expressive && root.checked ? Theme.m3eActiveScale : 1)
        radius: Theme.m3Expressive && toggleMouse.containsPress ? 12 : height / 2

        Behavior on radius {
            enabled: Theme.m3Expressive && !Theme.motionOff
            NumberAnimation {
                duration: Theme.m3eMorphDuration
                easing.type: Theme.springEasing
                easing.overshoot: Theme.m3eMorphOvershoot
            }
        }
        Behavior on color { ColorAnimation { duration: Theme.motionFast } }
        Behavior on border.color { ColorAnimation { duration: Theme.motionFast } }
        Behavior on scale {
            enabled: !Theme.motionOff
            SpringAnimation {
                spring: Theme.m3eSpring
                damping: Theme.m3eDamping
                mass: Theme.m3eMass
                epsilon: Theme.m3eEpsilon
            }
        }

        M3StateLayer {
            active: Theme.m3Expressive
            area: toggleMouse
            ink: root.checked ? Theme.onPrimary : Theme.onSurfaceVariant
            hoverOpacity: 0.10
            pressOpacity: 0.16
        }

        Rectangle {
            x: root.checked ? parent.width - targetWidth - 3 : 3
            y: (parent.height - height) / 2
            // Target x from the final width: chasing the animating width restarts the spring.
            readonly property real targetWidth: Theme.m3Expressive
                ? (root.checked ? 20 : 16) : 18
            width: targetWidth
            height: width
            radius: width / 2
            color: root.checked
                ? (Theme.m3Expressive ? Theme.onPrimary : Theme.bg)
                : (Theme.m3Expressive ? Theme.onSurfaceVariant : Theme.subtext)

            Behavior on x {
                enabled: !Theme.motionOff
                SpringAnimation {
                    spring: Theme.m3eSpring
                    damping: Theme.m3eDamping
                    mass: Theme.m3eMass
                    epsilon: Theme.m3ePixelEpsilon
                }
            }
            Behavior on width {
                NumberAnimation {
                    duration: Theme.m3eMorphDuration
                    easing.type: Theme.m3Expressive
                        ? Theme.springEasing : Easing.OutCubic
                    easing.overshoot: Theme.m3eMorphOvershoot
                }
            }
            Behavior on color { ColorAnimation { duration: Theme.motionFast } }

            PixelGlyph {
                anchors.centerIn: parent
                glyph: "✓"
                fontFamily: Theme.iconFont
                pixelSize: 10
                pixelIconSize: 14
                pixelArt: Theme.pixelIcons
                color: Theme.m3Expressive ? Theme.primary : Theme.accent
                opacity: root.checked ? 1 : 0
                scale: root.checked ? 1 : 0.5

                Behavior on opacity { NumberAnimation { duration: Theme.motionFast } }
                Behavior on scale {
                    enabled: !Theme.motionOff
                    SpringAnimation {
                        spring: Theme.m3eSpring
                        damping: Theme.m3eDamping
                        mass: Theme.m3eMass
                        epsilon: Theme.m3eEpsilon
                    }
                }
            }
        }

        MouseArea {
            id: toggleMouse
            anchors.fill: parent
            enabled: root.enabled
            cursorShape: root.enabled
                ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: toggleTrack.toggle()
        }

        FocusRing {
            focused: toggleTrack.activeFocus
            baseRadius: toggleTrack.radius
            ringColor: Theme.accent
            m3Expressive: Theme.m3Expressive
            ringInset: 0
        }
    }

    Item { Layout.fillWidth: true }
}
