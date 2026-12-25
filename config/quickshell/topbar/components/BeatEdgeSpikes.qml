import QtQuick
import Quickshell
import Quickshell.Wayland
import "shared"

// Beat-reactive edge ribbon (M3 Expressive, Settings > Beat effects > Edge waves).
// One click-through overlay per monitor carries two narrow strips along the
// left and right edges, drawing a continuous wavy road contour. This component
// renders the GPU shader used when the topbar itself runs OpenGL (e.g. Liquid
// glass enabled); under the default software renderer the topbar launches the
// tiny OpenGL edgewave helper process instead, because ShaderEffect is not
// available in Qt Quick's software scene graph.
Item {
    id: overlay

    property var modelData
    property var screen: null

    // qs-run.sh selects the software backend while liquid glass is off. The
    // standalone edgewave helper renders the same shader in that case.
    readonly property bool softwareRenderer:
        (Quickshell.env("QT_QUICK_BACKEND") || "") === "software"
            || (Quickshell.env("QSG_RHI_BACKEND") || "") === "software"

    // Balanced footprint: ~50 px max excursion + soft feather margin fits
    // inside this strip, with alpha reaching 0 before the inner edge.
    readonly property int ribbonBand: Math.max(108, Math.min(132,
        Math.round(Math.min(screen ? screen.width : 1920,
            screen ? screen.height : 1080) * 0.10)))
    // Keep vertical side bars clear by starting the ribbon roots just inside
    // them; top/bottom bars get a matching vertical fade in the shader.
    readonly property int sideInset: Theme.barVertical
        ? Theme.barHeight + 2 : 0
    readonly property real barClearTop: Theme.barEdge === "top"
        ? (Theme.barHeight + 6) / Math.max(1, screen ? screen.height : 1080)
        : 0
    readonly property real barClearBottom: Theme.barEdge === "bottom"
        ? (Theme.barHeight + 6) / Math.max(1, screen ? screen.height : 1080)
        : 0
    readonly property bool sourceActive: AudioBeat.beatActive
        && AudioBeat.edgeWavesEnabled
        && !overlay.softwareRenderer
        && Theme.m3Expressive
        && !Theme.motionOff

    // Theme polarity from Settings > Appearance. Dark mode uses deep
    // charcoal/tinted low-luminance shades; light mode uses soft off-white /
    // light-tinted shades. The shader keeps dark-mode highlights restrained.
    readonly property color wavePrimary: Theme.lightMode
        ? Theme.mixColor(Theme.surfaceContainerLowest, Theme.primary, 0.10)
        : Theme.mixColor(Theme.surfaceContainerLowest, Theme.primary, 0.15)
    readonly property color waveSecondary: Theme.lightMode
        ? Theme.mixColor(Theme.surfaceContainerLow, Theme.tertiary, 0.13)
        : Theme.mixColor(Theme.surfaceContainerLow, Theme.tertiary, 0.09)

    property real reveal: 0
    // Steady, delta-time-safe wave phase (radians). Beat/kick never alter
    // this velocity; they only drive road depth/intensity in the shader.
    property real phase: 0
    property real syncAccumulator: 0
    // Throttled copy of the audio envelope. Binding shader uniforms straight
    // to AudioBeat would re-render the overlay at cava's 30 Hz unthrottled.
    property real shaderBeat: 0
    property real shaderKick: 0
    property real shaderLow: 0
    property real shaderMid: 0
    property real shaderHigh: 0

    Behavior on reveal {
        NumberAnimation {
            duration: Theme.motionOff ? 1
                : (Theme.m3Expressive ? Theme.motionSlow : Theme.motionBase)
            easing.type: Easing.OutCubic
        }
    }

    onSourceActiveChanged: {
        overlay.reveal = overlay.sourceActive ? 1 : 0;
        overlay.syncAccumulator = 0;
        if (overlay.sourceActive)
            overlay.syncShaderLevels();
    }
    Component.onCompleted: {
        overlay.reveal = overlay.sourceActive ? 1 : 0;
        overlay.syncShaderLevels();
    }

    function syncShaderLevels() {
        overlay.shaderBeat = AudioBeat.beatLevel;
        overlay.shaderKick = AudioBeat.kick;
        overlay.shaderLow = AudioBeat.bass;
        overlay.shaderMid = AudioBeat.mid;
        overlay.shaderHigh = AudioBeat.high;
    }

    // Vsync-synced phase ticker. frameTime is the real delta in seconds, so
    // the ~0.42 rad/s glide (roughly a 15 s full cycle) stays identical at
    // 60Hz, 144Hz and 280Hz instead of running 4.6x fast on a 280Hz output.
    FrameAnimation {
        running: overlay.reveal > 0.001
        onTriggered: overlay.advance(frameTime)
    }

    function advance(frameDelta) {
        const raw = Number(frameDelta);
        if (!(raw > 0))
            return;
        const dt = Math.min(0.08, raw);
        overlay.phase = (overlay.phase + dt * 0.42) % (Math.PI * 2);
        // Keep the cava envelope copy at its native ~30 Hz while the shader's
        // spatial phase advances on every rendered frame.
        overlay.syncAccumulator += dt;
        if (overlay.syncAccumulator >= 1 / 30) {
            overlay.syncAccumulator = 0;
            overlay.syncShaderLevels();
        }
    }

    PanelWindow {
        id: leftWindow
        screen: overlay.screen
        anchors {
            top: true
            bottom: true
            left: true
        }
        margins {
            left: overlay.sideInset
        }
        implicitWidth: overlay.ribbonBand
        visible: overlay.reveal > 0.001
        color: "transparent"
        focusable: false
        exclusiveZone: -1
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "quickshell-beat-waves-"
            + (screen ? screen.name : "x") + "-l"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        mask: Region {
            intersection: Intersection.Subtract
            x: 0
            y: 0
            width: leftWindow.width
            height: leftWindow.height
        }

        Item {
            anchors.fill: parent
            opacity: overlay.reveal

            BeatEdgeShader {
                anchors.fill: parent
                mirror: 0
                phase: overlay.phase
                beat: overlay.shaderBeat
                kick: overlay.shaderKick
                low: overlay.shaderLow
                mid: overlay.shaderMid
                high: overlay.shaderHigh
                darkMode: Theme.lightMode ? 0 : 1
                barTop: overlay.barClearTop
                barBottom: overlay.barClearBottom
                primaryColor: overlay.wavePrimary
                secondaryColor: overlay.waveSecondary
            }
        }
    }

    PanelWindow {
        id: rightWindow
        screen: overlay.screen
        anchors {
            top: true
            bottom: true
            right: true
        }
        margins {
            right: overlay.sideInset
        }
        implicitWidth: overlay.ribbonBand
        visible: overlay.reveal > 0.001
        color: "transparent"
        focusable: false
        exclusiveZone: -1
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "quickshell-beat-waves-"
            + (screen ? screen.name : "x") + "-r"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        mask: Region {
            intersection: Intersection.Subtract
            x: 0
            y: 0
            width: rightWindow.width
            height: rightWindow.height
        }

        Item {
            anchors.fill: parent
            opacity: overlay.reveal

            BeatEdgeShader {
                anchors.fill: parent
                mirror: 1
                phase: overlay.phase
                beat: overlay.shaderBeat
                kick: overlay.shaderKick
                low: overlay.shaderLow
                mid: overlay.shaderMid
                high: overlay.shaderHigh
                darkMode: Theme.lightMode ? 0 : 1
                barTop: overlay.barClearTop
                barBottom: overlay.barClearBottom
                primaryColor: overlay.wavePrimary
                secondaryColor: overlay.waveSecondary
            }
        }
    }
}
