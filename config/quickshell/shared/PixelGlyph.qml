import QtQuick
import "pixelIcons.js" as PixelIcons

// Nerd Font glyph that switches to a pixel-art sprite when pixelArt is enabled
// (Theme.pixelIcons). The regular icon set keeps the original glyph and font
// metrics so its typography and icon weights remain untouched.
Item {
    id: root

    property string name: ""
    property string glyph: ""
    property int pixelSize: 16
    property int pixelIconSize: Math.max(18, Math.round(root.pixelSize * 1.35))
    property color color: "#ffffff"
    property string fontFamily: "JetBrainsMono Nerd Font"
    property bool pixelArt: false
    property bool bold: false

    readonly property bool usesPixel: root.pixelArt
        && PixelIcons.resolve(root.name, root.glyph) !== ""

    visible: root.glyph !== "" || root.name !== ""
    implicitWidth: root.usesPixel ? root.pixelIconSize
        : Math.max(0, textItem.implicitWidth)
    implicitHeight: root.usesPixel ? root.pixelIconSize
        : Math.max(0, textItem.implicitHeight)

    Text {
        id: textItem

        anchors.centerIn: parent
        visible: !root.usesPixel
        text: root.glyph
        font.family: root.fontFamily
        font.pixelSize: root.pixelSize
        font.weight: root.bold ? Font.DemiBold : Font.Normal
        color: root.color
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
    }

    PixelIcon {
        anchors.fill: parent
        visible: root.usesPixel
        name: root.name
        glyph: root.glyph
        iconSize: Math.min(width, height)
        color: root.color
        accentColor: root.color
        fallbackFamily: root.fontFamily
        fallbackFontSize: root.pixelSize
    }
}
