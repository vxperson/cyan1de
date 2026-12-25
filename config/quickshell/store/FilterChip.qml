import QtQuick
import "shared"

Item {
    id: root

    property string label: ""
    property string value: ""
    property bool active: false
    property bool enabled: true
    property int count: -1
    property color accent: value === "all" ? Theme.accent : Theme.sourceColor(value)
    signal clicked()

    implicitWidth: chip.implicitWidth
    implicitHeight: 28
    opacity: enabled ? 1 : 0.42
    activeFocusOnTab: enabled

    function focusSibling(delta) {
        const p = root.parent;
        if (!p)
            return;
        const list = [];
        for (let i = 0; i < p.children.length; i++) {
            const c = p.children[i];
            if (c && c.activeFocusOnTab && c.visible !== false
                    && c.enabled !== false)
                list.push(c);
        }
        const idx = list.indexOf(root);
        if (idx < 0 || list.length === 0)
            return;
        const next = list[(idx + delta + list.length) % list.length];
        if (next && next.forceActiveFocus)
            next.forceActiveFocus(Qt.TabFocusReason);
    }

    Keys.onPressed: function (event) {
        if (event.key === Qt.Key_Left) {
            focusSibling(-1);
            event.accepted = true;
        } else if (event.key === Qt.Key_Right) {
            focusSibling(1);
            event.accepted = true;
        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter
                || event.key === Qt.Key_Space) {
            if (root.enabled) {
                SoundFX.radio();
                root.clicked();
            }
            event.accepted = true;
        }
    }

    Rectangle {
        id: chip

        anchors.fill: parent
        implicitWidth: content.implicitWidth + 22
        radius: Theme.m3Expressive
            ? (root.active
                ? (hover.containsPress ? 8 : Math.min(11, height / 2))
                : (hover.containsPress ? 10 : height / 2))
            : height / 2
        color: root.active
            ? (Theme.m3Expressive ? Theme.secondaryContainer
                : Theme.withAlpha(root.accent, 0.16))
            : (hover.containsMouse && root.enabled
                ? (Theme.m3Expressive ? Theme.surfaceContainerHighest : Theme.hover)
                : (Theme.m3Expressive ? Theme.surfaceContainerHigh : "transparent"))
        border.width: Theme.m3Expressive ? 0 : 1
        border.color: root.active
            ? Theme.withAlpha(root.accent, 0.62) : Theme.border
        scale: hover.containsPress
            ? Theme.m3ePressScale
            : (root.active
                ? (Theme.m3Expressive ? 1.045 : 1.02)
                : (hover.containsMouse && Theme.m3Expressive
                    ? Theme.m3eHoverScale : 1))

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
            area: hover
            ink: root.active ? Theme.onSecondaryContainer : Theme.text
        }

        Row {
            id: content

            anchors.centerIn: parent
            spacing: 6

            Item {
                visible: root.active && Theme.m3Expressive
                width: visible ? 13 : 0
                height: 13
                anchors.verticalCenter: parent.verticalCenter

                Behavior on width {
                    enabled: Theme.m3Expressive && !Theme.motionOff
                    NumberAnimation {
                        duration: Theme.m3eMorphDuration
                        easing.type: Theme.springEasing
                        easing.overshoot: Theme.m3eOvershootBounce
                    }
                }

                PixelGlyph {
                    anchors.centerIn: parent
                    glyph: "✓"
                    fontFamily: Theme.iconFont
                    pixelSize: 10
                    pixelIconSize: 14
                    pixelArt: !Theme.m3Expressive
                    color: Theme.onSecondaryContainer
                    scale: root.active ? 1 : 0.3
                    Behavior on scale {
                        enabled: !Theme.motionOff
                        NumberAnimation {
                            duration: Theme.m3eMorphDuration
                            easing.type: Theme.springEasing
                            easing.overshoot: Theme.m3eOvershootBounce
                        }
                    }
                }
            }

            Rectangle {
                width: 5
                height: 5
                radius: 2.5
                anchors.verticalCenter: parent.verticalCenter
                color: root.value === "all" ? Theme.accent : Theme.sourceColor(root.value)
                visible: root.value !== "all"
                    && !(root.active && Theme.m3Expressive)
            }

            M3AnimatedText {
                text: root.label
                font.family: Theme.mono
                font.pixelSize: 10
                font.weight: root.active
                    ? (Theme.m3Expressive ? Font.Bold : Font.DemiBold) : Font.Normal
                color: root.active
                    ? (Theme.m3Expressive ? Theme.onSecondaryContainer : Theme.text)
                    : Theme.subtext
                m3Expressive: Theme.m3Expressive
                reducedMotion: Theme.reducedMotion
                performanceMode: Theme.performanceMode
            }

            M3AnimatedText {
                visible: root.count >= 0
                text: root.count >= 1000
                    ? (root.count / 1000).toFixed(root.count >= 10000 ? 0 : 1) + "k"
                    : String(root.count)
                font.family: Theme.mono
                font.pixelSize: 8
                color: root.active
                    ? Theme.withAlpha(root.accent, 0.9) : Theme.dim
                m3Expressive: Theme.m3Expressive
                reducedMotion: Theme.reducedMotion
                performanceMode: Theme.performanceMode
            }
        }
    }

    FocusRing {
        focused: root.activeFocus
        baseRadius: chip.radius
        ringColor: root.accent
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
            SoundFX.radio();
            root.clicked();
        }
    }
}
