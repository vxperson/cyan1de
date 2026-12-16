import QtQuick

// Consistent keyboard focus ring for custom controls. Drawn as a lightweight
// border only when the control actually has keyboard focus. m3_expressive uses
// a pill-shaped accent outline; default uses a crisp subtle border.
Rectangle {
    id: root

    property bool focused: false
    property real baseRadius: 12
    property color ringColor: "#7cc7f5"
    property bool m3Expressive: false
    property real ringInset: -3
    property bool pill: true

    anchors.fill: parent
    anchors.margins: root.ringInset
    radius: root.m3Expressive && root.pill
        ? Math.min(width, height) / 2
        : Math.max(0, root.baseRadius + Math.max(0, -root.ringInset))
    color: "transparent"
    border.width: root.focused ? (root.m3Expressive ? 2.5 : 1.5) : 0
    border.color: root.m3Expressive
        ? root.ringColor
        : Qt.rgba(root.ringColor.r, root.ringColor.g, root.ringColor.b, 0.72)
    visible: root.focused
    z: 100
    antialiasing: true
}
