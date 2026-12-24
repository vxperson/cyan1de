import QtQuick
import Quickshell
import Quickshell.Io
import "shared"

// cyan1de Files — the all-in-one cyan1de explorer, in a regular desktop window.
ShellRoot {
    id: root

    readonly property string home: Quickshell.env("HOME") || ""
    readonly property string launchPath: Quickshell.env("CYAN_FILES_START") || ""
    property string startPath: launchPath
    property string pendingPath: ""
    property bool quitting: false

    function focusWindow() {
        if (window.visible)
            focusProc.running = true;
    }
    function ensureVisible() {
        const wasHidden = !window.visible || window.minimized;
        window.visible = true;
        window.minimized = false;
        focusTimer.restart();
        focusWindow();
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
    function goTo(path) {
        const target = String(path || "");
        if (target === "" || !loader.item)
            return;
        root.startPath = target;
        loader.item.pendingSelect = target;
        loader.item.pendingOpen = target;
        const slash = target.replace(/\/+$/, "").lastIndexOf("/");
        const dir = target.indexOf("/") === 0 && slash >= 0
            ? (slash === 0 ? "/" : target.substring(0, slash)) : root.home;
        if (loader.item.mode !== "folder" || loader.item.cur !== dir)
            loader.item.go(dir);
        loader.item.pendingSelect = target;
        loader.item.afterLoad();
    }
    function openPath(path) {
        root.pendingPath = String(path || "");
        if (root.quitting)
            return;
        root.open();
        if (loader.item && root.pendingPath !== "") {
            const target = root.pendingPath;
            root.pendingPath = "";
            root.goTo(target);
        }
    }

    Timer {
        id: focusTimer
        interval: 40
        onTriggered: {
            if (loader.item && loader.item.forceActiveFocus)
                loader.item.forceActiveFocus();
        }
    }
    Process {
        id: focusProc
        command: ["hyprctl", "eval",
            'hl.dispatch(hl.dsp.focus({ window = "class:org.quickshell" }))']
    }

    Component.onCompleted: {
        SoundFX.openCloseApplet();
        focusTimer.restart();
    }

    IpcHandler {
        target: "files"

        function open(): void { root.open() }
        function close(): void { root.close() }
        function toggle(): void { root.toggle() }
        function openPath(path: string): void { root.openPath(path) }
    }

    FloatingWindow {
        id: window

        visible: true
        title: loader.item ? loader.item.title : "cyan1de Files"
        color: Theme.surface
        implicitWidth: 1240
        implicitHeight: 800
        minimumSize: Qt.size(760, 500)
        onClosed: root.close()

        Rectangle {
            id: frame
            anchors.fill: parent
            color: Theme.surface

            Loader {
                id: loader
                anchors.fill: parent
                asynchronous: true
                source: "FilesApp.qml"
                onLoaded: {
                    item.closeRequested.connect(root.close);
                    item.start(root.startPath !== "" ? [root.startPath] : []);
                    if (root.pendingPath !== "") {
                        const target = root.pendingPath;
                        root.pendingPath = "";
                        root.goTo(target);
                    }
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
