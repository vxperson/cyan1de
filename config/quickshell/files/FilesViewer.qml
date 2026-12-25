import QtQuick
import QtQuick.Layouts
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
    property bool dirty: false
    property bool saving: false
    property string savedText: ""
    property string savingText: ""
    property string saveError: ""
    property string textError: ""
    property int pdfPage: 1
    property int pdfPages: 0
    property string pdfImage: ""
    property bool pdfLoading: false
    property string pdfError: ""
    property string pdfReqPath: ""
    property int pdfReqPage: 0
    property bool maximized: false
    property bool scrubbing: false
    property real scrubValue: 0
    readonly property var media: mediaEngine.item
    readonly property real mediaDuration: root.media ? root.media.duration : 0
    readonly property real mediaPosition: root.media ? root.media.position : 0
    readonly property string mediaSourceUrl: (root.open && root.mediaKind && root.e)
        ? Theme.url(root.e.path) : ""
    readonly property real progressValue: root.scrubbing ? root.scrubValue
        : (root.mediaDuration > 0
            ? Math.max(0, Math.min(1, root.mediaPosition / root.mediaDuration)) : 0)
    signal maximizeRequested()

    readonly property string kind: root.e
        ? Theme.kind(root.e.name, false) : ""
    readonly property bool imageKind: root.kind === "image"
    readonly property bool videoKind: root.kind === "video"
    readonly property bool audioKind: root.kind === "audio"
    readonly property bool mediaKind: root.videoKind || root.audioKind
    readonly property bool pdfKind: root.kind === "pdf"
    readonly property bool codeKind: root.kind === "code"
    readonly property bool editableKind: /\.(txt|md|markdown)$/i.test(
        String(root.e ? root.e.name : ""))
    readonly property bool textKind: root.editableKind || root.codeKind
    readonly property string thumb: root.e && root.fa
        ? (root.fa.thumbs[root.e.path] || "") : ""
    readonly property bool playing: root.media ? root.media.playing : false

    function show(file, silent) {
        if (!file || file.dir)
            return;
        const k = Theme.kind(file.name, false);
        const editable = /\.(txt|md|markdown)$/i.test(String(file.name || ""));
        if (k !== "image" && k !== "video" && k !== "audio" && k !== "pdf" && k !== "code" && !editable)
            return;
        if (!silent)
            SoundFX.enter();
        root.e = file;
        root.open = true;
        root.zoom = 1;
        root.textContent = "";
        root.textReady = false;
        root.dirty = false;
        root.saving = false;
        root.savedText = "";
        root.savingText = "";
        root.saveError = "";
        root.textError = "";
        root.pdfPage = 1;
        root.pdfPages = 0;
        root.pdfImage = "";
        root.pdfLoading = false;
        root.pdfError = "";
        root.pdfReqPath = "";
        root.pdfReqPage = 0;
        root.scrubbing = false;
        root.scrubValue = 0;
        root.load();
    }
    function close() {
        if (root.open)
            SoundFX.button();
        if (root.open && root.editableKind && root.dirty)
            root.saveText(true);
        const holdText = root.editableKind && (root.dirty || root.saving);
        root.open = false;
        if (root.media)
            root.media.stop();
        if (!holdText)
            textFile.path = "";
        root.pdfImage = "";
        root.pdfLoading = false;
        root.scrubbing = false;
    }
    function saveText(quiet) {
        if (!root.e || !root.editableKind || !root.textReady)
            return;
        if (textView.text === root.savedText) {
            root.dirty = false;
            return;
        }
        if (root.saving)
            return;
        if (!quiet)
            SoundFX.apply();
        root.savingText = textView.text;
        root.saving = true;
        root.saveError = "";
        textFile.setText(root.savingText);
    }
    function renderPdf(page) {
        if (!root.e || !root.pdfKind)
            return;
        const path = root.e.path;
        if (root.pdfLoading && root.pdfReqPath === path && root.pdfReqPage === page)
            return;
        root.pdfReqPath = path;
        root.pdfReqPage = page;
        root.pdfLoading = true;
        root.pdfError = "";
        Sys.run(["pdf", path, String(page)], function(r) {
            if (!root.e || root.e.path !== path || !root.pdfKind)
                return;
            root.pdfLoading = false;
            if (!r || r.ok !== true) {
                root.pdfError = (r && r.error) ? r.error : "Could not render this PDF";
                root.pdfImage = "";
                return;
            }
            root.pdfPages = Number(r.pages) || 1;
            root.pdfPage = Number(r.page) || page;
            root.pdfImage = r.path || "";
        });
    }
    function pdfStep(delta) {
        if (!root.pdfKind || root.pdfPages <= 0)
            return;
        const p = root.pdfPage + delta;
        if (p < 1 || p > root.pdfPages)
            return;
        SoundFX.tab();
        root.pdfPage = p;
        root.renderPdf(p);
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
        if (root.media) {
            if (root.playing)
                root.media.pause();
            else
                root.media.play();
        }
    }
    function seekFraction(v) {
        if (!root.mediaKind || !root.open)
            return;
        if (root.mediaDuration <= 0 || !root.media)
            return;
        const f = Math.max(0, Math.min(1, Number(v) || 0));
        root.media.seekTo(f * root.mediaDuration);
    }
    function seekMedia(direction) {
        if (!root.mediaKind || !root.open)
            return;
        if (root.mediaDuration <= 0 || !root.media)
            return;
        const step = Math.max(1000, Math.min(10000, root.mediaDuration * 0.05));
        const target = Math.max(0, Math.min(root.mediaDuration,
            root.mediaPosition + direction * step));
        root.media.seekTo(target);
        SoundFX.key();
    }
    function load() {
        if (!root.e)
            return;
        root.textReady = false;
        root.dirty = false;
        root.saving = false;
        root.savedText = "";
        root.savingText = "";
        root.saveError = "";
        root.textError = "";
        textView.text = "";
        textFile.path = "";
        if (root.editableKind) {
            if (Number(root.e.size) >= 524288)
                root.textError = "This file is too large to edit here";
            else
                textFile.path = root.e.path;
        } else if (root.codeKind) {
            if (Number(root.e.size) >= 524288)
                root.textError = "This file is too large to view here";
            else
                textFile.path = root.e.path;
        }
        if (root.pdfKind)
            root.renderPdf(root.pdfPage || 1);
        else if (root.videoKind && root.thumb === "")
            root.fa.requestThumb(root.e.path);
    }

    onOpenChanged: if (open) root.load()
    onEChanged: if (open) root.load()

    FileView {
        id: textFile
        printErrors: false
        atomicWrites: true
        onPathChanged: {
            root.textReady = false;
            root.dirty = false;
            root.saving = false;
            root.saveError = "";
        }
        onLoaded: {
            if (!root.textKind)
                return;
            const t = text();
            root.savedText = t;
            root.textContent = t;
            textView.text = t;
            root.dirty = false;
            root.textReady = true;
            root.saving = false;
            root.saveError = "";
            root.textError = "";
            if (root.editableKind) {
                Qt.callLater(function() {
                    if (root.open && root.editableKind && root.textReady)
                        textView.forceActiveFocus();
                });
            }
        }
        onLoadFailed: function(error) {
            root.textReady = false;
            root.textError = "Could not read this file";
        }
        onSaved: {
            root.saving = false;
            root.savedText = root.savingText;
            root.dirty = textView.text !== root.savedText;
            if (root.dirty)
                textSaveT.restart();
        }
        onSaveFailed: function(error) {
            root.saving = false;
            root.saveError = "Could not save this file";
        }
    }
    Timer {
        id: textSaveT
        interval: 900
        onTriggered: if (root.open && root.editableKind && root.dirty) root.saveText(true)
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
                        || (root.pdfKind && root.pdfImage !== "" && !root.pdfLoading
                            && mainImage.status === Image.Ready)
                        || (root.videoKind && root.thumb !== ""
                            && mainImage.status === Image.Ready)
                    anchors.fill: parent
                    anchors.margins: 6
                    source: root.open && root.e
                        ? (root.imageKind ? Theme.url(root.e.path)
                            : (root.pdfKind ? (root.pdfImage !== "" ? Theme.url(root.pdfImage) : "")
                                : (root.thumb !== "" ? Theme.url(root.thumb) : "")))
                        : ""
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                    cache: false
                    smooth: true
                    sourceSize.width: 1600
                    sourceSize.height: 1600
                    scale: (root.imageKind || root.pdfKind) ? root.zoom : 1
                    Behavior on scale {
                        enabled: !Theme.motionOff
                        NumberAnimation {
                            duration: Theme.motionFast
                            easing.type: Easing.OutCubic
                        }
                    }
                }
                T {
                    visible: root.open && root.pdfKind && root.pdfLoading
                    anchors.centerIn: parent
                    text: "Rendering page " + root.pdfPage + "…"
                    role: "label"
                    color: Theme.inkVar
                }
                T {
                    visible: root.open && root.pdfKind && !root.pdfLoading && root.pdfError !== ""
                    anchors.centerIn: parent
                    width: Math.min(implicitWidth, parent.width - 32)
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    text: root.pdfError
                    role: "label"
                    color: Theme.inkVar
                }
                // Audio/video engine loads QtMultimedia only when a media
                // file is opened, keeping the Files window lightweight.
                Loader {
                    id: mediaEngine
                    anchors.fill: parent
                    active: root.open && root.mediaKind
                    source: "FilesMediaEngine.qml"
                    onLoaded: {
                        item.sourceUrl = Qt.binding(function() {
                            return root.mediaSourceUrl;
                        });
                        item.videoVisible = Qt.binding(function() {
                            return root.videoKind;
                        });
                    }
                }

                // Basic text editor for .txt / .md files
                Flickable {
                    id: textFlick
                    visible: root.textKind && root.open && root.textReady
                    anchors.fill: parent
                    anchors.margins: 8
                    clip: true
                    contentWidth: width
                    contentHeight: textView.height
                    boundsBehavior: Flickable.StopAtBounds
                    TextEdit {
                        id: textView
                        width: parent.width
                        height: Math.max(implicitHeight, 24)
                        readOnly: !root.editableKind
                        selectByMouse: true
                        activeFocusOnPress: true
                        wrapMode: TextEdit.Wrap
                        textFormat: TextEdit.PlainText
                        font.family: Theme.mono
                        font.pixelSize: 13
                        color: Theme.text
                        selectionColor: Theme.alpha(Theme.primary, 0.4)
                        selectedTextColor: Theme.text
                        onTextChanged: {
                            if (!root.textReady || !root.editableKind)
                                return;
                            if (text === root.savedText) {
                                root.dirty = false;
                            } else {
                                root.dirty = true;
                                textSaveT.restart();
                            }
                        }
                        Keys.onPressed: function(event) {
                            if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_S) {
                                root.saveText(false);
                                event.accepted = true;
                            }
                        }
                    }
                }
                T {
                    visible: root.open && root.textKind && !root.textReady && root.textError === ""
                    anchors.centerIn: parent
                    text: "Loading…"
                    role: "label"
                    color: Theme.inkVar
                }
                T {
                    visible: root.open && root.textKind && root.textError !== ""
                    anchors.centerIn: parent
                    width: Math.min(implicitWidth, parent.width - 32)
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    text: root.textError
                    role: "label"
                    color: Theme.inkVar
                }

                // Audio / fallback card
                Column {
                    visible: root.open && !root.imageKind && !root.videoKind
                        && !root.textKind && !root.pdfKind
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

                // Wheel zoom for images/PDFs, wheel seek for video/audio
                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.NoButton
                    enabled: root.open && (root.imageKind || root.pdfKind || root.mediaKind)
                    onWheel: function(wheel) {
                        if (root.mediaKind) {
                            if (wheel.angleDelta.y !== 0)
                                root.seekMedia(wheel.angleDelta.y > 0 ? 1 : -1);
                        } else {
                            root.zoom = Math.max(0.4, Math.min(6,
                                root.zoom + (wheel.angleDelta.y > 0 ? 0.15 : -0.15)));
                        }
                        wheel.accepted = true;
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

                    Item {
                        id: progressWrap
                        Layout.fillWidth: true
                        Layout.preferredHeight: 20
                        visible: root.mediaKind && root.open

                        readonly property real pad: 8
                        readonly property real trackW: Math.max(1, width - pad * 2)
                        readonly property real knobSize: 14

                        WavyProgress {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.leftMargin: progressWrap.pad
                            anchors.rightMargin: progressWrap.pad
                            anchors.verticalCenter: parent.verticalCenter
                            height: 10
                            value: root.progressValue
                            active: root.playing && !root.scrubbing
                            wave: Theme.m3Expressive
                            reducedMotion: Theme.reducedMotion
                            performanceMode: Theme.performanceMode
                            trackThickness: Theme.m3Expressive ? 3 : 6
                            amplitude: 2.2
                            wavelength: 14
                            activeColor: Theme.primary
                            trackColor: Theme.surfaceContainerHighest
                            showEndStop: Theme.m3Expressive
                            showEdge: false
                        }
                        Rectangle {
                            id: progressKnob
                            width: progressWrap.knobSize
                            height: progressWrap.knobSize
                            radius: Theme.sq ? 0 : (width / 2)
                            anchors.verticalCenter: parent.verticalCenter
                            x: progressWrap.pad + progressWrap.trackW * root.progressValue - width / 2
                            color: Theme.primary
                            border.width: 2
                            border.color: Theme.surfaceHigh
                            visible: root.mediaDuration > 0
                            scale: progressMouse.pressed ? 1.2 : 1
                            Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                        }
                        MouseArea {
                            id: progressMouse
                            anchors.fill: parent
                            enabled: root.mediaDuration > 0
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            preventStealing: true
                            function valueAt(mx) {
                                return Math.max(0, Math.min(1,
                                    (mx - progressWrap.pad) / progressWrap.trackW))
                            }
                            onPressed: function(m) {
                                root.scrubbing = true
                                root.scrubValue = valueAt(m.x)
                                root.seekFraction(root.scrubValue)
                                SoundFX.key()
                            }
                            onPositionChanged: function(m) {
                                if (!pressed || !root.scrubbing)
                                    return
                                const v = valueAt(m.x)
                                if (Math.abs(v - root.scrubValue) > 0.0001) {
                                    root.scrubValue = v
                                    root.seekFraction(v)
                                    SoundFX.key()
                                }
                            }
                            onReleased: function(m) {
                                if (!root.scrubbing)
                                    return
                                root.scrubValue = valueAt(m.x)
                                root.seekFraction(root.scrubValue)
                                root.scrubbing = false
                                SoundFX.button()
                            }
                            onCanceled: root.scrubbing = false
                            onWheel: function(wheel) {
                                if (wheel.angleDelta.y !== 0)
                                    root.seekMedia(wheel.angleDelta.y > 0 ? 1 : -1)
                                wheel.accepted = true
                            }
                        }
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
                        T {
                            visible: root.pdfKind
                            Layout.leftMargin: 4
                            text: "Page"
                            role: "small"
                            color: Theme.inkVar
                        }
                        IconBtn {
                            visible: root.pdfKind
                            icon: "chevron_left"
                            tip: "Previous page"
                            iconSize: 18
                            enabledBtn: root.pdfPage > 1
                            sound: "none"
                            onClicked: root.pdfStep(-1)
                        }
                        T {
                            visible: root.pdfKind
                            text: root.pdfPages > 0 ? root.pdfPage + " / " + root.pdfPages : "…"
                            role: "small"
                            color: Theme.inkVar
                        }
                        IconBtn {
                            visible: root.pdfKind
                            icon: "chevron_right"
                            tip: "Next page"
                            iconSize: 18
                            enabledBtn: root.pdfPages === 0 || root.pdfPage < root.pdfPages
                            sound: "none"
                            onClicked: root.pdfStep(1)
                        }
                        IconBtn {
                            visible: root.imageKind || root.pdfKind
                            icon: "minus"
                            tip: "Zoom out"
                            iconSize: 18
                            onClicked: root.zoom = Math.max(0.4, root.zoom - 0.2)
                        }
                        IconBtn {
                            visible: root.imageKind || root.pdfKind
                            icon: "plus"
                            tip: "Zoom in"
                            iconSize: 18
                            onClicked: root.zoom = Math.min(6, root.zoom + 0.2)
                        }
                        IconBtn {
                            visible: (root.imageKind || root.pdfKind) && Math.abs(root.zoom - 1) > 0.01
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
                        T {
                            visible: root.editableKind
                            role: "small"
                            color: root.saveError !== "" ? Theme.error : (root.dirty ? Theme.primary : Theme.inkVar)
                            text: root.saving ? "Saving…" : (root.saveError !== "" ? "Save failed" : (root.dirty ? "Unsaved" : "Saved"))
                        }
                        IconBtn {
                            visible: root.editableKind
                            icon: "save"
                            tip: "Save (Ctrl+S)"
                            iconSize: 18
                            enabledBtn: root.textReady && !root.saving && root.dirty
                            onClicked: root.saveText(false)
                        }

                        IconBtn {
                            icon: root.maximized ? "fullscreen_exit" : "fullscreen"
                            tip: root.maximized ? "Restore viewer" : "Maximize viewer"
                            iconSize: 18
                            onClicked: root.maximizeRequested()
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
