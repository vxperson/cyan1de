import QtQuick
import Quickshell
import Quickshell.Wayland

// One beat edge-wave overlay per screen: two narrow click-through layer
// surfaces hugging the left and right edges. Runs in the OpenGL helper
// process so the shader renders smoothly even when the main topbar uses the
// low-memory software renderer.
Item {
    id: overlay

    property var modelData
    property var screen: null
    property bool active: false
    property real beat: 0
    property real kick: 0
    property real low: 0
    property real mid: 0
    property real high: 0

    readonly property int ribbonBand: Math.max(108, Math.min(132,
        Math.round(Math.min(screen ? screen.width : 1920,
            screen ? screen.height : 1080) * 0.10)))
    readonly property int sideInset: Theme.barVertical
        ? Theme.barHeight + 2 : 0
    readonly property real barClearTop: Theme.barEdge === "top"
        ? (Theme.barHeight + 6) / Math.max(1, screen ? screen.height : 1080)
        : 0
    readonly property real barClearBottom: Theme.barEdge === "bottom"
        ? (Theme.barHeight + 6) / Math.max(1, screen ? screen.height : 1080)
        : 0

    readonly property color wavePrimary: Theme.lightMode
        ? Theme.mixColor(Theme.surfaceContainerLowest, Theme.primary, 0.10)
        : Theme.mixColor(Theme.surfaceContainerLowest, Theme.primary, 0.15)
    readonly property color waveSecondary: Theme.lightMode
        ? Theme.mixColor(Theme.surfaceContainerLow, Theme.tertiary, 0.13)
        : Theme.mixColor(Theme.surfaceContainerLow, Theme.tertiary, 0.09)

    property real reveal: 0
    property real phase: 0
    Behavior on reveal {
        NumberAnimation {
            duration: Theme.motionOff ? 1 : Theme.motionSlow
            easing.type: Easing.OutCubic
        }
    }
    onActiveChanged: overlay.reveal = overlay.active ? 1 : 0
    Component.onCompleted: overlay.reveal = overlay.active ? 1 : 0

    // One full-screen click-through layer surface per monitor carries both
    // narrow shader strips. Keeping the surface count to one per monitor
    // halves the Wayland frame-commit overhead on high-refresh displays.
    PanelWindow {
        id: window
        screen: overlay.screen
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        visible: overlay.reveal > 0.001
        color: "transparent"
        focusable: false
        exclusiveZone: -1
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "quickshell-beat-waves-"
            + (overlay.screen ? overlay.screen.name : "x")
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        mask: Region {
            intersection: Intersection.Subtract
            x: 0
            y: 0
            width: window.width
            height: window.height
        }

        Item {
            anchors.fill: parent
            opacity: overlay.reveal

            ShaderEffect {
                x: overlay.sideInset
                y: 0
                width: overlay.ribbonBand
                height: parent.height
                fragmentShader: Qt.resolvedUrl(
                    "shared/shaders/beat_spikes.frag.qsb")
                property vector2d itemSize: Qt.vector2d(width, height)
                property real phase: overlay.phase
                property real beat: overlay.beat
                property real kick: overlay.kick
                property real low: overlay.low
                property real mid: overlay.mid
                property real high: overlay.high
                property real mirror: 0
                property real darkMode: Theme.lightMode ? 0 : 1
                property real barTop: overlay.barClearTop
                property real barBottom: overlay.barClearBottom
                property color primaryColor: overlay.wavePrimary
                property color secondaryColor: overlay.waveSecondary
            }

            ShaderEffect {
                x: window.width - overlay.sideInset - width
                y: 0
                width: overlay.ribbonBand
                height: parent.height
                fragmentShader: Qt.resolvedUrl(
                    "shared/shaders/beat_spikes.frag.qsb")
                property vector2d itemSize: Qt.vector2d(width, height)
                property real phase: overlay.phase
                property real beat: overlay.beat
                property real kick: overlay.kick
                property real low: overlay.low
                property real mid: overlay.mid
                property real high: overlay.high
                property real mirror: 1
                property real darkMode: Theme.lightMode ? 0 : 1
                property real barTop: overlay.barClearTop
                property real barBottom: overlay.barClearBottom
                property color primaryColor: overlay.wavePrimary
                property color secondaryColor: overlay.waveSecondary
            }
        }
    }
}
