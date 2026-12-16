import QtQuick

// Liquid-glass pane drawn entirely by Quickshell. The caller supplies a
// backdrop item whose local (0,0) is the top-left of the screen (a wallpaper
// image for the bar, a live screen capture for popups) plus the region of that
// backdrop that sits behind this pane. The shader refracts and blurs that
// region, then draws it as a rounded rectangle.

Item {
    id: root

    property Item backdrop: null
    // Hide the backdrop item after rendering it into the shader texture. Live
    // backdrops (DesktopBackdrop) must stay in the scene to keep updating, so
    // they pass false and remain invisible with opacity ~0 instead.
    property bool hideBackdrop: true
    // Region of the backdrop behind this pane, in backdrop/screen coordinates.
    property rect sourceRect: Qt.rect(0, 0, 0, 0)
    // How much extra backdrop to capture beyond the shadow padding, so the
    // refraction and blur near the edge have real pixels to pull in.
    property int margin: 48
    // Padding inside the shader item for the drop shadow.
    property int pad: 10
    property real radius: 0
    property real tint: 0.28
    property real strength: 1.0
    property real blur: 14
    property real shadow: 1.0
    property bool dark: true
    // Flat white lift drawn over the shader in dark mode. The dark tint pulls
    // dark backdrops toward black; a little veil keeps the pane legible
    // without the washed-out look of the light-mode (white) tint.
    property real lighten: 0.0
    // Fine noise over the glass. Zero for the live window panes, where the
    // backdrop is already soft and grain reads as digital noise.
    property real grain: 0.02
    // Minimum luminance of the finished glass colour. Live window backdrops
    // can be much darker than the wallpaper, so the panes over them lift the
    // result to a readable floor instead of turning into black glass.
    property real lift: 0.0
    // Colour the flat tint pulls toward in dark mode. Near black keeps the
    // wallpaper panes deep; live window panes pass the theme surface so a
    // grey window behind still reads as tinted glass instead of grey glass.
    property color tintColor: "#17171a"
    property bool active: true
    // Keep the backdrop texture live while the shader is visible. Turn this
    // off for static backdrops (like the wallpaper) that cover a large area,
    // so the pane does not re-blur the whole surface every frame.
    property bool liveBackdrop: true
    // Debug view for development: 1 shows the raw backdrop texture.
    property real debug: 0
    // Flat pane used while the shader is loading or unavailable. Callers pass
    // their own surface colour so this component stays theme-agnostic.
    property color fallbackColor: "#cc1e1e20"
    property color fallbackBorder: "transparent"

    readonly property real shaderWidth: root.width + root.pad * 2
    readonly property real shaderHeight: root.height + root.pad * 2

    // The capture crop normally extends `pad + margin` beyond the pane so the
    // refraction has real pixels to pull from. A pane at the screen edge would
    // push that rectangle into negative coordinates, which makes the capture
    // unrenderable on some compositors, so clamp the crop to the backdrop and
    // carry the missing part in srcOffset instead.
    readonly property real backdropWidth: root.backdrop
        ? (root.backdrop.width > 0 ? root.backdrop.width
            : root.backdrop.implicitWidth) : 0
    readonly property real backdropHeight: root.backdrop
        ? (root.backdrop.height > 0 ? root.backdrop.height
            : root.backdrop.implicitHeight) : 0
    readonly property real cropLeft: Math.max(0, Math.floor(root.sourceRect.x
        - root.pad - root.margin))
    readonly property real cropTop: Math.max(0, Math.floor(root.sourceRect.y
        - root.pad - root.margin))
    readonly property real cropRight: root.backdropWidth > 0
        ? Math.min(root.backdropWidth, Math.ceil(root.sourceRect.x
            + root.width + root.pad + root.margin))
        : root.cropLeft + root.width + (root.pad + root.margin) * 2
    readonly property real cropBottom: root.backdropHeight > 0
        ? Math.min(root.backdropHeight, Math.ceil(root.sourceRect.y
            + root.height + root.pad + root.margin))
        : root.cropTop + root.height + (root.pad + root.margin) * 2
    readonly property real cropWidth: Math.max(1, root.cropRight - root.cropLeft)
    readonly property real cropHeight: Math.max(1, root.cropBottom - root.cropTop)
    readonly property vector2d backdropOffset: Qt.vector2d(
        root.sourceRect.x - root.pad - root.cropLeft,
        root.sourceRect.y - root.pad - root.cropTop)
    readonly property bool ready: root.active && root.backdrop !== null
        && root.width > 0 && root.height > 0 && fx.status === ShaderEffect.Compiled

    // Re-grab a static backdrop (useful when liveBackdrop is off).
    function refresh() {
        crop.scheduleUpdate()
    }

    // Backdrops containing live window captures do not notify the shader
    // source when a new frame arrives, so a `live` source keeps showing the
    // frame from when the surface opened. Re-grab the crop explicitly while
    // the pane is visible instead; 20 fps is enough for a blur behind UI.
    Timer {
        interval: 50
        repeat: true
        running: root.active && root.liveBackdrop
        onTriggered: crop.scheduleUpdate()
    }

    // A live backdrop only changes in the scene graph, which does not by
    // itself ask an idle shell window for another frame. An imperceptible
    // animation keeps the window presenting frames while the glass is open,
    // so the backdrop texture is actually re-grabbed instead of freezing on
    // the frame from when the surface opened.
    property real repaintTick: 0
    NumberAnimation on repaintTick {
        from: 0
        to: 1
        duration: 700
        loops: Animation.Infinite
        // Pump frames until the shader has compiled, then keep pumping only
        // for live backdrops. A static pane stops as soon as it is ready.
        running: root.active && (root.liveBackdrop
            || fx.status !== ShaderEffect.Compiled)
    }

    visible: root.active
    clip: false


    ShaderEffectSource {
        id: crop
        sourceItem: root.active ? root.backdrop : null
        sourceRect: Qt.rect(root.cropLeft, root.cropTop,
            root.cropWidth, root.cropHeight)
        textureSize: Qt.size(Math.max(1, Math.round(root.cropWidth)),
            Math.max(1, Math.round(root.cropHeight)))
        hideSource: root.hideBackdrop
        // Explicitly re-grabbed by the timer above for live backdrops.
        live: false
        mipmap: true
        visible: false
    }

    // Flat fallback while the shader is compiled or if the platform cannot
    // render it. The caller's own surface colour is the final fallback.
    Rectangle {
        anchors.fill: parent
        radius: root.radius
        visible: root.active && fx.status !== ShaderEffect.Compiled
        color: root.fallbackColor
        border.width: root.fallbackBorder === "transparent" ? 0 : 1
        border.color: root.fallbackBorder
    }

    ShaderEffect {
        id: fx

        x: -root.pad
        y: -root.pad
        width: root.shaderWidth
        height: root.shaderHeight
        visible: root.active
        fragmentShader: Qt.resolvedUrl("shaders/liquidglass.frag.qsb")

        property variant src: crop
        property vector2d itemSize: Qt.vector2d(width, height)
        property vector2d glassSize: Qt.vector2d(root.width, root.height)
        property vector2d srcSize: Qt.vector2d(root.cropWidth, root.cropHeight)
        property vector2d srcOffset: root.backdropOffset
        property real pad: root.pad
        property real radius: root.radius
        property real bezel: Math.min(root.height * 0.36, 26)
        property real thickness: 18 * root.strength
        property real dispersion: 0.05 * root.strength
        property real blurPx: root.blur
        property real tintMix: Math.min(0.85, root.tint * 2.0)
        property real saturation: 1.22
        property real dark: root.dark ? 1 : 0
        property real debug: root.debug
        property real rim: 0.45
        property real grain: root.grain + root.repaintTick * 0.000001
        property real magnify: 0.02 * root.strength
        property real shadowAmt: root.shadow
        property real rimTint: 1
        property real ringW: 0
        property real flatInner: 0
        property real lift: root.lift
        property vector3d tintColor: Qt.vector3d(root.tintColor.r,
            root.tintColor.g, root.tintColor.b)
    }

    // Above the shader, below the caller's content (GlassSurface itself is
    // placed behind the content by the caller).
    Rectangle {
        anchors.fill: parent
        radius: root.radius
        color: "white"
        opacity: root.active && root.dark ? root.lighten : 0
        visible: opacity > 0.001
    }
}
