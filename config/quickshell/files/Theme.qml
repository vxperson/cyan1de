pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "shared/m3.js" as M3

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

    // Shared liquid-glass recipe used by every Quickshell surface so topbar,
    // popups and panels match in tint, blur, refraction and luminance lift.
    readonly property real glassPaneTint: glassTint * 0.55
    readonly property int glassPaneBlur: Math.max(2, Math.min(64,
        Math.round(glassBlur * 1.4)))
    readonly property real glassPaneStrength: glassStrength
    readonly property real glassPaneLift: glassLift * 0.7

    // Reduced motion is honoured from settings.json and from a managed
    // ui_overrides.lua that disables the Hyprland animation tree.
    readonly property bool reducedMotion: !!(data.reducedMotion === true
        || effectsData.reducedMotion === true
        || accessibilityData.reducedMotion === true
        || accessibilityData.reduceMotion === true
        || uiReducedMotion)
    readonly property bool performanceMode: !!(data.performanceMode === true
        || effectsData.performanceMode === true
        || accessibilityData.performanceMode === true)

    // Shared motion language. Reduced motion keeps every state change but
    // collapses the duration to a single frame.
    readonly property bool motionOff: reducedMotion || performanceMode
    readonly property int motionInstant: motionOff ? 1 : 60
    readonly property int motionFast: motionOff ? 1 : 100
    readonly property int motionBase: motionOff ? 1 : 180
    readonly property int motionSlow: motionOff ? 1 : 280
    readonly property int motionStagger: motionOff ? 0 : 26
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
    readonly property real motionEnterScale: motionOff ? 1.0 : 0.962
    readonly property int motionEnterOffset: motionOff ? 0 : 14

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
    readonly property color legacyAccentInk: "#0b2635"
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
    readonly property color lightAccent: mixColor(baseAccent, legacyAccentInk, 0.42)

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
    readonly property color legacyAccentTeal: lightMode
        ? mixColor("#59c7b7", legacyAccentInk, 0.28) : "#5fd6c2"
    readonly property color legacyHover: Qt.lighter(legacySurfaceAlt, 1.14)
    readonly property color legacyActive: mixColor(legacySurfaceAlt, legacyAccent, 0.40)
    readonly property color legacyGreen: "#9bd48b"
    readonly property color legacyYellow: "#e6c384"
    readonly property color legacyRed: "#e78a8a"
    readonly property color legacyMauve: "#c6a0e8"
    readonly property color legacyOrange: "#f0a76a"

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

    readonly property color bg: m3Expressive ? m3.surfaceContainerLowest : legacyBg
    readonly property color surface: m3Expressive ? m3.surfaceContainer : legacySurface
    readonly property color surfaceAlt: m3Expressive ? m3.surfaceContainerHigh : legacySurfaceAlt
    readonly property color border: m3Expressive ? m3.outlineVariant : legacyBorder
    readonly property color text: m3Expressive ? m3.onSurface : legacyText
    readonly property color subtext: m3Expressive ? m3.onSurfaceVariant : legacySubtext
    readonly property color dim: m3Expressive ? m3.outline : legacyDim
    readonly property color accent: m3Expressive ? m3.primary : legacyAccent
    readonly property color accentSoft: m3Expressive
        ? m3.onSecondaryContainer : legacyAccentSoft
    readonly property color accentAlt: m3Expressive ? m3.tertiary : legacyAccentAlt
    readonly property color accentTeal: m3Expressive
        ? m3.secondary : legacyAccentTeal
    readonly property color hover: m3Expressive
        ? m3.surfaceContainerHighest : legacyHover
    readonly property color active: m3Expressive
        ? m3.secondaryContainer : legacyActive
    readonly property color green: legacyGreen
    readonly property color yellow: legacyYellow
    readonly property color red: m3Expressive ? m3.error : legacyRed
    readonly property color mauve: m3Expressive ? m3.tertiary : legacyMauve
    readonly property color orange: legacyOrange
    readonly property color accentInk: m3Expressive
        ? m3.onPrimary : legacyAccentInk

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
    readonly property int panelRadius: m3Expressive ? 26 : pillRadius + 2
    readonly property int controlRadius: m3Expressive ? 20
        : Math.round(panelRadius * 2 / 3)
    readonly property int cardRadius: m3Expressive ? 28
        : Math.max(10, panelRadius + 2)
    readonly property int rowRadius: m3Expressive ? 18 : panelRadius
    readonly property int dialogRadius: m3Expressive ? 28 : panelRadius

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

    function parseUiOverrides() {
        try {
            uiReader.reload();
            uiReader.waitForJob();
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
        watchChanges: true
        printErrors: false
        onLoadedChanged: if (loaded) root.reload()
        onFileChanged: root.reload()
    }

    property FileView uiReader: FileView {
        path: Quickshell.env("HOME") + "/.config/hypr/hyprland/ui_overrides.lua"
        preload: true
        blockLoading: true
        watchChanges: true
        printErrors: false
        onLoadedChanged: if (loaded) root.parseUiOverrides()
        onFileChanged: root.parseUiOverrides()
    }

    // ---------------------------------------------------------------------
    // cyan1de Files helpers and aliases. Both cyan1de Default and the
    // Material 3 Expressive design are supported through the shared palette
    // and motion tokens above.
    // ---------------------------------------------------------------------
    readonly property string home: Quickshell.env("HOME") || ""
    readonly property bool dark: !lightMode
    // Default mode keeps the small corners of the other cyan1de apps.
    function round(radius) {
        return m3Expressive ? radius : Math.min(radius, controlRadius);
    }

    readonly property color surfaceLowest: bg
    readonly property color surfaceLow: m3Expressive
        ? surfaceContainerLow : (lightMode ? lightBg : legacySurface)
    readonly property color surfaceC: m3Expressive
        ? surfaceContainer : (lightMode ? legacySurfaceAlt : legacySurface)
    readonly property color surfaceHigh: m3Expressive
        ? surfaceContainerHigh : legacyHover
    readonly property color surfaceHighest: m3Expressive
        ? surfaceContainerHighest : Qt.lighter(legacyHover, 1.06)
    readonly property color ink: text
    readonly property color inkVar: subtext
    readonly property color inkPrimary: m3Expressive ? onPrimary : accentInk
    readonly property color inkPrimaryC: onPrimaryContainer
    readonly property color inkSecondaryC: accentSoft
    readonly property color errorContainer: m3Expressive
        ? m3.error : withAlpha(error, 0.18)
    readonly property color inkErrorC: m3Expressive ? onError : error

    readonly property int rXS: m3Expressive ? 10 : 6
    readonly property int rS: m3Expressive ? 14 : 9
    readonly property int rM: m3Expressive ? 20 : 12
    readonly property int rL: m3Expressive ? 24 : 16
    readonly property int rXL: m3Expressive ? 30 : 20

    readonly property var emph: [0.2, 0, 0, 1, 1, 1]
    readonly property var decel: [0.05, 0.7, 0.1, 1, 1, 1]
    readonly property var accel: [0.3, 0, 0.8, 0.15, 1, 1]

    function d(ms) {
        return motionOff ? 1 : Math.max(1, Math.round(ms));
    }
    function mix(a, b, k) {
        return mixColor(a, b, k);
    }
    function alpha(c, a) {
        return withAlpha(c, a);
    }
    function url(path) {
        if (!path)
            return "";
        return "file://" + String(path).split("/").map(encodeURIComponent).join("/");
    }
    function size(bytes) {
        if (bytes === undefined || bytes === null || bytes < 0)
            return "";
        if (bytes < 1000)
            return bytes + " B";
        const units = ["kB", "MB", "GB", "TB"];
        let value = bytes / 1000;
        let i = 0;
        while (value >= 1000 && i < units.length - 1) {
            value /= 1000;
            i++;
        }
        return (value < 10 ? value.toFixed(1) : Math.round(value))
            + " " + units[i];
    }
    function when(dt) {
        if (!dt)
            return "";
        const date = new Date(dt);
        const now = new Date();
        if (isNaN(date.getTime()))
            return "";
        const day = 86400000;
        const today = new Date(now.getFullYear(), now.getMonth(),
            now.getDate()).getTime();
        if (date.getTime() >= today)
            return Qt.formatTime(date, "hh:mm");
        if (date.getTime() >= today - day)
            return "Yesterday " + Qt.formatTime(date, "hh:mm");
        if (date.getFullYear() === now.getFullYear())
            return Qt.formatDate(date, "d MMM");
        return Qt.formatDate(date, "d MMM yyyy");
    }
    function kind(name, isDir) {
        if (isDir)
            return "folder";
        const e = String(name).toLowerCase().replace(/^.*\./, "");
        if (/^(jpe?g|png|webp|gif|bmp|svg|avif|heic|tiff?|ico|jxl)$/.test(e))
            return "image";
        if (/^(mp4|mkv|webm|mov|avi|m4v|flv|wmv|ogv)$/.test(e))
            return "video";
        if (/^(mp3|flac|ogg|opus|wav|m4a|aac|wma|alac|aiff?)$/.test(e))
            return "audio";
        if (/^(zip|tar|gz|tgz|xz|zst|bz2|7z|rar|iso|deb|rpm)$/.test(e))
            return "archive";
        if (e === "pdf")
            return "pdf";
        if (/^(txt|md|odt|docx?|rtf|org|log|csv|ods|xlsx?|odp|pptx?|epub)$/.test(e))
            return "doc";
        if (/^(sh|py|js|ts|qml|c|cpp|h|rs|go|java|lua|json|toml|ya?ml|kdl|conf|css|html|xml|ini|nix|fish)$/.test(e))
            return "code";
        if (/^(appimage|desktop|exe|flatpakref)$/.test(e))
            return "app";
        return "other";
    }
    function kindColor(k) {
        const m3colors = {
            image: "#f2b8b5", video: "#ffb870", audio: "#d0bcff",
            doc: "#a8c7fa", code: "#9fe0b0", archive: "#e6c07a",
            pdf: "#ff8e80", app: "#8fd1ff", other: "#c4c6d0"
        };
        if (m3Expressive)
            return mixColor(m3colors[k] || m3colors.other, primary, 0.25);
        const classic = {
            image: legacyRed, video: legacyYellow, audio: legacyMauve,
            doc: legacyAccent, code: legacyGreen, archive: legacyYellow,
            pdf: legacyRed, app: legacyAccentAlt, other: legacySubtext
        };
        return classic[k] || classic.other;
    }
    function kindIcon(k) {
        return ({
            folder: "folder", image: "image", video: "movie",
            audio: "music_note", archive: "folder_zip", pdf: "file_pdf_box",
            doc: "file_document", code: "code_tags", app: "rocket_launch",
            other: "file_outline"
        })[k] || "file_outline";
    }
}
