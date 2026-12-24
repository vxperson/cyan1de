import QtQuick

// A round loader with a wavy edge that turns and breathes (Material 3
// Expressive), adapted from DarkShadowShell's WavyRing.qml.
// value < 0 keeps it spinning; 0 .. 1 shows that much of the ring.
Item {
    id: root

    property real value: -1
    property bool wavy: true
    property int thick: 3
    property color color: "#7cc7f5"
    property color track: "#2a3340"
    property bool running: true
    property real spin: 0
    property real phase: 0

    implicitWidth: 44
    implicitHeight: 44

    readonly property bool animating: root.visible && root.running

    NumberAnimation on spin {
        from: 0
        to: Math.PI * 2
        duration: 1600
        loops: Animation.Infinite
        running: root.animating
    }
    NumberAnimation on phase {
        from: 0
        to: Math.PI * 2
        duration: 900
        loops: Animation.Infinite
        running: root.animating && root.wavy
    }
    onSpinChanged: canvas.requestPaint()
    onPhaseChanged: canvas.requestPaint()
    onValueChanged: canvas.requestPaint()
    onThickChanged: canvas.requestPaint()
    onWavyChanged: canvas.requestPaint()
    onColorChanged: canvas.requestPaint()
    onTrackChanged: canvas.requestPaint()
    onWidthChanged: canvas.requestPaint()
    onHeightChanged: canvas.requestPaint()
    onVisibleChanged: if (visible) canvas.requestPaint()

    Canvas {
        id: canvas

        anchors.fill: parent
        renderStrategy: Canvas.Cooperative

        onPaint: {
            const c = getContext("2d");
            c.reset();
            const cx = width / 2;
            const cy = height / 2;
            const t = Math.max(1, root.thick);
            const amp = root.wavy ? 1.8 : 0;
            const r = Math.max(1, Math.min(width, height) / 2 - t - amp - 1);
            const busy = root.value < 0;
            const len = busy
                ? Math.PI * (0.9 + 0.5 * Math.sin(root.spin * 2))
                : Math.PI * 2 * Math.max(0.001, Math.min(1, root.value));
            const start = busy ? root.spin * 1.5 : -Math.PI / 2;
            c.lineCap = "round";
            c.lineWidth = t;
            if (!busy && root.value < 0.999) {
                c.strokeStyle = root.track;
                c.beginPath();
                c.arc(cx, cy, r, start + len + 0.35,
                    start + Math.PI * 2 - 0.35);
                c.stroke();
            }
            c.strokeStyle = root.color;
            c.beginPath();
            const n = Math.max(8, Math.round(len * r / 2));
            for (let i = 0; i <= n; i++) {
                const a = start + len * i / n;
                const rr = r + amp * Math.sin(a * 9 - root.phase);
                const x = cx + rr * Math.cos(a);
                const y = cy + rr * Math.sin(a);
                if (i === 0)
                    c.moveTo(x, y);
                else
                    c.lineTo(x, y);
            }
            c.stroke();
        }
    }
}
