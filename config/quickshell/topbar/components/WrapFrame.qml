import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import "shared"

// Frame that hugs the screen while the unified bar is in "wrap" mode. It
// paints the three edges the bar does not cover, then curves into the bar
// with a rounded inner corner on both sides of the bar.
PanelWindow {
    id: frame

    property var modelData

    readonly property bool active: Theme.barLayout === "unifiedWrap"

    // Keep the frame mapped while it fades so switching in and out of wrap
    // mode does not make the display border pop.
    property real reveal: active ? 1 : 0
    Behavior on reveal {
        NumberAnimation {
            duration: Theme.motionBase
            easing.type: Easing.OutCubic
        }
    }

    // Match the bar: fullscreen workspaces and maximized games on the currently
    // shown workspace should not get a frame either.
    readonly property bool fullscreenHere: {
        // Name-only comparison avoids a binding loop: monitorFor() depends on
        // Hyprland's window list, which includes this frame's own visibility.
        const name = screen ? screen.name : "";
        if (!name)
            return false;

        const workspaces = Hyprland.workspaces.values;
        for (let i = 0; i < workspaces.length; i++) {
            const workspace = workspaces[i];
            if (!workspace || !workspace.active || !workspace.hasFullscreen)
                continue;
            const wsMonitor = workspace.monitor;
            if (wsMonitor && wsMonitor.name === name)
                return true;
        }
        return false;
    }

    readonly property bool gameMaximizedHere: GameWindows.maximizedOn(frame.screen)

    screen: modelData
    anchors {
        top: true
        left: true
        right: true
        bottom: true
    }
    // The lightweight edge-strip windows draw the frame when glass is off;
    // only the full-screen glass/mask surface needs this window.
    visible: Theme.glassEnabled && (active || reveal > 0.001) && !fullscreenHere
        && !gameMaximizedHere
    // The Canvas may not have painted while the window was hidden, so paint
    // once more whenever the frame is shown.
    onVisibleChanged: if (visible) surface.requestPaint()
    color: "transparent"
    focusable: false
    // -1 keeps the surface covering the whole output instead of being pushed
    // below the bar; Ignore keeps it out of the compositor's usable area.
    exclusiveZone: -1
    exclusionMode: ExclusionMode.Ignore

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-wrap-" + (screen ? screen.name : "x")
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    // Empty input region: the frame never intercepts pointer events.
    mask: Region {
        intersection: Intersection.Subtract
        x: 0
        y: 0
        width: frame.width
        height: frame.height
    }

    // The wrap outline: the display edges minus the rounded-out window area.
    // Shared by the painted fill and the glass mask so the two cannot diverge.
    function framePath(ctx, w, h) {
        const t = Theme.panelHeight;
        // The wrap is a fixed 7px display border. Outer gaps only control
        // the space between this frame and the window area, so changing
        // that setting must not resize the frame.
        const gap = 7;
        // The frame thickness stays fixed, but its inner corners follow
        // Hyprland's window rounding so windows and wrap agree.
        const radius = Theme.windowRounding;
        const edge = Theme.barEdge;

        if (gap <= 0 || t <= 0)
            return false;

        ctx.beginPath();

        if (edge === "top") {
            // Left rail, bottom band, right rail. Every inner corner is
            // curved: the two under the bar and the two on the far side.
            ctx.moveTo(0, t);
            ctx.lineTo(0, h);
            ctx.lineTo(w, h);
            ctx.lineTo(w, t);
            ctx.lineTo(w - gap - radius, t);
            ctx.arc(w - gap - radius, t + radius, radius,
                -Math.PI / 2, 0, false);
            ctx.lineTo(w - gap, h - gap - radius);
            ctx.arc(w - gap - radius, h - gap - radius, radius,
                0, Math.PI / 2, false);
            ctx.lineTo(gap + radius, h - gap);
            ctx.arc(gap + radius, h - gap - radius, radius,
                Math.PI / 2, Math.PI, false);
            ctx.lineTo(gap, t + radius);
            ctx.arc(gap + radius, t + radius, radius,
                Math.PI, Math.PI * 1.5, false);
        } else if (edge === "bottom") {
            ctx.moveTo(0, h - t);
            ctx.lineTo(0, 0);
            ctx.lineTo(w, 0);
            ctx.lineTo(w, h - t);
            ctx.lineTo(w - gap - radius, h - t);
            ctx.arc(w - gap - radius, h - t - radius, radius,
                Math.PI / 2, 0, true);
            ctx.lineTo(w - gap, gap + radius);
            ctx.arc(w - gap - radius, gap + radius, radius,
                0, -Math.PI / 2, true);
            ctx.lineTo(gap + radius, gap);
            ctx.arc(gap + radius, gap + radius, radius,
                -Math.PI / 2, -Math.PI, true);
            ctx.lineTo(gap, h - t - radius);
            ctx.arc(gap + radius, h - t - radius, radius,
                Math.PI, Math.PI / 2, true);
        } else if (edge === "left") {
            ctx.moveTo(t, 0);
            ctx.lineTo(w, 0);
            ctx.lineTo(w, h);
            ctx.lineTo(t, h);
            ctx.lineTo(t, h - gap - radius);
            ctx.arc(t + radius, h - gap - radius, radius,
                Math.PI, Math.PI / 2, true);
            ctx.lineTo(w - gap - radius, h - gap);
            ctx.arc(w - gap - radius, h - gap - radius, radius,
                Math.PI / 2, 0, true);
            ctx.lineTo(w - gap, gap + radius);
            ctx.arc(w - gap - radius, gap + radius, radius,
                0, -Math.PI / 2, true);
            ctx.lineTo(t + radius, gap);
            ctx.arc(t + radius, gap + radius, radius,
                -Math.PI / 2, Math.PI, true);
        } else {
            ctx.moveTo(w - t, 0);
            ctx.lineTo(0, 0);
            ctx.lineTo(0, h);
            ctx.lineTo(w - t, h);
            ctx.lineTo(w - t, h - gap - radius);
            ctx.arc(w - t - radius, h - gap - radius, radius,
                0, Math.PI / 2, false);
            ctx.lineTo(gap + radius, h - gap);
            ctx.arc(gap + radius, h - gap - radius, radius,
                Math.PI / 2, Math.PI, false);
            ctx.lineTo(gap, gap + radius);
            ctx.arc(gap + radius, gap + radius, radius,
                Math.PI, Math.PI * 1.5, false);
            ctx.lineTo(w - t - radius, gap);
            ctx.arc(w - t - radius, gap + radius, radius,
                -Math.PI / 2, 0, false);
        }

        ctx.closePath();
        return true;
    }

    // Wallpaper backdrop for the glass band. Windows never reach the display
    // edge (the wrap gap keeps them inside), so the wallpaper is the correct
    // backdrop here and no screen capture is needed. The item is hidden but
    // still rendered into the glass shader's texture.
    Item {
        id: glassBackdrop
        visible: true
        opacity: 0
        enabled: false
        width: frame.width
        height: frame.height

        Rectangle {
            anchors.fill: parent
            color: Theme.bg
        }

        Image {
            anchors.fill: parent
            // The glass pane captures this backdrop once, when it first
            // renders. An asynchronous image would not be decoded by then and
            // the pane would sample the flat colour below instead.
            asynchronous: false
            cache: false
            smooth: true
            sourceSize.width: frame.width
            sourceSize.height: frame.height
            source: Theme.glassEnabled && frame.active
                && Theme.resolvedWallpaper.length > 0
                ? "file://" + Theme.resolvedWallpaper : ""
            fillMode: Theme.wallpaperMode === "fit"
                ? Image.PreserveAspectFit
                : (Theme.wallpaperMode === "stretch"
                    ? Image.Stretch : Image.PreserveAspectCrop)
            onStatusChanged: if (status === Image.Ready)
                glassPane.refresh()
        }
    }

    Canvas {
        id: surface
        anchors.fill: parent
        opacity: frame.reveal
        // The glass pane is masked by this canvas, which needs a texture.
        layer.enabled: Theme.glassEnabled && frame.active

        Component.onCompleted: if (frame.visible) requestPaint()
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()

        Connections {
            target: Theme
            function onBarLayoutChanged() { surface.requestPaint() }
            function onBarEdgeChanged() { surface.requestPaint() }
            function onPanelHeightChanged() { surface.requestPaint() }
            function onWindowRoundingChanged() { surface.requestPaint() }
            function onSurfaceChanged() { surface.requestPaint() }
            function onPillFillChanged() { surface.requestPaint() }
            function onGlassEnabledChanged() { surface.requestPaint() }
        }

        onPaint: {
            const ctx = surface.getContext("2d");
            if (!ctx)
                return;

            const w = surface.width;
            const h = surface.height;
            if (w <= 0 || h <= 0)
                return;

            ctx.clearRect(0, 0, w, h);
            if (!frame.framePath(ctx, w, h))
                return;

            ctx.fillStyle = String(Theme.surface);
            ctx.fill();

            // One-pixel overlap under the bar hides any compositing seam
            // between the two surfaces. The opaque bar covers it.
            const t = Theme.panelHeight;
            const edge = Theme.barEdge;
            if (edge === "top")
                ctx.fillRect(0, t - 1, w, 1);
            else if (edge === "bottom")
                ctx.fillRect(0, h - t, w, 1);
            else if (edge === "left")
                ctx.fillRect(t - 1, 0, 1, h);
            else
                ctx.fillRect(w - t, 0, 1, h);
        }
    }

    // Liquid glass band. One pane the size of the display, masked to the wrap
    // outline, so the border gets the same blurred, refracting glass as the
    // bar. The shader's bezel lands on the outer display edge; the inner edge
    // is a clean cut so windows still sit flush against it.
    Item {
        id: glass
        anchors.fill: parent
        visible: Theme.glassEnabled && frame.active && frame.reveal > 0.001
        opacity: frame.reveal
        layer.enabled: glass.visible
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: surface
        }
        onVisibleChanged: if (visible) glassPane.refresh()

        GlassSurface {
            id: glassPane
            anchors.fill: parent
            active: glass.visible
            backdrop: glassBackdrop
            sourceRect: Qt.rect(0, 0, width, height)
            // The pane covers the whole display, so capture margin and shadow
            // padding would only waste texture space.
            margin: 0
            pad: 0
            radius: 0
            blur: Theme.glassPaneBlur
            tint: Theme.glassPaneTint
            tintColor: Theme.surface
            lighten: 0
            grain: 0
            lift: Theme.glassPaneLift
            strength: Theme.glassPaneStrength
            shadow: 0
            // The wallpaper never moves; capture it once instead of re-blurring
            // a full-screen pane on every frame.
            liveBackdrop: false
            dark: !Theme.lightMode
            fallbackColor: Qt.rgba(Theme.surface.r, Theme.surface.g,
                Theme.surface.b, 1)
        }
    }
}
