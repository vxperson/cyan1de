import QtQuick

Item {
    id: root

    property int size: 18
    property color color: Theme.accent
    property bool running: true

    width: size
    height: size
    opacity: running ? 1 : 0
    visible: opacity > 0.01

    Item {
        id: arc

        anchors.fill: parent
        rotation: 0

        Rectangle {
            width: root.size * 0.20
            height: root.size * 0.20
            radius: width / 2
            color: root.color
            x: root.size * 0.5 - width / 2
            y: 0
        }

        Rectangle {
            width: root.size * 0.14
            height: root.size * 0.14
            radius: width / 2
            color: Theme.withAlpha(root.color, 0.45)
            x: root.size * 0.5 - width / 2
            y: root.size * 0.92 - height
        }

        RotationAnimation on rotation {
            running: root.running && !Theme.reducedMotion
            from: 0
            to: 360
            duration: 850
            loops: Animation.Infinite
        }
    }
}
