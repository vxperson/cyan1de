import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import "shared"

ColumnLayout {
    id: root

    property string icon: ""
    property string label: ""
    property real value: 0
    property bool muted: false
    property bool showMute: true
    property real stepSize: 0.05
    property color accent: Theme.accent
    property real lastSnapValue: value

    signal moved(real value)
    signal committed(real value)
    signal muteToggled()

    function toggleMute() {
        SoundFX.toggle(!root.muted);
        root.muteToggled();
    }

    spacing: 6

    RowLayout {
        Layout.fillWidth: true
        spacing: 8

        PixelGlyph {
            glyph: root.icon
            fontFamily: Theme.iconFont
            pixelSize: Theme.iconSize + 1
            pixelIconSize: 22
            pixelArt: !Theme.m3Expressive
            color: root.muted ? Theme.dim : Theme.text

            Behavior on color { ColorAnimation { duration: Theme.motionFast } }
        }

        Text {
            text: root.label
            font.family: Theme.mono
            font.pixelSize: 12
            color: Theme.subtext
        }

        Item { Layout.fillWidth: true }

        Text {
            text: root.muted ? "muted" : Math.round(root.value * 100) + "%"
            font.family: Theme.mono
            font.pixelSize: 12
            color: root.muted ? Theme.red : Theme.text

            Behavior on color { ColorAnimation { duration: Theme.motionFast } }
        }

        Item {
            implicitWidth: Theme.m3Expressive ? 28 : 24
            implicitHeight: Theme.m3Expressive ? 28 : 24
            visible: root.showMute
            property bool keyboardFocused: false
            activeFocusOnTab: root.showMute
            scale: Theme.m3Expressive && muteMouse.containsPress ? 0.86
                : (Theme.m3Expressive && muteMouse.containsMouse ? 1.06 : 1)

            Behavior on scale {
                enabled: Theme.m3Expressive && !Theme.motionOff
                NumberAnimation {
                    duration: Theme.motionSpringFast
                    easing.type: Easing.OutBack
                    easing.overshoot: 1.3
                }
            }

            Rectangle {
                anchors.fill: parent
                radius: Theme.m3Expressive
                    ? (muteMouse.containsPress ? 9 : height / 2) : 6
                color: Theme.m3Expressive
                    ? (muteMouse.containsMouse || parent.activeFocus
                        || parent.keyboardFocused
                            ? Theme.surfaceContainerHighest
                            : Theme.surfaceContainerHigh)
                    : (muteMouse.containsMouse || parent.activeFocus
                        || parent.keyboardFocused ? Theme.hover : "transparent")
                border.width: Theme.m3Expressive
                    ? (parent.activeFocus || parent.keyboardFocused ? 2 : 0)
                    : (parent.activeFocus || parent.keyboardFocused ? 1 : 0)
                border.color: Theme.m3Expressive
                    ? Theme.primary : Theme.accentSoft
                Behavior on color { ColorAnimation { duration: Theme.motionFast } }
                Behavior on radius {
                    enabled: Theme.m3Expressive && !Theme.motionOff
                    NumberAnimation {
                        duration: Theme.m3eMorphDuration
                        easing.type: Theme.springEasing
                        easing.overshoot: Theme.m3eMorphOvershoot
                    }
                }

                M3StateLayer {
                    active: Theme.m3Expressive
                    area: muteMouse
                    ink: Theme.text
                }
            }

            PixelGlyph {
                anchors.centerIn: parent
                glyph: root.muted ? "󰖁" : "󰕾"
                fontFamily: Theme.iconFont
                pixelSize: Theme.iconSize
                pixelIconSize: 22
                pixelArt: !Theme.m3Expressive
                color: root.muted ? Theme.red : Theme.subtext

                Behavior on color { ColorAnimation { duration: Theme.motionFast } }
            }

            MouseArea {
                id: muteMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.toggleMute()
            }

            function keyboardActivate() { root.toggleMute(); }

            Keys.onReturnPressed: {
                event.accepted = true;
                root.toggleMute();
            }

            Keys.onSpacePressed: {
                event.accepted = true;
                root.toggleMute();
            }
        }
    }

    Slider {
        id: slider
        Layout.fillWidth: true
        Layout.preferredHeight: 24
        property bool keyboardFocused: false
        activeFocusOnTab: true

        from: 0
        to: 1
        stepSize: root.stepSize
        snapMode: Slider.SnapAlways
        value: root.value

        onValueChanged: {
            if (slider.pressed
                    && Math.abs(slider.value - root.lastSnapValue) > 0.000001) {
                root.lastSnapValue = slider.value;
                SoundFX.sliderSnap();
            }
        }
        onMoved: root.moved(value)
        onPressedChanged: {
            if (pressed) {
                root.lastSnapValue = slider.value;
            } else {
                root.committed(value);
            }
        }

        function adjust(delta) {
            const next = Math.max(0, Math.min(1, Number(slider.value) + delta));
            if (Math.abs(next - slider.value) < 0.00001)
                return;
            root.lastSnapValue = next;
            SoundFX.sliderSnap();
            slider.value = next;
            root.moved(next);
            root.committed(next);
        }

        function keyboardKey(event) {
            const fine = event.modifiers & Qt.ShiftModifier
                ? Math.max(0.001, root.stepSize / 5) : root.stepSize;
            if (event.key === Qt.Key_Left || event.key === Qt.Key_Down) {
                adjust(-fine);
                return true;
            }
            if (event.key === Qt.Key_Right || event.key === Qt.Key_Up) {
                adjust(fine);
                return true;
            }
            if (event.key === Qt.Key_Home) {
                adjust(-slider.value);
                return true;
            }
            if (event.key === Qt.Key_End) {
                adjust(1 - slider.value);
                return true;
            }
            return false;
        }

        Keys.onPressed: function (event) {
            if (keyboardKey(event))
                event.accepted = true;
        }

        hoverEnabled: true

        background: Item {
            x: slider.leftPadding
            y: slider.topPadding + slider.availableHeight / 2 - height / 2
            width: slider.availableWidth
            height: Theme.m3Expressive ? 16 : 5

            WavyProgress {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width
                height: Theme.m3Expressive ? 14 : 5
                value: slider.visualPosition
                active: slider.pressed || slider.hovered
                wave: Theme.m3Expressive
                reducedMotion: Theme.reducedMotion
                performanceMode: Theme.performanceMode
                settleDuration: Theme.motionBase
                trackThickness: Theme.m3Expressive ? 4 : 5
                amplitude: 2.8
                wavelength: 16
                activeColor: root.muted
                    ? Theme.dim : (Theme.m3Expressive ? Theme.primary : root.accent)
                trackColor: Theme.m3Expressive
                    ? Theme.surfaceContainerHighest : Theme.surfaceAlt
                showEdge: Theme.m3Expressive
                edgeColor: Theme.outlineVariant
                showEndStop: Theme.m3Expressive
            }
        }

        handle: Rectangle {
            x: slider.leftPadding + slider.visualPosition
                * (slider.availableWidth - width)
            y: slider.topPadding + slider.availableHeight / 2 - height / 2
            width: Theme.m3Expressive
                ? (slider.pressed ? 8 : 20) : 14
            height: Theme.m3Expressive
                ? (slider.pressed ? 28 : 20) : 14
            radius: Theme.m3Expressive
                ? Math.min(width, height) / 2 : width / 2
            color: root.muted ? Theme.subtext
                : (Theme.m3Expressive ? Theme.primary : Theme.accentSoft)
            border.width: Theme.m3Expressive && slider.pressed ? 0 : 2
            border.color: slider.activeFocus || slider.keyboardFocused
                ? (Theme.m3Expressive ? Theme.onPrimary : Theme.accentSoft)
                : (Theme.m3Expressive ? Theme.onPrimary : Theme.surface)
            scale: slider.pressed
                ? (Theme.m3Expressive ? 1.06 : 1.15) : 1

            Behavior on color { ColorAnimation { duration: Theme.motionFast } }
            Behavior on width {
                enabled: Theme.m3Expressive && !Theme.motionOff
                NumberAnimation {
                    duration: Theme.m3eMorphDuration
                    easing.type: Theme.springEasing
                    easing.overshoot: Theme.m3eOvershootBounce
                }
            }
            Behavior on height {
                enabled: Theme.m3Expressive && !Theme.motionOff
                NumberAnimation {
                    duration: Theme.m3eMorphDuration
                    easing.type: Theme.springEasing
                    easing.overshoot: Theme.m3eOvershootBounce
                }
            }
            Behavior on scale {
                NumberAnimation {
                    duration: Theme.m3Expressive
                        ? Theme.motionSpringFast : Theme.motionFast
                    easing.type: Theme.m3Expressive
                        ? Theme.springEasing : Easing.OutCubic
                }
            }
        }

        function keyboardActivate() { root.committed(slider.value); }

        FocusRing {
            anchors.fill: parent
            anchors.margins: -2
            focused: slider.activeFocus || slider.keyboardFocused
            baseRadius: 10
            ringColor: Theme.accent
            m3Expressive: Theme.m3Expressive
            ringInset: 0
            pill: false
        }
    }

    onValueChanged: {
        root.lastSnapValue = root.value;
        if (!slider.pressed && Math.abs(slider.value - root.value) > 0.0001)
            slider.value = root.value;
    }
}
