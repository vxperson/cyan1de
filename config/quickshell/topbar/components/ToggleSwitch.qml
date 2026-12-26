import QtQuick
import "shared"

Rectangle {
    id: root

    property bool checked: false
    property bool keyboardFocused: false
    // When checked is bound to external state, emitters can leave the binding
    // intact and let the bound state drive the visual toggle.
    property bool autoToggle: true

    activeFocusOnTab: true

    signal toggled(bool checked)

    implicitWidth: 40
    implicitHeight: 22
    radius: 999
    color: root.checked
        ? (Theme.m3Expressive ? Theme.primary : Theme.accent)
        : (Theme.m3Expressive ? Theme.surfaceContainerHighest : Theme.surfaceAlt)
    border.width: root.activeFocus || root.keyboardFocused ? 2 : 1
    border.color: root.activeFocus || root.keyboardFocused
        ? Theme.accentSoft
        : (root.checked
            ? (Theme.m3Expressive ? Theme.primary : Theme.accent)
            : (Theme.m3Expressive ? Theme.outlineVariant : Theme.border))
    scale: (toggleArea.containsPress
            ? (Theme.m3Expressive ? Theme.m3ePressScale : 0.95)
            : (Theme.m3Expressive && root.checked ? Theme.m3eActiveScale : 1))

    Behavior on color {
        ColorAnimation {
            duration: Theme.m3Expressive ? Theme.m3eMorphDuration : Theme.motionFast
        }
    }
    Behavior on border.color {
        ColorAnimation {
            duration: Theme.m3Expressive ? Theme.motionBase : Theme.motionFast
        }
    }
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
        area: toggleArea
        ink: root.checked ? Theme.onPrimary : Theme.onSurfaceVariant
        hoverOpacity: 0.10
        pressOpacity: 0.16
    }

    Rectangle {
        // Target x from the final width: chasing the animating width restarts the spring.
        readonly property real targetWidth: Theme.m3Expressive
            ? (root.checked ? 19 : 18) : 18
        width: targetWidth
        height: width
        radius: width / 2
        y: (root.height - height) / 2
        x: root.checked ? root.width - targetWidth - 2 : 2
        color: root.checked
            ? (Theme.m3Expressive ? Theme.onPrimary : Theme.bg)
            : (Theme.m3Expressive ? Theme.onSurfaceVariant : Theme.subtext)

        scale: toggleArea.containsPress && Theme.m3Expressive ? 1.12 : 1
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
        Behavior on scale {
            enabled: !Theme.motionOff
            SpringAnimation {
                spring: Theme.m3eSpring
                damping: Theme.m3eDamping
                mass: Theme.m3eMass
                epsilon: Theme.m3eEpsilon
            }
        }
        Behavior on color {
            ColorAnimation {
                duration: Theme.m3Expressive ? Theme.motionBase : Theme.motionFast
            }
        }

        PixelGlyph {
            anchors.centerIn: parent
            glyph: "✓"
            fontFamily: Theme.iconFont
            pixelSize: 10
            pixelIconSize: 14
            pixelArt: Theme.pixelIcons
            color: Theme.m3Expressive ? Theme.primary : Theme.accent
            opacity: root.checked ? 1 : 0
            scale: root.checked ? (Theme.m3Expressive ? 1.08 : 1) : 0.35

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

    function trigger() {
        const next = !root.checked;
        if (root.autoToggle)
            root.checked = next;
        SoundFX.toggle(next);
        root.toggled(next);
    }

    MouseArea {
        id: toggleArea
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: root.trigger()
    }

    function keyboardActivate() {
        root.trigger();
    }

    Keys.onReturnPressed: {
        event.accepted = true;
        toggleArea.clicked();
    }

    Keys.onSpacePressed: {
        event.accepted = true;
        toggleArea.clicked();
    }

    Keys.onEnterPressed: {
        event.accepted = true;
        toggleArea.clicked();
    }

    FocusRing {
        focused: root.activeFocus || root.keyboardFocused
        baseRadius: root.radius
        ringColor: Theme.accent
        m3Expressive: Theme.m3Expressive
        ringInset: -3
    }
}
