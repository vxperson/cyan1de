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
    property real trackThickness: 6
    property color activeColor: "#7cc7f5"
    property color trackColor: "#1e2430"
    property color edgeColor: "#2a3342"
    property bool showEdge: false
    property bool showEndStop: false

    property bool animateValue: false
    property int valueDuration: 160
    property int valueEasing: Easing.OutCubic
    property real valueOvershoot: 1.0
    property int settleDuration: 160

    readonly property real clamped: Math.max(0, Math.min(1, Number(value) || 0))
    property real drawnValue: clamped
    readonly property real progress: Math.max(0, Math.min(1, root.drawnValue))
    readonly property real visualAmplitude: root.wave ? root.amplitude : 0

    // Hidden popups/pages leave their controls loaded; avoid repainting them
    // at beat rate until they are actually visible on screen.
    // Hidden popup windows (calendar/action popups) leave their controls
    // loaded; skip beat repaints while the containing window is invisible.
    readonly property bool onScreen: {
        const win = Window.window;
        if (win && win.visible === false)
            return false;
        return !root.parent || root.parent.visible !== false;
    }

    // Beat reactivity applies only to M3E waves while Spotify or Apple Music
    // is actually playing. The shared AudioBeat service already stops the
    // capture process under reduced motion / performance mode; gate here too
    // so the wave settles back to its normal idle amplitude.
    readonly property bool beatReactive: root.wave && root.active
        && root.onScreen && AudioBeat.beatActive
        && !root.reducedMotion && !root.performanceMode
    // Shape the normalized envelope with extra contrast and a boosted visual
    // multiplier so every kick/bass hit makes wavy bars surge dramatically
    // while still dipping between beats on dense/heavy tracks.
    readonly property real beatDrive: root.beatReactive
        ? Math.max(0, Math.min(1,
            (AudioBeat.beatLevel * 1.10 + AudioBeat.kick * 0.48 - 0.10)
            / 0.82))
        : 0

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
    readonly property bool waveActive: root.wave && root.onScreen
        && (root.active || root.beatReactive)
        && !root.reducedMotion && !root.performanceMode
    readonly property bool wantsBeatObserver: root.wave && root.active
        && root.onScreen && !root.reducedMotion && !root.performanceMode
        && AudioBeat.expressiveStyle && AudioBeat.beatEffectsEnabled
        && !AudioBeat.motionOff
    property bool beatObserving: false

    function syncBeatObserver() {
        if (root.wantsBeatObserver && !root.beatObserving) {
            root.beatObserving = true;
            AudioBeat.addBeatObserver();
        } else if (!root.wantsBeatObserver && root.beatObserving) {
            root.beatObserving = false;
            AudioBeat.removeBeatObserver();
        }
    }
    onWantsBeatObserverChanged: root.syncBeatObserver()
    Component.onDestruction: {
        if (root.beatObserving) {
            root.beatObserving = false;
            AudioBeat.removeBeatObserver();
        }
    }

    property bool reducedMotion: false
    property bool performanceMode: false

    implicitHeight: Math.max(root.trackThickness,
        root.trackThickness + root.visualAmplitude * 2 + 2)
    implicitWidth: 120

    property real phase: 0

    // Clamp the wave envelope inside the control's own height, leaving room
    // for the beat-driven thickness swell so the stroke never clips.
    readonly property real maxAmplitude: Math.max(0,
        (height - root.trackThickness - 2) / 2 - 0.35)
    readonly property real targetAmplitude: {
        if (!root.waveActive)
            return 0;
        const maxAmp = root.maxAmplitude;
        if (maxAmp <= 0)
            return 0;
        const base = Math.min(maxAmp,
            root.active ? root.amplitude : root.amplitude * 0.6);
        if (!root.beatReactive)
            return Math.max(0, base);
        const floor = Math.min(base, Math.max(0.35, maxAmp * 0.20));
        const peak = Math.min(maxAmp, Math.max(base, maxAmp * 0.99));
        return floor + (peak - floor) * (0.07 + 0.93 * root.beatDrive);
    }
    // The target amplitude follows active + beat state so the wave flattens
    // calmly when idle/paused and punches with a short attack during beats.
    property real liveAmplitude: root.targetAmplitude
    Behavior on liveAmplitude {
        NumberAnimation {
            duration: root.beatReactive
                ? Math.min(root.settleDuration, 55) : root.settleDuration
            easing.type: Easing.OutCubic
        }
    }

    function requestCanvasPaint() {
        if (canvas.visible && root.onScreen)
            canvas.requestPaint();
    }

    onValueChanged: root.requestCanvasPaint()
    onActiveColorChanged: root.requestCanvasPaint()
    onTrackColorChanged: root.requestCanvasPaint()
    onEdgeColorChanged: root.requestCanvasPaint()
    onShowEdgeChanged: root.requestCanvasPaint()
    onShowEndStopChanged: root.requestCanvasPaint()
    onLiveAmplitudeChanged: root.requestCanvasPaint()
    onWidthChanged: root.requestCanvasPaint()
    onHeightChanged: root.requestCanvasPaint()
    onWaveChanged: root.requestCanvasPaint()
    onTrackThicknessChanged: root.requestCanvasPaint()
    onPhaseChanged: root.requestCanvasPaint()
    onBeatReactiveChanged: root.requestCanvasPaint()
    onOnScreenChanged: if (root.onScreen) canvas.requestPaint()

    Connections {
        target: AudioBeat
        function onIsBeatSourcePlayingChanged() {
            root.requestCanvasPaint();
        }
    }

    // Vsync-locked wave phase. frameTime is the real delta in seconds, so the
    // wave travels the same distance per second at 60Hz, 144Hz and 280Hz.
    // Beat-reactive waves use the same delta-time integration instead of
    // waiting for 30Hz cava frames, keeping Canvas repaints frame-smooth.
    FrameAnimation {
        running: root.waveActive
        onTriggered: {
            const raw = Number(frameTime);
            if (!(raw > 0))
                return;
            const dt = Math.min(0.08, raw);
            const speed = root.beatReactive
                ? 4.92 + AudioBeat.beatLevel * 6.4
                : (Math.PI * 2 / 1.4);
            root.phase = (root.phase + dt * speed) % (Math.PI * 2);
        }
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

            const beatThickness = root.beatReactive
                ? root.beatDrive * 1.30 + AudioBeat.kick * 0.40 : 0;
            const th = Math.min(root.trackThickness + beatThickness,
                Math.max(1, h - 3));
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

            if (root.showEndStop && progress < 0.96 && w > th * 2) {
                ctx.fillStyle = root.activeColor;
                ctx.beginPath();
                ctx.arc(w - th / 2, cy, Math.max(1.5, th / 2 - 0.5),
                    0, Math.PI * 2);
                ctx.fill();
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
            // Clamp again to the live thickness so the beat swell can never
            // draw outside the control's height.
            const amp = Math.max(0, Math.min(root.liveAmplitude,
                (h - th) / 2 - 0.5));
            const wavelength = Math.max(6,
                root.wavelength * (1.0 - 0.10 * root.beatDrive));
            const taper = Math.min(7, activeW / 3);
            const step = 1.25;
            const wavePhase = root.phase;
            ctx.beginPath();
            for (let x = 0; x <= activeW + 0.001; x += step) {
                const edge = Math.min(1, x / taper, (activeW - x) / taper);
                const y = cy + Math.sin((x / wavelength) * Math.PI * 2 + wavePhase)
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

    Component.onCompleted: {
        root.syncBeatObserver();
        canvas.requestPaint();
    }
}
