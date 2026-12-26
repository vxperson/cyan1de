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
    property bool pixelArt: false
    property real glyphScale: 1
    // Per-glyph pixel correction for icons whose ink still sits off-centre.
    property int glyphDx: 0
    property int glyphDy: 0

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
        spinDuration: root.spinDuration
        spinning: root.animate && root.spin
    }

    PixelGlyph {
        anchors.centerIn: parent
        anchors.horizontalCenterOffset: usesPixel ? 0 : root.glyphDx
        anchors.verticalCenterOffset: usesPixel ? 0 : root.glyphDy
        glyph: root.glyph
        fontFamily: root.iconFont.length > 0
            ? root.iconFont : root.fontFamily
        pixelSize: root.iconSize
        pixelArt: root.pixelArt
        color: root.iconColor
        scale: root.glyphScale
    }
}
