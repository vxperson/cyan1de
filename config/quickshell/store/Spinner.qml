import QtQuick
import "shared"

Item {
    id: root

    property int size: 18
    property color color: Theme.accent
    property bool running: true

    width: size
    height: size
    opacity: running ? 1 : 0
    visible: opacity > 0.01

    M3WavyRing {
        anchors.fill: parent
        visible: Theme.m3Expressive
        value: -1
        wavy: true
        thick: Math.max(2, Math.round(root.size * 0.18))
        color: root.color
        track: Theme.surfaceContainerHighest
        running: root.running && !Theme.reducedMotion
            && !Theme.performanceMode
    }

    Item {
        id: arc

        anchors.fill: parent
        visible: !Theme.m3Expressive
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
