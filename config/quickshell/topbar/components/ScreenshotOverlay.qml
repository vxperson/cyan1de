import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "shared"

// Fullscreen region picker. It freezes the target output with a one-frame
// wf-recorder PNG capture and shows that file as a plain Image, which works in
// both the software and OpenGL renderers (ScreencopyView textures are not
// rendered by Qt Quick's software scene graph). The full frame plus crop rect
// are handed straight to the editor; the editor crops on display and export,
// so releasing the mouse does not wait for a second crop pass.
PanelWindow {
    id: overlay

    required property var screen
    property var request: null

    readonly property bool active: request !== null && request.screenName === overlay.screen.name

    property bool busy: false
    property bool dragging: false
    property point dragStart: Qt.point(0, 0)
    property int selX: 0
    property int selY: 0
    property int selW: 0
    property int selH: 0

    property bool locking: false
    property rect lockRect: Qt.rect(0, 0, 0, 0)
    property real chromeReveal: 0
    property real selectionOpacity: selW > 0 && selH > 0 ? 1 : 0
    property real lockPulse: 0

    readonly property bool motionOff: Theme.motionOff
    readonly property int revealDuration: motionOff ? 1
        : (Theme.m3Expressive ? Theme.motionBase : Theme.motionFast)
    readonly property int lockDuration: motionOff ? 0
        : (Theme.m3Expressive ? Theme.motionBase : Theme.motionFast)

    // Full-frame capture produced by wf-recorder. Qt Quick's software scene
    // graph cannot render ScreencopyView textures, so the frozen frame is
    // grabbed by the external helper and shown as a plain Image instead.
    property string captureTarget: ""
    property string capturePath: ""
    property bool capturePending: false
    property int captureSerial: 0
    property string captureError: ""
    readonly property bool hasFrame: frozen.status === Image.Ready
        && frozen.implicitWidth > 0 && frozen.implicitHeight > 0

    readonly property string runtimeDir: Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"

    visible: overlay.active && overlay.capturePath.length > 0
        && !overlay.capturePending
    color: "transparent"
    focusable: overlay.active

    WlrLayershell.namespace: "quickshell:screenshot"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
    exclusionMode: ExclusionMode.Ignore

    anchors {
        left: true
        right: true
        top: true
        bottom: true
    }

    function notify(summary: string, body: string, urgency: string): void {
        Quickshell.execDetached(["notify-send", "-u", urgency || "normal",
            "-a", "cyan1de", summary, body]);
    }

    function removeFile(path: string): void {
        if (path)
            Quickshell.execDetached(["rm", "-f", path]);
    }

    function resetSelection(): void {
        overlay.dragging = false;
        overlay.locking = false;
        overlay.lockPulse = 0;
        lockTimer.stop();
        lockAnim.stop();
        overlay.selX = 0;
        overlay.selY = 0;
        overlay.selW = 0;
        overlay.selH = 0;
    }

    function startChromeReveal(): void {
        if (!overlay.active)
            return;
        if (overlay.motionOff) {
            overlay.chromeReveal = 1;
            return;
        }
        overlay.chromeReveal = 0;
        chromeRevealFrame.restart();
    }

    function updateSelection(a: point, b: point): void {
        const left = Math.max(0, Math.min(overlay.width, Math.min(a.x, b.x)));
        const top = Math.max(0, Math.min(overlay.height, Math.min(a.y, b.y)));
        const right = Math.max(0, Math.min(overlay.width, Math.max(a.x, b.x)));
        const bottom = Math.max(0, Math.min(overlay.height, Math.max(a.y, b.y)));
        overlay.selX = Math.round(left);
        overlay.selY = Math.round(top);
        overlay.selW = Math.round(right - left);
        overlay.selH = Math.round(bottom - top);
    }

    function tempPath(): string {
        return overlay.runtimeDir + "/cyan1de-shot-" + Date.now()
            + "-" + Math.floor(Math.random() * 1000000) + ".png";
    }

    function cancelCapture(): void {
        overlay.captureSerial++;
        overlay.capturePending = false;
        if (captureProc.running)
            captureProc.running = false;
        overlay.removeFile(overlay.captureTarget);
        overlay.captureTarget = "";
        overlay.removeFile(overlay.capturePath);
        overlay.capturePath = "";
    }

    function startCapture(): void {
        overlay.cancelCapture();
        overlay.captureSerial++;
        overlay.captureError = "";
        const path = overlay.tempPath();
        overlay.captureTarget = path;
        overlay.capturePending = true;
        captureProc.serial = overlay.captureSerial;
        // The "@hflip" label stops wf-recorder from rotating frames that
        // Hyprland already delivers upright (see capture/common.sh).
        captureProc.command = [
            "wf-recorder", "--no-dmabuf", "-o", overlay.screen.name,
            "-F", "null@hflip", "-c", "png", "-f", path
        ];
        captureProc.running = true;
    }

    function fail(body: string): void {
        overlay.notify("Screenshot failed", body, "critical");
        overlay.cancelCapture();
        overlay.busy = false;
        overlay.resetSelection();
        ScreenshotService.clear();
    }

    function grab(rect: rect): void {
        if (overlay.busy || !overlay.hasFrame)
            return;

        const sourceW = frozen.implicitWidth;
        const sourceH = frozen.implicitHeight;
        if (sourceW < 1 || sourceH < 1) {
            overlay.fail("The captured frame has no size.");
            return;
        }

        overlay.busy = true;

        // Crop coordinates follow the captured frame's pixel dimensions, not
        // the logical size of the panel, so fractional monitor scaling stays
        // exact.
        const ratio = sourceW / Math.max(1, overlay.width);
        const cropX = Math.max(0, Math.min(sourceW - 1, Math.round(rect.x * ratio)));
        const cropY = Math.max(0, Math.min(sourceH - 1, Math.round(rect.y * ratio)));
        const cropW = Math.max(1, Math.min(sourceW - cropX,
            Math.round(rect.width * ratio)));
        const cropH = Math.max(1, Math.min(sourceH - cropY,
            Math.round(rect.height * ratio)));

        const full = overlay.capturePath;
        const monitor = overlay.screen.name;
        // Hand the temporary PNG over to the editor before clearing the
        // picker request so syncRequest does not delete it.
        overlay.capturePath = "";
        overlay.busy = false;
        overlay.resetSelection();
        ScreenshotEditor.open(full, sourceW, sourceH, monitor,
            cropX, cropY, cropW, cropH);
        ScreenshotService.clear();
    }

    function syncRequest(): void {
        overlay.busy = false;
        overlay.chromeReveal = 0;
        overlay.resetSelection();
        overlay.cancelCapture();
        overlay.captureError = "";
        if (!overlay.active)
            return;
        overlay.startCapture();
    }

    onActiveChanged: overlay.syncRequest()
    onRequestChanged: overlay.syncRequest()

    Process {
        id: captureProc
        property int serial: 0
        running: false
        command: []
        stdout: StdioCollector {
            waitForEnd: true
        }
        stderr: StdioCollector {
            waitForEnd: true
            onStreamFinished: overlay.captureError = text.trim()
        }
        onExited: function (exitCode) {
            if (captureProc.serial !== overlay.captureSerial)
                return;
            if (!overlay.active || !overlay.capturePending)
                return;
            overlay.capturePending = false;
            if (exitCode !== 0) {
                overlay.fail("Could not capture the screen.");
                return;
            }
            overlay.capturePath = overlay.captureTarget;
            overlay.captureTarget = "";
        }
    }

    // Plain Image works under both the software and OpenGL renderers.
    Image {
        id: frozen

        anchors.fill: parent
        source: overlay.capturePath.length > 0
            ? "file://" + overlay.capturePath : ""
        fillMode: Image.Stretch
        smooth: true
        cache: false
        asynchronous: false
        visible: overlay.active && overlay.capturePath.length > 0

        onStatusChanged: {
            if (status === Image.Error && overlay.active
                    && overlay.capturePath.length > 0 && !overlay.busy)
                overlay.fail("Could not read the captured frame.");
        }
    }

    onHasFrameChanged: {
        if (overlay.hasFrame && overlay.active && !overlay.busy) {
            selectionArea.forceActiveFocus();
            overlay.startChromeReveal();
        } else if (!overlay.hasFrame) {
            overlay.chromeReveal = 0;
        }
    }

    Behavior on chromeReveal {
        enabled: !overlay.motionOff
        NumberAnimation {
            duration: overlay.revealDuration
            easing.type: Easing.OutCubic
        }
    }
    Behavior on selectionOpacity {
        enabled: !overlay.motionOff
        NumberAnimation {
            duration: overlay.revealDuration
            easing.type: Easing.OutCubic
        }
    }

    Rectangle {
        anchors.fill: parent
        color: "#000000"
        opacity: 0.38 * overlay.chromeReveal
        visible: overlay.active && overlay.hasFrame && !overlay.busy
    }

    Rectangle {
        id: selectionGlow
        x: overlay.selX
        y: overlay.selY
        width: overlay.selW
        height: overlay.selH
        color: "transparent"
        border.width: 4 + overlay.lockPulse * 3
        border.color: Theme.accent
        opacity: overlay.selectionOpacity * (0.14 + overlay.lockPulse * 0.36)
        visible: overlay.active && overlay.hasFrame && !overlay.busy
            && overlay.selW > 0 && overlay.selH > 0
    }

    Rectangle {
        x: overlay.selX
        y: overlay.selY
        width: overlay.selW
        height: overlay.selH
        color: "transparent"
        border.width: 2 + overlay.lockPulse * 0.8
        border.color: Theme.accent
        opacity: overlay.selectionOpacity
        visible: overlay.active && overlay.hasFrame && !overlay.busy
            && overlay.selW > 0 && overlay.selH > 0
    }

    Text {
        visible: overlay.active && overlay.hasFrame && !overlay.busy
            && overlay.selW > 0 && overlay.selH > 0
        x: Math.max(8, Math.min(overlay.width - implicitWidth - 8, overlay.selX))
        y: overlay.selY > 28
            ? overlay.selY - 24 : Math.min(overlay.height - implicitHeight - 4, overlay.selY + 6)
        text: overlay.selW + " × " + overlay.selH
        font.family: Theme.mono
        font.pixelSize: Theme.barFontSize
        font.weight: Font.DemiBold
        color: Theme.accentSoft
        opacity: overlay.selectionOpacity
        z: 2
    }

    // Next-frame reveal kick: FrameAnimation fires on the first rendered
    // frame instead of waiting a hardcoded 16ms timer.
    FrameAnimation {
        id: chromeRevealFrame
        running: false
        onTriggered: {
            running = false;
            if (overlay.active)
                overlay.chromeReveal = 1;
        }
    }

    SequentialAnimation {
        id: lockAnim
        NumberAnimation {
            target: overlay
            property: "lockPulse"
            from: 0
            to: 1
            duration: Math.max(1, overlay.lockDuration)
            easing.type: Easing.OutCubic
        }
    }

    Timer {
        id: lockTimer
        interval: overlay.lockDuration + 20
        repeat: false
        onTriggered: {
            if (!overlay.locking)
                return;
            const rect = overlay.lockRect;
            overlay.locking = false;
            overlay.grab(rect);
        }
    }

    MouseArea {
        id: selectionArea

        anchors.fill: parent
        enabled: overlay.active && overlay.hasFrame && !overlay.busy
            && !overlay.locking
        hoverEnabled: true
        cursorShape: Qt.CrossCursor
        focus: enabled
        z: 3

        onPressed: mouse => {
            overlay.lockPulse = 0;
            overlay.dragStart = Qt.point(mouse.x, mouse.y);
            overlay.dragging = true;
            overlay.updateSelection(overlay.dragStart, overlay.dragStart);
        }

        onPositionChanged: mouse => {
            if (overlay.dragging)
                overlay.updateSelection(overlay.dragStart, Qt.point(mouse.x, mouse.y));
        }

        onReleased: mouse => {
            if (!overlay.dragging)
                return;

            overlay.dragging = false;
            overlay.updateSelection(overlay.dragStart, Qt.point(mouse.x, mouse.y));

            if (overlay.selW < 4 || overlay.selH < 4) {
                overlay.notify("Screenshot cancelled", "The selected region was too small.", "normal");
                ScreenshotService.clear();
                return;
            }

            const rect = Qt.rect(overlay.selX, overlay.selY,
                overlay.selW, overlay.selH);
            if (overlay.motionOff || overlay.lockDuration <= 0) {
                overlay.grab(rect);
                return;
            }
            overlay.lockRect = rect;
            overlay.locking = true;
            overlay.lockPulse = 0;
            lockAnim.restart();
            lockTimer.restart();
        }

        Keys.onPressed: event => {
            if (event.key !== Qt.Key_Escape)
                return;
            event.accepted = true;
            SoundFX.button();
            if (overlay.locking) {
                overlay.locking = false;
                lockTimer.stop();
                lockAnim.stop();
                overlay.lockPulse = 0;
                selectionArea.forceActiveFocus();
                return;
            }
            ScreenshotService.clear();
        }
    }
}
