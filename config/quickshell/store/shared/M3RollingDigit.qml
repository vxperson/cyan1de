import QtQuick

// One rolling clock digit, adapted from DarkShadowShell's ClockWidget.qml.
// When the character changes the old glyph rolls up and away while the new
// one settles into place with a soft expressive overshoot.
Item {
    id: root

    property string ch: "0"
    property int pixelSize: 64
    property int fontWeight: Font.Black
    property string fontFamily: "sans-serif"
    property color color: "#ffffff"
    property bool animate: true
    property string shown: "0"
    property string prev: "0"
    property real roll: 1

    width: Math.max(current.implicitWidth, previous.implicitWidth)
    height: current.implicitHeight * 0.86
    clip: true

    Component.onCompleted: {
        root.shown = root.ch;
        root.prev = root.ch;
        root.roll = 1;
    }
    onChChanged: {
        const next = String(root.ch || "0");
        if (next === root.shown)
            return;
        root.prev = root.shown;
        root.shown = next;
        if (!root.animate) {
            root.roll = 1;
            return;
        }
        rollAnim.restart();
    }

    NumberAnimation {
        id: rollAnim
        target: root
        property: "roll"
        from: 0
        to: 1
        duration: 620
        easing.type: Easing.OutBack
        easing.overshoot: 1.2
    }

    Text {
        id: previous
        y: (root.height - implicitHeight) / 2 - root.roll * root.height
        opacity: 1 - root.roll
        text: root.prev
        font.family: root.fontFamily
        font.pixelSize: root.pixelSize
        font.weight: root.fontWeight
        color: root.color
        visible: root.roll < 0.999
    }

    Text {
        id: current
        y: (root.height - implicitHeight) / 2
            + (1 - root.roll) * root.height
        text: root.shown
        font.family: root.fontFamily
        font.pixelSize: root.pixelSize
        font.weight: root.fontWeight
        color: root.color
    }
}
