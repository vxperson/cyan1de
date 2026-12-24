import QtQuick
import QtQuick.Layouts
import QtMultimedia
import Quickshell.Io
import "shared"

// Right-side viewer dock: preview on top, transport/controller bar on the
// bottom. Double-clicking a file in cyan1de Files opens it here.
Item {
    id: root

    property var fa: null
    property var e: null
    property bool open: false
    property real zoom: 1
    property string textContent: ""
    property bool textReady: false

    readonly property string kind: root.e
        ? Theme.kind(root.e.name, false) : ""
    readonly property bool imageKind: root.kind === "image"
    readonly property bool videoKind: root.kind === "video"
    readonly property bool audioKind: root.kind === "audio"
    readonly property bool mediaKind: root.videoKind || root.audioKind
    readonly property bool pdfKind: root.kind === "pdf"
    readonly property bool textKind: root.kind === "code"
        || root.kind === "doc"
        || (root.kind === "other" && root.e && Number(root.e.size) < 65536)
    readonly property string thumb: root.e && root.fa
        ? (root.fa.thumbs[root.e.path] || "") : ""
    readonly property bool playing:
        mediaPlayer.playbackState === MediaPlayer.PlayingState

    function show(file, silent) {
        if (!file || file.dir)
            return;
        const k = Theme.kind(file.name, false);
        if (k !== "image" && k !== "video" && k !== "audio")
            return;
        if (!silent)
            SoundFX.enter();
        root.e = file;
        root.open = true;
        root.zoom = 1;
        root.textContent = "";
        root.textReady = false;
        root.load();
    }
    function close() {
        if (root.open)
            SoundFX.button();
        root.open = false;
        mediaPlayer.stop();
        mediaPlayer.source = "";
        textFile.path = "";
    }
    function step(delta) {
        if (!root.fa || !root.e)
            return;
        let index = root.fa.indexOf(root.e.path);
        for (let n = 0; n < root.fa.count; n++) {
            index = (index + delta + root.fa.count) % root.fa.count;
            const entry = root.fa.at(index);
            if (entry && !entry.dir) {
                SoundFX.tab();
                root.fa.selectOnly(index);
                root.show(entry, true);
                return;
            }
        }
    }
    function togglePlay() {
        if (!root.mediaKind)
            return;
        SoundFX.toggle(!root.playing);
        if (root.playing)
            mediaPlayer.pause();
        else
            mediaPlayer.play();
    }
    function load() {
        if (!root.e)
            return;
        textFile.path = "";
        if (root.mediaKind) {
            mediaPlayer.source = Theme.url(root.e.path);
        } else {
            mediaPlayer.stop();
            mediaPlayer.source = "";
        }
        if (root.textKind && Number(root.e.size) < 524288)
            textFile.path = root.e.path;
        if ((root.videoKind || root.pdfKind) && root.thumb === "")
            root.fa.requestThumb(root.e.path);
    }

    onOpenChanged: if (open) root.load()
    onEChanged: if (open) root.load()

    AudioOutput {
        id: audioOut
        volume: 0.8
        muted: false
    }
    MediaPlayer {
        id: mediaPlayer
        audioOutput: audioOut
        videoOutput: videoOut
        onErrorOccurred: function(error, errorString) {
            if (errorString && errorString.length > 0)
                console.warn("cyan1de Files viewer:", errorString);
        }
    }
    FileView {
        id: textFile
        printErrors: false
        onPathChanged: root.textReady = false
        onLoaded: {
            root.textContent = text().substring(0, 60000);
            root.textReady = true;
        }
        onLoadFailed: root.textReady = false
    }

    Rectangle {
        visible: root.open
        anchors.fill: parent
        anchors.leftMargin: 10
        anchors.rightMargin: 10
        anchors.topMargin: 6
        anchors.bottomMargin: 6
        radius: Theme.cardRadius
        color: Theme.surfaceLow
        border.width: 1
        border.color: Theme.border
        clip: true

        // M3 Expressive: subtle cycling shape in the preview corner.
        M3AnimatedShape {
            visible: Theme.m3Expressive && root.open
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.rightMargin: 12
            anchors.topMargin: 10
            width: 74
            height: 74
            opacity: 0.30
            kinds: ["cookie", "flower", "clover", "daisy", "scallop"]
            cycleInterval: 6200
            animate: Theme.m3Expressive && root.open && !Theme.motionOff
            color: Theme.withAlpha(Theme.primary, 0.10)
            line: Theme.withAlpha(Theme.primary, 0.20)
            lineWidth: 1
            RotationAnimator on rotation {
                from: 0
                to: 360
                duration: 90000
                loops: Animation.Infinite
                running: Theme.m3Expressive && root.open && !Theme.motionOff
            }
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 10
            spacing: 8

            Item {
                id: preview
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true

                // Image / PDF preview
                Image {
                    id: mainImage
                    visible: (root.imageKind && mainImage.status === Image.Ready)
                        || (root.pdfKind && root.thumb !== "")
                    anchors.fill: parent
                    anchors.margins: 6
                    source: root.open && root.e
                        ? (root.imageKind ? Theme.url(root.e.path)
                            : (root.thumb !== "" ? Theme.url(root.thumb) : ""))
                        : ""
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                    cache: false
                    smooth: true
                    sourceSize.width: 1600
                    sourceSize.height: 1600
                    scale: root.imageKind ? root.zoom : 1
                    Behavior on scale {
                        enabled: !Theme.motionOff
                        NumberAnimation {
                            duration: Theme.motionFast
                            easing.type: Easing.OutCubic
                        }
                    }
                }
                // Video output
                VideoOutput {
                    id: videoOut
                    visible: root.videoKind && root.open
                    anchors.fill: parent
                    anchors.margins: 6
                    fillMode: VideoOutput.PreserveAspectFit
                }

                // Text preview
                Flickable {
                    visible: root.textKind && root.open
                    anchors.fill: parent
                    anchors.margins: 8
                    clip: true
                    contentWidth: width
                    contentHeight: textView.implicitHeight
                    boundsBehavior: Flickable.StopAtBounds
                    TextEdit {
                        id: textView
                        width: parent.width
                        readOnly: true
                        selectByMouse: true
                        wrapMode: TextEdit.Wrap
                        textFormat: TextEdit.PlainText
                        font.family: Theme.mono
                        font.pixelSize: 12
                        color: Theme.text
                        text: root.textReady
                            ? root.textContent
                            : (root.textKind ? "Loading…" : "")
                    }
                }

                // Audio / fallback card
                Column {
                    visible: root.open && !root.imageKind && !root.videoKind
                        && !root.textKind && !(root.pdfKind && root.thumb !== "")
                    anchors.centerIn: parent
                    spacing: 12
                    Item {
                        width: 150
                        height: 150
                        anchors.horizontalCenter: parent.horizontalCenter

                        M3AnimatedShape {
                            anchors.fill: parent
                            visible: Theme.m3Expressive
                            kinds: ["cookie", "flower", "clover", "scallop", "blob"]
                            cycleInterval: 4600
                            animate: Theme.m3Expressive && root.open && !Theme.motionOff
                            color: Theme.withAlpha(Theme.primary, 0.16)
                            line: Theme.withAlpha(Theme.primary, 0.35)
                            lineWidth: 1.2
                            RotationAnimator on rotation {
                                from: 0
                                to: 360
                                duration: 50000
                                loops: Animation.Infinite
                                running: Theme.m3Expressive && root.open && !Theme.motionOff
                            }
                        }
                        Rectangle {
                            visible: !Theme.m3Expressive
                            anchors.fill: parent
                            anchors.margins: 10
                            radius: Theme.cardRadius
                            color: Theme.surfaceAlt
                            border.width: 1
                            border.color: Theme.border
                        }
                        FileTile {
                            visible: !Theme.m3Expressive
                            anchors.centerIn: parent
                            width: 112
                            height: 112
                            path: root.e ? root.e.path : ""
                            name: root.e ? root.e.name : ""
                            isDir: false
                            thumb: root.thumb
                        }
                        Ic {
                            anchors.centerIn: parent
                            visible: Theme.m3Expressive
                            name: root.audioKind ? "music_note" : Theme.kindIcon(root.kind)
                            size: 54
                            color: root.audioKind ? Theme.primary : Theme.kindColor(root.kind)
                        }
                    }
                    T {
                        anchors.horizontalCenter: parent.horizontalCenter
                        role: "label"
                        color: Theme.inkVar
                        text: root.e ? Theme.size(Number(root.e.size)) : ""
                    }
                }

                // Wheel zoom for images
                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.NoButton
                    enabled: root.imageKind && root.open
                    onWheel: function(wheel) {
                        root.zoom = Math.max(0.4, Math.min(6,
                            root.zoom + (wheel.angleDelta.y > 0 ? 0.15 : -0.15)));
                    }
                }
            }

            // Controller on the bottom of the viewer
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 68
                radius: Theme.controlRadius
                color: Theme.surfaceAlt
                border.width: 1
                border.color: Theme.border

                ColumnLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 8
                    anchors.topMargin: 6
                    anchors.bottomMargin: 5
                    spacing: 4

                    WavyProgress {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 10
                        visible: root.mediaKind && root.open
                        value: mediaPlayer.duration > 0
                            ? Math.max(0, Math.min(1,
                                mediaPlayer.position / mediaPlayer.duration)) : 0
                        active: root.playing
                        wave: Theme.m3Expressive
                        reducedMotion: Theme.reducedMotion
                        performanceMode: Theme.performanceMode
                        trackThickness: Theme.m3Expressive ? 3 : 3
                        amplitude: 2.2
                        wavelength: 14
                        activeColor: Theme.primary
                        trackColor: Theme.surfaceContainerHighest
                        showEndStop: Theme.m3Expressive
                        showEdge: false
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 4

                        IconBtn {
                            icon: "chevron_left"
                            tip: "Previous file"
                            iconSize: 19
                            sound: "none"
                            onClicked: root.step(-1)
                        }
                        IconBtn {
                            visible: root.mediaKind
                            icon: root.playing ? "pause" : "play_arrow"
                            tip: root.playing ? "Pause" : "Play"
                            iconSize: 22
                            kind: "filled"
                            sound: "none"
                            onClicked: root.togglePlay()
                        }
                        IconBtn {
                            icon: "chevron_right"
                            tip: "Next file"
                            iconSize: 19
                            sound: "none"
                            onClicked: root.step(1)
                        }
                        IconBtn {
                            visible: root.imageKind
                            icon: "minus"
                            tip: "Zoom out"
                            iconSize: 18
                            onClicked: root.zoom = Math.max(0.4, root.zoom - 0.2)
                        }
                        IconBtn {
                            visible: root.imageKind
                            icon: "plus"
                            tip: "Zoom in"
                            iconSize: 18
                            onClicked: root.zoom = Math.min(6, root.zoom + 0.2)
                        }
                        IconBtn {
                            visible: root.imageKind && Math.abs(root.zoom - 1) > 0.01
                            icon: "fit_screen"
                            tip: "Fit"
                            iconSize: 18
                            onClicked: root.zoom = 1
                        }

                        T {
                            Layout.fillWidth: true
                            Layout.leftMargin: 4
                            role: "small"
                            color: Theme.inkVar
                            elide: Text.ElideMiddle
                            text: root.e ? root.e.name : ""
                        }

                        IconBtn {
                            icon: "open_in_new"
                            tip: "Open externally"
                            iconSize: 18
                            enabledBtn: root.e !== null
                            onClicked: if (root.e) Sys.open(root.e.path)
                        }
                        IconBtn {
                            icon: "close"
                            tip: "Close viewer (Esc)"
                            iconSize: 18
                            sound: "none"
                            onClicked: root.close()
                        }
                    }
                }
            }
        }
    }
}
