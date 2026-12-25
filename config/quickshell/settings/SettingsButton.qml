import QtQuick
import QtQuick.Controls.Basic
import "shared"

Rectangle {
    id: root

    property string icon: ""
    property string text: ""
    property string tooltip: ""
    property bool primary: false
    property bool danger: false
    property real press: 0
    // "button" for the standard click, "apply" for Apply actions, "none" to mute.
    property string sound: "button"

    signal clicked()

    function playClickSound() {
        if (root.sound === "apply")
            SoundFX.apply();
        else if (root.sound !== "none")
            SoundFX.button();
    }

    activeFocusOnTab: true

    implicitWidth: label.implicitWidth + 26
    implicitHeight: 30
    radius: Theme.m3Expressive
        ? (mouse.containsPress ? 10 : (mouse.containsMouse ? height / 2 : 16))
        : Theme.controlRadius
    color: primary
        ? (Theme.m3Expressive
            ? (mouse.containsMouse ? Qt.lighter(Theme.primary, 1.10) : Theme.primary)
            : (mouse.containsMouse ? Qt.lighter(Theme.accent, 1.12) : Theme.accent))
        : (danger
            ? (Theme.m3Expressive
                ? Theme.withAlpha(Theme.error, mouse.containsMouse ? 0.24 : 0.14)
                : (mouse.containsMouse ? "#2a181b" : "#1e1416"))
            : (mouse.containsMouse ? Theme.hover
                : (Theme.m3Expressive ? Theme.surfaceContainerHighest : Theme.surfaceAlt)))
    border.width: root.activeFocus ? 2 : 1
    border.color: root.activeFocus
        ? Theme.primary
        : (primary
            ? (Theme.m3Expressive ? Theme.primary : Theme.accent)
            : (danger ? Theme.withAlpha(Theme.error, 0.45)
                : (Theme.m3Expressive ? Theme.outlineVariant : Theme.border)))
    scale: root.press > 0.5
        ? Theme.m3ePressScale
        : (mouse.containsMouse && Theme.m3Expressive ? Theme.m3eHoverScale : 1)
    opacity: 1 - 0.06 * root.press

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

    M3StateLayer {
        active: Theme.m3Expressive
        area: mouse
        ink: root.primary ? Theme.onPrimary
            : (root.danger ? Theme.red : Theme.text)
    }

    Row {
        id: label
        anchors.centerIn: parent
        spacing: root.icon !== "" && root.text !== "" ? 6 : 0

        PixelGlyph {
            visible: root.icon !== ""
            glyph: root.icon
            fontFamily: Theme.iconFont
            pixelSize: 13
            pixelIconSize: 22
            pixelArt: !Theme.m3Expressive
            color: root.primary
                ? (Theme.m3Expressive ? Theme.onPrimary : Theme.bg)
                : (root.danger ? Theme.red : Theme.accent)
            anchors.verticalCenter: parent.verticalCenter

            Behavior on color { ColorAnimation { duration: Theme.motionFast } }
        }

        Text {
            visible: root.text !== ""
            text: root.text
            font.family: Theme.mono
            font.pixelSize: 11
            font.weight: root.primary ? Font.DemiBold : Font.Normal
            color: root.primary
                ? (Theme.m3Expressive ? Theme.onPrimary : Theme.bg)
                : (root.danger ? Theme.red : Theme.text)
            anchors.verticalCenter: parent.verticalCenter
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onPressedChanged: root.press = containsPress ? 1 : 0
        onClicked: {
            root.forceActiveFocus();
            root.playClickSound();
            root.clicked();
        }
    }

    Keys.onReturnPressed: {
        event.accepted = true;
        if (root.sound !== "none")
            SoundFX.enter();
        root.clicked();
    }
    Keys.onEnterPressed: {
        event.accepted = true;
        if (root.sound !== "none")
            SoundFX.enter();
        root.clicked();
    }
    Keys.onSpacePressed: {
        event.accepted = true;
        root.playClickSound();
        root.clicked();
    }

    FocusRing {
        focused: root.activeFocus
        baseRadius: root.radius
        ringColor: Theme.accent
        m3Expressive: Theme.m3Expressive
        ringInset: 0
    }

    ToolTip {
        visible: root.tooltip !== "" && (mouse.containsMouse || root.activeFocus)
        text: root.tooltip
        delay: 250
    }
}
