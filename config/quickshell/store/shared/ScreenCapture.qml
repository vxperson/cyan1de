import QtQuick
import Quickshell.Wayland

// One frozen screenshot of an output for a liquid-glass pane.
//
// The capture is recreated from scratch every time begin() is called. That is
// the important part: a pane must never reuse the frame that was on screen when
// some earlier pane opened, or it would show an old wallpaper, an old
// workspace or an old window layout.
//
// Callers keep their glass surface fully transparent between begin() and the
// captured() signal, so the first frame the compositor delivers cannot contain
// the pane itself. The item is drawn at (-originX, -originY) so its local
// coordinates are screen coordinates, matching GlassSurface.sourceRect.
Item {
    id: root

    property var screen: null
    // Screen position of the parent window's top-left corner.
    property real originX: 0
    property real originY: 0

    readonly property bool hasContent: capture.hasContent
    // The raw item GlassSurface uses as its backdrop. Hide-source works on
    // this item, so do not wrap it in another item for that purpose.
    readonly property Item view: capture

    // Emitted once a fresh frame is available (or the retry limit is hit).
    signal captured()

    // Discard the old frame and ask the compositor for a new one.
    function begin() {
        retry.stop()
        timeout.stop()
        capture.live = false
        capture.captureSource = null
        capture.captureSource = root.screen
        retry.restart()
        if (root.screen)
            timeout.restart()
    }

    // Stop retrying but keep the frozen frame on screen (used while closing).
    function end() {
        retry.stop()
        timeout.stop()
        capture.live = false
    }

    // Drop the capture entirely, releasing its buffers.
    function release() {
        end()
        capture.captureSource = null
    }

    x: -root.originX
    y: -root.originY
    width: root.screen ? root.screen.width : 1
    height: root.screen ? root.screen.height : 1

    ScreencopyView {
        id: capture
        anchors.fill: parent
        opacity: 0.001
        live: false
        paintCursor: false
    }

    // The context created by captureSource requests a frame by itself, but a
    // request can arrive before the item is mapped. Keep asking until the
    // compositor answers instead of revealing an empty pane.
    Timer {
        id: retry
        interval: 30
        repeat: true
        onTriggered: {
            if (capture.hasContent) {
                root.finishCapture()
                return
            }
            if (!root.screen)
                return
            // window.screen can resolve a moment after begin(), so attach the
            // source lazily instead of warning about a missing context.
            if (capture.captureSource !== root.screen) {
                capture.captureSource = root.screen
                timeout.restart()
            } else {
                capture.captureFrame()
            }
        }
    }

    // Never leave a pane hidden forever if the compositor refuses to send a
    // frame. The caller shows its flat fallback instead.
    Timer {
        id: timeout
        interval: 400
        onTriggered: root.notifyTimeout()
    }

    // Reveal the flat pane if the compositor has not answered yet, but keep
    // retrying: a late frame is still delivered and replaces the flat pane.
    function notifyTimeout() {
        root.captured()
    }

    function finishCapture() {
        if (!retry.running && !timeout.running)
            return
        retry.stop()
        timeout.stop()
        root.captured()
    }

    Connections {
        target: view
        function onHasContentChanged() {
            if (capture.hasContent)
                root.finishCapture()
        }
    }
}
