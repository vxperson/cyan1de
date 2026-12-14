import QtQuick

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
    scale: 1 - 0.05 * (toggleArea.containsPress ? 1 : 0)

    Behavior on color { ColorAnimation { duration: Theme.motionFast } }
    Behavior on border.color { ColorAnimation { duration: Theme.motionFast } }
    Behavior on scale {
        NumberAnimation {
            duration: Theme.m3Expressive
                ? Theme.motionSpringFast : Theme.motionFast
            easing.type: Theme.m3Expressive
                ? Theme.springEasing : Easing.OutCubic
        }
    }

    Rectangle {
        width: 18
        height: 18
        radius: 9
        y: (root.height - height) / 2
        x: root.checked ? root.width - width - 2 : 2
        color: root.checked
            ? (Theme.m3Expressive ? Theme.onPrimary : Theme.bg)
            : (Theme.m3Expressive ? Theme.onSurfaceVariant : Theme.subtext)

        Behavior on x {
            NumberAnimation {
                duration: Theme.m3Expressive
                    ? Theme.motionSpringFast : Theme.motionFast
                easing.type: Theme.m3Expressive
                    ? Theme.springEasing : Easing.OutCubic
                easing.overshoot: Theme.m3Expressive ? 1.2 : 1.0
            }
        }
        Behavior on color { ColorAnimation { duration: Theme.motionFast } }

        Text {
            anchors.centerIn: parent
            text: "✓"
            font.family: Theme.iconFont
            font.pixelSize: 10
            color: Theme.m3Expressive ? Theme.primary : Theme.accent
            opacity: root.checked ? 1 : 0
            scale: root.checked ? 1 : 0.45

            Behavior on opacity { NumberAnimation { duration: Theme.motionFast } }
            Behavior on scale {
                NumberAnimation {
                    duration: Theme.m3Expressive ? Theme.motionSpringFast : Theme.motionFast
                    easing.type: Theme.m3Expressive ? Theme.springEasing : Easing.OutCubic
                    easing.overshoot: Theme.m3Expressive ? 1.35 : 1.0
                }
            }
        }
    }

    function trigger() {
        const next = !root.checked;
        if (root.autoToggle)
            root.checked = next;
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
}
