import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Io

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
            id: backgroundWindow

            WlrLayershell.layer: WlrLayer.Background
            WlrLayershell.namespace: "quickshell-background"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            property string cachedWallpaper: ""
            property string wallpaperSource: backgroundRoot.effectiveWallpaper
            property int wallpaperW: Math.max(1, Math.round(width))
            property int wallpaperH: Math.max(1, Math.round(height))

            function refreshCachedWallpaper() {
                const src = backgroundRoot.effectiveWallpaper;
                if (src.length === 0) {
                    cachedWallpaper = "";
                    return;
                }
                wallpaperCache.command = [
                    Quickshell.env("HOME") + "/.config/quickshell/shared/wallpaper-cache.sh",
                    src,
                    String(wallpaperW),
                    String(wallpaperH),
                    Theme.wallpaperMode,
                    String(Theme.bg).replace("#", "")
                ];
                wallpaperCache.running = false;
                wallpaperCache.running = true;
            }

            Process {
                id: wallpaperCache
                running: false
                command: []
                stdout: StdioCollector {
                    waitForEnd: true
                    onStreamFinished: {
                        const out = text.trim();
                        if (out.length > 0)
                            backgroundWindow.cachedWallpaper = "file://" + out;
                    }
                }
            }

            Timer {
                id: wallpaperCacheDebounce
                interval: 40
                onTriggered: backgroundWindow.refreshCachedWallpaper()
            }

            Connections {
                target: backgroundRoot
                function onEffectiveWallpaperChanged() { wallpaperCacheDebounce.restart(); }
            }
            Connections {
                target: Theme
                function onWallpaperModeChanged() { wallpaperCacheDebounce.restart(); }
                function onBgChanged() { wallpaperCacheDebounce.restart(); }
                function onLightModeChanged() { wallpaperCacheDebounce.restart(); }
            }

            onWallpaperSourceChanged: wallpaperCacheDebounce.restart()
            onWallpaperWChanged: wallpaperCacheDebounce.restart()
            onWallpaperHChanged: wallpaperCacheDebounce.restart()
            Component.onCompleted: wallpaperCacheDebounce.restart()

            Image {
                anchors.fill: parent
                asynchronous: false
                cache: false
                smooth: backgroundWindow.cachedWallpaper.length === 0
                source: backgroundWindow.cachedWallpaper.length > 0
                    ? backgroundWindow.cachedWallpaper
                    : (backgroundRoot.effectiveWallpaper.length > 0
                        ? "file://" + backgroundRoot.effectiveWallpaper : "")
                // The cached copy is already screen-sized and composited in
                // the selected wallpaper mode; fall back to live scaling only
                // while the first cache file is being generated.
                fillMode: backgroundWindow.cachedWallpaper.length > 0
                    ? Image.Stretch
                    : (Theme.wallpaperMode === "fit"
                        ? Image.PreserveAspectFit
                        : (Theme.wallpaperMode === "stretch"
                            ? Image.Stretch : Image.PreserveAspectCrop))
            }

            // Solid wrap frame. Drawn as three thin edge strips plus four
            // tiny corner Canvas items instead of one full-screen Canvas.
            // A screen-sized Canvas kept a full-resolution backing store per
            // monitor alive (~100+ MB on a dual-monitor setup); these strips
            // use only a few kilobytes while keeping the exact WrapPath arcs.
            Item {
                id: solidFrame
                anchors.fill: parent
                visible: backgroundRoot.solidFrameVisible

                readonly property real fw: width
                readonly property real fh: height
                readonly property int gap: 7
                readonly property int t: Theme.panelHeight
                readonly property int cornerR: Theme.windowRounding
                readonly property string edge: Theme.barEdge
                readonly property color fill: Theme.popupFill(Theme.surface)
                readonly property real innerX: edge === "left" ? t : gap
                readonly property real innerY: edge === "top" ? t : gap
                readonly property real innerW: edge === "left"
                    ? fw - t - gap
                    : (edge === "right" ? fw - t - gap : fw - gap * 2)
                readonly property real innerH: edge === "top"
                    ? fh - t - gap
                    : (edge === "bottom" ? fh - t - gap : fh - gap * 2)

                Rectangle {
                    visible: solidFrame.edge !== "top"
                    x: solidFrame.edge === "left" ? solidFrame.t : 0
                    y: 0
                    width: (solidFrame.edge === "right"
                        ? solidFrame.fw - solidFrame.t : solidFrame.fw) - x
                    height: solidFrame.gap
                    color: solidFrame.fill
                }
                Rectangle {
                    visible: solidFrame.edge !== "bottom"
                    x: solidFrame.edge === "left" ? solidFrame.t : 0
                    y: solidFrame.fh - solidFrame.gap
                    width: (solidFrame.edge === "right"
                        ? solidFrame.fw - solidFrame.t : solidFrame.fw) - x
                    height: solidFrame.gap
                    color: solidFrame.fill
                }
                Rectangle {
                    visible: solidFrame.edge !== "left"
                    x: 0
                    y: solidFrame.edge === "top" ? solidFrame.t : 0
                    width: solidFrame.gap
                    height: (solidFrame.edge === "bottom"
                        ? solidFrame.fh - solidFrame.t : solidFrame.fh) - y
                    color: solidFrame.fill
                }
                Rectangle {
                    visible: solidFrame.edge !== "right"
                    x: solidFrame.fw - solidFrame.gap
                    y: solidFrame.edge === "top" ? solidFrame.t : 0
                    width: solidFrame.gap
                    height: (solidFrame.edge === "bottom"
                        ? solidFrame.fh - solidFrame.t : solidFrame.fh) - y
                    color: solidFrame.fill
                }

                // 1px overlap under the bar hides the compositing seam.
                Rectangle {
                    visible: solidFrame.edge === "left"
                    x: solidFrame.t - 1
                    y: 0
                    width: 1
                    height: solidFrame.fh
                    color: solidFrame.fill
                }
                Rectangle {
                    visible: solidFrame.edge === "right"
                    x: solidFrame.fw - solidFrame.t
                    y: 0
                    width: 1
                    height: solidFrame.fh
                    color: solidFrame.fill
                }
                Rectangle {
                    visible: solidFrame.edge === "top"
                    x: 0
                    y: solidFrame.t - 1
                    width: solidFrame.fw
                    height: 1
                    color: solidFrame.fill
                }
                Rectangle {
                    visible: solidFrame.edge === "bottom"
                    x: 0
                    y: solidFrame.fh - solidFrame.t
                    width: solidFrame.fw
                    height: 1
                    color: solidFrame.fill
                }

                // Four inner rounded-corner wedges (outside the rounded window
                // area, inside the frame). All four reuse one small painter.
                Repeater {
                    id: cornerRepeater
                    model: solidFrame.cornerR > 0 ? 4 : 0

                    Canvas {
                        required property int index
                        width: solidFrame.cornerR
                        height: solidFrame.cornerR
                        visible: backgroundRoot.solidFrameVisible
                        antialiasing: true
                        renderStrategy: Canvas.Immediate
                        x: index === 0 || index === 2
                            ? solidFrame.innerX
                            : solidFrame.innerX + solidFrame.innerW
                                - solidFrame.cornerR
                        y: index < 2
                            ? solidFrame.innerY
                            : solidFrame.innerY + solidFrame.innerH
                                - solidFrame.cornerR
                        property color paintColor: solidFrame.fill
                        property real paintR: solidFrame.cornerR
                        onPaintColorChanged: requestPaint()
                        onPaintRChanged: requestPaint()
                        onWidthChanged: requestPaint()
                        onHeightChanged: requestPaint()
                        onVisibleChanged: if (visible) requestPaint()
                        Component.onCompleted: if (visible) requestPaint()

                        onPaint: {
                            const ctx = getContext("2d");
                            const r = width;
                            if (!ctx || r <= 0)
                                return;
                            ctx.clearRect(0, 0, width, height);
                            ctx.fillStyle = String(paintColor);
                            ctx.beginPath();
                            if (index === 0) {
                                // top-left corner, circle centred at (r,r)
                                ctx.moveTo(0, 0);
                                ctx.lineTo(r, 0);
                                ctx.arc(r, r, r, -Math.PI / 2, -Math.PI, true);
                                ctx.closePath();
                            } else if (index === 1) {
                                // top-right corner, circle centred at (0,r)
                                ctx.moveTo(r, 0);
                                ctx.lineTo(r, r);
                                ctx.arc(0, r, r, 0, -Math.PI / 2, true);
                                ctx.closePath();
                            } else if (index === 2) {
                                // bottom-left corner, circle centred at (r,0)
                                ctx.moveTo(0, 0);
                                ctx.lineTo(0, r);
                                ctx.lineTo(r, r);
                                ctx.arc(r, 0, r, Math.PI / 2, Math.PI, false);
                                ctx.closePath();
                            } else {
                                // bottom-right corner, circle centred at (0,0)
                                ctx.moveTo(r, 0);
                                ctx.lineTo(r, r);
                                ctx.lineTo(0, r);
                                ctx.arc(0, 0, r, Math.PI / 2, 0, true);
                                ctx.closePath();
                            }
                            ctx.fill();
                        }
                    }
                }

                Connections {
                    target: Theme
                    function onSurfaceChanged() { solidFrame.requestCornerPaint() }
                    function onPillFillChanged() { solidFrame.requestCornerPaint() }
                }
                function requestCornerPaint() {
                    for (let i = 0; i < cornerRepeater.count; i++) {
                        const item = cornerRepeater.itemAt(i);
                        if (item)
                            item.requestPaint();
                    }
                }
                onVisibleChanged: if (visible) Qt.callLater(requestCornerPaint)
            }
        }
    }
}
