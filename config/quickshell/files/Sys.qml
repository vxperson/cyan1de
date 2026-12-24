pragma Singleton
import Quickshell
import QtQuick

// Runs the cyan1de Files helper and small desktop commands for the app.
Singleton {
    id: s
    readonly property string home: Quickshell.env("HOME") || ""
    readonly property string helper: {
        let url = Qt.resolvedUrl("files_helper.py").toString();
        if (url.indexOf("file://") === 0)
            url = decodeURIComponent(url.substring(7));
        return url;
    }
    property Component jobC: Component { Job { } }
    function run(args, done, prog) {
        const j = jobC.createObject(s, {
            command: ["python3", helper].concat(args),
            done: done || null,
            prog: prog || null
        });
        j.running = true;
        return j;
    }
    function sh(script, args) {
        Quickshell.execDetached(["bash", "-c", script, "_"].concat(args || []));
    }
    function open(path) {
        Quickshell.execDetached(["xdg-open", path]);
    }
    function app(name, paths) {
        if (name === "files") {
            const p = paths && paths.length > 0 ? paths[0] : "";
            Quickshell.execDetached([
                s.home + "/.config/quickshell/files/toggle.sh",
                p
            ]);
        }
    }
    function savePrefs(name, obj) {
        run(["prefs", name, "set", JSON.stringify(obj)]);
    }
}
