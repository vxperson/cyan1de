import QtQuick
import "shared"

// Compact status cluster that sits immediately before Bluetooth. Every active
// status gets its own small symbol; a trailing rule separates this cluster
// from the regular action buttons.
Flow {
    id: root

    property bool vertical: false
    property bool showSeparator: false

    flow: root.vertical ? Flow.TopToBottom : Flow.LeftToRight
    spacing: 2

    RecordingIndicator {
        visible: RecordingState.active
        vertical: root.vertical
        replayMode: false
    }

    // Keep the two time chips distinct when both capture states are active.
    Item {
        visible: RecordingState.active && ReplayState.active
        width: root.vertical ? 26 : 1
        height: root.vertical ? 1 : 26

        Rectangle {
            anchors.centerIn: parent
            width: root.vertical ? 16 : 1
            height: root.vertical ? 1 : 16
            color: Theme.barBorder
        }
    }

    RecordingIndicator {
        visible: ReplayState.active
        vertical: root.vertical
        replayMode: true
    }

    Item {
        id: idleChip
        visible: IdleState.active
        width: 26
        height: 26
        opacity: visible ? 1 : 0
        scale: visible ? 1 : (Theme.m3Expressive ? 0.86 : 0.92)

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.motionFast
                easing.type: Easing.OutCubic
            }
        }
        Behavior on scale {
            NumberAnimation {
                duration: Theme.m3Expressive ? Theme.m3eSpringFast : Theme.motionFast
                easing.type: Theme.m3Expressive ? Theme.springEasing : Easing.OutCubic
                easing.overshoot: Theme.m3eOvershootBounce
            }
        }

        Rectangle {
            anchors.fill: parent
            radius: Theme.controlRadiusFor(width, height)
            color: Theme.barActive
            border.width: 1
            border.color: Theme.barBorder
        }

        PixelGlyph {
            anchors.centerIn: parent
            glyph: "󰅶"
            fontFamily: Theme.iconFont
            pixelSize: 13

            pixelIconSize: 17

            pixelArt: !Theme.m3Expressive
            color: Theme.barInk
        }
    }

    Item {
        id: controllerChip
        visible: ControllerState.connected
        width: 26
        height: 26
        opacity: visible ? 1 : 0
        scale: visible ? 1 : (Theme.m3Expressive ? 0.86 : 0.92)

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.motionFast
                easing.type: Easing.OutCubic
            }
        }
        Behavior on scale {
            NumberAnimation {
                duration: Theme.m3Expressive ? Theme.m3eSpringFast : Theme.motionFast
                easing.type: Theme.m3Expressive ? Theme.springEasing : Easing.OutCubic
                easing.overshoot: Theme.m3eOvershootBounce
            }
        }

        Rectangle {
            anchors.fill: parent
            radius: Theme.controlRadiusFor(width, height)
            color: Theme.barActive
            border.width: 1
            border.color: Theme.barBorder
        }

        PixelGlyph {
            anchors.centerIn: parent
            glyph: "\uf11b"
            fontFamily: Theme.mono
            pixelSize: 14
            pixelIconSize: 18
            pixelArt: !Theme.m3Expressive
            color: Theme.barInk
        }
    }

    // Flow pins raw children to the cluster's leading edge, so give the
    // separator a full-height slot and centre the rule inside it.
    Item {
        visible: root.showSeparator
        width: root.vertical ? 26 : 1
        height: root.vertical ? 1 : 26

        Rectangle {
            anchors.centerIn: parent
            width: root.vertical ? 16 : 1
            height: root.vertical ? 1 : 16
            color: Theme.barBorder
        }
    }
}
