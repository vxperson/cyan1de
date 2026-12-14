import QtQuick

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

    Rectangle {
        id: chip

        anchors.fill: parent
        implicitWidth: content.implicitWidth + 22
        radius: height / 2
        color: root.active
            ? (Theme.m3Expressive ? Theme.secondaryContainer
                : Theme.withAlpha(root.accent, 0.16))
            : (hover.containsMouse && root.enabled
                ? (Theme.m3Expressive ? Theme.surfaceContainerHighest : Theme.hover)
                : (Theme.m3Expressive ? Theme.surfaceContainerHigh : "transparent"))
        border.width: Theme.m3Expressive ? 0 : 1
        border.color: root.active
            ? Theme.withAlpha(root.accent, 0.62) : Theme.border
        scale: hover.containsPress ? 0.96 : (root.active ? 1.02 : 1)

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

        Row {
            id: content

            anchors.centerIn: parent
            spacing: 6

            Rectangle {
                width: 5
                height: 5
                radius: 2.5
                anchors.verticalCenter: parent.verticalCenter
                color: root.value === "all" ? Theme.accent : Theme.sourceColor(root.value)
                visible: root.value !== "all"
            }

            Text {
                text: root.label
                font.family: Theme.mono
                font.pixelSize: 10
                font.weight: root.active ? Font.DemiBold : Font.Normal
                color: root.active
                    ? (Theme.m3Expressive ? Theme.onSecondaryContainer : Theme.text)
                    : Theme.subtext
            }

            Text {
                visible: root.count >= 0
                text: root.count >= 1000
                    ? (root.count / 1000).toFixed(root.count >= 10000 ? 0 : 1) + "k"
                    : String(root.count)
                font.family: Theme.mono
                font.pixelSize: 8
                color: root.active
                    ? Theme.withAlpha(root.accent, 0.9) : Theme.dim
            }
        }
    }

    MouseArea {
        id: hover
        anchors.fill: parent
        enabled: root.enabled
        hoverEnabled: true
        cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: root.clicked()
    }
}
