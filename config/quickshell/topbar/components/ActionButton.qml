import QtQuick

Rectangle {
    id: root

    property string icon: ""
    property string label: ""
    property color accent: Theme.text
    property bool danger: false
    property real press: 0
    property bool keyboardFocused: false
    property bool entranceEnabled: false
    property int entranceIndex: 0
    property real entrance: 1

    activeFocusOnTab: true

    signal clicked()

    implicitHeight: 64
    radius: Theme.controlRadius
    color: mouse.containsMouse
        ? (danger ? "#2a181b" : Theme.hover)
        : Theme.surfaceAlt
    border.width: root.activeFocus || root.keyboardFocused ? 2 : 1
    border.color: root.activeFocus || root.keyboardFocused
        ? Theme.accentSoft
        : (danger ? "#4a2a2e" : Theme.border)
    scale: (1 - (Theme.m3Expressive ? 0.055 : 0.03) * root.press)
        * (0.94 + 0.06 * root.entrance)
    opacity: root.entrance
    transform: Translate {
        y: (1 - root.entrance) * (Theme.m3Expressive ? 12 : 7)
    }

    Behavior on color { ColorAnimation { duration: Theme.motionFast } }
    Behavior on border.color { ColorAnimation { duration: Theme.motionFast } }
    Behavior on scale {
        NumberAnimation {
            duration: Theme.m3Expressive ? Theme.motionSpringFast : Theme.motionFast
            easing.type: Theme.m3Expressive ? Theme.springEasing : Easing.OutCubic
            easing.overshoot: Theme.m3Expressive ? 1.15 : 1.0
        }
    }

    SequentialAnimation {
        id: entranceIntro
        PauseAnimation {
            duration: root.entranceEnabled && !Theme.reducedMotion
                ? root.entranceIndex * (Theme.m3Expressive ? 45 : Theme.motionStagger)
                : 0
        }
        NumberAnimation {
            target: root
            property: "entrance"
            from: 0
            to: 1
            duration: Theme.m3Expressive
                ? Theme.motionSpringBase : Theme.motionBase
            easing.type: Theme.m3Expressive
                ? Theme.springEasing : Easing.OutCubic
            easing.overshoot: Theme.m3Expressive ? 1.18 : 1.0
        }
    }

    function playEntrance() {
        if (!root.entranceEnabled)
            return;
        root.entrance = 0;
        entranceIntro.restart();
    }

    onVisibleChanged: if (visible) root.playEntrance()
    Component.onCompleted: if (visible) root.playEntrance()

    Column {
        anchors.centerIn: parent
        spacing: 5

        Text {
            id: iconText
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.icon
            font.family: Theme.iconFont
            font.pixelSize: 19
            color: root.danger ? Theme.red : root.accent

            Behavior on color { ColorAnimation { duration: Theme.motionFast } }
        }

        Text {
            id: labelText
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.label
            font.family: Theme.mono
            font.pixelSize: 10
            color: root.danger ? Theme.red : Theme.text

            Behavior on color { ColorAnimation { duration: Theme.motionFast } }
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onPressedChanged: root.press = containsPress ? 1 : 0
        onClicked: root.clicked()
    }

    function keyboardActivate() { root.clicked(); }

    Keys.onReturnPressed: {
        event.accepted = true;
        root.clicked();
    }

    Keys.onSpacePressed: {
        event.accepted = true;
        root.clicked();
    }
}
