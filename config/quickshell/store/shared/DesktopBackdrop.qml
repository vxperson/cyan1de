import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland

// Live reconstruction of the desktop behind a shell surface: the wallpaper plus
// every mapped toplevel on the monitor's active workspace.
//
// Capturing the output with ScreencopyView can only ever produce a frozen frame
// of the background, because a live output capture would also contain the glass
// surface itself and feed its own output back into the shader. Toplevel captures
// do not include layer surfaces, so the glass is never part of this backdrop and
// it can stay live.
//
// The item is placed at (-originX, -originY) so its local coordinates are screen
// coordinates, matching GlassSurface.sourceRect. Its children must be rendered
// for the captures to update, so callers keep it invisible with opacity 0.001
// and sample it through a ShaderEffectSource with hideSource disabled.
Item {
    id: root

    property var screen: null
    // Screen position of the parent window's top-left corner.
    property real originX: 0
    property real originY: 0
    property string wallpaperSource: ""
    property string wallpaperMode: "crop"
    property color backgroundColor: "#000000"
    // Stop the window streams when the surface is not visible.
    property bool active: true

    // Same shape as ScreenCapture so callers can switch without extra logic:
    // the backdrop is available as soon as the component exists.
    readonly property bool hasContent: root.active

    signal captured()

    function begin() { root.captured() }
    function end() {}
    function release() {}

    x: -root.originX
    y: -root.originY
    width: root.screen ? root.screen.width : 1
    height: root.screen ? root.screen.height : 1

    readonly property var monitor: root.screen
        ? Hyprland.monitorFor(root.screen) : null
    readonly property var monitorIpc: root.monitor
        ? root.monitor.lastIpcObject : null
    readonly property int activeWorkspaceId: root.monitor
        ? (root.monitor.activeWorkspace
            ? root.monitor.activeWorkspace.id
            : (root.monitorIpc && root.monitorIpc.activeWorkspace
                ? root.monitorIpc.activeWorkspace.id : -1))
        : -1
    readonly property int monitorId: root.monitor ? root.monitor.id : -1

    Rectangle {
        anchors.fill: parent
        color: root.backgroundColor
    }

    Image {
        anchors.fill: parent
        asynchronous: false
        cache: false
        smooth: true
        // Decode the wallpaper at the output resolution and only while the
        // backdrop is active, otherwise every hidden shell/popup keeps a
        // full-resolution texture resident.
        sourceSize.width: Math.max(1, Math.round(root.width))
        sourceSize.height: Math.max(1, Math.round(root.height))
        source: root.active ? root.wallpaperSource : ""
        fillMode: root.wallpaperMode === "fit"
            ? Image.PreserveAspectFit
            : (root.wallpaperMode === "stretch"
                ? Image.Stretch : Image.PreserveAspectCrop)
    }

    Repeater {
        model: root.active ? Hyprland.toplevels : []

        delegate: Item {
            id: win

            required property var modelData

            readonly property var ipc: win.modelData
                ? win.modelData.lastIpcObject : null
            readonly property bool shownHere: win.ipc
                && win.ipc.mapped === true
                && win.ipc.hidden !== true
                && win.ipc.workspace
                && win.ipc.workspace.id === root.activeWorkspaceId
                && win.ipc.monitor === root.monitorId

            visible: root.active && win.shownHere
            x: win.ipc && win.ipc.at ? win.ipc.at[0] : 0
            y: win.ipc && win.ipc.at ? win.ipc.at[1] : 0
            width: win.ipc && win.ipc.size ? win.ipc.size[0] : 0
            height: win.ipc && win.ipc.size ? win.ipc.size[1] : 0

            ScreencopyView {
                anchors.fill: parent
                captureSource: root.active && win.shownHere && win.modelData
                    ? win.modelData.wayland : null
                live: true
                paintCursor: false
            }
        }
    }

    Component.onCompleted: Hyprland.refreshToplevels()
    onActiveChanged: if (active) Hyprland.refreshToplevels()

    // Hyprland only refreshes lastIpcObject when asked. Moves, resizes and
    // workspace changes are reflected a moment later.
    Timer {
        interval: 250
        repeat: true
        running: root.active
        onTriggered: {
            Hyprland.refreshToplevels();
            // Resolve the monitor's workspace if the initial IPC state was
            // not ready when this backdrop was created.
            if (root.activeWorkspaceId < 0)
                Hyprland.refreshMonitors();
        }
    }
}
