import QtQuick

Item {
    id: root

    property string icon: ""
    property string label: ""
    property bool active: false
    property int badge: 0
    signal clicked()

    implicitHeight: 44
    scale: hover.containsPress ? 0.975 : (hover.containsMouse ? 1.01 : 1)

    Behavior on scale {
        NumberAnimation {
            duration: Theme.m3Expressive ? Theme.motionSpringFast : Theme.motionFast
            easing.type: Theme.m3Expressive ? Theme.springEasing : Easing.OutCubic
            easing.overshoot: Theme.m3Expressive ? 1.15 : 1.0
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: Theme.controlRadius
        color: root.active
            ? (Theme.m3Expressive ? Theme.secondaryContainer
                : Theme.withAlpha(Theme.accent, 0.12))
            : (hover.containsMouse && Theme.m3Expressive
                ? Theme.surfaceContainerHigh
                : (hover.containsMouse ? Theme.hover : "transparent"))
        border.width: Theme.m3Expressive && root.active ? 0 : (root.active ? 1 : 0)
        border.color: Theme.withAlpha(Theme.accent, 0.35)
        Behavior on color { ColorAnimation { duration: Theme.motionFast } }
    }

    Row {
        anchors.left: parent.left
        anchors.leftMargin: 12
        anchors.right: parent.right
        anchors.rightMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        spacing: 11

        Text {
            text: root.icon
            width: 20
            horizontalAlignment: Text.AlignHCenter
            font.family: Theme.font
            font.pixelSize: 16
            color: root.active
                ? (Theme.m3Expressive ? Theme.onSecondaryContainer : Theme.accent)
                : Theme.dim
            Behavior on color { ColorAnimation { duration: Theme.motionFast } }
        }

        Text {
            text: root.label
            font.family: Theme.font
            font.pixelSize: 12
            font.weight: root.active ? Font.DemiBold : Font.Normal
            color: root.active
                ? (Theme.m3Expressive ? Theme.onSecondaryContainer : Theme.text)
                : Theme.subtext
            Behavior on color { ColorAnimation { duration: Theme.motionFast } }
        }

        Item { width: 1; height: 1 }

        Rectangle {
            visible: root.badge > 0
            width: Math.max(18, badgeText.implicitWidth + 8)
            height: 18
            radius: 9
            color: root.active
                ? (Theme.m3Expressive ? Theme.primaryContainer
                    : Theme.withAlpha(Theme.accent, 0.18))
                : Theme.withAlpha(Theme.yellow, 0.11)
            anchors.verticalCenter: parent.verticalCenter

            Text {
                id: badgeText
                anchors.centerIn: parent
                text: root.badge > 99 ? "99+" : String(root.badge)
                font.family: Theme.mono
                font.pixelSize: 8
                color: root.active
                    ? (Theme.m3Expressive ? Theme.onPrimaryContainer : Theme.accent)
                    : Theme.yellow
            }
        }
    }

    MouseArea {
        id: hover
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
