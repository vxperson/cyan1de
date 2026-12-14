import QtQuick

// A cheap, clipped highlight used by skeletons and loading thumbnails. The
// animation is disabled under reduced motion, leaving a calm static surface.
Item {
    id: root

    property bool active: true
    property color baseColor: Theme.innerFill
    property color highlightColor: Theme.withAlpha(Theme.text, 0.08)
    property real radius: Theme.controlRadius

    clip: true
    opacity: active ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: Theme.motionFast } }

    Rectangle {
        anchors.fill: parent
        radius: root.radius
        color: root.baseColor
    }

    Rectangle {
        id: sweep

        width: Math.max(54, root.width * 0.45)
        height: root.height * 2.2
        y: -root.height * 0.6
        rotation: 18
        visible: !Theme.reducedMotion
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: "transparent" }
            GradientStop { position: 0.5; color: root.highlightColor }
            GradientStop { position: 1.0; color: "transparent" }
        }
        opacity: root.active ? 0.9 : 0

        SequentialAnimation on x {
            running: root.active && root.visible && !Theme.reducedMotion
            loops: Animation.Infinite
            PauseAnimation { duration: 700 }
            NumberAnimation {
                from: -sweep.width
                to: root.width + sweep.width
                duration: 1100
                easing.type: Easing.InOutQuad
            }
        }
    }
}
