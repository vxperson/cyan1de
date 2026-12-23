import QtQuick
import Quickshell
import Quickshell.Wayland
import "shared"

// Fullscreen region picker. It freezes the target output with ScreencopyView,
// writes one full-frame PNG, and hands that frame plus the crop rect straight
// to the editor. The editor crops on display and on export, so releasing the
// mouse does not wait for a second crop pass.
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

    property string fullPath: ""

    readonly property string runtimeDir: Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"

    visible: overlay.active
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

    // The surface may not be mapped yet when the shortcut fires. Keep asking
    // for a frame until the screencopy source reports content.
    Timer {
        id: captureRetry
        interval: 50
        repeat: true
        running: overlay.active && !frozen.hasContent && !overlay.busy
        onTriggered: frozen.captureFrame()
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

    function fail(body: string): void {
        overlay.notify("Screenshot failed", body, "critical");
        overlay.removeFile(overlay.fullPath);
        overlay.fullPath = "";
        overlay.busy = false;
        overlay.resetSelection();
        ScreenshotService.clear();
    }

    function grab(rect: rect): void {
        if (overlay.busy || !frozen.hasContent)
            return;

        const sourceW = frozen.sourceSize.width;
        const sourceH = frozen.sourceSize.height;
        if (sourceW < 1 || sourceH < 1) {
            overlay.fail("The captured frame has no size.");
            return;
        }

        // Hide the picker chrome on the same frame as the release. The frame
        // itself stays frozen while it is being written.
        overlay.busy = true;

        // Crop coordinates follow the screencopy buffer, not the logical size
        // of the panel, so fractional monitor scaling stays exact.
        const ratio = sourceW / Math.max(1, overlay.width);
        const cropX = Math.max(0, Math.min(sourceW - 1, Math.round(rect.x * ratio)));
        const cropY = Math.max(0, Math.min(sourceH - 1, Math.round(rect.y * ratio)));
        const cropW = Math.max(1, Math.min(sourceW - cropX,
            Math.round(rect.width * ratio)));
        const cropH = Math.max(1, Math.min(sourceH - cropY,
            Math.round(rect.height * ratio)));

        overlay.removeFile(overlay.fullPath);
        overlay.fullPath = overlay.tempPath();
        const full = overlay.fullPath;
        const monitor = overlay.screen.name;

        const started = frozen.grabToImage(function (result) {
            if (!result || !result.saveToFile(full)) {
                overlay.fail("Could not read the captured frame.");
                return;
            }

            overlay.fullPath = "";
            overlay.busy = false;
            overlay.resetSelection();
            ScreenshotEditor.open(full, sourceW, sourceH, monitor,
                cropX, cropY, cropW, cropH);
            ScreenshotService.clear();
        }, Qt.size(sourceW, sourceH));

        if (!started)
            overlay.fail("Could not grab the captured frame.");
    }

    function syncRequest(): void {
        overlay.busy = false;
        overlay.chromeReveal = 0;
        overlay.resetSelection();
        if (!overlay.active) {
            overlay.removeFile(overlay.fullPath);
            overlay.fullPath = "";
            frozen.captureSource = null;
            captureRetry.stop();
            return;
        }

        frozen.captureSource = overlay.screen;
        captureRetry.restart();
        Qt.callLater(function () {
            if (overlay.active)
                frozen.captureFrame();
        });
    }

    onActiveChanged: overlay.syncRequest()
    onRequestChanged: overlay.syncRequest()

    ScreencopyView {
        id: frozen

        anchors.fill: parent
        live: false
        paintCursor: false
        visible: overlay.active

        onHasContentChanged: {
            if (hasContent && overlay.active && !overlay.busy) {
                selectionArea.forceActiveFocus();
                overlay.startChromeReveal();
            }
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
        visible: overlay.active && frozen.hasContent && !overlay.busy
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
        visible: overlay.active && frozen.hasContent && !overlay.busy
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
        visible: overlay.active && frozen.hasContent && !overlay.busy
            && overlay.selW > 0 && overlay.selH > 0
    }

    Text {
        visible: overlay.active && frozen.hasContent && !overlay.busy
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
        enabled: overlay.active && frozen.hasContent && !overlay.busy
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
