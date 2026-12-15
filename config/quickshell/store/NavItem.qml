import QtQuick
import "shared"

Item {
    id: root

    property string icon: ""
    property string label: ""
    property bool active: false
    property int badge: 0
    signal clicked()

    implicitHeight: 44
    scale: hover.containsPress
        ? Theme.m3ePressScale
        : (hover.containsMouse && Theme.m3Expressive ? Theme.m3eHoverScale : 1)

    Behavior on scale {
        enabled: !Theme.motionOff
        SpringAnimation {
            spring: Theme.m3eSpring
            damping: Theme.m3eDamping
            mass: Theme.m3eMass
            epsilon: Theme.m3eEpsilon
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: Theme.m3Expressive ? (root.active ? height / 2 : 14) : Theme.controlRadius
        color: root.active
            ? (Theme.m3Expressive ? Theme.secondaryContainer
                : Theme.withAlpha(Theme.accent, 0.12))
            : (hover.containsMouse && Theme.m3Expressive
                ? Theme.surfaceContainerHigh
                : (hover.containsMouse ? Theme.hover : "transparent"))
        border.width: Theme.m3Expressive && root.active ? 0 : (root.active ? 1 : 0)
        border.color: Theme.withAlpha(Theme.accent, 0.35)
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

        M3AnimatedText {
            text: root.label
            font.family: Theme.font
            font.pixelSize: 12
            font.weight: root.active ? Font.DemiBold : Font.Normal
            color: root.active
                ? (Theme.m3Expressive ? Theme.onSecondaryContainer : Theme.text)
                : Theme.subtext
            m3Expressive: Theme.m3Expressive
            reducedMotion: Theme.reducedMotion
            performanceMode: Theme.performanceMode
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
