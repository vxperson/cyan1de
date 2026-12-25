import QtQuick
import "shared"

// Compact segmented control used for sort mode and small setting choices.
Item {
    id: root

    property string label: ""
    property var options: []
    property string value: ""
    property bool enabled: true

    signal selected(string value)

    implicitHeight: label.length > 0 ? 46 : 30

    Text {
        id: caption

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        visible: root.label.length > 0
        text: root.label
        font.family: Theme.mono
        font.pixelSize: 8
        font.letterSpacing: 0.7
        color: Theme.dim
    }

    Rectangle {
        id: track

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 30
        radius: Theme.m3Expressive ? 999 : 9
        color: Theme.m3Expressive ? Theme.surfaceContainerHighest
            : Theme.withAlpha(Theme.surfaceAlt, 0.72)
        border.width: 1
        border.color: Theme.m3Expressive ? Theme.outlineVariant : Theme.border
        opacity: root.enabled ? 1 : 0.5

        Row {
            id: row

            anchors.fill: parent
            anchors.margins: 3
            spacing: 3

            Repeater {
                model: root.options

                delegate: Rectangle {
                    required property var modelData
                    required property int index

                    readonly property bool active:
                        String(modelData.value) === String(root.value)
                    activeFocusOnTab: root.enabled

                    Keys.onPressed: function (event) {
                        if (event.key === Qt.Key_Left) {
                            root.focusSegment(index, -1);
                            event.accepted = true;
                        } else if (event.key === Qt.Key_Right) {
                            root.focusSegment(index, 1);
                            event.accepted = true;
                        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter
                                || event.key === Qt.Key_Space) {
                            if (root.enabled) {
                                SoundFX.radio();
                                root.selected(String(modelData.value));
                            }
                            event.accepted = true;
                        }
                    }

                    width: {
                        let total = 0;
                        const visible = root.options.length;
                        for (let i = 0; i < visible; i++)
                            total += 1;
                        return (row.width - (visible - 1) * row.spacing) / Math.max(1, visible);
                    }
                    height: row.height
                    radius: Theme.m3Expressive
                        ? (active ? height / 2 : (segmentMouse.containsPress ? 6 : 9))
                        : (active ? 7 : 7)
                    color: active
                        ? (Theme.m3Expressive ? Theme.primary
                            : Theme.withAlpha(Theme.accent, 0.17)) : "transparent"
                    border.width: Theme.m3Expressive ? 0 : 1
                    border.color: active
                        ? Theme.withAlpha(Theme.accent, 0.42) : "transparent"
                    scale: segmentMouse.containsPress
                        ? Theme.m3ePressScale
                        : (active && Theme.m3Expressive ? 1.03
                            : (segmentMouse.containsMouse && Theme.m3Expressive
                                ? 1.015 : 1))

                    Behavior on radius {
                        enabled: Theme.m3Expressive && !Theme.motionOff
                        NumberAnimation {
                            duration: Theme.m3eMorphDuration
                            easing.type: Theme.springEasing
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
                    Behavior on color { ColorAnimation { duration: Theme.motionFast } }
                    Behavior on border.color { ColorAnimation { duration: Theme.motionFast } }

                    M3StateLayer {
                        active: Theme.m3Expressive
                        area: segmentMouse
                        ink: active ? Theme.onPrimary : Theme.text
                    }

                    Row {
                        anchors.centerIn: parent
                        spacing: 0

                        Item {
                            visible: Theme.m3Expressive && active
                            width: visible ? 17 : 0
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
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                glyph: "✓"
                                fontFamily: Theme.iconFont
                                pixelSize: 9
                                pixelIconSize: 14
                                pixelArt: !Theme.m3Expressive
                                color: Theme.onPrimary
                                scale: active ? 1 : 0.3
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

                        M3AnimatedText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: modelData.label
                            elide: Text.ElideRight
                            font.family: Theme.mono
                            font.pixelSize: 9
                            font.weight: active ? Font.DemiBold : Font.Normal
                            color: active
                                ? (Theme.m3Expressive ? Theme.onPrimary
                                    : Theme.text) : Theme.subtext
                            m3Expressive: Theme.m3Expressive
                            reducedMotion: Theme.reducedMotion
                            performanceMode: Theme.performanceMode
                        }
                    }

                    FocusRing {
                        focused: parent.activeFocus
                        baseRadius: parent.radius
                        ringColor: Theme.accent
                        m3Expressive: Theme.m3Expressive
                        ringInset: -2
                    }

                    MouseArea {
                        id: segmentMouse
                        anchors.fill: parent
                        enabled: root.enabled
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            SoundFX.radio();
                            root.selected(String(modelData.value));
                        }
                    }
                }
            }
        }
    }
}
