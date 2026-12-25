import QtQuick
import Quickshell
import Quickshell.Io
import "shared"

// cyan1de Processes — a task manager in a regular desktop window. Same shell
// pattern as cyan1de Files and cyan1de Store: FloatingWindow, IpcHandler and
// an asynchronously loaded app item.
ShellRoot {
    id: root

    property bool quitting: false

    function ensureVisible() {
        const wasHidden = !window.visible || window.minimized;
        window.visible = true;
        window.minimized = false;
        focusTimer.restart();
        focusProc.running = true;
        if (wasHidden)
            SoundFX.openCloseApplet();
    }

    function open() {
        if (root.quitting)
            return;
        root.ensureVisible();
    }

    function close() {
        if (root.quitting)
            return;
        root.quitting = true;
        SoundFX.openCloseApplet();
        window.visible = false;
        Qt.callLater(Qt.quit);
    }

    function toggle() {
        root.open();
    }

    Timer {
        id: focusTimer
        interval: 40
        onTriggered: if (loader.item) loader.item.forceActiveFocus()
    }
    Process {
        id: focusProc
        command: ["hyprctl", "eval",
            'hl.dispatch(hl.dsp.focus({ window = "class:org.quickshell" }))']
    }

    Component.onCompleted: {
        SoundFX.openCloseApplet();
        window.visible = true;
    }

    IpcHandler {
        target: "processes"

        function open(): void { root.open() }
        function close(): void { root.close() }
        function toggle(): void { root.toggle() }
    }

    FloatingWindow {
        id: window

        visible: true
        title: "cyan1de Processes"
        color: Theme.surface
        implicitWidth: 1180
        implicitHeight: 760
        minimumSize: Qt.size(720, 460)
        onClosed: root.close()

        Rectangle {
            id: frame
            anchors.fill: parent
            color: Theme.surface

            Loader {
                id: loader
                anchors.fill: parent
                asynchronous: true
                source: "ProcessesApp.qml"
                onLoaded: {
                    item.closeRequested.connect(root.close);
                    item.forceActiveFocus();
                }
            }

            Overlay {
                anchors.fill: parent
                z: 1000
            }
        }
    }
}