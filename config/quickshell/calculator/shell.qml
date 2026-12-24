import QtQuick
import Quickshell
import Quickshell.Io
import "shared"

// cyan1de Calculator — regular desktop window app.
ShellRoot {
    id: root
    property bool quitting: false

    function open() {
        if (root.quitting)
            return;
        window.visible = true;
        window.minimized = false;
        focusTimer.restart();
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
        if (window.visible && !root.quitting)
            root.close();
        else
            root.open();
    }

    Timer {
        id: focusTimer
        interval: 40
        onTriggered: if (calc) calc.forceActiveFocus()
    }

    Component.onCompleted: {
        SoundFX.openCloseApplet();
        focusTimer.restart();
    }

    IpcHandler {
        target: "calc"

        function open(): void { root.open() }
        function close(): void { root.close() }
        function toggle(): void { root.toggle() }
    }

    FloatingWindow {
        id: window
        visible: true
        title: "cyan1de Calculator"
        color: Theme.surface
        implicitWidth: 430
        implicitHeight: 720
        minimumSize: Qt.size(340, 640)
        onClosed: root.close()

        Calculator {
            id: calc
            anchors.fill: parent
            hostWindow: window
            onCloseRequested: root.close()
        }
    }
}
