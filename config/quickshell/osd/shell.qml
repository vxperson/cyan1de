import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Pipewire
import Quickshell.Wayland
import "shared"

// Replacement for swayosd: volume/microphone/brightness feedback.
// Volume and microphone changes are observed from Pipewire, brightness is
// polled from the backlight sysfs attribute (sysfs does not support inotify).
ShellRoot {
    id: osd

    property string kind: "volume"
    property real value: 0
    property bool muted: false
    property bool shown: false
    property real reveal: 0
    property bool closing: false
    property bool glassCaptured: false
    property bool ready: false
    property real revealFrom: 0
    property real revealTo: 0
    property real revealStarted: 0
    property bool revealAnimating: false
    property real revealTickerValue: 0

    // Follow Hyprland's focused monitor, mapped to the matching Quickshell
    // screen. The window's own `screen` is unreliable while it is hidden, and
    // pinning to the first screen puts the OSD on the wrong display.
    readonly property var focusedScreen: {
        const monitor = Hyprland.focusedMonitor;
        const name = monitor ? monitor.name : "";
        const screens = Quickshell.screens;
        for (let i = 0; i < screens.length; i++) {
            if (screens[i].name === name)
                return screens[i];
        }
        return screens.length > 0 ? screens[0] : null;
    }

    // The animation driver advances per frame in this Quickshell build, so a
    // plain tween runs faster on high-refresh monitors. Use the animation only
    // as a frame ticker and derive progress from real elapsed time instead.
    NumberAnimation {
        id: revealTicker
        target: osd
        property: "revealTickerValue"
        from: 0
        to: 1
        duration: 60000
        loops: Animation.Infinite
        running: osd.revealAnimating
    }

    onRevealTickerValueChanged: {
        if (!osd.revealAnimating)
            return;

        const elapsed = Date.now() - osd.revealStarted;
        const t = Math.min(1, elapsed / Theme.motionSlow);
        let eased = 1 - Math.pow(1 - t, 3);
        if (Theme.m3Expressive && !Theme.motionOff
                && osd.revealTo > osd.revealFrom) {
            const c1 = 1.18;
            const c3 = c1 + 1;
            const u = t - 1;
            eased = 1 + c3 * u * u * u + c1 * u * u;
        }
        osd.reveal = osd.revealFrom
            + (osd.revealTo - osd.revealFrom) * eased;

        if (t < 1)
            return;

        osd.reveal = osd.revealTo;
        osd.revealAnimating = false;
        if (osd.revealTo <= 0) {
            osd.shown = false;
            osd.closing = false;
            osd.glassCaptured = false;
            glassCapture.release();
        }
    }

    function animateReveal(to) {
        if (Math.abs(osd.reveal - to) < 0.001) {
            osd.reveal = to;
            return;
        }
        osd.revealFrom = osd.reveal;
        osd.revealTo = to;
        osd.revealStarted = Date.now();
        osd.revealAnimating = true;
    }

    property string backlightDir: ""
    property int maxRaw: 0
    property int lastRaw: -1

    property string kbdDir: ""
    property int kbdMaxRaw: 0
    property int kbdLastRaw: -1

    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var source: Pipewire.defaultAudioSource
    readonly property var sinkAudio: sink ? sink.audio : null
    readonly property var sourceAudio: source ? source.audio : null

    readonly property color tone: kind === "brightness"
        ? Theme.yellow
        : (kind === "kbd"
            ? Theme.mauve
            : (kind === "mic" ? Theme.accentAlt : Theme.accent))

    readonly property string glyph: {
        if (kind === "brightness")
            return "󰃠";
        if (kind === "kbd")
            return "󰌌";
        if (kind === "mic")
            return muted ? "󰍭" : "󰍬";
        if (muted || value <= 0.01)
            return "󰖁";
        return value < 0.5 ? "󰖀" : "󰕾";
    }

    readonly property string valueText: muted ? "Muted" : Math.round(value * 100) + "%"

    function present() {
        closing = false;
        const wasShown = shown && reveal > 0.001;
        shown = true;
        hideTimer.restart();

        // While the OSD was hidden the first frame has to be captured before
        // the card is drawn, or the glass would contain the card itself.
        if (Theme.glassEnabled && !wasShown) {
            beginGlass();
            return;
        }

        if (reveal < 1)
            animateReveal(1);
        else
            reveal = 1;
    }

    function beginGlass() {
        if (!Theme.glassEnabled) {
            reveal = 1;
            return;
        }
        const wasVisible = reveal > 0.01;
        reveal = 0;
        glassSettleTimer.stop();
        glassCapture.end();
        glassCaptured = false;
        // A fresh open can capture immediately; the window is still
        // hidden. Only a surface that was already visible needs one
        // presented frame with the old content cleared first, or the
        // capture would contain the surface itself.
        // 50 ms lets the compositor map the transparent surface; an
        // already-visible surface needs a little longer to clear.
        glassSettleTimer.interval = wasVisible ? 100 : 50;
        glassSettleTimer.restart();
    }

    function startGlassCapture() {
        glassSettleTimer.stop();
        glassCapture.begin();
    }

    function primeGlass() {
        glassSettleTimer.stop();
        if (closing || !shown)
            return;
        glassCaptured = true;
        if (reveal < 1)
            animateReveal(1);
        else
            reveal = 1;
    }

    function flash(nextKind) {
        if (nextKind === "volume") {
            if (!sinkAudio)
                return;
            kind = "volume";
            value = sinkAudio.volume;
            muted = sinkAudio.muted;
        } else if (nextKind === "mic") {
            if (!sourceAudio)
                return;
            kind = "mic";
            value = sourceAudio.volume;
            muted = sourceAudio.muted;
        }

        present();
    }

    function flashBrightness(percent) {
        kind = "brightness";
        value = Math.max(0, Math.min(1, percent / 100));
        muted = false;
        present();
    }

    function flashKeyboard(percent) {
        kind = "kbd";
        value = Math.max(0, Math.min(1, percent / 100));
        muted = false;
        present();
    }

    function pollBrightness() {
        if (backlightDir === "")
            return;

        brightnessFile.reload();
        const raw = parseInt(brightnessFile.text(), 10);
        if (isNaN(raw))
            return;

        if (maxRaw <= 0) {
            maxFile.reload();
            const max = parseInt(maxFile.text(), 10);
            if (!isNaN(max) && max > 0)
                maxRaw = max;
        }

        if (maxRaw > 0 && lastRaw >= 0 && raw !== lastRaw)
            flashBrightness(Math.round(raw / maxRaw * 100));

        lastRaw = raw;
    }

    function pollKeyboard() {
        if (kbdDir === "")
            return;

        kbdFile.reload();
        const raw = parseInt(kbdFile.text(), 10);
        if (isNaN(raw))
            return;

        if (kbdMaxRaw <= 0) {
            kbdMaxFile.reload();
            const max = parseInt(kbdMaxFile.text(), 10);
            if (!isNaN(max) && max > 0)
                kbdMaxRaw = max;
        }

        if (kbdMaxRaw > 0 && kbdLastRaw >= 0 && raw !== kbdLastRaw)
            flashKeyboard(Math.round(raw / kbdMaxRaw * 100));

        kbdLastRaw = raw;
    }

    // Keep the audio nodes bound so their volume/mute changes are visible.
    PwObjectTracker {
        objects: [Pipewire.defaultAudioSink, Pipewire.defaultAudioSource]
    }

    Timer {
        interval: 1200
        running: true
        onTriggered: osd.ready = true
    }

    Timer {
        id: hideTimer
        interval: 1400
        onTriggered: {
            osd.closing = true;
            glassSettleTimer.stop();
            glassCapture.end();
            osd.glassCaptured = false;
            if (osd.reveal > 0) {
                osd.animateReveal(0);
            } else {
                osd.shown = false;
                osd.closing = false;
                glassCapture.release();
            }
        }
    }

    Connections {
        target: osd.ready ? osd.sinkAudio : null

        function onVolumeChanged() {
            if (osd.sinkAudio)
                osd.flash("volume");
        }

        function onMutedChanged() {
            if (osd.sinkAudio)
                osd.flash("volume");
        }
    }

    Connections {
        target: osd.ready ? osd.sourceAudio : null

        function onVolumeChanged() {
            if (osd.sourceAudio)
                osd.flash("mic");
        }

        function onMutedChanged() {
            if (osd.sourceAudio)
                osd.flash("mic");
        }
    }

    Process {
        id: backlightProbe
        command: ["sh", "-c", "ls /sys/class/backlight 2>/dev/null | head -n1"]

        stdout: StdioCollector {
            onStreamFinished: {
                const name = text.trim();
                if (name.length > 0)
                    osd.backlightDir = "/sys/class/backlight/" + name;
            }
        }

        Component.onCompleted: running = true
    }

    FileView {
        id: brightnessFile
        path: osd.backlightDir === "" ? "" : osd.backlightDir + "/brightness"
        preload: true
        blockLoading: true
        printErrors: false
    }

    FileView {
        id: maxFile
        path: osd.backlightDir === "" ? "" : osd.backlightDir + "/max_brightness"
        preload: true
        blockLoading: true
        printErrors: false
    }

    Process {
        id: kbdProbe
        command: ["sh", "-c", "ls /sys/class/leds 2>/dev/null | grep -i kbd_backlight | head -n1"]

        stdout: StdioCollector {
            onStreamFinished: {
                const name = text.trim();
                if (name.length > 0)
                    osd.kbdDir = "/sys/class/leds/" + name;
            }
        }

        Component.onCompleted: running = true
    }

    FileView {
        id: kbdFile
        path: osd.kbdDir === "" ? "" : osd.kbdDir + "/brightness"
        preload: true
        blockLoading: true
        printErrors: false
    }

    FileView {
        id: kbdMaxFile
        path: osd.kbdDir === "" ? "" : osd.kbdDir + "/max_brightness"
        preload: true
        blockLoading: true
        printErrors: false
    }

    Timer {
        interval: 200
        repeat: true
        running: osd.backlightDir !== "" || osd.kbdDir !== ""
        onTriggered: {
            osd.pollBrightness();
            osd.pollKeyboard();
        }
    }

    PanelWindow {
        id: window

        visible: osd.shown
        screen: osd.focusedScreen
        anchors {
            bottom: true
            left: true
        }
        margins {
            left: osd.focusedScreen
                ? Math.max(0, (osd.focusedScreen.width - 340) / 2)
                : 0
        }
        implicitWidth: 340
        implicitHeight: 150
        // Global position of this small layer surface, used to line the
        // screen capture up with the real output.
        readonly property int glassOriginX: window.screen
            ? Math.round((window.screen.width - window.width) / 2) : 0
        readonly property int glassOriginY: window.screen
            ? Math.round(window.screen.height - window.height) : 0
        exclusiveZone: 0
        color: "transparent"
        focusable: false

        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "quickshell-osd"

        Loader {
            anchors.fill: card
            opacity: osd.reveal
            z: 1000
            source: "SoftwareDimOverlay.qml"
            onLoaded: item.radius = Qt.binding(function() { return card.radius; })
        }

        // Screen capture behind the card. The OSD window is only as large as
        // the card, so the capture item is screen-sized and offset by the
        // window's global position. The card is transparent until the first
        // frame arrives (see present()), keeping the glass free of itself.
        ScreenCapture {
            id: glassCapture
            screen: window.screen
            originX: window.glassOriginX
            originY: window.glassOriginY
            onCaptured: osd.primeGlass()
        }

        Timer {
            id: glassSettleTimer
            interval: 100
            onTriggered: osd.startGlassCapture()
        }

        // Turning the setting on while this surface is already open must hide
        // it for one capture frame, otherwise the frozen backdrop would contain
        // the surface itself.
        Connections {
            target: Theme
            function onGlassEnabledChanged() {
                if (Theme.glassEnabled && osd.shown && !osd.closing) {
                    osd.beginGlass();
                } else if (!Theme.glassEnabled && !osd.closing) {
                    glassSettleTimer.stop();
                    glassCapture.release();
                    osd.glassCaptured = false;
                    osd.reveal = 1;
                }
            }
        }

        Rectangle {
            anchors.fill: card
            anchors.margins: -1
            radius: card.radius + 1
            color: "#55000000"
            opacity: osd.reveal
            z: -1
        }

        Rectangle {
            id: card

            width: 340
            height: 52
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 56

            radius: Theme.panelRadius
            color: Theme.panelFill(Theme.surface, "osd")
            border.width: Theme.glassEnabled ? 0 : 1
            border.color: Theme.border

            Rectangle {
                anchors.fill: parent
                radius: card.radius
                visible: Theme.glassEnabled && !glassCapture.hasContent
                color: Qt.rgba(Theme.surface.r, Theme.surface.g, Theme.surface.b, 0.9)
                z: -2
            }

            GlassSurface {
                anchors.fill: parent
                radius: card.radius
                active: Theme.glassEnabled && glassCapture.hasContent
                backdrop: glassCapture.view
                sourceRect: {
                    const p = card.mapToItem(window.contentItem, 0, 0);
                    return Qt.rect(window.glassOriginX + p.x,
                        window.glassOriginY + p.y, card.width, card.height);
                }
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
                fallbackColor: Qt.rgba(Theme.surface.r, Theme.surface.g, Theme.surface.b, 0.9)
                z: -1
            }

            opacity: Math.min(1, osd.reveal)
            scale: Theme.m3Expressive
                ? 0.9 + 0.1 * Math.min(1, osd.reveal) : 1
            // Travel the full card height plus its bottom margin so the OSD
            // enters from below the screen edge and retracts back down when
            // the hide timer fires.
            transform: Translate {
                y: (1 - osd.reveal) * (card.height + card.anchors.bottomMargin)
            }

            Behavior on color { ColorAnimation { duration: Theme.motionFast } }
            Behavior on border.color { ColorAnimation { duration: Theme.motionFast } }

            Item {
                anchors.fill: parent
                anchors.margins: 14

                Item {
                    id: iconBadge
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    width: Theme.m3Expressive ? 36 : iconText.implicitWidth
                    height: Theme.m3Expressive ? 36 : iconText.implicitHeight

                    M3AnimatedShape {
                        anchors.fill: parent
                        visible: Theme.m3Expressive
                        kinds: osd.kind === "brightness"
                            ? ["sun8", "cookie", "daisy", "star4"]
                            : (osd.kind === "kbd"
                                ? ["clover", "scallop", "cookie", "blob"]
                                : ["cookie", "flower", "blob", "scallop"])
                        cycleInterval: 4200
                        animate: Theme.m3Expressive && osd.shown
                            && !osd.closing && !Theme.motionOff
                        color: Theme.withAlpha(osd.tone, 0.20)
                        line: Theme.withAlpha(osd.tone, 0.45)
                        lineWidth: 1.2
                        RotationAnimator on rotation {
                            from: 0
                            to: 360
                            duration: 42000
                            loops: Animation.Infinite
                            running: Theme.m3Expressive && osd.shown
                                && !osd.closing && !Theme.motionOff
                        }
                    }

                    Text {
                        id: iconText
                        anchors.centerIn: parent
                        text: osd.glyph
                        font.family: Theme.font
                        font.pixelSize: Theme.m3Expressive ? 18 : 20
                        color: osd.tone
                    }
                }

                Text {
                    id: valueLabel
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    text: osd.valueText
                    font.family: Theme.mono
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                    color: osd.muted ? Theme.red : Theme.text
                }

                WavyProgress {
                    id: track
                    anchors.left: iconBadge.right
                    anchors.leftMargin: 12
                    anchors.right: valueLabel.left
                    anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    height: Theme.m3Expressive ? 14 : 6
                    value: osd.value
                    active: osd.shown && !osd.closing && !osd.muted
                    wave: Theme.m3Expressive
                    reducedMotion: Theme.reducedMotion
                    performanceMode: Theme.performanceMode
                    settleDuration: Theme.motionBase
                    animateValue: Theme.m3Expressive
                    valueDuration: Theme.m3Expressive ? Theme.motionSpringBase : 0
                    valueEasing: Theme.m3Expressive ? Theme.springEasing : Easing.OutCubic
                    valueOvershoot: 1.0
                    trackThickness: Theme.m3Expressive ? 4 : 6
                    amplitude: 3
                    wavelength: 18
                    activeColor: osd.muted ? Theme.dim : osd.tone
                    trackColor: Theme.m3Expressive
                        ? Theme.surfaceContainerHighest : Theme.surfaceAlt
                    showEdge: Theme.m3Expressive
                    edgeColor: Theme.outlineVariant
                    showEndStop: Theme.m3Expressive && !osd.muted
                }
            }
        }
    }
}
