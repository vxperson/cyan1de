import QtQuick
import "shared"

Item {
    id: root

    property string icon: ""
    property bool silent: false
    property bool spin: false
    signal clicked()

    width: 30
    height: 30
    activeFocusOnTab: true

    scale: Theme.m3Expressive
        ? (hover.containsPress ? 0.86
            : (hover.containsMouse ? 1.06 : 1))
        : 1 + (hover.containsMouse ? 0.05 : 0)
            - 0.07 * (hover.containsPress ? 1 : 0)
    Behavior on scale {
        NumberAnimation {
            duration: Theme.m3Expressive ? Theme.motionSpringFast : Theme.motionFast
            easing.type: Theme.m3Expressive ? Theme.springEasing : Easing.OutCubic
            easing.overshoot: Theme.m3Expressive ? 1.32 : 1.0
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: Theme.m3Expressive
            ? (hover.containsPress ? 11 : height / 2)
            : Theme.controlRadius
        color: Theme.m3Expressive
            ? (hover.containsMouse
                ? Theme.surfaceContainerHighest : "transparent")
            : (hover.containsMouse ? Theme.hover : "transparent")
        border.width: hover.containsMouse || root.activeFocus ? 1 : 0
        border.color: root.activeFocus ? Theme.accent
            : (hover.containsMouse ? Theme.border : "transparent")
        Behavior on color { ColorAnimation { duration: Theme.motionFast } }
        Behavior on radius {
            enabled: Theme.m3Expressive && !Theme.motionOff
            NumberAnimation {
                duration: Theme.m3eMorphDuration
                easing.type: Theme.springEasing
                easing.overshoot: Theme.m3eMorphOvershoot
            }
        }
        Behavior on border.color { ColorAnimation { duration: Theme.motionFast } }

        M3StateLayer {
            active: Theme.m3Expressive
            area: hover
            ink: Theme.text
        }
    }

    PixelGlyph {
        anchors.centerIn: parent
        glyph: root.icon
        fontFamily: Theme.iconFont
        pixelSize: 15
        pixelIconSize: 22
        pixelArt: !Theme.m3Expressive
        color: hover.containsMouse ? Theme.text : Theme.subtext
        rotation: Theme.m3Expressive && root.spin && hover.containsMouse ? 90 : 0
        Behavior on color { ColorAnimation { duration: Theme.motionFast } }
        Behavior on rotation {
            enabled: !Theme.motionOff
            NumberAnimation {
                duration: Theme.motionSpringFast
                easing.type: Easing.OutBack
                easing.overshoot: 1.3
            }
        }
    }

    MouseArea {
        id: hover
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            if (!root.silent)
                SoundFX.button();
            root.clicked();
        }
    }

    Keys.onReturnPressed: {
        event.accepted = true;
        if (!root.silent)
            SoundFX.enter();
        root.clicked();
    }
    Keys.onEnterPressed: {
        event.accepted = true;
        if (!root.silent)
            SoundFX.enter();
        root.clicked();
    }
    Keys.onSpacePressed: {
        event.accepted = true;
        if (!root.silent)
            SoundFX.button();
        root.clicked();
    }
}
