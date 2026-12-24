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
        focusWindow();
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

            // ---------------------------------------------------- window title bar
            Rectangle {
                id: titleBar
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                height: 44
                color: Theme.surfaceLow
                z: 10

                MouseArea {
                    id: titleDrag
                    property real pressX: 0
                    property real pressY: 0
                    property bool moving: false
                    anchors.fill: parent
                    acceptedButtons: Qt.LeftButton
                    onPressed: function(m) {
                        titleDrag.pressX = m.x;
                        titleDrag.pressY = m.y;
                        titleDrag.moving = false;
                    }
                    onPositionChanged: function(m) {
                        if (!pressed || titleDrag.moving)
                            return;
                        if (Math.abs(m.x - titleDrag.pressX) + Math.abs(m.y - titleDrag.pressY) > 4) {
                            titleDrag.moving = true;
                            window.startSystemMove();
                        }
                    }
                    onReleased: titleDrag.moving = false
                    onDoubleClicked: window.maximized = !window.maximized
                }

                Row {
                    anchors.left: parent.left
                    anchors.leftMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 10

                    Item {
                        width: 24
                        height: 24
                        anchors.verticalCenter: parent.verticalCenter
                        FolderGlyph {
                            anchors.centerIn: parent
                            width: 22
                            height: 18
                        }
                    }
                    T {
                        anchors.verticalCenter: parent.verticalCenter
                        text: loader.item ? loader.item.title : "cyan1de Files"
                        role: "title"
                        font.pixelSize: 14
                        font.weight: 550
                        color: Theme.ink
                    }
                }

                Row {
                    anchors.right: parent.right
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2

                    WinBtn {
                        glyph: "window_minimize"
                        label: "Minimize"
                        onActivated: window.minimized = true
                    }
                    WinBtn {
                        glyph: window.maximized ? "window_restore" : "window_maximize"
                        label: window.maximized ? "Restore" : "Maximize"
                        onActivated: window.maximized = !window.maximized
                    }
                    WinBtn {
                        glyph: "window_close"
                        label: "Close"
                        danger: true
                        onActivated: root.close()
                    }
                }

                Rectangle {
                    anchors.bottom: parent.bottom
                    width: parent.width
                    height: 1
                    color: Theme.outlineVariant
                }
            }

            Item {
                id: content
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: titleBar.bottom
                anchors.bottom: parent.bottom

                Loader {
                    id: loader
                    anchors.fill: parent
                    asynchronous: true
                    source: "FilesApp.qml"
                    onLoaded: {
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

        component WinBtn: Rectangle {
            id: wb
            property string glyph: ""
            property string label: ""
            property bool danger: false
            signal activated()
            width: 32
            height: 32
            radius: Theme.sq ? 0 : 16
            color: ma.containsMouse
                ? (wb.danger ? Theme.withAlpha(Theme.error, 0.18) : Theme.surfaceHigh)
                : "transparent"
            Behavior on color { ColorAnimation { duration: 120 } }
            Ic {
                anchors.centerIn: parent
                name: wb.glyph
                size: 16
                color: ma.containsMouse && wb.danger ? Theme.error : Theme.inkVar
            }
            MouseArea {
                id: ma
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: wb.activated()
            }
        }
    }
}
