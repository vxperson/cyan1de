import QtQuick

// Material 3 Expressive progress track: a flat rounded inactive rail with a
// sine-wave active stroke. The wave phase animates while `active` is true and
// the amplitude settles smoothly to zero when idle, paused, under reduced
// motion, or in performance mode. In default mode (`wave: false`) it renders
// the classic flat filled bar/pill.
Item {
    id: root

    property real value: 0
    property bool active: true
    property bool wave: false
    property real amplitude: 3.2
    property real wavelength: 18
    property real trackThickness: 5
    property color activeColor: "#7cc7f5"
    property color trackColor: "#1e2430"
    property color edgeColor: "#2a3342"
    property bool showEdge: false

    property bool animateValue: false
    property int valueDuration: 160
    property int valueEasing: Easing.OutCubic
    property real valueOvershoot: 1.0
    property int settleDuration: 160

    readonly property real clamped: Math.max(0, Math.min(1, Number(value) || 0))
    property real drawnValue: clamped
    readonly property real progress: Math.max(0, Math.min(1, root.drawnValue))
    readonly property real visualAmplitude: root.wave ? root.amplitude : 0
    Behavior on drawnValue {
        enabled: root.animateValue
        NumberAnimation {
            duration: root.valueDuration
            easing.type: root.valueEasing
            easing.overshoot: root.valueOvershoot
        }
    }
    onClampedChanged: root.drawnValue = root.clamped
    onDrawnValueChanged: canvas.requestPaint()
    readonly property bool waveActive: root.wave && root.active
        && !root.reducedMotion && !root.performanceMode

    property bool reducedMotion: false
    property bool performanceMode: false

    implicitHeight: Math.max(root.trackThickness,
        root.trackThickness + root.visualAmplitude * 2 + 2)
    implicitWidth: 120

    property real phase: 0

    // The target amplitude follows active state so the wave flattens and
    // re-expands with a calm damped transition instead of popping.
    property real liveAmplitude: root.waveActive
        ? Math.max(0, Math.min(root.amplitude,
            (height - root.trackThickness) / 2 - 0.5))
        : 0
    Behavior on liveAmplitude {
        NumberAnimation {
            duration: root.settleDuration
            easing.type: Easing.OutCubic
        }
    }

    onValueChanged: canvas.requestPaint()
    onActiveColorChanged: canvas.requestPaint()
    onTrackColorChanged: canvas.requestPaint()
    onEdgeColorChanged: canvas.requestPaint()
    onShowEdgeChanged: canvas.requestPaint()
    onLiveAmplitudeChanged: canvas.requestPaint()
    onWidthChanged: canvas.requestPaint()
    onHeightChanged: canvas.requestPaint()
    onWaveChanged: canvas.requestPaint()
    onTrackThicknessChanged: canvas.requestPaint()
    onPhaseChanged: canvas.requestPaint()

    NumberAnimation on phase {
        running: root.waveActive
        loops: Animation.Infinite
        from: 0
        to: Math.PI * 2
        duration: 1400
        easing.type: Easing.Linear
    }

    function roundedRect(ctx, x, y, w, h, r) {
        const radius = Math.max(0, Math.min(r, w / 2, h / 2));
        ctx.beginPath();
        ctx.moveTo(x + radius, y);
        ctx.lineTo(x + w - radius, y);
        ctx.quadraticCurveTo(x + w, y, x + w, y + radius);
        ctx.lineTo(x + w, y + h - radius);
        ctx.quadraticCurveTo(x + w, y + h, x + w - radius, y + h);
        ctx.lineTo(x + radius, y + h);
        ctx.quadraticCurveTo(x, y + h, x, y + h - radius);
        ctx.lineTo(x, y + radius);
        ctx.quadraticCurveTo(x, y, x + radius, y);
        ctx.closePath();
    }

    Canvas {
        id: canvas

        anchors.fill: parent
        antialiasing: true
        renderStrategy: Canvas.Cooperative

        onPaint: {
            const ctx = getContext("2d");
            const w = width;
            const h = height;
            if (w <= 0 || h <= 0)
                return;
            ctx.clearRect(0, 0, w, h);

            const th = Math.min(root.trackThickness, h);
            const cy = h / 2;
            const radius = th / 2;
            const progress = root.progress;
            const activeW = w * progress;
            const waveActive = root.wave && root.liveAmplitude >= 0.08
                && activeW > th + 2;
            const gap = root.wave
                ? Math.min(9, Math.max(4, th + 2)) : 0;

            const drawTrack = function(startX, endX) {
                const length = endX - startX;
                if (length <= 0.5)
                    return;
                const rr = Math.min(radius, length / 2);
                root.roundedRect(ctx, startX, cy - th / 2, length, th, rr);
                ctx.fillStyle = root.trackColor;
                ctx.fill();
                if (root.showEdge) {
                    ctx.lineWidth = 1;
                    ctx.strokeStyle = root.edgeColor;
                    ctx.stroke();
                }
            };

            // Inactive rail: starts after the active wave/thumb with a clean
            // gap so the straight track never shows through the wave.
            if (activeW <= 0.5) {
                drawTrack(0, w);
            } else {
                const trackStart = root.wave
                    ? Math.min(w, activeW + gap) : activeW;
                if (w - trackStart > 0.5)
                    drawTrack(trackStart, w);
            }

            if (activeW <= 0.5)
                return;

            const drawActiveFlat = function(endX) {
                const length = Math.max(Math.min(th, w), endX);
                const rr = Math.min(radius, length / 2);
                root.roundedRect(ctx, 0, cy - th / 2, length, th, rr);
                ctx.fillStyle = root.activeColor;
                ctx.fill();
                if (root.showEdge) {
                    ctx.lineWidth = 1;
                    ctx.strokeStyle = root.activeColor;
                    ctx.stroke();
                }
            };

            // A short active segment stays a clean pill.
            if (!waveActive) {
                const length = Math.min(w, activeW);
                if (length <= th + 2) {
                    const d = Math.max(th, Math.min(w, length));
                    root.roundedRect(ctx, 0, cy - th / 2, d, th,
                        Math.min(radius, d / 2));
                    ctx.fillStyle = root.activeColor;
                    ctx.fill();
                } else {
                    drawActiveFlat(length);
                }
                return;
            }

            // Only the active span carries ink in wave mode: a smooth sine
            // stroke with rounded caps, tapered to the centreline at both ends.
            const amp = root.liveAmplitude;
            const wavelength = Math.max(6, root.wavelength);
            const taper = Math.min(7, activeW / 3);
            const step = 1.25;
            ctx.beginPath();
            for (let x = 0; x <= activeW + 0.001; x += step) {
                const edge = Math.min(1, x / taper, (activeW - x) / taper);
                const y = cy + Math.sin((x / wavelength) * Math.PI * 2 + root.phase)
                    * amp * Math.max(0, edge);
                if (x === 0)
                    ctx.moveTo(x, y);
                else
                    ctx.lineTo(Math.min(x, activeW), y);
            }
            ctx.lineWidth = th;
            ctx.lineCap = "round";
            ctx.lineJoin = "round";
            ctx.strokeStyle = root.activeColor;
            ctx.stroke();
        }
    }

    Component.onCompleted: canvas.requestPaint()
}
