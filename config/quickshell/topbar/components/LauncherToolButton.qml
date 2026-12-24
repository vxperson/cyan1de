import QtQuick
import "shared"

Item {
    id: root

    property string icon: ""
    property bool silent: false
    signal clicked()

    width: 30
    height: 30
    activeFocusOnTab: true

    scale: 1 + (hover.containsMouse ? 0.05 : 0) - 0.07 * (hover.containsPress ? 1 : 0)
    Behavior on scale {
        NumberAnimation {
            duration: Theme.m3Expressive ? Theme.motionSpringFast : Theme.motionFast
            easing.type: Theme.m3Expressive ? Theme.springEasing : Easing.OutCubic
            easing.overshoot: Theme.m3Expressive ? 1.22 : 1.0
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: Theme.controlRadius
        color: hover.containsMouse ? Theme.hover : "transparent"
        border.width: hover.containsMouse || root.activeFocus ? 1 : 0
        border.color: root.activeFocus ? Theme.accent
            : (hover.containsMouse ? Theme.border : "transparent")
        Behavior on color { ColorAnimation { duration: Theme.motionFast } }
        Behavior on border.color { ColorAnimation { duration: Theme.motionFast } }
    }

    Text {
        anchors.centerIn: parent
        text: root.icon
        font.family: Theme.iconFont
        font.pixelSize: 15
        color: hover.containsMouse ? Theme.text : Theme.subtext
        Behavior on color { ColorAnimation { duration: Theme.motionFast } }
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
