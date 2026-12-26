pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "shared/m3.js" as M3

// Live theme singleton. Reads ~/.config/quickshell/settings.json and updates
// every bound property when the settings app writes a new version.
QtObject {
    id: root

    property var data: ({})
    property var barData: data.bar || ({})
    property var pillData: barData.pills || ({})
    property var elementData: barData.elements || ({})

    readonly property var elementLayout: {
        const fallback = {
            left: ["appMenu", "workspaces"],
            center: ["clock"],
            right: ["tray", "bluetooth", "network", "volume",
                    "brightness", "battery", "power"]
        };
        const saved = barData.elementLayout;
        if (!saved || typeof saved !== "object")
            return fallback;
        const keys = ["appMenu", "workspaces", "clock", "tray", "bluetooth",
                      "network", "volume", "brightness", "battery", "power"];
        const sectionOf = {
            appMenu: "left", workspaces: "left", clock: "center",
            tray: "right", bluetooth: "right", network: "right",
            volume: "right", brightness: "right", battery: "right", power: "right"
        };
        const seen = {};
        const out = { left: [], center: [], right: [] };
        const sections = ["left", "center", "right"];
        for (let s = 0; s < sections.length; s++) {
            const section = sections[s];
            const list = Array.isArray(saved[section]) ? saved[section] : fallback[section];
            for (let i = 0; i < list.length; i++) {
                const key = list[i];
                if (keys.indexOf(key) < 0 || seen[key])
                    continue;
                out[section].push(key);
                seen[key] = true;
            }
        }
        for (let i = 0; i < keys.length; i++) {
            const key = keys[i];
            if (!seen[key])
                out[sectionOf[key]].push(key);
        }

        // Live status symbols always sit directly before Bluetooth. The slot
        // is transient, so it is injected here instead of being a saved
        // setting; the trailing rule is drawn by StatusIndicators.
        let statusSection = "right";
        for (let s = 0; s < sections.length; s++) {
            if (out[sections[s]].indexOf("bluetooth") >= 0) {
                statusSection = sections[s];
                break;
            }
        }
        const statusList = out[statusSection];
        const bluetoothIndex = statusList.indexOf("bluetooth");
        statusList.splice(bluetoothIndex >= 0 ? bluetoothIndex : 0,
            0, "status");
        return out;
    }
    property var hyprData: data.hypr || ({})
    property var notifyData: data.notifications || ({})
    property var effectsData: data.effects || ({})

    // Optional Quickshell-rendered liquid glass. The shader lives in
    // shared/GlassSurface.qml; the compositor's own window blur is not
    // involved, so these panes work with Hyprland blur disabled.
    readonly property bool glassEnabled: effectsData.glass === true
    // Beat effects and edge ribbon: enabled by default in M3 Expressive,
    // persisted via Settings > Effects, and inactive outside M3 Expressive.
    readonly property bool beatEffects: effectsData.beatEffects !== false
    readonly property bool beatEdgeWaves: effectsData.beatEdgeWaves !== undefined
        ? effectsData.beatEdgeWaves !== false
        : (effectsData.spotifyEdgeWaves !== false)
    readonly property bool spotifyEdgeWaves: beatEdgeWaves
    readonly property real glassStrength: {
        const n = Number(effectsData.glassStrength);
        return isFinite(n) ? Math.max(25, Math.min(200, n)) / 100 : 1.0;
    }
    readonly property int glassBlur: {
        const n = Number(effectsData.glassBlur);
        return isFinite(n) ? Math.max(2, Math.min(48, Math.round(n))) : 14;
    }
    readonly property real glassTint: {
        const n = Number(effectsData.glassTint);
        return isFinite(n) ? Math.max(0, Math.min(80, n)) / 100 : 0.28;
    }
    // Live window backdrops are darker than the wallpaper. Panes over them
    // lift their finished colour to this luminance floor so the glass stays
    // readable instead of going black. Bright backdrops never hit the floor.
    readonly property real glassLift: 0.19

    // Shared liquid-glass recipe used by every Quickshell surface so topbar,
    // popups and panels match in tint, blur, refraction and luminance lift.
    readonly property real glassPaneTint: glassTint * 0.55
    readonly property int glassPaneBlur: Math.max(2, Math.min(64,
        Math.round(glassBlur * 1.4)))
    readonly property real glassPaneStrength: glassStrength
    readonly property real glassPaneLift: glassLift * 0.7

    // Quickshell surfaces use their saved opaque colours. When liquid glass
    // is on the pane itself is drawn by GlassSurface, so the plain colour
    // behind it becomes transparent.
    function panelFill(color, panel, alpha) {
        return glassEnabled ? "transparent" : color;
    }

    function popupFill(color) {
        return glassEnabled ? "transparent" : color;
    }
    property string lastText: ""

    // Typography. Default mode keeps the classic JetBrains Mono families;
    // M3 Expressive activates the selected font (Google Sans by default) and
    // the Font Switcher can override it explicitly.
    readonly property string uiStyle: data.uiStyle === "m3_expressive"
        ? "m3_expressive" : "default"
    readonly property bool m3Expressive: uiStyle === "m3_expressive"
    // Pixel-art icons follow the style unless automatic switching is off.
    readonly property bool pixelIcons: data.icons && data.icons.auto === false
        ? data.icons.set === "pixel" : !m3Expressive
    readonly property string styleFont: m3Expressive ? "Google Sans"
        : "JetBrainsMono Nerd Font"
    // Glyph-only controls use Nerd Font directly so icons survive any
    // proportional family selection.
    readonly property string iconFont: "JetBrainsMono Nerd Font"
    readonly property string fontOverride: {
        const fonts = data.fonts;
        if (fonts && typeof fonts === "object"
                && typeof fonts.family === "string"
                && fonts.family.trim().length > 0)
            return fonts.family.trim();
        return "";
    }
    readonly property bool fontCustom: !!(data.fonts
        && data.fonts.custom === true)
    readonly property string font: fontOverride.length > 0
        ? fontOverride : styleFont
    readonly property string mono: (m3Expressive || fontCustom)
        ? font : "JetBrainsMono Nerd Font Mono"
    readonly property bool reducedMotion: !!(data.reducedMotion === true
        || (data.effects && data.effects.reducedMotion === true)
        || (data.accessibility && (data.accessibility.reducedMotion === true
            || data.accessibility.reduceMotion === true)))
    readonly property bool performanceMode: !!(data.performanceMode === true
        || (data.effects && data.effects.performanceMode === true)
        || (data.accessibility && data.accessibility.performanceMode === true))

    function mixColor(a, b, amount) {
        const t = Math.min(1, Math.max(0, amount));
        return Qt.rgba(
            a.r * (1 - t) + b.r * t,
            a.g * (1 - t) + b.g * t,
            a.b * (1 - t) + b.b * t,
            1
        );
    }

    readonly property bool lightMode: data.themeMode === "light"

    readonly property color darkBg: "#0a0c11"
    readonly property color darkSubtext: "#8b96ab"
    readonly property color darkDim: "#5f6a80"
    readonly property color accentInk: "#0b3b5a"
    readonly property color baseSurface: barData.surface || "#11141b"
    readonly property color baseSurfaceAlt: barData.pill || "#171b24"
    readonly property color basePill: barData.pill || "#121722"
    readonly property color baseBorder: barData.pillBorder || "#232a37"
    readonly property color basePillBorder: barData.pillBorder || "#2b3547"
    readonly property color baseAccent: barData.accent || "#7cc7f5"
    readonly property color baseText: barData.text || "#cdd6e6"

    // Palette shared by every Quickshell panel. Dark mode uses the saved
    // colours as-is; light mode derives soft paper tones from them so the
    // existing colour controls still affect both modes.
    readonly property color white: "#ffffff"
    readonly property color lightBg: mixColor(darkBg, white, 0.94)
    readonly property color lightSurface: baseSurface
    readonly property color lightSurfaceAlt: basePill
    readonly property color lightBorder: mixColor(baseBorder, white, 0.62)
    readonly property color lightText: "#1c2430"
    readonly property color lightSubtext: "#4b5563"
    readonly property color lightDim: "#6b7280"
    readonly property color lightAccent: mixColor(baseAccent, accentInk, 0.42)

    // Classic cyan1de palette, kept intact for Default mode.
    readonly property color legacyBg: lightMode ? lightBg : darkBg
    readonly property color legacySurface: lightMode ? lightSurface : baseSurface
    readonly property color legacySurfaceAlt: lightMode ? lightSurfaceAlt : baseSurfaceAlt
    readonly property color legacyBorder: lightMode ? lightBorder : baseBorder
    readonly property color legacyText: lightMode ? lightText : baseText
    readonly property color legacySubtext: lightMode ? lightSubtext : darkSubtext
    readonly property color legacyDim: lightMode ? lightDim : darkDim
    readonly property color legacyAccent: lightMode ? lightAccent : baseAccent
    readonly property color legacyAccentSoft: mixColor(legacyAccent, white, 0.45)
    readonly property color legacyAccentAlt: mixColor(legacyAccent, white, 0.20)
    readonly property color legacyHover: Qt.lighter(legacySurfaceAlt, 1.14)
    readonly property color legacyActive: mixColor(legacySurfaceAlt, legacyAccent, 0.40)
    readonly property color legacyGreen: "#9bd48b"
    readonly property color legacyYellow: "#e6c384"
    readonly property color legacyRed: "#e78a8a"
    readonly property color legacyMauve: "#c6a0e8"

    // ---------------------------------------------------------------------
    // Material 3 Expressive token resolver + expressive motion helpers
    // ---------------------------------------------------------------------
    readonly property var m3: M3.resolve({
        uiStyle: uiStyle,
        lightMode: lightMode,
        bg: legacyBg,
        surface: legacySurface,
        surfaceAlt: legacySurfaceAlt,
        border: legacyBorder,
        text: legacyText,
        subtext: legacySubtext,
        dim: legacyDim,
        accent: legacyAccent,
        accentSoft: legacyAccentSoft,
        accentAlt: legacyAccentAlt,
        hover: legacyHover,
        active: legacyActive,
        red: legacyRed,
        mauve: legacyMauve,
        seedAccent: baseAccent,
        seedSurface: baseSurface,
        seedText: baseText,
        seedSubtext: darkSubtext
    })
    readonly property color surfaceContainerLowest: m3.surfaceContainerLowest
    readonly property color surfaceContainerLow: m3.surfaceContainerLow
    readonly property color surfaceContainer: m3.surfaceContainer
    readonly property color surfaceContainerHigh: m3.surfaceContainerHigh
    readonly property color surfaceContainerHighest: m3.surfaceContainerHighest
    readonly property color primary: m3.primary
    readonly property color onPrimary: m3.onPrimary
    readonly property color primaryContainer: m3.primaryContainer
    readonly property color onPrimaryContainer: m3.onPrimaryContainer
    readonly property color secondary: m3.secondary
    readonly property color onSecondary: m3.onSecondary
    readonly property color secondaryContainer: m3.secondaryContainer
    readonly property color onSecondaryContainer: m3.onSecondaryContainer
    readonly property color tertiary: m3.tertiary
    readonly property color onTertiary: m3.onTertiary
    readonly property color tertiaryContainer: m3.tertiaryContainer
    readonly property color onTertiaryContainer: m3.onTertiaryContainer
    readonly property color outline: m3.outline
    readonly property color outlineVariant: m3.outlineVariant
    readonly property color onSurface: m3.onSurface
    readonly property color onSurfaceVariant: m3.onSurfaceVariant
    readonly property color error: m3.error
    readonly property color onError: m3.onError

    // Effective palette aliases. Default mode reproduces the classic theme;
    // M3 Expressive remaps every surface, accent and ink role to the tonal
    // scheme so all existing components pick it up without moving controls.
    readonly property color bg: m3Expressive ? m3.surfaceContainerLowest : legacyBg
    readonly property color surface: m3Expressive ? m3.surfaceContainer : legacySurface
    readonly property color surfaceAlt: m3Expressive ? m3.surfaceContainerHigh : legacySurfaceAlt
    // M3 Expressive draws no hairlines in pop-ups and panels.
    readonly property color border: m3Expressive ? "transparent" : legacyBorder
    readonly property color text: m3Expressive ? m3.onSurface : legacyText
    readonly property color subtext: m3Expressive ? m3.onSurfaceVariant : legacySubtext
    readonly property color dim: m3Expressive ? m3.outline : legacyDim
    readonly property color accent: m3Expressive ? m3.primary : legacyAccent
    readonly property color accentSoft: m3Expressive
        ? m3.onSecondaryContainer : legacyAccentSoft
    readonly property color accentAlt: m3Expressive ? m3.tertiary : legacyAccentAlt
    readonly property color hover: m3Expressive
        ? m3.surfaceContainerHighest : legacyHover
    readonly property color active: m3Expressive
        ? m3.secondaryContainer : legacyActive
    readonly property color green: legacyGreen
    readonly property color yellow: legacyYellow
    readonly property color red: m3Expressive ? m3.error : legacyRed
    readonly property color mauve: m3Expressive ? m3.tertiary : legacyMauve

    // Expressive spring/damped motion. Reduced motion collapses every
    // transition to a single frame.
    readonly property bool motionOff: reducedMotion || performanceMode
    readonly property int motionInstant: motionOff ? 1 : 60
    readonly property int motionFast: motionOff ? 1 : 90
    readonly property int motionBase: motionOff ? 1 : 150
    readonly property int motionSlow: motionOff ? 1 : 220
    // Pixel / M3 Expressive spatial spring tokens. Every token degrades to
    // restrained fast motion with no overshoot in Default mode.
    readonly property int motionSpringFast: motionOff ? 1 : (m3Expressive ? 280 : 180)
    readonly property int motionSpringBase: motionOff ? 1 : (m3Expressive ? 380 : 220)
    readonly property int motionSpringSlow: motionOff ? 1 : (m3Expressive ? 500 : 280)
    readonly property int springEasing: Easing.OutBack
    readonly property int m3eSpringFast: motionOff ? 1 : (m3Expressive ? 300 : 90)
    readonly property int m3eSpringBase: motionOff ? 1 : (m3Expressive ? 420 : 150)
    readonly property int m3eSpringSlow: motionOff ? 1 : (m3Expressive ? 540 : 220)
    readonly property real m3eOvershootSoft: m3Expressive ? 1.12 : 1.0
    readonly property real m3eOvershootFast: m3Expressive ? 1.24 : 1.0
    readonly property real m3eOvershootBounce: m3Expressive ? 1.46 : 1.0
    readonly property real m3ePressScale: m3Expressive ? 0.90 : 0.97
    readonly property real m3eActiveScale: m3Expressive ? 1.05 : 1.012
    readonly property real m3eHoverScale: m3Expressive ? 1.035 : 1.015
    readonly property int m3eMorphDuration: motionOff ? 1 : (m3Expressive ? 320 : 90)
    readonly property real m3eMorphOvershoot: m3Expressive ? 1.22 : 1.0
    readonly property int m3eStagger: motionOff ? 0 : (m3Expressive ? 34 : 18)
    // Qt Quick SpringAnimation tokens: low damping on M3E gives visible
    // Pixel overshoot; Default uses a stiff critical spring with no wobble.
    readonly property real m3eSpring: m3Expressive ? 4.2 : 32.0
    readonly property real m3eDamping: m3Expressive ? 0.30 : 1.0
    readonly property real m3eMass: 1.0
    readonly property real m3eEpsilon: 0.005
    // Pixel-valued springs stop at a quarter pixel: the invisible tail would
    // otherwise repaint its surface for another half second.
    readonly property real m3ePixelEpsilon: 0.25
    readonly property real m3eSpringScale: m3Expressive ? 0.92 : 0.97
    readonly property real motionEnterScale: motionOff ? 1.0 : 0.965
    readonly property int motionEnterOffset: motionOff ? 0 : 10

    // Calendar menu typography: Event Creator and Timetable Setup bind to
    // these tokens so M3 Expressive gets an expressive scale/weight/letter
    // spacing treatment while Default returns to the restrained scale.
    readonly property int menuHeadingSize: m3Expressive ? 15 : 11
    readonly property int menuHeadingWeight: m3Expressive ? Font.Bold : Font.DemiBold
    readonly property real menuHeadingSpacing: m3Expressive ? 0.15 : 0.0
    readonly property int menuSubtitleSize: m3Expressive ? 10 : 9
    readonly property int menuSubtitleWeight: m3Expressive ? Font.Medium : Font.Normal
    readonly property real menuSubtitleSpacing: m3Expressive ? 0.15 : 0.0
    readonly property int menuSectionSize: m3Expressive ? 10 : 9
    readonly property int menuSectionWeight: m3Expressive ? Font.DemiBold : Font.Normal
    readonly property real menuSectionSpacing: m3Expressive ? 0.5 : 0.0
    readonly property int menuLabelSize: m3Expressive ? 11 : 10
    readonly property int menuLabelWeight: m3Expressive ? Font.Medium : Font.Normal
    readonly property real menuLabelSpacing: m3Expressive ? 0.1 : 0.0
    readonly property int menuFieldSize: m3Expressive ? 11 : 10
    readonly property int menuFieldWeight: m3Expressive ? Font.Medium : Font.Normal
    readonly property real menuFieldSpacing: m3Expressive ? 0.12 : 0.0
    readonly property int menuTimeSize: m3Expressive ? 12 : 11
    readonly property int menuTimeWeight: m3Expressive ? Font.DemiBold : Font.Normal
    readonly property real menuTimeSpacing: m3Expressive ? 0.3 : 0.0
    readonly property int menuCounterSize: m3Expressive ? 8 : 7
    readonly property int menuCounterWeight: m3Expressive ? Font.DemiBold : Font.Normal
    readonly property real menuCounterSpacing: m3Expressive ? 0.25 : 0.0
    readonly property int menuOptionSize: m3Expressive ? 9 : 8
    readonly property int menuOptionWeight: m3Expressive ? Font.Medium : Font.Normal
    readonly property real menuOptionSpacing: m3Expressive ? 0.2 : 0.0
    readonly property int menuButtonSize: m3Expressive ? 12 : 11
    readonly property int menuButtonWeight: m3Expressive ? Font.Bold : Font.Normal
    readonly property real menuButtonSpacing: m3Expressive ? 0.25 : 0.0
    readonly property int menuCompactButtonSize: m3Expressive ? 10 : 9
    readonly property int menuCompactButtonWeight: m3Expressive ? Font.DemiBold : Font.Normal
    readonly property real menuCompactButtonSpacing: m3Expressive ? 0.2 : 0.0
    readonly property int menuHintSize: m3Expressive ? 9 : 8
    readonly property int menuHintWeight: m3Expressive ? Font.Normal : Font.Normal
    readonly property real menuHintSpacing: m3Expressive ? 0.05 : 0.0
    readonly property int menuTabSize: m3Expressive ? 10 : 9
    readonly property real menuTabSpacing: m3Expressive ? 0.3 : 0.0
    readonly property int menuListTitleSize: m3Expressive ? 11 : 10
    readonly property int menuListSubtitleSize: m3Expressive ? 9 : 8

    function withAlpha(color, alpha) {
        if (color.a === 0)
            return color; // alpha on "transparent" would paint black
        return Qt.rgba(color.r, color.g, color.b,
            Math.max(0, Math.min(1, alpha)));
    }

    // Panel geometry. panelHeight is the actual thickness of every layout;
    // older configs may still contain pillHeight, which meant the same thing.
    readonly property int panelHeight: {
        if (barData.panelHeight !== undefined)
            return Math.max(30, Math.min(56, barData.panelHeight));
        if (barData.pillHeight !== undefined)
            return Math.max(30, Math.min(56, barData.pillHeight));
        return 34;
    }
    readonly property int pillRadius: barData.pillRadius !== undefined ? barData.pillRadius : 12
    readonly property int m3BarRadius: m3Expressive ? 999 : pillRadius
    readonly property int sideMargin: barData.sideMargin !== undefined ? barData.sideMargin : 10
    readonly property int iconSize: barData.iconSize !== undefined ? barData.iconSize : 15
    readonly property int barFontSize: barData.fontSize !== undefined ? barData.fontSize : 12
    readonly property real pillOpacity: barData.pillOpacity !== undefined ? barData.pillOpacity : 1.0
    // In M3 Expressive every topbar surface/pill role comes from the reactive
    // accent-derived tonal resolver. Default still honors the manual base
    // colors, but shifts them toward the live Accent so old saved surfaces
    // cannot leave a stale green tint behind when Accent changes.
    readonly property color pill: m3Expressive
        ? surfaceContainerHigh
        : mixColor(lightMode ? lightSurfaceAlt : basePill, legacyAccent,
            lightMode ? 0.16 : 0.24)
    readonly property color pillFill: Qt.rgba(pill.r, pill.g, pill.b, pillOpacity)
    readonly property color pillBorder: m3Expressive
        ? outlineVariant
        : mixColor(lightMode ? lightBorder : basePillBorder, legacyAccent,
            lightMode ? 0.20 : 0.28)

    // Panel placement: layout mode, screen edge and display filter.
    readonly property string barLayout: {
        const v = barData.layout;
        const known = ["pills", "unified", "unifiedCorners",
            "unifiedWrap", "island"];
        if (v === "unifiedRamp")
            return "unifiedWrap";
        if (v === "unified" && barData.unifiedCorners === true)
            return "unifiedCorners";
        if (known.indexOf(v) >= 0)
            return v;
        return "pills";
    }
    readonly property string barEdge: {
        const v = barData.edge;
        return (v === "bottom" || v === "left" || v === "right") ? v : "top";
    }
    readonly property bool barVertical: barEdge === "left" || barEdge === "right"
    readonly property string barDisplay: barData.display || "all"

    // Outer gaps now set both the window gap and the bar's breathing room.
    // Detached layouts reserve one gap around the bar; attached layouts sit
    // flush and leave all spacing to the compositor's outer gap.
    readonly property int outerGap: hyprData.gapsOut !== undefined
        ? Math.max(0, Math.min(20, hyprData.gapsOut)) : 5
    // Hyprland's window corner rounding, reused by the wrap frame so its
    // inner corners match the windows sitting inside it.
    readonly property int windowRounding: hyprData.rounding !== undefined
        ? Math.max(0, Math.min(20, hyprData.rounding)) : 5
    readonly property int barOuterInset: (barLayout === "pills"
        || barLayout === "unified") ? outerGap : 0
    readonly property int barHeight: panelHeight + barOuterInset
    readonly property bool barUnifiedCorners: barLayout === "unifiedCorners"
        || barLayout === "unifiedWrap"

    // Unified layouts can either encapsulate each section in its own pill
    // backplate or sit on one continuous bar (Settings > Panel > Layout).
    readonly property bool barUnifiedLayout: barLayout === "unified"
        || barLayout === "unifiedCorners" || barLayout === "unifiedWrap"
    readonly property bool unifiedSectionPills: barUnifiedLayout
        && barData.encapsulateSections !== false
    readonly property color unifiedSectionPillFill: {
        if (m3Expressive) {
            if (glassEnabled)
                return Qt.rgba(primary.r, primary.g, primary.b, 0.20);
            return mixColor(surfaceContainerHighest, primary, 0.10);
        }
        if (glassEnabled) {
            const tinted = mixColor(pill, legacyAccent, 0.22);
            return Qt.rgba(tinted.r, tinted.g, tinted.b, 0.22);
        }
        // Default mode lifts capsules just slightly above the popup-coloured
        // bar so sections stay readable without looking like bright pills.
        return mixColor(surface, legacyAccent, 0.12);
    }
    readonly property color workspaceMarkerFill: m3Expressive
        ? secondaryContainer
        : mixColor(unifiedSectionPills ? unifiedSectionPillFill : pillFill,
            legacyAccent, 0.44)
    // Replay status sits above the section pill, so it gets an accent-tinted
    // container colour instead of a neutral gray/green saved fill.
    readonly property color statusChipFill: m3Expressive
        ? primaryContainer
        : mixColor(unifiedSectionPills ? unifiedSectionPillFill : pillFill,
            legacyAccent, 0.36)

    // Section content keeps the regular palette; aliases are accent-reactive
    // in both Default and M3 Expressive so active pills, badges and indicators
    // always follow the live Accent.
    readonly property color barInk: text
    readonly property color barMutedInk: subtext
    readonly property color barDimInk: dim
    readonly property color barHover: m3Expressive
        ? hover : mixColor(legacySurfaceAlt, legacyAccent, 0.18)
    readonly property color barActive: active
    readonly property color barBorder: m3Expressive
        ? outlineVariant
        : mixColor(legacyBorder, legacyAccent, 0.28)
    readonly property color barSurfaceAlt: m3Expressive
        ? surfaceAlt
        : mixColor(legacySurfaceAlt, legacyAccent, 0.24)

    // Individually removable panel elements. Missing keys default to visible.
    readonly property bool showAppMenu: elementData.appMenu !== false
    readonly property bool showWorkspaces: elementData.workspaces !== false
    readonly property bool showClock: elementData.clock !== false
    readonly property bool showTray: elementData.tray !== false
    readonly property bool showBluetooth: elementData.bluetooth !== false
    readonly property bool showNetwork: elementData.network !== false
    readonly property bool showVolume: elementData.volume !== false
    readonly property bool showBrightness: elementData.brightness !== false
    readonly property bool showBattery: elementData.battery !== false
    readonly property bool showPower: elementData.power !== false

    readonly property bool calendarMedia: barData.calendarMedia !== undefined ? barData.calendarMedia : true
    readonly property string calendarMediaPosition: {
        const v = barData.calendarMediaPosition;
        return (v === "top" || v === "bottom") ? v : "bottom";
    }
    readonly property string calendarNotificationsSide: {
        const v = barData.calendarNotificationsSide;
        return (v === "left" || v === "right") ? v : "right";
    }
    readonly property int calendarWidth: {
        const n = Number(barData.calendarWidth);
        return isFinite(n) ? Math.max(700, Math.min(1100, n)) : 700;
    }
    readonly property bool calendarNotifications: notifyData.calendarNotifications !== undefined ? notifyData.calendarNotifications : true
    // Notification daemon settings (hosted in this process).
    readonly property string notifyPosition: notifyData.position || "top-right"
    readonly property int notifyTimeout: notifyData.timeout !== undefined ? notifyData.timeout : 5000
    readonly property int notifyMaxVisible: notifyData.maxVisible !== undefined ? notifyData.maxVisible : 4
    readonly property bool notifyPauseOnHover: notifyData.pauseOnHover !== undefined ? notifyData.pauseOnHover : true
    readonly property bool notifyPersistent: notifyData.persistent !== undefined ? notifyData.persistent : false
    readonly property bool notifyShowAppIcon: notifyData.showAppIcon !== undefined ? notifyData.showAppIcon : true
    readonly property bool notifyShowAppName: notifyData.showAppName !== undefined ? notifyData.showAppName : true
    readonly property bool lowBatteryEnabled: notifyData.lowBatteryEnabled !== undefined ? notifyData.lowBatteryEnabled : true
    readonly property int lowBatteryThreshold: notifyData.lowBatteryThreshold !== undefined ? notifyData.lowBatteryThreshold : 20

    // Pill positions, stored as fractions of the available bar width.
    readonly property real pillLeft: pillData.left !== undefined ? pillData.left : 0
    readonly property real pillCenter: pillData.center !== undefined ? pillData.center : 0.5
    readonly property real pillRight: pillData.right !== undefined ? pillData.right : 1

    // Shared corner radii. Default keeps the classic cyan1de progression;
    // M3 Expressive uses large rounded containers and full-pill controls.
    readonly property int panelRadius: m3Expressive ? 26 : pillRadius
    readonly property int controlRadius: m3Expressive ? 20
        : Math.round(panelRadius * 2 / 3)
    readonly property int cardRadius: m3Expressive ? 28 : panelRadius
    readonly property int rowRadius: m3Expressive ? 18 : panelRadius
    readonly property int dialogRadius: m3Expressive ? 28 : panelRadius

    function controlRadiusFor(width, height) {
        return Math.min(controlRadius, Math.min(width, height) / 2);
    }

    // Wallpaper
    readonly property string wallpaper: data.wallpaper || ""
    readonly property string wallpaperMode: data.wallpaperMode || "crop"
    // settings.json may store "~" for portability; QML needs a real path.
    readonly property string resolvedWallpaper: wallpaper.startsWith("~/")
        ? (Quickshell.env("HOME") || "") + wallpaper.substring(1)
        : wallpaper

    function reload() {
        try {
            reader.reload();
            reader.waitForJob();
            const text = reader.text();
            if (!text || text === lastText)
                return;
            lastText = text;
            data = JSON.parse(text);
        } catch (e) {
            // Keep the previous theme if the file is mid-write or invalid.
        }
    }

    property FileView reader: FileView {
        path: Quickshell.env("HOME") + "/.config/quickshell/settings.json"
        preload: true
        blockLoading: true
        watchChanges: true
        printErrors: false
        onLoadedChanged: if (loaded) root.reload()
        onFileChanged: root.reload()
    }
}
