import QtQuick
import "shared"

Item {
    id: root

    property string label: ""
    property string icon: ""
    property bool primary: true
    property bool danger: false
    property bool quiet: false
    property bool busy: false
    property string tooltip: ""
    signal clicked()

    implicitWidth: Math.max(96, content.implicitWidth + 26)
    implicitHeight: 38
    opacity: enabled ? 1 : 0.44
    activeFocusOnTab: true

    Keys.onPressed: function (event) {
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter
                || event.key === Qt.Key_Space) {
            if (root.enabled) {
                SoundFX.enter();
                root.clicked();
            }
            event.accepted = true;
        }
    }

    Rectangle {
        id: surface
        anchors.fill: parent
        radius: Theme.m3Expressive
            ? (hover.containsPress ? 12 : (hover.containsMouse ? height / 2 : 16))
            : Theme.controlRadius
        color: {
            if (!root.enabled)
                return Theme.withAlpha(Theme.surfaceAlt, 0.5);
            if (root.danger)
                return hover.containsMouse ? Theme.withAlpha(Theme.red, 0.22)
                    : Theme.withAlpha(Theme.red, 0.10);
            if (root.primary)
                return Theme.m3Expressive
                    ? (hover.containsMouse ? Theme.primaryContainer : Theme.primary)
                    : (hover.containsMouse ? Theme.accentAlt : Theme.accent);
            if (root.quiet)
                return hover.containsMouse ? Theme.hover : "transparent";
            return hover.containsMouse ? Theme.hover : Theme.withAlpha(Theme.surfaceAlt, 0.7);
        }
        border.width: root.primary && !Theme.m3Expressive ? 0 : 1
        border.color: root.danger
            ? Theme.withAlpha(Theme.red, 0.38)
            : (Theme.m3Expressive ? Theme.outlineVariant : Theme.border)
        scale: hover.containsPress
            ? Theme.m3ePressScale
            : (hover.containsMouse && Theme.m3Expressive ? Theme.m3eHoverScale : 1)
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
            area: hover
            ink: root.primary ? Theme.onPrimary
                : (root.danger ? Theme.red : Theme.text)
        }
    }

    Row {
        id: content

        anchors.centerIn: parent
        spacing: 7

        Spinner {
            width: 14
            height: 14
            size: 14
            running: root.busy
            color: root.primary
                ? (Theme.m3Expressive ? Theme.onPrimary : Theme.accentInk)
                : Theme.accent
            anchors.verticalCenter: parent.verticalCenter
        }

        PixelGlyph {
            visible: root.icon.length > 0 && !root.busy
            glyph: root.icon
            fontFamily: Theme.iconFont
            pixelSize: 13
            pixelIconSize: 22
            pixelArt: !Theme.m3Expressive
            color: root.primary
                ? (Theme.m3Expressive ? Theme.onPrimary : Theme.accentInk)
                : (root.danger ? Theme.red : Theme.text)
            anchors.verticalCenter: parent.verticalCenter
        }

        M3AnimatedText {
            text: root.label
            font.family: Theme.font
            font.pixelSize: 11
            font.weight: Font.DemiBold
            color: root.primary
                ? (Theme.m3Expressive ? Theme.onPrimary : Theme.accentInk)
                : (root.danger ? Theme.red : (root.quiet ? Theme.subtext : Theme.text))
            anchors.verticalCenter: parent.verticalCenter
            m3Expressive: Theme.m3Expressive
            reducedMotion: Theme.reducedMotion
            performanceMode: Theme.performanceMode
        }
    }

    FocusRing {
        focused: root.activeFocus
        baseRadius: Theme.m3Expressive ? 18 : Theme.controlRadius
        ringColor: Theme.accent
        m3Expressive: Theme.m3Expressive
        ringInset: -3
    }

    MouseArea {
        id: hover
        anchors.fill: parent
        enabled: root.enabled
        hoverEnabled: true
        cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: {
            SoundFX.button();
            root.clicked();
        }
    }
}
