import QtQuick

// A glyph sitting on a slowly turning, shape-cycling Material 3 Expressive
// badge. Theme-free so every app's shared directory can use it; callers pass
// colours, fonts and motion state.
Item {
    id: root

    property string glyph: ""
    property var kinds: ["cookie", "flower", "clover", "daisy", "blob"]
    property int shapeOffset: 0
    property int cycleInterval: 5200
    property bool animate: true
    property bool spin: true
    property int spinDuration: 42000
    property color color: "#33363a"
    property color line: "transparent"
    property real lineWidth: 1.2
    property color iconColor: "#ffffff"
    property int iconSize: 18
    property string fontFamily: "sans-serif"
    property string iconFont: ""
    property real glyphScale: 1

    implicitWidth: 36
    implicitHeight: 36
    clip: true

    M3AnimatedShape {
        anchors.fill: parent
        kinds: root.kinds
        currentIndex: root.shapeOffset
        cycleInterval: root.cycleInterval
        animate: root.animate
        color: root.color
        line: root.line
        lineWidth: root.lineWidth
        RotationAnimator on rotation {
            from: 0
            to: 360
            duration: root.spinDuration
            loops: Animation.Infinite
            running: root.animate && root.spin
        }
    }

    Text {
        anchors.centerIn: parent
        text: root.glyph
        font.family: root.iconFont.length > 0
            ? root.iconFont : root.fontFamily
        font.pixelSize: root.iconSize
        color: root.iconColor
        scale: root.glyphScale
    }
}
