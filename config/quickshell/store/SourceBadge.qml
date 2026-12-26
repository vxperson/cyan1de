import QtQuick

Item {
    id: root

    property string source: "extra"
    property bool compact: false
    property bool showDot: true

    implicitWidth: badge.implicitWidth
    implicitHeight: badge.implicitHeight

    Rectangle {
        id: badge

        implicitWidth: row.implicitWidth + (root.compact ? 12 : 16)
        implicitHeight: root.compact ? 18 : 21
        radius: height / 2
        color: Theme.sourceSoft(root.source, 0.14)
        border.width: Theme.m3Expressive ? 0 : 1
        border.color: Theme.sourceSoft(root.source, 0.36)
        Behavior on border.color { ColorAnimation { duration: Theme.motionFast } }
        Behavior on color { ColorAnimation { duration: Theme.motionFast } }

        Row {
            id: row

            anchors.centerIn: parent
            spacing: 5

            Rectangle {
                width: root.compact ? 4 : 5
                height: width
                radius: width / 2
                color: Theme.sourceColor(root.source)
                anchors.verticalCenter: parent.verticalCenter
                visible: root.showDot
            }

            Text {
                text: Theme.sourceLabel(root.source)
                font.family: Theme.mono
                font.pixelSize: root.compact ? 8 : 9
                font.weight: Font.DemiBold
                font.letterSpacing: 0.4
                color: Theme.sourceColor(root.source)
            }
        }
    }
}
