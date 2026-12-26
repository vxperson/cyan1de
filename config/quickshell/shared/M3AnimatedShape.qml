import QtQuick

// Material 3 Expressive / Pixel shape cycler. It swaps between shape-library
// kinds with a spring pop on every change; set spinDuration for the slow
// turning Pixel lock-screen shape effect.
Item {
    id: root

    property var kinds: ["cookie", "flower", "clover", "daisy", "blob"]
    property int currentIndex: 0
    property int cycleInterval: 6000
    property bool animate: true
    property color color: "#33363a"
    property color line: "transparent"
    property real lineWidth: 0
    property real pop: 1
    // Milliseconds per turn; negative turns counter-clockwise, 0 stands still.
    property int spinDuration: 0
    property bool spinning: root.animate

    readonly property string kind: root.kinds && root.kinds.length > 0
        ? String(root.kinds[root.currentIndex % root.kinds.length]) : "cookie"

    Timer {
        interval: root.cycleInterval
        repeat: true
        running: root.visible && root.animate
            && root.kinds !== undefined && root.kinds.length > 1
        onTriggered: {
            root.currentIndex = (root.currentIndex + 1) % root.kinds.length;
            popAnim.restart();
        }
    }

    SequentialAnimation {
        id: popAnim

        NumberAnimation {
            target: root
            property: "pop"
            from: 0.86
            to: 1
            duration: 560
            easing.type: Easing.OutBack
            easing.overshoot: 1.65
        }
    }

    scale: root.pop

    M3Shape {
        anchors.fill: parent
        kind: root.kind
        color: root.color
        line: root.line
        lineWidth: root.lineWidth
        spinDuration: root.spinDuration
        spinning: root.spinning
    }
}
