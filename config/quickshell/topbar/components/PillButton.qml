import QtQuick
import "shared"

Rectangle {
    id: root

    property string icon: ""
    property string label: ""
    property color accent: Theme.accent
    property bool danger: false
    property bool selected: false
    property int fontSize: 12
    property int fontWeight: Font.Normal
    property real letterSpacing: 0.0
    property int horizontalPadding: 22
    property real press: 0
    property bool keyboardFocused: false

    activeFocusOnTab: true

    signal clicked()

    implicitWidth: row.implicitWidth + root.horizontalPadding
    implicitHeight: 30
    radius: Theme.m3Expressive
        ? (root.selected || root.press > 0.5 ? height / 2 : 14)
        : Theme.controlRadius
    color: mouse.containsMouse
        ? (danger ? "#2a181b"
            : (root.selected && Theme.m3Expressive
                ? Theme.primaryContainer : Theme.hover))
        : (danger ? "#1e1416"
            : (root.selected
                ? (Theme.m3Expressive
                    ? Theme.primaryContainer : Theme.active)
                : Theme.surfaceAlt))
    border.width: root.activeFocus || root.keyboardFocused ? 2 : 1
    border.color: root.activeFocus || root.keyboardFocused
        ? Theme.accentSoft
        : (root.selected
            ? (Theme.m3Expressive ? Theme.primary : Theme.accent)
            : (danger ? (Theme.m3Expressive ? Theme.border : "#4a2a2e") : Theme.border))
    scale: root.press > 0.5
        ? Theme.m3ePressScale
        : (mouse.containsMouse && Theme.m3Expressive ? Theme.m3eHoverScale : 1)
    opacity: (1 - 0.06 * root.press) * (root.enabled ? 1 : 0.42)

    Behavior on radius {
        enabled: Theme.m3Expressive && !Theme.motionOff
        NumberAnimation {
            duration: Theme.m3eMorphDuration
            easing.type: Theme.springEasing
            easing.overshoot: Theme.m3eMorphOvershoot
        }
    }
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
        ink: root.danger ? Theme.red
            : (root.selected && Theme.m3Expressive
                ? Theme.onPrimaryContainer : Theme.text)
    }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: root.icon !== "" && root.label !== "" ? 6 : 0

        PixelGlyph {
            visible: root.icon !== ""
            glyph: root.icon
            fontFamily: Theme.iconFont
            pixelSize: Theme.iconSize
            pixelIconSize: 20
            pixelArt: Theme.pixelIcons
            color: root.danger ? Theme.red : root.accent
            anchors.verticalCenter: parent.verticalCenter
        }

        M3AnimatedText {
            visible: root.label !== ""
            text: root.label
            font.family: Theme.mono
            font.pixelSize: root.fontSize
            font.weight: root.fontWeight
            font.letterSpacing: root.letterSpacing
            color: root.danger ? Theme.red : Theme.text
            anchors.verticalCenter: parent.verticalCenter
            m3Expressive: Theme.m3Expressive
            reducedMotion: Theme.reducedMotion
            performanceMode: Theme.performanceMode
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        enabled: root.enabled
        hoverEnabled: true
        cursorShape: root.enabled
            ? Qt.PointingHandCursor : Qt.ArrowCursor
        onPressedChanged: root.press = containsPress ? 1 : 0
        onClicked: {
            if (!root.enabled)
                return;
            SoundFX.button();
            root.clicked();
        }
    }

    function keyboardActivate() {
        if (root.enabled) {
            SoundFX.enter();
            root.clicked();
        }
    }

    Keys.onReturnPressed: {
        event.accepted = true;
        if (root.enabled) {
            SoundFX.enter();
            root.clicked();
        }
    }

    Keys.onSpacePressed: {
        event.accepted = true;
        if (root.enabled) {
            SoundFX.button();
            root.clicked();
        }
    }
}
