import QtQuick

// Material 3 state layer: a soft wash of ink while hovered, a stronger one
// while pressed. Adapted from DarkShadowShell's Layer.qml. It only paints in
// M3 Expressive mode; Default keeps each control's classic hover feel.
Rectangle {
    id: root

    property var area: null
    property color ink: "#ffffff"
    property bool active: false
    property bool on: false
    property real hoverOpacity: 0.08
    property real pressOpacity: 0.14
    property int duration: 90

    anchors.fill: parent
    radius: parent && parent.radius !== undefined ? parent.radius : 0
    color: ink
    visible: root.active
    opacity: !root.active || !root.area ? 0
        : (root.area.containsPress ? root.pressOpacity
            : (root.area.containsMouse || root.on ? root.hoverOpacity : 0))

    Behavior on opacity {
        NumberAnimation {
            duration: root.duration
            easing.type: Easing.OutCubic
        }
    }
}
