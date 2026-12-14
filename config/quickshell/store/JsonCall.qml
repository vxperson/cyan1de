import QtQuick
import Quickshell
import Quickshell.Io

// One-shot JSON request to backend/store.py. Each call owns its own process,
// so a newer search can destroy an older one without racing a restart. The
// process is only used for list/detail commands; package actions use the
// long-lived streaming process in shell.qml.
Item {
    id: root

    property var args: []
    property string stdinPayload: ""
    property bool sendStdin: false

    signal finished(var data)
    signal failed(string message)

    readonly property string backendPath: {
        let url = Qt.resolvedUrl("backend/store.py").toString();
        if (url.indexOf("file://") === 0)
            url = decodeURIComponent(url.substring(7));
        return url;
    }

    property bool done: false

    function start() {
        if (done)
            return;
        const command = ["python3", root.backendPath].concat(root.args);
        proc.command = command;
        proc.running = true;
    }

    function finishWith(data, error) {
        if (root.done)
            return;
        root.done = true;
        if (error)
            root.failed(String(error));
        else
            root.finished(data);
        Qt.callLater(function () {
            if (root)
                root.destroy();
        });
    }

    Process {
        id: proc

        command: []
        stdinEnabled: root.sendStdin

        onStarted: {
            if (root.sendStdin)
                write(root.stdinPayload + "\n");
        }

        onExited: exitGuard.restart()

        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                const raw = text.trim();
                if (raw.length === 0) {
                    root.finishWith(null, "The backend returned no data");
                    return;
                }
                let data = null;
                try {
                    data = JSON.parse(raw);
                } catch (e) {
                    root.finishWith(null, "The backend returned invalid JSON");
                    return;
                }
                if (data && data.error)
                    root.finishWith(null, String(data.error));
                else
                    root.finishWith(data, "");
            }
        }

        stderr: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                const raw = text.trim();
                if (raw.length > 0)
                    console.warn("store backend:", raw);
            }
        }
    }

    Timer {
        id: exitGuard
        interval: 400
        onTriggered: {
            if (!root.done)
                root.finishWith(null, "The backend exited before returning data");
        }
    }
}
