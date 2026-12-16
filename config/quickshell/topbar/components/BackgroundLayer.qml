import QtQuick
import Quickshell
import Quickshell.Wayland
import "WrapPath.js" as WrapPath

// Wallpaper layer hosted in the topbar process. Keeping the background,
// notifications and OSD together with the bar avoids paying the full Qt/QML
// and driver footprint once per service process.
Item {
    id: backgroundRoot

    readonly property var slides: Array.isArray(Theme.data.wallpaperSlides)
        ? Theme.data.wallpaperSlides : []
    property int slideIndex: 0
    readonly property string slideWallpaper: {
        if (slides.length < 2)
            return Theme.resolvedWallpaper;
        const item = slides[slideIndex % slides.length];
        const value = typeof item === "object" ? (item.path || "") : String(item || "");
        const expanded = String(value).startsWith("~/")
            ? (Quickshell.env("HOME") || "") + String(value).substring(1)
            : String(value);
        return expanded;
    }
    readonly property string effectiveWallpaper: slides.length >= 2
        ? slideWallpaper : Theme.resolvedWallpaper
    // Solid wrap frame is painted here, behind the windows, in the exact gap
    // reserved by Hyprland. That removes the need for a persistent full-screen
    // overlay window while keeping identical visuals. Glass mode still uses
    // WrapFrame.qml because it needs to sample the wallpaper.
    readonly property bool solidFrameVisible: Theme.barLayout === "unifiedWrap"
        && !Theme.glassEnabled

    Timer {
        interval: 300000
        repeat: true
        running: backgroundRoot.slides.length > 1
        onTriggered: backgroundRoot.slideIndex = (backgroundRoot.slideIndex + 1) % backgroundRoot.slides.length
    }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            required property var modelData

            screen: modelData
            anchors {
                top: true
                left: true
                right: true
                bottom: true
            }
            // Cover the whole output, including the area reserved by the bar.
            exclusiveZone: -1
            color: Theme.bg

            WlrLayershell.layer: WlrLayer.Background
            WlrLayershell.namespace: "quickshell-background"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            Image {
                anchors.fill: parent
                asynchronous: true
                cache: false
                smooth: true
                sourceSize.width: Math.max(1, Math.round(width))
                sourceSize.height: Math.max(1, Math.round(height))
                source: backgroundRoot.effectiveWallpaper.length > 0
                    ? "file://" + backgroundRoot.effectiveWallpaper : ""
                fillMode: Theme.wallpaperMode === "fit"
                    ? Image.PreserveAspectFit
                    : (Theme.wallpaperMode === "stretch"
                        ? Image.Stretch : Image.PreserveAspectCrop)
            }

            Canvas {
                id: frameSurface
                anchors.fill: parent
                visible: backgroundRoot.solidFrameVisible
                opacity: visible ? 1 : 0
                Component.onCompleted: if (visible) requestPaint()
                onVisibleChanged: if (visible) requestPaint()
                onWidthChanged: if (visible) requestPaint()
                onHeightChanged: if (visible) requestPaint()

                Connections {
                    target: Theme
                    function onBarLayoutChanged() { frameSurface.requestPaint() }
                    function onBarEdgeChanged() { frameSurface.requestPaint() }
                    function onPanelHeightChanged() { frameSurface.requestPaint() }
                    function onWindowRoundingChanged() { frameSurface.requestPaint() }
                    function onPillFillChanged() { frameSurface.requestPaint() }
                    function onGlassEnabledChanged() { frameSurface.requestPaint() }
                    function onBarVerticalChanged() { frameSurface.requestPaint() }
                }

                onPaint: {
                    const ctx = frameSurface.getContext("2d");
                    if (!ctx)
                        return;
                    const w = frameSurface.width;
                    const h = frameSurface.height;
                    ctx.clearRect(0, 0, w, h);
                    if (!backgroundRoot.solidFrameVisible || w <= 0 || h <= 0)
                        return;
                    const t = Theme.panelHeight;
                    const edge = Theme.barEdge;
                    ctx.fillStyle = Theme.pillFill;
                    if (WrapPath.framePath(ctx, w, h, t, edge,
                            Theme.windowRounding)) {
                        ctx.fill();
                        // One-pixel overlap under the bar hides any compositing
                        // seam between the bar surface and the frame.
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
            }
        }
    }
}
