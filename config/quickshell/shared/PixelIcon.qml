import QtQuick
import "pixelIcons.js" as PixelIcons

// Crisp pixel-art icon renderer used by the pixel icon set. Sprites live in
// pixelIcons.js as 11x11 grids and are drawn on integer pixel boundaries so
// they stay sharp without smoothing or fractional cell sizes. If no sprite is
// available the original glyph is drawn with the supplied font as a fallback.
Item {
    id: root

    property string name: ""
    property string glyph: ""
    property int iconSize: 20
    property color color: "#ffffff"
    property color accentColor: root.color
    property string fallbackFamily: "JetBrainsMono Nerd Font"
    property int fallbackFontSize: 0

    readonly property string spriteName: PixelIcons.resolve(root.name, root.glyph)
    readonly property var sprite: PixelIcons.sprite(root.spriteName)
    readonly property bool pixelArt: root.sprite !== null

    implicitWidth: root.iconSize
    implicitHeight: root.iconSize
    visible: root.pixelArt || root.glyph !== ""

    onSpriteNameChanged: canvas.requestPaint()
    onColorChanged: canvas.requestPaint()
    onAccentColorChanged: canvas.requestPaint()
    onWidthChanged: canvas.requestPaint()
    onHeightChanged: canvas.requestPaint()

    Canvas {
        id: canvas

        anchors.fill: parent
        visible: root.pixelArt
        antialiasing: false
        renderStrategy: Canvas.Immediate

        Component.onCompleted: requestPaint()
        onVisibleChanged: if (visible) requestPaint()

        onPaint: {
            const ctx = getContext("2d");
            const rows = root.sprite;
            if (!ctx || !rows || rows.length === 0) {
                if (ctx)
                    ctx.clearRect(0, 0, width, height);
                return;
            }

            const cols = rows[0].length;
            const cell = Math.max(1, Math.floor(
                Math.min(width, height) / Math.max(cols, rows.length)));
            const ox = Math.floor((width - cols * cell) / 2);
            const oy = Math.floor((height - rows.length * cell) / 2);
            const ink = String(root.color);
            const accent = String(root.accentColor);

            ctx.clearRect(0, 0, width, height);
            for (let y = 0; y < rows.length; y++) {
                const row = rows[y];
                for (let x = 0; x < cols; x++) {
                    const ch = row.charAt(x);
                    if (ch === ".")
                        continue;
                    ctx.fillStyle = ch === "o" ? accent : ink;
                    ctx.fillRect(ox + x * cell, oy + y * cell, cell, cell);
                }
            }
        }
    }

    Text {
        anchors.centerIn: parent
        visible: !root.pixelArt && root.glyph !== ""
        text: root.glyph
        font.family: root.fallbackFamily
        font.pixelSize: root.fallbackFontSize > 0
            ? root.fallbackFontSize : Math.round(root.iconSize * 0.9)
        color: root.color
    }
}
