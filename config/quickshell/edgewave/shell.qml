import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Standalone OpenGL helper that draws the M3 Expressive beat edge waves for
// the software-rendered topbar. It reads the shared AudioBeat state file and
// the same settings/Theme as the rest of the shell, and is started/stopped on
// demand by the topbar so it uses no memory while idle.
ShellRoot {
    id: root

    readonly property string statePath: {
        const runtime = Quickshell.env("XDG_RUNTIME_DIR") || "";
        return runtime
            ? runtime + "/cyan1de-audio-beat.json"
            : "/tmp/cyan1de-audio-beat.json";
    }
    property var stateData: ({})
    readonly property bool beatEffects: {
        const fx = Theme.effectsData || ({});
        return fx.beatEffects !== false;
    }
    readonly property bool edgeWaves: {
        const fx = Theme.effectsData || ({});
        if (fx.beatEdgeWaves !== undefined)
            return fx.beatEdgeWaves !== false;
        return fx.spotifyEdgeWaves !== false;
    }
    readonly property bool active: root.stateData.active === true
        && Theme.m3Expressive && !Theme.motionOff
        && root.beatEffects && root.edgeWaves
    readonly property real beat: Number(root.stateData.beat) || 0
    readonly property real kick: Number(root.stateData.kick) || 0
    readonly property real low: Number(root.stateData.bass) || 0
    readonly property real mid: Number(root.stateData.mid) || 0
    readonly property real high: Number(root.stateData.high) || 0

    // Render values are updated together at 30 fps (matching cava's envelope
    // rate). Driving every shader uniform from one coalesced tick avoids
    // several separate Wayland frame commits per state-file update and keeps
    // the OpenGL helper's CPU use low even on a 280 Hz output.
    property real renderPhase: 0
    property real renderBeat: 0
    property real renderKick: 0
    property real renderLow: 0
    property real renderMid: 0
    property real renderHigh: 0
    property real lastTickMs: 0
    function tick() {
        const now = Date.now();
        const dt = root.lastTickMs > 0
            ? Math.min(0.1, Math.max(0.001, (now - root.lastTickMs) / 1000))
            : 1 / 30;
        root.lastTickMs = now;
        root.renderPhase = (root.renderPhase + dt * 0.42) % (Math.PI * 2);
        root.renderBeat = root.beat;
        root.renderKick = root.kick;
        root.renderLow = root.low;
        root.renderMid = root.mid;
        root.renderHigh = root.high;
    }
    onActiveChanged: {
        root.lastTickMs = 0;
        if (root.active)
            root.tick();
    }
    Timer {
        interval: 33
        repeat: true
        running: root.active
        onTriggered: root.tick()
    }
    readonly property int parentPid:
        Number(Quickshell.env("CYAN_EDGE_PARENT") || 0)

    function consumeState() {
        try {
            const text = stateReader.text();
            const parsed = text ? JSON.parse(text) : ({});
            root.stateData = parsed && typeof parsed === "object"
                ? parsed : ({});
        } catch (e) {
            // Mid-write or missing state file: keep the previous values.
        }
    }

    FileView {
        id: stateReader
        path: root.statePath
        watchChanges: true
        preload: true
        blockLoading: true
        printErrors: false
        onFileChanged: stateReader.reload()
        onLoaded: root.consumeState()
        onLoadFailed: root.consumeState()
    }

    Variants {
        model: Quickshell.screens

        EdgewaveOverlay {
            property var modelData
            screen: modelData
            active: root.active
            phase: root.renderPhase
            beat: root.renderBeat
            kick: root.renderKick
            low: root.renderLow
            mid: root.renderMid
            high: root.renderHigh
        }
    }

    // Safety net: if the topbar exits without stopping this helper, exit
    // shortly after so no orphaned OpenGL process stays resident.
    Timer {
        interval: 2000
        repeat: true
        running: root.parentPid > 0
        onTriggered: if (root.parentPid > 0 && !parentProbe.running)
            parentProbe.running = true
    }
    Process {
        id: parentProbe
        command: ["sh", "-c", "kill -0 " + String(root.parentPid)]
        onExited: function(exitCode) {
            if (exitCode !== 0)
                Qt.quit();
        }
    }

    Component.onCompleted: root.consumeState()
}
