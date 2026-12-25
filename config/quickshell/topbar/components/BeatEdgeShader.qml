import QtQuick
import "shared"

// GPU path for the M3 Expressive beat edge ribbon. Used when Quickshell runs
// with the OpenGL renderer (e.g. Liquid glass enabled). The software renderer
// uses BeatEdgeWaveCanvas.qml instead because ShaderEffect is unsupported
// there.
ShaderEffect {
    id: root

    property real phase: 0
    property real beat: 0
    property real kick: 0
    property real low: 0
    property real mid: 0
    property real high: 0
    property real mirror: 0
    property real darkMode: 1
    property real barTop: 0
    property real barBottom: 0
    property color primaryColor: "#7cc7f5"
    property color secondaryColor: "#7cc7f5"
    property vector2d itemSize: Qt.vector2d(width, height)

    fragmentShader: Qt.resolvedUrl("shared/shaders/beat_spikes.frag.qsb")
}
