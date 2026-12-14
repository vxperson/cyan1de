import QtQuick

Item {
    id: root

    property real radius: Theme.cardRadius

    Rectangle {
        anchors.fill: parent
        anchors.margins: -1
        anchors.topMargin: 5
        radius: root.radius + 1
        color: Qt.rgba(0, 0, 0, 0.14)
    }

    Rectangle {
        anchors.fill: parent
        radius: root.radius
        color: Theme.innerFill
        border.width: 1
        border.color: Theme.border
    }

    Row {
        anchors.fill: parent
        anchors.margins: 14
        spacing: 12

        Shimmer {
            width: 56
            height: 56
            radius: 13
        }

        Column {
            width: parent.width - 68
            spacing: 9

            Shimmer { width: parent.width * 0.58; height: 13; radius: 5 }
            Shimmer { width: parent.width; height: 9; radius: 4 }
            Shimmer { width: parent.width * 0.82; height: 9; radius: 4 }
            Row {
                spacing: 8
                Shimmer { width: 48; height: 16; radius: 8 }
                Shimmer { width: 64; height: 16; radius: 8 }
            }
        }
    }
}
