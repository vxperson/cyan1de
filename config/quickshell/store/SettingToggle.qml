import QtQuick
import "shared"

// Settings row with a compact animated switch.
Item {
    id: root

    property string label: ""
    property string description: ""
    property bool checked: false
    property bool enabled: true

    signal toggled(bool value)

    implicitHeight: Math.max(44, textColumn.implicitHeight + 12)
    opacity: enabled ? 1 : 0.45

    function toggle() {
        if (!root.enabled)
            return;
        const next = !root.checked;
        SoundFX.toggle(next);
        root.toggled(next);
    }

    Column {
        id: textColumn

        anchors.left: parent.left
        anchors.right: toggle.left
        anchors.rightMargin: 16
        anchors.verticalCenter: parent.verticalCenter
        spacing: 3

        Text {
            width: parent.width
            text: root.label
            elide: Text.ElideRight
            font.family: Theme.font
            font.pixelSize: 12
            color: Theme.text
        }

        Text {
            width: parent.width
            visible: root.description.length > 0
            text: root.description
            wrapMode: Text.WordWrap
            font.family: Theme.font
            font.pixelSize: 9
            lineHeight: 1.2
            color: Theme.dim
        }
    }

    Rectangle {
        id: toggle

        width: Theme.m3Expressive ? 50 : 40
        height: Theme.m3Expressive ? 28 : 22
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        activeFocusOnTab: root.enabled

        Keys.onPressed: function (event) {
            if (event.key === Qt.Key_Space || event.key === Qt.Key_Return
                    || event.key === Qt.Key_Enter) {
                root.toggle();
                event.accepted = true;
            }
        }

        color: root.checked
            ? (Theme.m3Expressive ? Theme.primary
                : Theme.withAlpha(Theme.accent, 0.82))
            : (Theme.m3Expressive ? Theme.surfaceContainerHighest
                : Theme.withAlpha(Theme.surfaceAlt, 0.95))
        border.width: 1
        border.color: root.checked
            ? (Theme.m3Expressive ? Theme.primary
                : Theme.withAlpha(Theme.accent, 0.95))
            : (Theme.m3Expressive ? Theme.outlineVariant : Theme.border)
        scale: root.enabled
            ? (mouseArea.containsPress
                ? Theme.m3ePressScale
                : (Theme.m3Expressive && root.checked ? Theme.m3eActiveScale : 1))
            : 1
        radius: Theme.m3Expressive && mouseArea.containsPress ? 13 : height / 2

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
            area: mouseArea
            ink: root.checked ? Theme.onPrimary : Theme.onSurfaceVariant
            hoverOpacity: 0.10
            pressOpacity: 0.16
        }

        Rectangle {
            id: knob

            // Target x from the final width: chasing the animating width restarts the spring.
            readonly property real targetWidth: Theme.m3Expressive ? (root.checked ? 22 : 18) : 16
            width: targetWidth
            height: width
            radius: width / 2
            y: (parent.height - height) / 2
            x: root.checked ? toggle.width - targetWidth - 4 : 4
            color: root.checked
                ? (Theme.m3Expressive ? Theme.onPrimary : Theme.accentInk)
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
                pixelSize: 11
                pixelIconSize: 15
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

        FocusRing {
            focused: parent.activeFocus
            baseRadius: parent.radius
            ringColor: Theme.accent
            m3Expressive: Theme.m3Expressive
            ringInset: -3
        }

        MouseArea {
            id: mouseArea
            anchors.fill: parent
            enabled: root.enabled
            cursorShape: Qt.PointingHandCursor
            onClicked: root.toggle()
        }
    }
}
