pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Live cyan1de theme for the package store. Everything except the store-only
// additions comes from the same settings.json contract used by the other
// Quickshell panels, so colours, glass, typography and motion stay in sync.
QtObject {
    id: root

    property var data: ({})
    property var barData: data.bar || ({})
    property var effectsData: data.effects || ({})
    property var accessibilityData: data.accessibility || ({})
    property string lastText: ""
    property string uiOverridesText: ""
    property bool uiReducedMotion: false

    readonly property var emojiFont: "Noto Color Emoji"
    readonly property string font: "JetBrainsMono Nerd Font"
    readonly property string mono: "JetBrainsMono Nerd Font Mono"

    readonly property bool glassEnabled: effectsData.glass === true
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
    readonly property real glassLift: 0.19

    // Reduced motion is honoured from settings.json and from a managed
    // ui_overrides.lua that disables the Hyprland animation tree.
    readonly property bool reducedMotion: data.reducedMotion === true
        || effectsData.reducedMotion === true
        || accessibilityData.reducedMotion === true
        || accessibilityData.reduceMotion === true
        || uiReducedMotion

    // Shared motion language. Reduced motion keeps every state change but
    // collapses the duration to a single frame.
    readonly property int motionInstant: reducedMotion ? 1 : 60
    readonly property int motionFast: reducedMotion ? 1 : 100
    readonly property int motionBase: reducedMotion ? 1 : 180
    readonly property int motionSlow: reducedMotion ? 1 : 280
    readonly property int motionStagger: reducedMotion ? 0 : 26
    readonly property real motionEnterScale: reducedMotion ? 1.0 : 0.962
    readonly property int motionEnterOffset: reducedMotion ? 0 : 14

    function mixColor(a, b, amount) {
        const t = Math.min(1, Math.max(0, amount));
        return Qt.rgba(
            a.r * (1 - t) + b.r * t,
            a.g * (1 - t) + b.g * t,
            a.b * (1 - t) + b.b * t,
            1
        );
    }

    function withAlpha(color, alpha) {
        return Qt.rgba(color.r, color.g, color.b,
            Math.max(0, Math.min(1, alpha)));
    }

    readonly property bool lightMode: data.themeMode === "light"
    readonly property color darkBg: "#0a0c11"
    readonly property color darkSubtext: "#8b96ab"
    readonly property color darkDim: "#5f6a80"
    readonly property color accentInk: "#0b2635"
    readonly property color baseSurface: barData.surface || "#11141b"
    readonly property color baseSurfaceAlt: barData.pill || "#171b24"
    readonly property color basePill: barData.pill || "#121722"
    readonly property color baseBorder: barData.pillBorder || "#232a37"
    readonly property color basePillBorder: barData.pillBorder || "#2b3547"
    readonly property color baseAccent: barData.accent || "#7cc7f5"
    readonly property color baseText: barData.text || "#cdd6e6"

    readonly property color white: "#ffffff"
    readonly property color lightBg: mixColor(darkBg, white, 0.94)
    readonly property color lightSurface: baseSurface
    readonly property color lightSurfaceAlt: baseSurfaceAlt
    readonly property color lightBorder: mixColor(baseBorder, white, 0.62)
    readonly property color lightText: "#1c2430"
    readonly property color lightSubtext: "#4b5563"
    readonly property color lightDim: "#6b7280"
    readonly property color lightAccent: mixColor(baseAccent, accentInk, 0.42)

    readonly property color bg: lightMode ? lightBg : darkBg
    readonly property color surface: lightMode ? lightSurface : baseSurface
    readonly property color surfaceAlt: lightMode ? lightSurfaceAlt : baseSurfaceAlt
    readonly property color border: lightMode ? lightBorder : baseBorder
    readonly property color text: lightMode ? lightText : baseText
    readonly property color subtext: lightMode ? lightSubtext : darkSubtext
    readonly property color dim: lightMode ? lightDim : darkDim
    readonly property color accent: lightMode ? lightAccent : baseAccent
    readonly property color accentSoft: mixColor(accent, white, 0.45)
    readonly property color accentAlt: mixColor(accent, white, 0.20)
    readonly property color accentTeal: lightMode
        ? mixColor("#59c7b7", accentInk, 0.28) : "#5fd6c2"
    readonly property color hover: Qt.lighter(surfaceAlt, 1.14)
    readonly property color active: mixColor(surfaceAlt, accent, 0.18)
    readonly property color green: "#9bd48b"
    readonly property color yellow: "#e6c384"
    readonly property color red: "#e78a8a"
    readonly property color mauve: "#c6a0e8"
    readonly property color orange: "#f0a76a"

    readonly property color shadow: Qt.rgba(0, 0, 0, lightMode ? 0.16 : 0.46)
    readonly property color scrim: Qt.rgba(0, 0, 0, lightMode ? 0.18 : 0.34)
    readonly property color cardFill: glassEnabled ? "transparent"
        : Qt.rgba(surface.r, surface.g, surface.b, 0.985)
    readonly property color innerFill: Qt.rgba(surfaceAlt.r, surfaceAlt.g,
        surfaceAlt.b, glassEnabled ? 0.58 : 0.62)
    readonly property color innerFillStrong: Qt.rgba(surfaceAlt.r, surfaceAlt.g,
        surfaceAlt.b, glassEnabled ? 0.78 : 0.9)
    readonly property color chipFill: Qt.rgba(surfaceAlt.r, surfaceAlt.g,
        surfaceAlt.b, 0.72)

    readonly property int panelHeight: {
        if (barData.panelHeight !== undefined)
            return Math.max(30, Math.min(56, barData.panelHeight));
        if (barData.pillHeight !== undefined)
            return Math.max(30, Math.min(56, barData.pillHeight));
        return 34;
    }
    readonly property int pillRadius: barData.pillRadius !== undefined ? barData.pillRadius : 12
    readonly property int panelRadius: pillRadius + 2
    readonly property int controlRadius: Math.round(panelRadius * 2 / 3)
    readonly property int cardRadius: Math.max(10, panelRadius + 2)

    readonly property string wallpaper: data.wallpaper || ""
    readonly property string wallpaperMode: data.wallpaperMode || "crop"
    readonly property string resolvedWallpaper: wallpaper.startsWith("~/")
        ? (Quickshell.env("HOME") || "") + wallpaper.substring(1)
        : wallpaper

    function sourceColor(source) {
        switch (String(source || "").toLowerCase()) {
        case "core": return accent;
        case "extra": return accentTeal;
        case "multilib": return mauve;
        case "aur": return orange;
        case "flathub": return "#5fb9e8";
        case "local": return subtext;
        default: return accent;
        }
    }

    function sourceSoft(source, alpha) {
        return withAlpha(sourceColor(source), alpha === undefined ? 0.16 : alpha);
    }

    function sourceLabel(source) {
        switch (String(source || "").toLowerCase()) {
        case "core": return "core";
        case "extra": return "extra";
        case "multilib": return "multilib";
        case "aur": return "AUR";
        case "flathub": return "Flathub";
        case "local": return "local";
        default: return String(source || "");
        }
    }

    function sourceGlyph(source) {
        switch (String(source || "").toLowerCase()) {
        case "core": return "󰣇";
        case "extra": return "󰏗";
        case "multilib": return "󰈹";
        case "aur": return "󰊤";
        case "flathub": return "󰟀";
        default: return "󰏗";
        }
    }

    function panelFill(color) {
        return glassEnabled ? "transparent" : color;
    }

    function popupFill(color) {
        return glassEnabled ? "transparent" : color;
    }

    function reload() {
        try {
            reader.reload();
            const text = reader.text();
            if (!text || text === lastText)
                return;
            lastText = text;
            data = JSON.parse(text);
        } catch (e) {
            // Keep the previous theme if the file is mid-write or invalid.
        }
    }

    function parseUiOverrides() {
        try {
            uiReader.reload();
            const text = uiReader.text();
            if (!text || text === uiOverridesText)
                return;
            uiOverridesText = text;
            // Accept both a managed block and a hand-written setting. Only
            // disable motion when the file explicitly says so.
            const disabled = /animations\s*=\s*\{[^}]*enabled\s*=\s*false/.test(text)
                || /animations\.enabled\s*=\s*false/.test(text)
                || /reduced[_-]?motion\s*=\s*true/i.test(text);
            uiReducedMotion = disabled;
        } catch (e) {
            uiReducedMotion = false;
        }
    }

    property FileView reader: FileView {
        path: Quickshell.env("HOME") + "/.config/quickshell/settings.json"
        preload: true
        blockLoading: true
        printErrors: false
        onLoadedChanged: if (loaded) root.reload()
    }

    property FileView uiReader: FileView {
        path: Quickshell.env("HOME") + "/.config/hypr/hyprland/ui_overrides.lua"
        preload: true
        blockLoading: true
        printErrors: false
        onLoadedChanged: if (loaded) root.parseUiOverrides()
    }

    property Timer poll: Timer {
        interval: 150
        repeat: true
        running: true
        onTriggered: root.reload()
    }
}
