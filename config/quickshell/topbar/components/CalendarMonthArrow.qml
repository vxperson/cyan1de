import QtQuick
import "shared"

// Month switcher arrow with directional nudge and scale feedback. M3
// Expressive uses a bouncier spring; Default stays tighter and cleaner.
Item {
    id: root

    property int direction: -1
    property string glyph: root.direction < 0 ? "󰅁" : "󰅂"
    property bool keyboardFocused: false
    property real nudge: 0
    property real popScale: 1

    readonly property bool m3: Theme.m3Expressive
    readonly property bool motionOff: Theme.motionOff
    readonly property real nudgeDistance: root.m3 ? 5.0 : 3.0

    signal activated()

    implicitWidth: 28
    implicitHeight: 28
    activeFocusOnTab: true

    function trigger() {
        SoundFX.button();
        if (!root.motionOff) {
            nudgeAnim.restart();
            popAnim.restart();
        }
        root.activated();
    }

    property real hoverScale: root.motionOff ? 1
        : (arrowMouse.containsPress
            ? (root.m3 ? 0.88 : 0.93)
            : ((arrowMouse.containsMouse || root.activeFocus || root.keyboardFocused)
                ? (root.m3 ? 1.05 : 1.02) : 1))
    scale: root.hoverScale * root.popScale
    transform: Translate { x: root.nudge }

    Behavior on hoverScale {
        enabled: !root.motionOff
        NumberAnimation {
            duration: root.m3 ? Theme.motionBase : Theme.motionFast
            easing.type: root.m3 ? Theme.springEasing : Easing.OutCubic
            easing.overshoot: root.m3 ? 1.12 : 1.0
        }
    }

    SequentialAnimation {
        id: nudgeAnim

        NumberAnimation {
            target: root
            property: "nudge"
            from: 0
            to: root.direction * root.nudgeDistance
            duration: root.m3 ? 95 : 65
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            target: root
            property: "nudge"
            from: root.direction * root.nudgeDistance
            to: 0
            duration: root.m3 ? Theme.motionSpringBase : Theme.motionBase
            easing.type: root.m3 ? Theme.springEasing : Easing.OutCubic
            easing.overshoot: root.m3 ? 1.35 : 1.06
        }
    }

    SequentialAnimation {
        id: popAnim

        NumberAnimation {
            target: root
            property: "popScale"
            from: 1
            to: root.m3 ? 1.12 : 1.05
            duration: root.m3 ? 105 : 60
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            target: root
            property: "popScale"
            from: root.m3 ? 1.12 : 1.05
            to: 1
            duration: root.m3 ? Theme.motionSpringFast : Theme.motionFast
            easing.type: root.m3 ? Theme.springEasing : Easing.OutCubic
            easing.overshoot: root.m3 ? 1.28 : 1.02
        }
    }

    Rectangle {
        id: background

        anchors.fill: parent
        radius: Theme.m3Expressive
            ? (arrowMouse.containsPress ? 9
                : (arrowMouse.containsMouse || root.activeFocus
                    || root.keyboardFocused ? 15 : 12))
            : Theme.controlRadius
        color: Theme.m3Expressive
            ? (arrowMouse.containsMouse || root.activeFocus
                || root.keyboardFocused
                    ? Theme.surfaceContainerHighest
                    : Theme.surfaceContainerHigh)
            : (arrowMouse.containsMouse || root.activeFocus
                || root.keyboardFocused ? Theme.hover : "transparent")
        border.width: root.activeFocus || root.keyboardFocused
            ? (Theme.m3Expressive ? 2 : 1.5) : 0
        border.color: Theme.m3Expressive ? Theme.primary : Theme.accent

        Behavior on color { ColorAnimation { duration: Theme.motionFast } }
        Behavior on border.color { ColorAnimation { duration: Theme.motionFast } }
        Behavior on radius {
            enabled: root.m3 && !root.motionOff
            NumberAnimation {
                duration: Theme.m3eMorphDuration
                easing.type: Theme.springEasing
                easing.overshoot: Theme.m3eOvershootBounce
            }
        }

        M3StateLayer {
            active: Theme.m3Expressive
            area: arrowMouse
            ink: Theme.text
        }
    }

    PixelGlyph {
        anchors.centerIn: parent
        glyph: root.glyph
        fontFamily: Theme.iconFont
        pixelSize: 14
        pixelIconSize: 18
        pixelArt: !Theme.m3Expressive
        color: arrowMouse.containsMouse || root.activeFocus
            ? Theme.accentSoft : Theme.subtext

        Behavior on color { ColorAnimation { duration: Theme.motionFast } }
    }

    MouseArea {
        id: arrowMouse

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.trigger()
    }

    function keyboardActivate() { root.trigger(); }

    Keys.onReturnPressed: {
        event.accepted = true;
        root.trigger();
    }

    Keys.onEnterPressed: {
        event.accepted = true;
        root.trigger();
    }

    Keys.onSpacePressed: {
        event.accepted = true;
        root.trigger();
    }
}
