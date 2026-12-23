import QtQuick
import Quickshell
import Quickshell.Wayland
import "shared"

// Fullscreen screenshot editor. The captured image sits above a docked bottom
// toolbar that holds every annotation and completion control, so the canvas
// stays unobstructed and commands stay reachable on every screen edge.
PanelWindow {
    id: window

    required property var screen
    property var request: null

    readonly property bool active: request !== null && request.screenName === window.screen.name
    readonly property string imagePath: active ? String(request.path || "") : ""
    readonly property int fullWidth: active ? Math.max(1, Number(request.width) || 1) : 1
    readonly property int fullHeight: active ? Math.max(1, Number(request.height) || 1) : 1
    readonly property int cropX: active ? Math.max(0, Number(request.cropX) || 0) : 0
    readonly property int cropY: active ? Math.max(0, Number(request.cropY) || 0) : 0
    readonly property int imageWidth: active ? Math.max(1, Number(request.cropW) || 1) : 1
    readonly property int imageHeight: active ? Math.max(1, Number(request.cropH) || 1) : 1

    property string tool: "brush"
    property string selectedColor: "#e5484d"
    property int thickness: 5
    property var strokes: []
    property var currentStroke: null
    property bool busy: false
    property bool closing: false
    property real overlayReveal: 0
    property real dockReveal: 0
    property var pendingCloseCallback: null

    readonly property string home: Quickshell.env("HOME") || ""
    readonly property string finishScript: home + "/.config/quickshell/screenshot/finish.sh"
    readonly property string runtimeDir: Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"

    readonly property bool motionOff: Theme.motionOff
    readonly property bool m3: Theme.m3Expressive
    readonly property int margin: Math.max(10, Math.min(24,
        Math.round(Math.min(window.width, window.height) * 0.018)))
    // Keep the dock clear of the panel when it is anchored on the bottom or
    // side edges; top/other edges only need the normal outer margin.
    readonly property int safeLeft: (Theme.barEdge === "left"
        ? Theme.barHeight + 10 : 0) + margin
    readonly property int safeRight: (Theme.barEdge === "right"
        ? Theme.barHeight + 10 : 0) + margin
    readonly property int safeTop: (Theme.barEdge === "top"
        ? Theme.barHeight + 10 : 0) + margin
    readonly property int safeBottom: (Theme.barEdge === "bottom"
        ? Theme.barHeight + 10 : 0) + margin

    readonly property int revealDuration: motionOff ? 1
        : (m3 ? Theme.motionBase : Theme.motionFast)
    readonly property int dockDuration: motionOff ? 1
        : (m3 ? Theme.motionSpringFast : Theme.motionBase)
    readonly property int controlDuration: motionOff ? 1
        : (m3 ? Theme.motionSpringFast : Theme.motionFast)
    readonly property int closeDuration: motionOff ? 1
        : (m3 ? Theme.motionBase : Theme.motionFast)

    readonly property int dockPad: m3 ? 14 : 10
    readonly property int dockGap: m3 ? 16 : 12
    readonly property real toolGroupWidth: toolGroup.implicitWidth
    readonly property real actionGroupWidth: actionGroup.implicitWidth
    readonly property real availableDockWidth: Math.max(220,
        window.width - window.safeLeft - window.safeRight)
    readonly property real singleDockWidth: toolGroupWidth + actionGroupWidth
        + dockPad * 2 + dockGap
    readonly property bool dockSingleRow: availableDockWidth >= singleDockWidth
    readonly property real dockWidth: dockSingleRow
        ? Math.min(availableDockWidth, Math.max(360, singleDockWidth))
        : Math.min(availableDockWidth,
            Math.max(260, Math.max(toolGroupWidth, actionGroupWidth) + dockPad * 2))
    readonly property real dockHeight: (dockSingleRow
        ? Math.max(toolGroup.implicitHeight, actionGroup.implicitHeight)
        : toolGroup.implicitHeight + actionGroup.implicitHeight + 10)
        + dockPad * 2

    visible: window.active
    color: "transparent"
    focusable: window.active

    WlrLayershell.namespace: "quickshell:screenshot-editor"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: window.active
        ? WlrKeyboardFocus.Exclusive
        : WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore

    anchors {
        left: true
        right: true
        top: true
        bottom: true
    }

    Behavior on overlayReveal {
        enabled: !window.motionOff
        NumberAnimation {
            duration: window.closing ? window.closeDuration : window.revealDuration
            easing.type: Easing.OutCubic
        }
    }
    Behavior on dockReveal {
        enabled: !window.motionOff
        NumberAnimation {
            duration: window.closing ? window.closeDuration : window.dockDuration
            easing.type: window.m3 ? Theme.springEasing : Easing.OutCubic
            easing.overshoot: window.m3 ? 1.08 : 1.0
        }
    }

    function notify(summary: string, body: string, urgency: string): void {
        Quickshell.execDetached(["notify-send", "-u", urgency || "normal",
            "-a", "cyan1de", summary, body]);
    }

    function tempPath(): string {
        return window.runtimeDir + "/cyan1de-edit-" + Date.now()
            + "-" + Math.floor(Math.random() * 1000000) + ".png";
    }

    function paintAnnotations(ctx: var): void {
        ctx.clearRect(0, 0, ctx.canvas.width, ctx.canvas.height);
        ctx.lineCap = "round";
        ctx.lineJoin = "round";

        for (let i = 0; i < window.strokes.length; i++) {
            const stroke = window.strokes[i];
            const points = stroke.points;
            if (!points || points.length === 0)
                continue;

            ctx.save();
            if (stroke.tool === "eraser") {
                ctx.globalCompositeOperation = "destination-out";
                ctx.strokeStyle = "#000000";
                ctx.lineWidth = stroke.width * 2.5;
            } else {
                ctx.globalCompositeOperation = "source-over";
                ctx.strokeStyle = stroke.color;
                ctx.globalAlpha = stroke.tool === "marker" ? 0.35 : 1;
                ctx.lineWidth = stroke.tool === "marker" ? stroke.width * 3 : stroke.width;
            }

            ctx.beginPath();
            ctx.moveTo(points[0].x, points[0].y);
            for (let j = 1; j < points.length; j++)
                ctx.lineTo(points[j].x, points[j].y);
            if (points.length === 1)
                ctx.lineTo(points[0].x + 0.01, points[0].y + 0.01);
            ctx.stroke();
            ctx.restore();
        }
    }

    function startStroke(point: point): void {
        if (window.busy || window.closing)
            return;
        const stroke = {
            tool: window.tool,
            color: window.selectedColor,
            width: window.thickness,
            points: [Qt.point(point.x, point.y)]
        };
        window.strokes.push(stroke);
        window.currentStroke = stroke;
        annotation.requestPaint();
    }

    function extendStroke(point: point): void {
        if (!window.currentStroke || window.busy || window.closing)
            return;
        window.currentStroke.points.push(Qt.point(point.x, point.y));
        annotation.requestPaint();
    }

    function endStroke(): void {
        window.currentStroke = null;
    }

    function playEntrance(): void {
        if (!window.active)
            return;
        entranceFrame.stop();
        dockDelayTimer.stop();
        closeTimer.stop();
        window.closing = false;
        if (window.motionOff) {
            window.overlayReveal = 1;
            window.dockReveal = 1;
            return;
        }
        window.overlayReveal = 0;
        window.dockReveal = 0;
        entranceFrame.restart();
    }

    function beginClose(callback): void {
        if (window.closing)
            return;
        window.closing = true;
        window.pendingCloseCallback = callback || null;
        if (window.motionOff) {
            window.overlayReveal = 0;
            window.dockReveal = 0;
            window.finishClose();
            return;
        }
        window.overlayReveal = 0;
        window.dockReveal = 0;
        closeTimer.restart();
    }

    function finishClose(): void {
        closeTimer.stop();
        const callback = window.pendingCloseCallback;
        window.pendingCloseCallback = null;
        if (callback)
            callback();
        window.busy = false;
    }

    function exportImage(mode: string): void {
        if (window.busy || window.closing || baseImage.status !== Image.Ready)
            return;

        window.busy = true;
        const target = window.tempPath();
        const width = window.imageWidth;
        const height = window.imageHeight;

        const started = editorFrame.grabToImage(function (result) {
            if (!result || !result.saveToFile(target)) {
                window.notify("Screenshot failed", "Could not export the edited image.", "critical");
                window.busy = false;
                return;
            }

            Quickshell.execDetached([window.finishScript, target, mode]);
            window.beginClose(function () {
                window.busy = false;
                ScreenshotEditor.close();
            });
        }, Qt.size(width, height));

        if (!started) {
            window.notify("Screenshot failed", "Could not render the edited image.", "critical");
            window.busy = false;
        }
    }

    function discard(): void {
        if (window.busy || window.closing)
            return;
        window.busy = true;
        window.beginClose(function () {
            window.busy = false;
            ScreenshotEditor.close();
        });
    }

    function resetEditor(): void {
        entranceFrame.stop();
        dockDelayTimer.stop();
        closeTimer.stop();
        window.pendingCloseCallback = null;
        window.closing = false;
        window.overlayReveal = 0;
        window.dockReveal = 0;
        window.strokes = [];
        window.currentStroke = null;
        window.tool = "brush";
        window.selectedColor = "#e5484d";
        window.thickness = 5;
        window.busy = false;
        if (annotation)
            annotation.requestPaint();
        if (window.active)
            window.playEntrance();
    }

    onRequestChanged: window.resetEditor()
    onActiveChanged: {
        if (window.active) {
            editorRoot.forceActiveFocus();
            window.playEntrance();
        } else {
            entranceFrame.stop();
            dockDelayTimer.stop();
            closeTimer.stop();
            window.overlayReveal = 0;
            window.dockReveal = 0;
            window.closing = false;
            window.busy = false;
            window.pendingCloseCallback = null;
        }
    }

    // Next-frame reveal kick (vsync-synced rather than a fixed 16ms timer).
    FrameAnimation {
        id: entranceFrame
        running: false
        onTriggered: {
            running = false;
            if (!window.active || window.closing)
                return;
            window.overlayReveal = 1;
            dockDelayTimer.restart();
        }
    }

    Timer {
        id: dockDelayTimer
        interval: window.m3 ? 70 : 24
        repeat: false
        onTriggered: {
            if (window.active && !window.closing)
                window.dockReveal = 1;
        }
    }

    Timer {
        id: closeTimer
        interval: window.closeDuration + 20
        repeat: false
        onTriggered: window.finishClose()
    }

    // Dim backdrop fades with the editor reveal.
    Rectangle {
        anchors.fill: parent
        color: "#000000"
        opacity: 0.58 * window.overlayReveal
        visible: window.active
        z: 0
    }

    Item {
        id: editorRoot

        anchors.fill: parent
        visible: window.active
        focus: window.active
        z: 1

        Keys.onPressed: event => {
            if (event.key !== Qt.Key_Escape)
                return;
            event.accepted = true;
            SoundFX.button();
            window.discard();
        }

        // Preview sits in the area above the docked toolbar.
        Item {
            id: previewArea

            anchors.top: parent.top
            anchors.topMargin: window.safeTop
            anchors.left: parent.left
            anchors.leftMargin: window.safeLeft
            anchors.right: parent.right
            anchors.rightMargin: window.safeRight
            anchors.bottom: dock.top
            anchors.bottomMargin: window.m3 ? 20 : 16

            readonly property real fitScale: Math.min(
                Math.max(1, width) / window.imageWidth,
                Math.max(1, height) / window.imageHeight,
                2
            )
            readonly property int frameW: Math.max(32,
                Math.round(window.imageWidth * fitScale))
            readonly property int frameH: Math.max(32,
                Math.round(window.imageHeight * fitScale))

            Item {
                id: previewCard

                anchors.centerIn: parent
                width: previewArea.frameW
                height: previewArea.frameH
                opacity: window.overlayReveal
                scale: window.motionOff ? 1
                    : 0.985 + 0.015 * window.overlayReveal

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: -2
                    radius: (window.m3 ? Theme.cardRadius : Theme.panelRadius) + 2
                    color: "#55000000"
                    z: -1
                }

                Rectangle {
                    anchors.fill: parent
                    color: "#000000"
                }

                Item {
                    id: editorFrame

                    anchors.fill: parent
                    clip: true

                    Image {
                        id: baseImage

                        anchors.fill: parent
                        source: window.active && window.imagePath
                            ? "file://" + window.imagePath : ""
                        sourceSize: Qt.size(window.fullWidth, window.fullHeight)
                        cache: false
                        sourceClipRect: Qt.rect(window.cropX, window.cropY,
                            window.imageWidth, window.imageHeight)
                        fillMode: Image.Stretch
                        smooth: true
                    }

                    Canvas {
                        id: annotation

                        anchors.fill: parent
                        contextType: "2d"
                        onPaint: window.paintAnnotations(annotation.getContext("2d"))
                    }

                    MouseArea {
                        id: drawArea

                        anchors.fill: parent
                        acceptedButtons: Qt.LeftButton
                        enabled: !window.busy && !window.closing
                        preventStealing: true
                        cursorShape: Qt.CrossCursor

                        onPressed: mouse => window.startStroke(Qt.point(mouse.x, mouse.y))
                        onPositionChanged: mouse => {
                            if (pressed)
                                window.extendStroke(Qt.point(mouse.x, mouse.y));
                        }
                        onReleased: window.endStroke()
                        onCanceled: window.endStroke()
                    }
                }

                Rectangle {
                    anchors.fill: parent
                    radius: window.m3 ? Theme.cardRadius : Theme.panelRadius
                    color: "transparent"
                    border.width: 1
                    border.color: window.m3 ? Theme.outlineVariant : Theme.pillBorder
                    z: 3
                }
            }
        }

        // Docked editor toolbar anchored along the bottom of the overlay.
        Rectangle {
            id: dock

            x: Math.round((window.width - width) / 2)
            y: window.height - window.safeBottom - height
            width: window.dockWidth
            height: window.dockHeight
            radius: window.m3 ? Theme.dialogRadius : Theme.panelRadius
            color: window.m3 ? Theme.surfaceContainerHigh : Theme.surface
            border.width: 1
            border.color: window.m3 ? Theme.outlineVariant : Theme.pillBorder
            opacity: window.dockReveal
            scale: window.motionOff ? 1
                : 0.965 + 0.035 * window.dockReveal
            transformOrigin: Item.Bottom
            transform: Translate {
                y: (1 - window.dockReveal) * (window.m3 ? 18 : 10)
            }

            Row {
                id: toolGroup

                x: window.dockPad
                y: window.dockPad
                spacing: 8

                Repeater {
                    model: ["Brush", "Eraser", "Marker"]

                    Rectangle {
                        id: toolButton

                        readonly property bool selected: window.tool === modelData.toLowerCase()
                        readonly property bool hovered: toolMouse.containsMouse

                        width: 64
                        height: 32
                        radius: window.m3 ? height / 2 : 8
                        color: selected
                            ? (window.m3 ? Theme.primaryContainer : Theme.accent)
                            : (hovered ? Theme.hover : Theme.pillFill)
                        border.width: 1
                        border.color: selected
                            ? (window.m3 ? Theme.primary : Theme.accent)
                            : (hovered ? Theme.accent : Theme.pillBorder)
                        opacity: window.busy || window.closing ? 0.65 : 1
                        scale: window.motionOff ? 1 : (
                            (selected ? 1.04 : (hovered ? 1.02 : 1))
                            - (toolMouse.containsPress ? 0.06 : 0))

                        Behavior on color {
                            ColorAnimation { duration: Theme.motionFast }
                        }
                        Behavior on border.color {
                            ColorAnimation { duration: Theme.motionFast }
                        }
                        Behavior on opacity {
                            NumberAnimation {
                                duration: Theme.motionFast
                                easing.type: Easing.OutCubic
                            }
                        }
                        Behavior on scale {
                            enabled: !window.motionOff
                            NumberAnimation {
                                duration: window.controlDuration
                                easing.type: window.m3
                                    ? Theme.springEasing : Easing.OutCubic
                                easing.overshoot: window.m3 ? 1.12 : 1.0
                            }
                        }

                        Text {
                            anchors.centerIn: parent
                            text: modelData
                            font.family: Theme.font
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                            color: toolButton.selected
                                ? (window.m3 ? Theme.onPrimaryContainer : Theme.bg)
                                : Theme.text

                            Behavior on color {
                                ColorAnimation { duration: Theme.motionFast }
                            }
                        }

                        MouseArea {
                            id: toolMouse

                            anchors.fill: parent
                            enabled: !window.busy && !window.closing
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                SoundFX.radio();
                                window.tool = modelData.toLowerCase();
                            }
                        }
                    }
                }

                Item {
                    width: 1
                    height: 32

                    Rectangle {
                        anchors.centerIn: parent
                        width: 1
                        height: 24
                        color: window.m3 ? Theme.outlineVariant : Theme.pillBorder
                    }
                }

                Repeater {
                    model: ["#e5484d", "#f5c518", "#30a46c", "#3b82f6", "#ffffff", "#111111"]

                    Item {
                        width: 22
                        height: 32

                        Rectangle {
                            id: swatch

                            readonly property bool selected: window.selectedColor === modelData

                            anchors.centerIn: parent
                            width: 18
                            height: 18
                            radius: 9
                            color: modelData
                            border.width: selected ? 2 : 1
                            border.color: selected
                                ? (window.m3 ? Theme.primary : Theme.accentSoft)
                                : (window.m3 ? Theme.outlineVariant : Theme.pillBorder)
                            scale: window.motionOff ? 1 : (
                                (selected ? 1.18
                                    : (swatchMouse.containsMouse ? 1.1 : 1))
                                - (swatchMouse.containsPress ? 0.09 : 0))

                            Behavior on scale {
                                enabled: !window.motionOff
                                NumberAnimation {
                                    duration: window.controlDuration
                                    easing.type: window.m3
                                        ? Theme.springEasing : Easing.OutCubic
                                    easing.overshoot: window.m3 ? 1.18 : 1.0
                                }
                            }
                            Behavior on border.color {
                                ColorAnimation { duration: Theme.motionFast }
                            }
                        }

                        MouseArea {
                            id: swatchMouse

                            anchors.fill: parent
                            enabled: !window.busy && !window.closing
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                SoundFX.radio();
                                window.selectedColor = modelData;
                                if (window.tool === "eraser")
                                    window.tool = "brush";
                            }
                        }
                    }
                }

                Item {
                    width: 1
                    height: 32

                    Rectangle {
                        anchors.centerIn: parent
                        width: 1
                        height: 24
                        color: window.m3 ? Theme.outlineVariant : Theme.pillBorder
                    }
                }

                Repeater {
                    model: [3, 5, 10, 18]

                    Item {
                        width: 28
                        height: 32

                        Rectangle {
                            id: sizeButton

                            readonly property bool selected: window.thickness === modelData

                            anchors.centerIn: parent
                            width: 26
                            height: 26
                            radius: width / 2
                            color: selected
                                ? (window.m3 ? Theme.primaryContainer : Theme.active)
                                : (sizeMouse.containsMouse ? Theme.hover : Theme.pillFill)
                            border.width: 1
                            border.color: selected
                                ? (window.m3 ? Theme.primary : Theme.accent)
                                : (sizeMouse.containsMouse
                                    ? Theme.accent : Theme.pillBorder)
                            scale: window.motionOff ? 1 : (
                                (selected ? 1.1
                                    : (sizeMouse.containsMouse ? 1.05 : 1))
                                - (sizeMouse.containsPress ? 0.07 : 0))

                            Behavior on color {
                                ColorAnimation { duration: Theme.motionFast }
                            }
                            Behavior on border.color {
                                ColorAnimation { duration: Theme.motionFast }
                            }
                            Behavior on scale {
                                enabled: !window.motionOff
                                NumberAnimation {
                                    duration: window.controlDuration
                                    easing.type: window.m3
                                        ? Theme.springEasing : Easing.OutCubic
                                    easing.overshoot: window.m3 ? 1.14 : 1.0
                                }
                            }

                            Rectangle {
                                width: Math.min(14, modelData + 2)
                                height: width
                                radius: width / 2
                                color: window.tool === "eraser"
                                    ? Theme.subtext : window.selectedColor
                                anchors.centerIn: parent
                            }
                        }

                        MouseArea {
                            id: sizeMouse

                            anchors.fill: parent
                            enabled: !window.busy && !window.closing
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                SoundFX.radio();
                                window.thickness = modelData;
                            }
                        }
                    }
                }
            }

            Row {
                id: actionGroup

                x: window.dockSingleRow
                    ? dock.width - window.dockPad - actionGroup.implicitWidth
                    : window.dockPad
                y: window.dockSingleRow
                    ? window.dockPad
                    : window.dockPad + toolGroup.implicitHeight + 10
                spacing: 8

                Repeater {
                    model: [
                        { label: "Save", action: "save", kind: "primary", width: 78 },
                        { label: "Copy", action: "copy", kind: "normal", width: 78 },
                        { label: "Discard", action: "discard", kind: "danger", width: 84 }
                    ]

                    Rectangle {
                        id: actionButton

                        readonly property bool hovered: actionMouse.containsMouse
                        readonly property bool actionable: !window.busy && !window.closing
                            && (modelData.action === "discard"
                                || baseImage.status === Image.Ready)

                        width: modelData.width
                        height: 32
                        radius: window.m3 ? height / 2 : 8
                        color: modelData.kind === "danger"
                            ? (hovered
                                ? Theme.withAlpha(Theme.red, 0.16) : "transparent")
                            : (modelData.kind === "primary"
                                ? (window.m3 ? Theme.primaryContainer : Theme.pillFill)
                                : (hovered ? Theme.hover
                                    : (window.m3
                                        ? Theme.surfaceContainerHighest : Theme.pillFill)))
                        border.width: 1
                        border.color: modelData.kind === "danger"
                            ? Theme.red
                            : (modelData.kind === "primary"
                                ? (window.m3 ? Theme.primary : Theme.pillBorder)
                                : (hovered ? Theme.accent
                                    : (window.m3
                                        ? Theme.outlineVariant : Theme.pillBorder)))
                        opacity: actionable ? 1 : 0.5
                        scale: window.motionOff ? 1 : (
                            (hovered && actionable ? 1.02 : 1)
                            - (actionMouse.containsPress && actionable ? 0.06 : 0))

                        Behavior on color {
                            ColorAnimation { duration: Theme.motionFast }
                        }
                        Behavior on border.color {
                            ColorAnimation { duration: Theme.motionFast }
                        }
                        Behavior on opacity {
                            NumberAnimation {
                                duration: Theme.motionFast
                                easing.type: Easing.OutCubic
                            }
                        }
                        Behavior on scale {
                            enabled: !window.motionOff
                            NumberAnimation {
                                duration: window.controlDuration
                                easing.type: window.m3
                                    ? Theme.springEasing : Easing.OutCubic
                                easing.overshoot: window.m3 ? 1.12 : 1.0
                            }
                        }

                        Text {
                            anchors.centerIn: parent
                            text: modelData.label
                            font.family: Theme.font
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                            color: modelData.kind === "danger"
                                ? Theme.red
                                : (modelData.kind === "primary" && window.m3
                                    ? Theme.onPrimaryContainer : Theme.text)

                            Behavior on color {
                                ColorAnimation { duration: Theme.motionFast }
                            }
                        }

                        MouseArea {
                            id: actionMouse

                            anchors.fill: parent
                            enabled: actionButton.actionable
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                SoundFX.button();
                                if (modelData.action === "save")
                                    window.exportImage("save");
                                else if (modelData.action === "copy")
                                    window.exportImage("copy");
                                else
                                    window.discard();
                            }
                        }
                    }
                }
            }
        }
    }
}
