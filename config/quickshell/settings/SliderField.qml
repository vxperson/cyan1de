import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import "shared"

// Labelled slider with a value readout. In M3 Expressive mode the active
// track is a wavy progress line that animates while dragging and settles when
// idle; default mode keeps the classic flat slider.
RowLayout {
    id: root

    property string label: ""
    property real from: 0
    property real to: 100
    property real stepSize: 1
    property real value: 0
    property string suffix: ""
    property int decimals: 0
    property string tooltip: ""

    signal moved(real value)

    property real lastSnapValue: value

    spacing: 10

    SettingLabel {
        Layout.preferredWidth: 132
        text: root.label
        tooltipText: root.tooltip
        elide: Text.ElideRight
        color: root.enabled ? Theme.subtext : Theme.withAlpha(Theme.dim, 0.45)
        opacity: root.enabled ? 1 : 0.55
    }

    Slider {
        id: slider

        Layout.fillWidth: true
        Layout.preferredHeight: 24
        activeFocusOnTab: root.enabled
        from: root.from
        to: root.to
        stepSize: root.stepSize
        snapMode: Slider.SnapAlways
        value: root.value
        enabled: root.enabled
        hoverEnabled: root.enabled
        opacity: root.enabled ? 1 : 0.62

        background: Item {
            x: slider.leftPadding
            y: slider.topPadding + slider.availableHeight / 2 - height / 2
            width: slider.availableWidth
            height: Theme.m3Expressive ? 16 : 4

            WavyProgress {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width
                height: Theme.m3Expressive ? 14 : 4
                value: slider.visualPosition
                active: root.enabled && (slider.pressed || slider.hovered)
                wave: Theme.m3Expressive && root.enabled
                reducedMotion: Theme.reducedMotion
                performanceMode: Theme.performanceMode
                settleDuration: Theme.motionBase
                trackThickness: Theme.m3Expressive ? 4 : 4
                amplitude: 2.8
                wavelength: 16
                activeColor: root.enabled
                    ? (Theme.m3Expressive ? Theme.primary : Theme.accent)
                    : Theme.withAlpha(Theme.outline, 0.45)
                trackColor: root.enabled
                    ? (Theme.m3Expressive
                        ? Theme.surfaceContainerHighest : Theme.surfaceAlt)
                    : Theme.withAlpha(Theme.outlineVariant, 0.28)
                showEdge: Theme.m3Expressive && root.enabled
                edgeColor: Theme.outlineVariant
                showEndStop: Theme.m3Expressive && root.enabled
            }
        }

        handle: Rectangle {
            x: slider.leftPadding + slider.visualPosition
                * (slider.availableWidth - width)
            y: slider.topPadding + (slider.availableHeight - height) / 2
            width: Theme.m3Expressive
                ? (slider.pressed ? 8 : 20) : 14
            height: Theme.m3Expressive
                ? (slider.pressed ? 28 : 20) : 14
            radius: Theme.m3Expressive
                ? Math.min(width, height) / 2 : width / 2
            color: !root.enabled
                ? Theme.withAlpha(Theme.outline, 0.5)
                : (slider.pressed
                    ? (Theme.m3Expressive ? Theme.primary : Theme.accentSoft)
                    : (Theme.m3Expressive ? Theme.primary : Theme.accent))
            border.width: Theme.m3Expressive && slider.pressed ? 0 : 2
            border.color: !root.enabled
                ? Theme.withAlpha(Theme.bg, 0.45)
                : (Theme.m3Expressive ? Theme.onPrimary : Theme.bg)
            scale: root.enabled && slider.pressed
                ? (Theme.m3Expressive ? 1.06 : 1.05) : 1
            opacity: root.enabled ? 1 : 0.8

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
                enabled: !Theme.motionOff
                SpringAnimation {
                    spring: Theme.m3eSpring
                    damping: Theme.m3eDamping
                    mass: Theme.m3eMass
                    epsilon: Theme.m3eEpsilon
                }
            }
            Behavior on color { ColorAnimation { duration: Theme.motionFast } }
        }

        function adjust(delta) {
            if (!root.enabled)
                return;
            const next = Math.max(root.from, Math.min(root.to,
                Number(slider.value) + delta));
            if (Math.abs(next - slider.value) < 0.000001)
                return;
            root.lastSnapValue = next;
            SoundFX.sliderSnap();
            slider.value = next;
            root.moved(next);
        }

        function keyboardKey(event) {
            const fine = event.modifiers & Qt.ShiftModifier
                ? Math.max(0.0001, root.stepSize / 10) : root.stepSize;
            if (event.key === Qt.Key_Left || event.key === Qt.Key_Down) {
                adjust(-fine);
                return true;
            }
            if (event.key === Qt.Key_Right || event.key === Qt.Key_Up) {
                adjust(fine);
                return true;
            }
            if (event.key === Qt.Key_PageDown) {
                adjust(-root.stepSize * 10);
                return true;
            }
            if (event.key === Qt.Key_PageUp) {
                adjust(root.stepSize * 10);
                return true;
            }
            if (event.key === Qt.Key_Home) {
                adjust(root.from - slider.value);
                return true;
            }
            if (event.key === Qt.Key_End) {
                adjust(root.to - slider.value);
                return true;
            }
            return false;
        }

        Keys.onPressed: function (event) {
            if (keyboardKey(event))
                event.accepted = true;
        }

        onValueChanged: {
            if (root.enabled && slider.pressed
                    && Math.abs(slider.value - root.lastSnapValue) > 0.000001) {
                root.lastSnapValue = slider.value;
                SoundFX.sliderSnap();
            }
        }
        onMoved: if (root.enabled) root.moved(value)
        onPressedChanged: {
            if (root.enabled && pressed)
                root.lastSnapValue = slider.value;
        }

        FocusRing {
            anchors.fill: parent
            anchors.margins: 0
            focused: slider.activeFocus
            baseRadius: 10
            ringColor: Theme.accent
            m3Expressive: Theme.m3Expressive
            ringInset: 0
            pill: false
        }
    }

    Text {
        Layout.preferredWidth: 56
        text: Number(root.value).toFixed(root.decimals) + root.suffix
        font.family: Theme.mono
        font.pixelSize: 11
        color: root.enabled ? Theme.text : Theme.dim
        opacity: root.enabled ? 1 : 0.5
        horizontalAlignment: Text.AlignRight
    }

    onValueChanged: {
        root.lastSnapValue = root.value;
        if (Math.abs(slider.value - root.value) > 0.0001)
            slider.value = root.value;
    }
}
