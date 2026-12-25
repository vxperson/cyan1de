import QtQuick
import Quickshell
import Quickshell.Io

// One-shot signal command against processes_helper.py (term|kill|stop|cont).
// Each start() owns its own process run; the JSON result arrives on finished().
Item {
    id: root

    property var args: []

    signal finished(bool ok, string message)

    readonly property string helperPath: {
        let url = Qt.resolvedUrl("processes_helper.py").toString();
        if (url.indexOf("file://") === 0)
            url = decodeURIComponent(url.substring(7));
        return url;
    }

    function start() {
        if (proc.running)
            proc.running = false;
        proc.command = ["python3", root.helperPath].concat(root.args);
        proc.running = true;
    }

    Process {
        id: proc

        command: []

        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                const raw = text.trim();
                let data = null;
                if (raw.length > 0) {
                    try { data = JSON.parse(raw) } catch (e) { data = null }
                }
                if (data && data.ok === true)
                    root.finished(true, "");
                else if (data && data.error)
                    root.finished(false, String(data.error));
                else
                    root.finished(false, "The helper returned no result");
            }
        }

        stderr: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                const raw = text.trim();
                if (raw.length > 0)
                    console.warn("processes helper:", raw);
            }
        }
    }
}