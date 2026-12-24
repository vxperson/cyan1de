import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "shared"

// cyan1de Files — the all-in-one cyan1de explorer.
ShellRoot {
    id: root

    readonly property string home: Quickshell.env("HOME") || ""
    property bool shown: false
    property bool closing: false
    property real reveal: 0
    readonly property string launchPath: Quickshell.env("CYAN_FILES_START") || ""
    property string startPath: ""
    property string pendingPath: ""
    property bool launchConsumed: false

    function open() {
        if (root.shown && !root.closing) {
            focusTimer.restart();
            return;
        }
        exitTimer.stop();
        root.closing = false;
        root.shown = true;
        root.startPath = root.pendingPath !== ""
            ? root.pendingPath : (root.launchConsumed ? "" : root.launchPath);
        if (root.pendingPath !== "" || !root.launchConsumed)
            root.launchConsumed = true;
        root.pendingPath = "";
        if (Theme.glassEnabled) {
            root.reveal = 0;
            backdrop.begin();
            glassGuard.restart();
        } else {
            root.reveal = 1;
        }
        SoundFX.openCloseApplet();
        focusTimer.restart();
    }
    function close() {
        if (!root.shown || root.closing)
            return;
        root.closing = true;
        glassGuard.stop();
        root.reveal = 0;
        SoundFX.openCloseApplet();
        exitTimer.restart();
    }
    function toggle() {
        if (root.shown && !root.closing)
            root.close();
        else
            root.open();
    }
    function openPath(path) {
        root.pendingPath = String(path || "");
        root.startPath = root.pendingPath;
        if (root.shown && !root.closing && loader.item) {
            root.pendingPath = "";
            loader.item.pendingSelect = root.startPath;
            const slash = root.startPath.replace(/\/+$/, "").lastIndexOf("/");
            const dir = root.startPath.indexOf("/") === 0 && slash >= 0
                ? (slash === 0 ? "/" : root.startPath.substring(0, slash)) : root.home;
            loader.item.go(dir);
            if (root.startPath !== "") {
                loader.item.pendingSelect = root.startPath;
                loader.item.afterLoad();
            }
            return;
        }
        root.open();
    }

    Timer {
        id: exitTimer
        interval: Theme.motionBase + 30
        onTriggered: {
            root.shown = false;
            root.closing = false;
        }
    }
    Timer {
        id: focusTimer
        interval: 50
        onTriggered: {
            if (loader.item && loader.item.forceActiveFocus)
                loader.item.forceActiveFocus();
        }
    }
    Timer {
        id: glassGuard
        interval: 260
        onTriggered: if (root.shown) root.reveal = 1
    }

    Component.onCompleted: Qt.callLater(root.open)

    IpcHandler {
        target: "files"

        function open(): void { root.open() }
        function close(): void { root.close() }
        function toggle(): void { root.toggle() }
        function openPath(path: string): void { root.openPath(path) }
    }

    PanelWindow {
        id: window

        visible: root.shown
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        exclusiveZone: 0
        color: "transparent"
        focusable: true

        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "quickshell-files-surface"
        WlrLayershell.keyboardFocus: root.shown
            ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        Rectangle {
            anchors.fill: parent
            color: "#000000"
            opacity: 0.46 * root.reveal
        }

        MouseArea {
            anchors.fill: parent
            onClicked: root.close()
        }

        DesktopBackdrop {
            id: backdrop
            screen: window.screen
            wallpaperSource: Theme.resolvedWallpaper.length > 0
                ? "file://" + Theme.resolvedWallpaper : ""
            wallpaperMode: Theme.wallpaperMode
            backgroundColor: Theme.bg
            opacity: 0.001
            active: root.shown && Theme.glassEnabled && !root.closing
            onCaptured: {
                glassGuard.stop();
                if (root.shown && !root.closing)
                    root.reveal = 1;
            }
        }

        Rectangle {
            id: card

            anchors.centerIn: parent
            width: Math.min(parent.width - 48, 1360)
            height: Math.min(parent.height - 44, 900)
            radius: Theme.cardRadius + 4
            color: Theme.glassEnabled ? "transparent" : Theme.surface
            border.width: 1
            border.color: Theme.glassEnabled
                ? "transparent" : Theme.border
            clip: true

            opacity: root.reveal
            scale: Theme.motionEnterScale
                + (1 - Theme.motionEnterScale) * root.reveal
            transform: Translate {
                y: -(1 - root.reveal) * Theme.motionEnterOffset
            }

            GlassSurface {
                anchors.fill: parent
                z: -1
                radius: card.radius
                active: Theme.glassEnabled
                backdrop: backdrop
                hideBackdrop: false
                sourceRect: Qt.rect(card.x, card.y, card.width, card.height)
                margin: 48
                pad: 10
                blur: Theme.glassPaneBlur
                tint: Theme.glassPaneTint
                tintColor: Theme.surface
                lighten: 0
                grain: 0
                lift: Theme.glassPaneLift
                strength: Theme.glassPaneStrength
                dark: !Theme.lightMode
                fallbackColor: Qt.rgba(Theme.surface.r, Theme.surface.g,
                    Theme.surface.b, 0.94)
            }

            Loader {
                id: loader
                anchors.fill: parent
                active: root.shown
                asynchronous: true
                source: "FilesApp.qml"
                onLoaded: {
                    item.start(root.startPath !== "" ? [root.startPath] : []);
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
