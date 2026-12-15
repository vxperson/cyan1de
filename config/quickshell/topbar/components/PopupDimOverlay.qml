import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

// Dims a topbar PopupWindow from inside its own surface. Topbar popups are
// separate xdg popup surfaces mapped after the full-screen dimmer, so the
// full-screen overlay cannot cover them. Input passes through because the
// rectangle is disabled.
Rectangle {
    id: root

    readonly property string monitorName: Hyprland.focusedMonitor
        ? Hyprland.focusedMonitor.name : ""
    property int level: 100
    property real reveal: 1
    // Attached popups have a concave shape, so the dimmer follows the same
    // outline instead of painting a plain rectangle over the transparent
    // corners where the popup meets the bar.
    property bool attached: false
    property string attachEdge: "top"
    property int filletRadius: 0
    property int cornerRadius: 0
    property int wrapWidth: 0
    // Hidden popups still exist as QML objects. Only poll while this overlay's
    // own popup is actually on screen; otherwise every popup would spawn a
    // hyprctl process twice per second in the background.
    property bool active: true
    readonly property real dimAlpha: Math.max(0, Math.min(0.95, (100 - level) / 100))

    anchors.fill: parent
    color: root.attached ? "transparent" : "black"
    opacity: root.dimAlpha * root.reveal
    visible: root.dimAlpha > 0
    enabled: false
    z: 1000

    AttachedPopupShape {
        anchors.fill: parent
        visible: root.attached
        edge: root.attachEdge
        filletRadius: root.filletRadius
        cornerRadius: root.cornerRadius
        fillColor: "black"
        wrapColor: "black"
        wrapWidth: root.wrapWidth
    }

    FileView {
        id: brightnessFile
        path: (Quickshell.env("HOME") || "") + "/.config/quickshell/soft-brightness.json"
        preload: true
        blockLoading: true
        printErrors: false
        onLoadedChanged: if (loaded && root.active) root.reload()
    }

    Timer {
        interval: 500
        repeat: true
        running: root.active
        onTriggered: root.reload()
    }

    onActiveChanged: {
        if (root.active)
            root.reload();
    }
    onMonitorNameChanged: if (root.active) root.reload()

    function reload() {
        try {
            brightnessFile.reload();
            const parsed = JSON.parse(brightnessFile.text());
            const value = parsed[root.monitorName];
            root.level = typeof value === "number"
                ? Math.max(0, Math.min(100, Math.round(value)))
                : 100;
        } catch (e) {
            // Keep the last good value if the file is mid-write or missing.
        }
    }

    Component.onCompleted: if (root.active) root.reload()
}
