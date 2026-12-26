import QtQuick
import QtQml.Models
import QtQuick.Layouts
import QtQuick.Controls.Basic
import QtQuick.Dialogs
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "shared"

// Quickshell Settings — desktop control center.
// Manages wallpaper (drawn by Quickshell), top bar appearance (live via the
// Theme singleton) and the Hyprland look & feel / autostart / environment.
ShellRoot {
    id: root

    readonly property string home: Quickshell.env("HOME") || ""
    readonly property string settingsPath: home + "/.config/quickshell/settings.json"
    readonly property string hyprDir: home + "/.config/hypr/hyprland"

    property bool shown: false
    property bool ready: false
    property real reveal: 0
    property bool closing: false
    property bool applying: false
    property bool pendingCloseAfterApply: false
    property string pendingApplyScript: ""
    property Item dragOverlayHost: null
    property int page: 0
    property int renderedPage: 0
    property int pageDirection: 1
    property int loadedPageMask: 0
    property int outgoingPageIndex: -1
    property bool outgoingPageActive: false
    readonly property real pageSlideDistance: 22
    readonly property bool pageMotionOn: root.shown
        && Theme.m3Expressive && !Theme.motionOff
    readonly property var currentPageLoader: {
        if (!root.shown)
            return null;
        if (root.searchActive)
            return searchPageLoader;
        return pageLoaderRepeater.itemAt(root.renderedPage);
    }
    property string appearanceSection: "panel"
    readonly property var appearanceSections: [
        { label: "Panel", value: "panel" },
        { label: "Style", value: "style" },
        { label: "Themes", value: "themes" },
        { label: "Cursor", value: "cursor" },
        { label: "Wallpaper", value: "wallpaper" },
        { label: "Typography", value: "fonts" }
    ]
    readonly property var appearanceSectionHints: ({
        panel: "Layout, elements, preview",
        style: "Theme mode, colours, sizing",
        themes: "Save and load appearance presets",
        cursor: "Pointer theme and size",
        wallpaper: "Wallpaper source and fit",
        fonts: "M3 Expressive, font switcher, drag-and-drop .ttf"
    })
    readonly property var appearanceSectionNames: ({
        panel: "Panel",
        style: "Style",
        themes: "Themes",
        cursor: "Cursor",
        wallpaper: "Wallpaper",
        fonts: "Typography"
    })

    // Search spans every control, not just page titles. The results are a
    // flat index built from the same labels and help text used by the pages,
    // plus the editable lists (keybinds, rules, autostart and environment).
    property string searchQuery: ""
    property string pendingSearchLabel: ""
    readonly property bool searchActive: root.searchQuery.trim().length > 0
    property bool confirmReset: false
    readonly property string statusIdle: "Saved locally — press Apply for Hyprland changes"
    readonly property var pages: [
        { icon: "󰖲", title: "Appearance",
            subtitle: "Wallpaper, panel, theme and cursor" },
        { icon: "", title: "Windows",
            subtitle: "Borders, rounding and gaps" },
        { icon: "", title: "Effects",
            subtitle: "Animations, blur and UI sounds" },
        { icon: "", title: "Input",
            subtitle: "Keyboard, mouse and touchpad behavior" },
        { icon: "󰌋", title: "Keybindings",
            subtitle: "Keyboard shortcuts and window actions" },
        { icon: "󰍹", title: "Monitors",
            subtitle: "Display layout and scaling" },
        { icon: "󰥔", title: "Lockscreen",
            subtitle: "Lock screen media controls, fingerprint unlock, idle dimming and lock" },
        { icon: "󰎟", title: "Notifications",
            subtitle: "Notification style and behavior" },
        { icon: "󱓞", title: "Autostart",
            subtitle: "Applications launched with your session" },
        { icon: "󰀻", title: "Programs",
            subtitle: "Default terminal, browser and utilities" },
        { icon: "󰫧", title: "Environment",
            subtitle: "Variables exported to every application" },
        { icon: "󰰞", title: "Rules",
            subtitle: "Window rules and per-app overrides" },
        { icon: "󰄄", title: "Screen Capturing",
            subtitle: "Recordings, replay clips and screenshots" }
    ]
    readonly property var currentPage: pages[page] || pages[0]

    function buildSearchResults() {
        const q = root.searchQuery.trim().toLowerCase();
        if (!q)
            return [];

        const out = [];
        const seen = {};
        const add = function(label, pageIndex, section, keywords, detail) {
            const pageTitle = root.pages[pageIndex] ? root.pages[pageIndex].title : "";
            const sectionTitle = section
                ? (root.appearanceSectionNames[section] || section) : "";
            const helpText = SettingHelp.textFor(label);
            const detailText = detail && detail !== "" ? detail : helpText;
            const haystack = [label, pageTitle, sectionTitle, keywords || "",
                detailText].join(" ").toLowerCase();
            if (haystack.indexOf(q) < 0)
                return;
            const key = pageIndex + "|" + section + "|" + label + "|" + (keywords || "");
            if (seen[key])
                return;
            seen[key] = true;
            out.push({
                label: label,
                pageIndex: pageIndex,
                section: section,
                pageTitle: pageTitle,
                sectionTitle: sectionTitle,
                detail: detailText,
                keywords: keywords || ""
            });
        };

        // Appearance — Style
        add("Light mode", 0, "style", "dark theme gtk qt palette");
        add("Use wallpaper colors", 0, "style", "average tint palette accent");
        add("Accent", 0, "style", "colour gtk qt highlight");
        add("Font color", 0, "style", "colour text");
        add("Popup surface", 0, "style", "colour calendar notification");
        add("Background", 0, "style", "colour panel pill");
        add("Border", 0, "style", "colour outline");
        add("Panel height", 0, "style", "thickness size");
        add("Corner radius", 0, "style", "roundness pill panel");
        add("Side margin", 0, "style", "spacing edge screen");
        add("Text size", 0, "style", "font pixels");
        add("Icon size", 0, "style", "glyph pixels");
        add("Pill opacity", 0, "style", "transparency");
        add("Encapsulate sections", 0, "panel", "unified sections pills capsules backplate", "Draw a separate pill backplate around each section in unified layouts.");

        // Appearance — Typography
        add("UI style", 0, "fonts", "default m3 expressive material material3 google sans", "Switch between the classic cyan1de interface and Material 3 Expressive.");
        add("Font family", 0, "fonts", "typography font switcher google sans jetbrains ttf", "Choose the font family used across Quickshell and the desktop.");
        add("Font Switcher", 0, "fonts", "drop ttf otf browse import typography font", "Drag and drop a .ttf or .otf font file, or browse for one.");
        add("Automatic icon set switching", 0, "fonts", "icons pixel art regular style", "Use pixel art icons in Default and regular icons in M3 Expressive.");
        add("Icon set", 0, "fonts", "icons pixel art regular nerd font glyphs", "Choose pixel art or regular icons for either style.");
        add("Import font", 0, "fonts", "drop ttf otf browse add typeface", "Install a font file into the user font directory and select it.");

        // Appearance — Themes
        add("Save as", 0, "themes", "theme name preset", "Name for the saved appearance preset.");
        add("Save theme", 0, "themes", "preset appearance windows", "Save the current appearance and window settings.");
        add("Saved themes", 0, "themes", "load delete preset", "Saved appearance presets. Click one to load it.");

        // Appearance — Cursor
        add("Theme", 0, "cursor", "cursor pointer xcursor", "Installed cursor theme used for the mouse pointer.");
        add("Rescan", 0, "cursor", "cursor themes refresh", "Look for installed cursor themes again.");
        add("Pointer size", 0, "cursor", "cursor pixels", "Cursor size in pixels.");

        // Appearance — Panel
        add("Layout", 0, "panel", "pills unified wrap corners island");
        add("Edge", 0, "panel", "top bottom left right");
        add("Display", 0, "panel", "monitor all displays");
        add("Application menu", 0, "panel", "launcher button");
        add("Workspaces", 0, "panel", "workspace switcher");
        add("Clock", 0, "panel", "calendar date time");
        add("System tray", 0, "panel", "tray icons separator");
        add("Bluetooth", 0, "panel", "status control");
        add("Network", 0, "panel", "status control");
        add("Volume", 0, "panel", "sound status control");
        add("Brightness", 0, "panel", "display status control");
        add("Battery", 0, "panel", "laptop status control");
        add("Power", 0, "panel", "session menu");

        // Appearance — Wallpaper
        add("Wallpaper", 0, "wallpaper", "image background", "Choose the desktop wallpaper.");
        add("Scaling", 0, "wallpaper", "crop stretch fit tile");
        add("Pictures folder", 0, "wallpaper", "library directory images");
        add("Wallpaper library", 0, "wallpaper", "images browse", "Images found in the Pictures folder.");
        add("Custom path", 0, "wallpaper", "image file browse");
        add("Set wallpaper", 0, "wallpaper", "apply image", "Use the selected image as the wallpaper.");

        // Windows
        add("Active border", 1, "", "focused colour gradient");
        add("Gradient end", 1, "", "focused border colour");
        add("Inactive border", 1, "", "unfocused colour");
        add("Gradient border", 1, "", "two colour blend");
        add("Gradient angle", 1, "", "border direction");
        add("Border size", 1, "", "thickness width");
        add("Corner rounding", 1, "", "radius wrap frame");
        add("Inner gaps", 1, "", "spacing between windows");
        add("Outer gaps", 1, "", "spacing edge wrap frame display");

        // Effects
        add("Window open", 2, "", "animation appear style spring pop slide popin",
            "Style used when a new window opens. Built-in styles use the Motion feel curve; named expressive styles use their own tuned curve. Apply writes hyprland/animations.lua.");
        add("Window close", 2, "", "animation disappear style fade exit",
            "Style used when a window closes. Exits stay crisp and never floaty. Apply writes hyprland/animations.lua.");
        add("Workspace switch", 2, "", "animation desktop slide fade workspace",
            "Motion style used when switching workspaces. Apply writes hyprland/animations.lua.");
        add("Layer / popup", 2, "", "animation layer shell popup tactile",
            "Reveal style for Hyprland layers and popups; keeps interaction snappy. Apply writes hyprland/animations.lua.");
        add("Motion feel", 2, "", "animation preset curve spring easing feel bouncy smooth",
            "Bundled motion feel for built-in animation styles. Manual style choices below are kept. Apply writes hyprland/animations.lua.");
        add("Animation speed", 2, "", "duration global speed scale",
            "Higher values make animations faster by scaling every generated duration. Apply writes hyprland/animations.lua.");
        add("Hyprland blur", 2, "", "transparent windows");
        add("Alacritty blur", 2, "", "terminal background");
        add("Alacritty blur strength", 2, "", "terminal amount");
        add("Hyprland blur radius", 2, "", "amount compositor");
        add("Liquid glass", 2, "", "quickshell glass blur refraction transparency effects");
        add("Glass strength", 2, "", "quickshell glass refraction liquid amount");
        add("Glass blur", 2, "", "quickshell glass background radius");
        add("Glass tint", 2, "", "quickshell glass colour opacity");
        add("Beat effects", 2, "", "spotify apple music m3 expressive beat shapes progress bars edge ribbon waves audio", "Make M3 Expressive progress bars, shapes and edge ribbons react to the music.");
        add("Edge waves", 2, "", "spotify apple music m3 expressive edge ribbon waves audio", "Show wavy beat-reactive ribbons along the left and right screen edges while music plays.");
        add("Interface sounds", 2, "", "ui sounds sfx click button keypress toggle notification audio");
        add("Sound volume", 2, "", "ui sounds volume level audio");

        // Input
        add("Layout", 3, "Keyboard", "keyboard xkb us");
        add("Variant", 3, "Keyboard", "keyboard xkb dvorak nodeadkeys");
        add("Model", 3, "Keyboard", "keyboard xkb hardware");
        add("Options", 3, "Keyboard", "keyboard xkb comma");
        add("Rules", 3, "Keyboard", "keyboard xkb");
        add("Follow mouse", 3, "Pointer", "active monitor pointer");
        add("Sensitivity", 3, "Pointer", "mouse speed", "Mouse movement sensitivity multiplier.");
        add("Accel profile", 3, "Pointer", "libinput flat adaptive");
        add("Disable acceleration", 3, "Pointer", "libinput raw input");
        add("Natural scrolling", 3, "Touchpad", "reverse scroll direction");
        add("Fingers", 3, "Gestures", "touchpad swipe count");
        add("Direction", 3, "Gestures", "swipe horizontal vertical");
        add("Action", 3, "Gestures", "swipe workspace");
        add("Device name", 3, "Per-device override", "libinput hardware");
        add("Sensitivity", 3, "Per-device override", "device speed",
            "Optional sensitivity override for a named device.");

        // Keybindings
        add("Bind", 4, "", "shortcut keys", "Shortcut keys assigned to an action.");
        add("Command", 4, "", "action keysbind", "Command run by a shortcut.");
        add("Label", 4, "", "description shortcut", "Description shown for a shortcut.");
        add("Add keybinding", 4, "", "new shortcut", "Add a new keyboard shortcut.");
        const binds = root.keybinds || [];
        for (let i = 0; i < binds.length; i++) {
            const bind = binds[i];
            add(bind.label || "Keybinding", 4, "",
                String(bind.bind || "") + " " + String(bind.command || ""),
                String(bind.command || ""));
        }

        // Monitors
        add("Display arrangement", 5, "", "drag outputs layout positions");
        add("Resolution", 5, "", "display pixels");
        add("Refresh rate", 5, "", "display hz");
        add("Scale", 5, "", "display hidpi factor");
        add("Rotation", 5, "", "display portrait landscape");
        add("Enabled", 5, "", "display turn on off");
        add("Re-detect", 5, "", "refresh outputs monitors");

        // Lockscreen
        add("Media controller", 6, "", "lock screen now playing music mpris", "Show now-playing controls at the bottom of the lock screen.");
        add("Fingerprint recognition", 6, "", "fingerprint fprintd biometric lock screen unlock toggle", "Allow unlocking the lock screen with an enrolled fingerprint.");
        add("Fingerprint for sudo", 6, "", "fingerprint sudo pam fprintd authenticate password", "Let sudo accept an enrolled fingerprint first and fall back to the password.");
        add("Fingerprint for polkit", 6, "", "fingerprint polkit pam fprintd authenticate authorization password", "Let polkit authorization prompts accept an enrolled fingerprint first and fall back to the password.");
        add("Enrolled fingerprints", 6, "", "fingerprint fprintd biometric list remove delete", "Fingerprints currently enrolled for this account with fprintd.");
        add("Add fingerprint", 6, "", "fingerprint fprintd enroll biometric add new hand picker password prompt", "Open the hand picker, choose a finger, complete the password prompt and follow the scan progress until you click Done.");
        add("Remove fingerprint", 6, "", "fingerprint fprintd delete biometric remove", "Remove an enrolled fingerprint for this account.");
        add("Auto dim and lock", 6, "", "hypridle idle");
        add("Dim screen", 6, "", "idle brightness");
        add("Dim after", 6, "", "idle timeout seconds");
        add("Dim brightness", 6, "", "idle percentage");
        add("Lock screen", 6, "", "idle timeout");
        add("Lock after", 6, "", "idle timeout seconds");

        // Notifications
        add("Position", 7, "", "popup edge side");
        add("Display time", 7, "", "popup duration timeout");
        add("Max popups", 7, "", "banner limit count");
        add("Pause on hover", 7, "", "banner mouse");
        add("Persistent popups", 7, "", "banner dismiss timeout");
        add("Low battery warning", 7, "", "power notification");
        add("Warn at", 7, "", "battery percentage threshold");
        add("Notification history", 7, "", "calendar dismissed list");
        add("Media controls", 7, "", "calendar now playing");
        add("Media position", 7, "", "calendar above below");
        add("Popup width", 7, "", "calendar notification width");
        add("Show app icon", 7, "", "notification source icon");
        add("Show app name", 7, "", "notification source title");
        add("Send test notification", 7, "", "preview banner", "Send a test notification banner.");
        add("Clear popups", 7, "", "dismiss banners", "Dismiss all active notification banners.");

        // Autostart
        add("Autostart commands", 8, "", "startup login hyprland", "Commands run when Hyprland starts.");
        add("Add command", 8, "", "startup login", "Add an autostart command.");
        const autoList = root.autostart || [];
        for (let i = 0; i < autoList.length; i++)
            add("Command " + (i + 1), 8, "", String(autoList[i]), String(autoList[i]));

        // Programs
        add("Terminal", 9, "", "alacritty console");
        add("File manager", 9, "", "nautilus files");
        add("Launcher", 9, "", "application menu");
        add("Browser", 9, "", "web firefox");
        add("Text editor", 9, "", "editor files");
        add("Image viewer", 9, "", "photos pictures");
        add("PDF viewer", 9, "", "documents");

        // Environment
        add("Variable", 10, "", "env export key value");
        add("Add variable", 10, "", "env export new", "Add an exported environment variable.");
        const envList = root.envVars || [];
        for (let i = 0; i < envList.length; i++) {
            const env = envList[i];
            add(String(env.key || ("Variable " + (i + 1))), 10, "",
                String(env.value || ""), String(env.value || ""));
        }

        // Rules
        add("Window rule", 11, "", "match floating position", "Read-only overview of active window rules.");
        const ruleList = root.rules || [];
        for (let i = 0; i < ruleList.length; i++) {
            const rule = ruleList[i];
            add(String(rule.name || ("Rule " + (i + 1))), 11, "",
                String(rule.match || ""), String(rule.match || ""));
        }

        // Screen Capturing
        add("Desktop audio level", 12, "", "desktop speaker system audio volume gain capture recording clip", "Capture-only desktop audio level for recordings and clips.");
        add("Mute desktop audio", 12, "", "mute desktop speaker system audio capture recording clip", "Mute the desktop audio channel in recordings and clips.");
        add("Microphone level", 12, "", "mic microphone input gain volume audio capture recording clip", "Capture-only microphone level for recordings and clips.");
        add("Mute microphone", 12, "", "mute mic microphone input capture recording clip", "Mute the real-life microphone in recordings and clips.");
        add("Organize by app folders", 12, "", "folder application game window recording clip base profile", "Save recordings and clips in a subfolder named after the active app; use Base Profile when no app is found.");
        add("Recording folder", 12, "", "recording video directory save", "Folder used for full recordings.");
        add("Recording display", 12, "", "monitor output focused screen", "Monitor used for full recordings.");
        add("Recording refresh rate", 12, "", "fps framerate capture", "Constant frame rate for recordings; 0 uses variable timing.");
        add("Recording resolution", 12, "", "size scale native", "Output resolution for recordings.");
        add("Record audio", 12, "", "sound microphone audio", "Include desktop audio and microphone as separate channels using the Audio controls; falls back to video only.");
        add("Recording quality", 12, "", "crf bitrate size", "Encoder quality preset for recordings.");
        add("Replay clips", 12, "", "replay buffer rolling clip last minute", "Keep a rolling buffer so a key press can save recent footage.");
        add("Clip folder", 12, "", "clip video directory save", "Folder used for replay clips.");
        add("Clip length", 12, "", "seconds duration replay buffer", "How many seconds a saved clip reaches back.");
        add("Clip display", 12, "", "monitor output focused screen", "Monitor used by the replay buffer.");
        add("Clip refresh rate", 12, "", "fps framerate replay", "Frame rate used while recording the rolling buffer.");
        add("Clip resolution", 12, "", "size scale native", "Output resolution for replay clips.");
        add("Clip audio", 12, "", "sound microphone audio", "Attempt to include audio in the rolling buffer.");
        add("Clip quality", 12, "", "crf bitrate size", "Encoder quality preset for replay clips.");
        add("Screenshot folder", 12, "", "images pictures capture", "Folder used for screenshots saved to disk.");
        add("Screenshot format", 12, "", "png jpg image", "File format for screenshots saved to disk.");
        add("Copy screenshots", 12, "", "clipboard image", "Also copy file screenshots to the clipboard.");

        return out;
    }

    readonly property var searchResults: root.buildSearchResults()
    readonly property var groupedSearchResults: {
        const groups = [];
        const lookup = {};
        const list = root.searchResults;
        for (let i = 0; i < list.length; i++) {
            const item = list[i];
            const key = item.pageIndex + "|" + item.section;
            if (!lookup[key]) {
                lookup[key] = {
                    pageIndex: item.pageIndex,
                    pageTitle: item.pageTitle,
                    section: item.section,
                    sectionTitle: item.sectionTitle,
                    items: []
                };
                groups.push(lookup[key]);
            }
            lookup[key].items.push(item);
        }
        return groups;
    }

    property string status: statusIdle
    property color statusColor: Theme.dim

    // The settings card keeps its native layout and is scaled as a whole when
    // Hyprland reports a small logical surface (high display scale). Letting
    // the layout reflow into that tiny surface is what pushed rows off screen.
    readonly property real settingsBaseWidth: 1100
    readonly property real settingsBaseHeight: 720
    // Bounded viewport height for pages that own a virtualized ListView.
    readonly property real pageViewportHeight: Math.max(260, scroller ? scroller.height - 32 : 480)

    // Sliding sidebar highlight, driven by the same rect-sync pattern as the
    // top bar's action indicator.
    property rect navHighlightRect: Qt.rect(0, 0, 0, 0)
    property bool navHighlightVisible: false
    property bool navHighlightAnimate: false

    function navHighlightGeometry() {
        const item = navRepeater.itemAt(root.page);
        if (!item || !navList)
            return null;
        const origin = item.mapToItem(navList, 0, 0);
        return Qt.rect(0, origin.y, navList.width, item.height);
    }

    function syncNavHighlight() {
        const rect = root.navHighlightGeometry();
        if (!rect) {
            root.navHighlightVisible = false;
            root.navHighlightAnimate = false;
            return;
        }
        const wasVisible = root.navHighlightVisible;
        root.navHighlightRect = rect;
        root.navHighlightVisible = true;
        if (!wasVisible) {
            // First layout snaps into place; later tab changes glide.
            root.navHighlightAnimate = false;
            Qt.callLater(function () {
                if (root.navHighlightVisible)
                    root.navHighlightAnimate = true;
            });
        }
    }

    Component.onCompleted: {
        root.ready = true;
        Qt.callLater(root.syncNavHighlight);
        // Launched on demand: open immediately and quit again once dismissed.
        Qt.callLater(function () {
            if (!root.shown)
                root.open();
        });
    }

    Behavior on reveal {
        NumberAnimation {
            duration: root.closing
                ? Theme.motionFast
                : (Theme.m3Expressive ? Theme.motionSpringSlow : Theme.motionBase)
            easing.type: root.closing
                ? Easing.OutCubic
                : (Theme.m3Expressive ? Theme.springEasing : Easing.OutCubic)
        }
    }

    // Page swaps cross-fade the old page into the new one while the sidebar
    // highlight slides between rows.
    Connections {
        target: root

        function onPageChanged() {
            // Keep visited pages in a cached Loader pool. Only the outgoing
            // and incoming Loaders are visible during the short M3E swap; all
            // other cached tabs stay dormant, and the outgoing Loader is
            // hidden as soon as its fade finishes.
            const previous = root.renderedPage;
            if (root.pageMotionOn && previous !== page) {
                root.outgoingPageIndex = previous;
                root.outgoingPageActive = true;
                outgoingTimer.restart();
            } else {
                root.outgoingPageIndex = -1;
                root.outgoingPageActive = false;
                outgoingTimer.stop();
            }
            renderedPage = page;
            root.markPageLoaded(page);
            scroller.contentItem.contentY = 0;
            // Hidden pages keep their delegates cached; drop focus from any
            // text field they own so TypingFeedback's caret blink cannot keep
            // painting on an inactive tab.
            const focusItem = window ? window.activeFocusItem : null;
            if (focusItem && focusItem !== window
                    && typeof focusItem.cursorPosition === "number")
                focusItem.focus = false;
            root.syncNavHighlight();
        }

        function onSearchQueryChanged() {
            scroller.contentItem.contentY = 0;
            revealTimer.stop();
        }
    }

    // Material 3 Expressive style + system-wide typography
    property string uiStyle: "default"
    property string fontFamily: "JetBrainsMono Nerd Font"
    property bool fontCustom: false
    property bool iconSetAuto: true
    property string iconSet: ""   // "" until the user picks one
    property var fontFamilies: ["JetBrainsMono Nerd Font", "Noto Sans"]
    property bool fontsLoaded: false
    readonly property bool softwareRenderer:
        (Quickshell.env("QT_QUICK_BACKEND") || "") === "software"
    property bool wallpapersScanned: false
    property bool cursorsScanned: false
    property bool monitorsScanned: false
    property string gtkAppliedKey: ""
    property string fontGoogleSans: ""
    property string fontM3Fallback: "Noto Sans"
    property string fontStatus: ""
    property color fontStatusColor: Theme.dim
    property bool fontDragActive: false
    property bool fontImportBusy: false
    property bool fontBusy: false
    property bool fontListQueued: false
    property bool fontProvisionBusy: false
    property bool fontProvisionForStyle: false
    property string pendingFontApply: ""
    property bool fontApplyRunning: false
    readonly property string fontManagerPath: {
        let url = Qt.resolvedUrl("font_manager.py").toString();
        if (url.indexOf("file://") === 0)
            url = decodeURIComponent(url.substring(7));
        return url;
    }
    readonly property var fontFamilyOptions: {
        const out = [];
        const add = function(value) {
            const v = String(value || "").trim();
            if (v.length === 0)
                return;
            for (let i = 0; i < out.length; i++) {
                if (out[i].toLowerCase() === v.toLowerCase())
                    return;
            }
            out.push(v);
        };
        add("JetBrainsMono Nerd Font");
        if (root.fontGoogleSans.length > 0)
            add(root.fontGoogleSans);
        for (let i = 0; i < root.fontFamilies.length; i++)
            add(root.fontFamilies[i]);
        add(root.fontFamily);
        out.sort(function(a, b) {
            return a.toLowerCase().localeCompare(b.toLowerCase());
        });
        return out;
    }

    // Wallpaper
    property string wallpaperPath: ""
    readonly property string resolvedWallpaperPath: resolveWallpaperPath(wallpaperPath)
    property string wallpaperMode: "crop"
    property string themeMode: "dark"
    property var themeColors: ({
        dark: { surface: "#11141b", pill: "#121722" },
        light: { surface: "#f5f6f8", pill: "#ffffff" }
    })
    property var wallpapers: []

    // Saved appearance + window themes
    readonly property string themesPath: home + "/.config/quickshell/themes.json"
    property var themeNames: []
    property var themePreviews: ({})
    property string selectedTheme: ""
    property string newThemeName: ""

    // Cursor
    property string cursorTheme: "default"
    property int cursorSize: 24
    property var cursorThemes: []
    readonly property var cursorThemeOptions: {
        const list = root.cursorThemes.slice();
        if (list.indexOf("default") < 0)
            list.unshift("default");
        if (root.cursorTheme && list.indexOf(root.cursorTheme) < 0)
            list.push(root.cursorTheme);
        return list;
    }
    readonly property var cursorThemeLabels: {
        const labels = {};
        const list = root.cursorThemeOptions;
        for (let i = 0; i < list.length; i++) {
            const value = list[i];
            labels[value] = value === "default"
                ? "System default"
                : String(value).replace(/_/g, " ").replace(/-/g, " ");
        }
        return labels;
    }

    // Bar
    readonly property string gtkAccentHelper: home
        + "/.config/quickshell/settings/apply-gtk-accent.sh"
    property string barAccent: "#7cc7f5"
    onBarAccentChanged: {
        if (root.ready && root.shown)
            gtkAccentDebounce.restart();
    }
    property string barSurface: "#11141b"
    property string barPill: "#121722"
    property string barPillBorder: "#2b3547"
    property string barText: "#cdd6e6"
    // Layouts are now exposed as single choices instead of a unified bar plus
    // a separate corners toggle. Old unifiedCorners and unifiedRamp settings
    // migrate to the attached variants on load.
    property string barLayout: "pills"
    property bool barEncapsulateSections: true
    readonly property bool barUnifiedLayout: barLayout === "unified"
        || barLayout === "unifiedCorners" || barLayout === "unifiedWrap"
    property string barEdge: "top"
    property string barDisplay: "all"
    readonly property bool barUnifiedCorners: barLayout === "unifiedCorners"
        || barLayout === "unifiedWrap"
    readonly property var barLayoutOptions: ["pills", "unified",
        "unifiedCorners", "unifiedWrap", "island"]
    readonly property var barLayoutLabels: ({
        "pills": "Floating pills",
        "unified": "Unified bar",
        "unifiedCorners": "Unified + corners",
        "unifiedWrap": "Unified + wrap",
        "island": "Floating island"
    })
    readonly property var barEdgeOptions: ["top", "bottom", "left", "right"]
    readonly property var barEdgeLabels: ({
        "top": "Top",
        "bottom": "Bottom",
        "left": "Left",
        "right": "Right"
    })
    property int barPanelHeight: 34
    property int barPillRadius: 12
    property int barSideMargin: 10
    property int barFontSize: 12
    property int barIconSize: 15
    property real barPillOpacity: 1.0
    property bool calendarMedia: true
    property string calendarMediaPosition: "bottom"
    property string calendarNotificationsSide: "right"
    property int calendarWidth: 700

    // Individual panel elements. All are visible by default so existing
    // configs keep the panel they already have.
    property bool barShowAppMenu: true
    property bool barShowWorkspaces: true
    property bool barShowClock: true
    property bool barShowTray: true
    property bool barShowBluetooth: true
    property bool barShowNetwork: true
    property bool barShowVolume: true
    property bool barShowBrightness: true
    property bool barShowBattery: true
    property bool barShowPower: true

    readonly property var barElementKeys: [
        "appMenu", "workspaces", "clock", "tray", "bluetooth",
        "network", "volume", "brightness", "battery", "power"
    ]
    readonly property var barSectionKeys: ["left", "center", "right"]
    property var barElementLayout: ({
        left: ["appMenu", "workspaces"],
        center: ["clock"],
        right: ["tray", "bluetooth", "network", "volume",
                "brightness", "battery", "power"]
    })

    property real barPillLeft: 0
    property real barPillCenter: 0.5
    property real barPillRight: 1
    // Three fixed slots shared by every pill. Pills can only ever occupy
    // one of these positions; dropping onto an occupied slot swaps them.
    readonly property var barPillSlots: [0, 0.5, 1]

    // Notifications
    property string notifyPosition: "top-right"
    property int notifyTimeout: 5000
    property int notifyMaxVisible: 4
    property bool notifyPauseOnHover: true
    property bool notifyPersistent: false
    property bool notifyShowAppIcon: true
    property bool notifyShowAppName: true
    property bool calendarNotifications: true
    property bool lowBatteryEnabled: true
    property int lowBatteryThreshold: 20

    // Hyprland look & feel
    property string hyprBorder1: "#0292e3"
    property string hyprBorder2: "#01d6be"
    property bool hyprGradient: true
    property int hyprAngle: 45
    property string hyprInactive: "#0f3246"
    property int hyprBorderSize: 1
    property int hyprRounding: 5
    property int hyprGapsIn: 5
    property int hyprGapsOut: 5
    property bool hyprBlur: true
    property int hyprBlurSize: 10
    property bool alacrittyBlur: true
    property int alacrittyBlurStrength: 60

    // Quickshell liquid glass (rendered by the bar and popups themselves, not
    // by the compositor).
    property bool glassEnabled: false
    onGlassEnabledChanged: {
        if (!root.ready || !root.shown)
            return;
        if (root.softwareRenderer) {
            root.saveGlassSettings();
            Quickshell.execDetached([root.home
                + "/.config/quickshell/shared/restart-topbar.sh"]);
            root.status = "Liquid glass updated — restarting the panel";
            root.statusColor = Theme.yellow;
            statusTimer.restart();
        }
    }
    property int glassStrength: 100
    property int glassBlur: 14
    property int glassTint: 28
    property bool glassCaptured: false
    property bool beatEffects: true
    property bool beatEdgeWaves: true

    // Quickshell UI sound effects (read live by every shell via shared SoundFX)
    property bool uiSounds: true
    property int uiSoundVolume: 80

    // Animations (hyprland/animations.lua is generated on Apply)
    // "auto" follows the active UI style (M3 Expressive -> Spring Pop,
    // Default -> Hyprland Classic). Explicit presets and per-target styles are
    // manual choices and are kept as-is.
    property string animPreset: "auto"
    property string animWindowOpen: "popin 87%"
    property string animWindowClose: "popin 87%"
    property string animWorkspace: "slide"
    property string animLayer: "fade"
    property int animSpeed: 10

    readonly property var customAnimStyles: [
        "springPop", "snappySpring", "glideSlide", "bouncyZoom", "smoothFloat"
    ]
    readonly property var animPresetOptions: [
        "auto", "classic", "springPop", "snappySpring", "glideSlide",
        "bouncyZoom", "smoothFloat"
    ]
    readonly property var animPresetLabels: ({
        "auto": "Auto (match UI style)",
        "classic": "Hyprland Classic",
        "springPop": "Spring Pop",
        "snappySpring": "Snappy Spring",
        "glideSlide": "Glide Slide",
        "bouncyZoom": "Bouncy Zoom",
        "smoothFloat": "Smooth Float"
    })
    readonly property var animPresetDescriptions: ({
        "auto": "Follows UI style: Hyprland Classic in Default, Spring Pop in M3 Expressive.",
        "classic": "Smooth ease-out, gentle spring open, crisp close and classic slides.",
        "springPop": "Crisp spring open, fast clean close, tactile layers, snappy slides.",
        "snappySpring": "Critically damped zero-overshoot spring: fastest settle, clean slides.",
        "glideSlide": "Smooth snappy glide with zero-overshoot settling for workspaces and moves.",
        "bouncyZoom": "Playful zoom open with controlled bounce; crisp close, clean slides.",
        "smoothFloat": "Gentle damped float with soft settle, calm layers and clean exits."
    })

    // Curated built-in Hyprland 0.57.2 styles plus the expressive styles.
    // "default" resolves to the classic per-target style and stays selectable.
    readonly property var windowAnimStyles: [
        "default", "popin 87%", "gnomed",
        "slide", "slide top", "slide bottom", "slide left", "slide right",
        "springPop", "snappySpring", "glideSlide", "bouncyZoom", "smoothFloat"
    ]
    readonly property var workspaceAnimStyles: [
        "default", "fade", "slidevert", "slidefadevert",
        "slide", "slide top", "slide bottom", "slide left", "slide right",
        "slidefade", "slidefade top", "slidefade bottom",
        "slidefade left", "slidefade right",
        "springPop", "snappySpring", "glideSlide", "bouncyZoom", "smoothFloat"
    ]
    readonly property var layerAnimStyles: [
        "default", "fade", "popin 87%",
        "slide", "slide top", "slide bottom", "slide left", "slide right",
        "springPop", "snappySpring", "glideSlide", "bouncyZoom", "smoothFloat"
    ]
    readonly property var animDefaultStyles: ({
        "open": "popin 87%",
        "close": "popin 87%",
        "workspace": "slide",
        "layer": "fade"
    })

    readonly property var animStyleLabels: ({
        "default": "Default (Hyprland)",
        "popin 87%": "Pop In",
        "gnomed": "Center Expand",
        "slide": "Slide In",
        "slide top": "Slide In from Top",
        "slide bottom": "Slide In from Bottom",
        "slide left": "Slide In from Left",
        "slide right": "Slide In from Right",
        "fade": "Fade",
        "slidevert": "Vertical Slide",
        "slidefadevert": "Vertical Slide + Fade",
        "slidefade": "Slide + Fade",
        "slidefade top": "Slide + Fade from Top",
        "slidefade bottom": "Slide + Fade from Bottom",
        "slidefade left": "Slide + Fade from Left",
        "slidefade right": "Slide + Fade from Right",
        "springPop": "Spring Pop",
        "snappySpring": "Snappy Spring",
        "glideSlide": "Glide Slide",
        "bouncyZoom": "Bouncy Zoom",
        "smoothFloat": "Smooth Float"
    })

    // Every curve referenced by generated rules is declared in animations.lua.
    // Spring stiffness/damping values target a damping ratio around 0.64-1.02:
    // open springs get a small controlled settle, exits/slides stay crisp.
    readonly property var animCurveDefs: [
        { name: "easeOutQuint", kind: "bezier", points: [[0.23, 1], [0.32, 1]] },
        { name: "easeInOutCubic", kind: "bezier", points: [[0.65, 0.05], [0.36, 1]] },
        { name: "linear", kind: "bezier", points: [[0, 0], [1, 1]] },
        { name: "almostLinear", kind: "bezier", points: [[0.5, 0.5], [0.75, 1]] },
        { name: "quick", kind: "bezier", points: [[0.15, 0], [0.1, 1]] },
        { name: "glideSlide", kind: "bezier", points: [[0.18, 0.92], [0.24, 1]] },
        { name: "tactileOut", kind: "bezier", points: [[0.16, 1], [0.3, 1]] },
        { name: "crispExit", kind: "bezier", points: [[0.22, 0.95], [0.32, 1]] },
        { name: "softExit", kind: "bezier", points: [[0.32, 0.86], [0.42, 1]] },
        { name: "easy", kind: "spring", mass: 1, stiffness: 238.1191, damping: 24.21279333 },
        { name: "springPop", kind: "spring", mass: 1, stiffness: 420, damping: 29.5 },
        { name: "springSnappy", kind: "spring", mass: 1, stiffness: 560, damping: 48 },
        { name: "springBouncy", kind: "spring", mass: 1, stiffness: 340, damping: 23.5 },
        { name: "springSmooth", kind: "spring", mass: 1, stiffness: 190, damping: 28 }
    ]

    // Custom named target styles resolve to a complete tuned style + curve +
    // base duration for each window-space role. Close/workspace always use
    // zero-overshoot curves so closing and switching never feel floaty.
    readonly property var animCustomStyleSpecs: ({
        "springPop": {
            open: { style: "popin 82%", kind: "spring", curve: "springPop", speed: 3.0 },
            close: { style: "popin 95%", kind: "bezier", curve: "crispExit", speed: 1.5 },
            workspace: { style: "slide", kind: "bezier", curve: "glideSlide", speed: 2.8 },
            layer: { style: "popin 92%", kind: "bezier", curve: "tactileOut", speed: 1.8 }
        },
        "snappySpring": {
            open: { style: "popin 90%", kind: "spring", curve: "springSnappy", speed: 2.4 },
            close: { style: "popin 96%", kind: "bezier", curve: "crispExit", speed: 1.2 },
            workspace: { style: "slide", kind: "bezier", curve: "glideSlide", speed: 2.4 },
            layer: { style: "popin 94%", kind: "bezier", curve: "tactileOut", speed: 1.4 }
        },
        "glideSlide": {
            open: { style: "slide", kind: "bezier", curve: "glideSlide", speed: 2.7 },
            close: { style: "slide", kind: "bezier", curve: "crispExit", speed: 1.4 },
            workspace: { style: "slide", kind: "bezier", curve: "glideSlide", speed: 2.8 },
            layer: { style: "slide", kind: "bezier", curve: "tactileOut", speed: 1.7 }
        },
        "bouncyZoom": {
            open: { style: "popin 75%", kind: "spring", curve: "springBouncy", speed: 3.2 },
            close: { style: "popin 96%", kind: "bezier", curve: "crispExit", speed: 1.4 },
            workspace: { style: "slidefade", kind: "bezier", curve: "glideSlide", speed: 2.8 },
            layer: { style: "popin 88%", kind: "bezier", curve: "tactileOut", speed: 1.7 }
        },
        "smoothFloat": {
            open: { style: "popin 94%", kind: "spring", curve: "springSmooth", speed: 3.4 },
            close: { style: "popin 97%", kind: "bezier", curve: "softExit", speed: 1.7 },
            workspace: { style: "slidefade", kind: "bezier", curve: "glideSlide", speed: 3.0 },
            layer: { style: "fade", kind: "bezier", curve: "tactileOut", speed: 2.0 }
        }
    })

    // Preset recipes define leaf curves and base durations (in deciseconds,
    // i.e. Hyprland's speed value) at the balanced speed setting. The UI speed
    // slider scales these values; the final duration is base * 10 / animSpeed.
    readonly property var animPresetDefs: ({
        "classic": {
            global: { kind: "bezier", curve: "default", speed: 10 },
            border: { kind: "bezier", curve: "easeOutQuint", speed: 5.39 },
            windows: { kind: "spring", curve: "easy", speed: 4.79 },
            windowsIn: { kind: "spring", curve: "easy", speed: 4.1 },
            windowsOut: { kind: "bezier", curve: "linear", speed: 1.49 },
            windowsMove: { kind: "bezier", curve: "easeOutQuint", speed: 3.2 },
            fadeIn: { kind: "bezier", curve: "almostLinear", speed: 1.73 },
            fadeOut: { kind: "bezier", curve: "almostLinear", speed: 1.46 },
            fade: { kind: "bezier", curve: "quick", speed: 3.03 },
            layers: { kind: "bezier", curve: "easeOutQuint", speed: 3.81 },
            layersIn: { kind: "bezier", curve: "easeOutQuint", speed: 4.0 },
            layersOut: { kind: "bezier", curve: "linear", speed: 1.5 },
            fadeLayersIn: { kind: "bezier", curve: "almostLinear", speed: 1.79 },
            fadeLayersOut: { kind: "bezier", curve: "almostLinear", speed: 1.39 },
            workspaces: { kind: "bezier", curve: "easeOutQuint", speed: 6.0 },
            workspacesIn: { kind: "bezier", curve: "easeOutQuint", speed: 6.0 },
            workspacesOut: { kind: "bezier", curve: "easeOutQuint", speed: 6.0 },
            specialWorkspace: { kind: "bezier", curve: "easeOutQuint", speed: 6.0 },
            specialWorkspaceIn: { kind: "bezier", curve: "easeOutQuint", speed: 6.0 },
            specialWorkspaceOut: { kind: "bezier", curve: "easeOutQuint", speed: 6.0 },
            zoomFactor: { kind: "bezier", curve: "quick", speed: 7.0 }
        },
        "springPop": {
            global: { kind: "bezier", curve: "default", speed: 10 },
            border: { kind: "bezier", curve: "easeOutQuint", speed: 4.2 },
            windows: { kind: "spring", curve: "springPop", speed: 3.2 },
            windowsIn: { kind: "spring", curve: "springPop", speed: 3.0 },
            windowsOut: { kind: "bezier", curve: "crispExit", speed: 1.5 },
            windowsMove: { kind: "bezier", curve: "glideSlide", speed: 2.6 },
            fadeIn: { kind: "bezier", curve: "tactileOut", speed: 1.5 },
            fadeOut: { kind: "bezier", curve: "crispExit", speed: 1.3 },
            fade: { kind: "bezier", curve: "quick", speed: 2.2 },
            layers: { kind: "bezier", curve: "tactileOut", speed: 2.4 },
            layersIn: { kind: "bezier", curve: "tactileOut", speed: 1.8 },
            layersOut: { kind: "bezier", curve: "crispExit", speed: 1.2 },
            fadeLayersIn: { kind: "bezier", curve: "tactileOut", speed: 1.4 },
            fadeLayersOut: { kind: "bezier", curve: "crispExit", speed: 1.2 },
            workspaces: { kind: "bezier", curve: "glideSlide", speed: 2.7 },
            workspacesIn: { kind: "bezier", curve: "glideSlide", speed: 2.7 },
            workspacesOut: { kind: "bezier", curve: "glideSlide", speed: 2.7 },
            specialWorkspace: { kind: "bezier", curve: "glideSlide", speed: 2.7 },
            specialWorkspaceIn: { kind: "bezier", curve: "glideSlide", speed: 2.7 },
            specialWorkspaceOut: { kind: "bezier", curve: "glideSlide", speed: 2.7 },
            zoomFactor: { kind: "bezier", curve: "quick", speed: 5.0 }
        },
        "snappySpring": {
            global: { kind: "bezier", curve: "default", speed: 10 },
            border: { kind: "bezier", curve: "easeOutQuint", speed: 3.4 },
            windows: { kind: "spring", curve: "springSnappy", speed: 2.4 },
            windowsIn: { kind: "spring", curve: "springSnappy", speed: 2.2 },
            windowsOut: { kind: "bezier", curve: "crispExit", speed: 1.2 },
            windowsMove: { kind: "bezier", curve: "glideSlide", speed: 2.0 },
            fadeIn: { kind: "bezier", curve: "tactileOut", speed: 1.2 },
            fadeOut: { kind: "bezier", curve: "crispExit", speed: 1.0 },
            fade: { kind: "bezier", curve: "quick", speed: 1.8 },
            layers: { kind: "bezier", curve: "tactileOut", speed: 1.8 },
            layersIn: { kind: "spring", curve: "springSnappy", speed: 1.4 },
            layersOut: { kind: "bezier", curve: "crispExit", speed: 1.0 },
            fadeLayersIn: { kind: "bezier", curve: "tactileOut", speed: 1.1 },
            fadeLayersOut: { kind: "bezier", curve: "crispExit", speed: 1.0 },
            workspaces: { kind: "bezier", curve: "glideSlide", speed: 2.2 },
            workspacesIn: { kind: "bezier", curve: "glideSlide", speed: 2.2 },
            workspacesOut: { kind: "bezier", curve: "glideSlide", speed: 2.2 },
            specialWorkspace: { kind: "bezier", curve: "glideSlide", speed: 2.2 },
            specialWorkspaceIn: { kind: "bezier", curve: "glideSlide", speed: 2.2 },
            specialWorkspaceOut: { kind: "bezier", curve: "glideSlide", speed: 2.2 },
            zoomFactor: { kind: "bezier", curve: "quick", speed: 4.0 }
        },
        "glideSlide": {
            global: { kind: "bezier", curve: "default", speed: 10 },
            border: { kind: "bezier", curve: "easeOutQuint", speed: 4.0 },
            windows: { kind: "spring", curve: "springSnappy", speed: 3.0 },
            windowsIn: { kind: "bezier", curve: "glideSlide", speed: 2.6 },
            windowsOut: { kind: "bezier", curve: "crispExit", speed: 1.4 },
            windowsMove: { kind: "bezier", curve: "glideSlide", speed: 2.4 },
            fadeIn: { kind: "bezier", curve: "tactileOut", speed: 1.4 },
            fadeOut: { kind: "bezier", curve: "crispExit", speed: 1.2 },
            fade: { kind: "bezier", curve: "quick", speed: 2.4 },
            layers: { kind: "bezier", curve: "tactileOut", speed: 2.0 },
            layersIn: { kind: "bezier", curve: "tactileOut", speed: 1.7 },
            layersOut: { kind: "bezier", curve: "crispExit", speed: 1.2 },
            fadeLayersIn: { kind: "bezier", curve: "tactileOut", speed: 1.3 },
            fadeLayersOut: { kind: "bezier", curve: "crispExit", speed: 1.1 },
            workspaces: { kind: "bezier", curve: "glideSlide", speed: 2.8 },
            workspacesIn: { kind: "bezier", curve: "glideSlide", speed: 2.8 },
            workspacesOut: { kind: "bezier", curve: "glideSlide", speed: 2.8 },
            specialWorkspace: { kind: "bezier", curve: "glideSlide", speed: 2.8 },
            specialWorkspaceIn: { kind: "bezier", curve: "glideSlide", speed: 2.8 },
            specialWorkspaceOut: { kind: "bezier", curve: "glideSlide", speed: 2.8 },
            zoomFactor: { kind: "bezier", curve: "quick", speed: 5.0 }
        },
        "bouncyZoom": {
            global: { kind: "bezier", curve: "default", speed: 10 },
            border: { kind: "bezier", curve: "easeOutQuint", speed: 4.2 },
            windows: { kind: "spring", curve: "springBouncy", speed: 3.4 },
            windowsIn: { kind: "spring", curve: "springBouncy", speed: 3.2 },
            windowsOut: { kind: "bezier", curve: "crispExit", speed: 1.4 },
            windowsMove: { kind: "bezier", curve: "glideSlide", speed: 2.6 },
            fadeIn: { kind: "bezier", curve: "tactileOut", speed: 1.5 },
            fadeOut: { kind: "bezier", curve: "crispExit", speed: 1.2 },
            fade: { kind: "bezier", curve: "quick", speed: 2.4 },
            layers: { kind: "bezier", curve: "tactileOut", speed: 2.0 },
            layersIn: { kind: "bezier", curve: "tactileOut", speed: 1.7 },
            layersOut: { kind: "bezier", curve: "crispExit", speed: 1.2 },
            fadeLayersIn: { kind: "bezier", curve: "tactileOut", speed: 1.4 },
            fadeLayersOut: { kind: "bezier", curve: "crispExit", speed: 1.2 },
            workspaces: { kind: "bezier", curve: "glideSlide", speed: 2.8 },
            workspacesIn: { kind: "bezier", curve: "glideSlide", speed: 2.8 },
            workspacesOut: { kind: "bezier", curve: "glideSlide", speed: 2.8 },
            specialWorkspace: { kind: "bezier", curve: "glideSlide", speed: 2.8 },
            specialWorkspaceIn: { kind: "bezier", curve: "glideSlide", speed: 2.8 },
            specialWorkspaceOut: { kind: "bezier", curve: "glideSlide", speed: 2.8 },
            zoomFactor: { kind: "bezier", curve: "quick", speed: 5.0 }
        },
        "smoothFloat": {
            global: { kind: "bezier", curve: "default", speed: 10 },
            border: { kind: "bezier", curve: "easeOutQuint", speed: 4.8 },
            windows: { kind: "spring", curve: "springSmooth", speed: 3.6 },
            windowsIn: { kind: "spring", curve: "springSmooth", speed: 3.4 },
            windowsOut: { kind: "bezier", curve: "softExit", speed: 1.7 },
            windowsMove: { kind: "bezier", curve: "glideSlide", speed: 2.8 },
            fadeIn: { kind: "bezier", curve: "tactileOut", speed: 1.7 },
            fadeOut: { kind: "bezier", curve: "softExit", speed: 1.4 },
            fade: { kind: "bezier", curve: "quick", speed: 2.6 },
            layers: { kind: "bezier", curve: "tactileOut", speed: 2.2 },
            layersIn: { kind: "bezier", curve: "tactileOut", speed: 1.9 },
            layersOut: { kind: "bezier", curve: "softExit", speed: 1.3 },
            fadeLayersIn: { kind: "bezier", curve: "tactileOut", speed: 1.6 },
            fadeLayersOut: { kind: "bezier", curve: "softExit", speed: 1.3 },
            workspaces: { kind: "bezier", curve: "glideSlide", speed: 3.0 },
            workspacesIn: { kind: "bezier", curve: "glideSlide", speed: 3.0 },
            workspacesOut: { kind: "bezier", curve: "glideSlide", speed: 3.0 },
            specialWorkspace: { kind: "bezier", curve: "glideSlide", speed: 3.0 },
            specialWorkspaceIn: { kind: "bezier", curve: "glideSlide", speed: 3.0 },
            specialWorkspaceOut: { kind: "bezier", curve: "glideSlide", speed: 3.0 },
            zoomFactor: { kind: "bezier", curve: "quick", speed: 5.0 }
        }
    })

    readonly property string animEffectivePreset: {
        if (animPreset === "auto")
            return uiStyle === "m3_expressive" ? "springPop" : "classic";
        return animPresetDefs[animPreset] ? animPreset : "classic";
    }
    readonly property string animSummaryText: {
        const eff = root.animEffectivePreset;
        const desc = root.animPresetDescriptions[eff] || "";
        const prefix = root.animPreset === "auto"
            ? "Auto → " + root.animPresetLabels[eff] + ": "
            : "";
        return prefix + desc + " Apply writes animations.lua.";
    }

    function resolveAnimStyle(targetKey, value) {
        const fallback = root.animDefaultStyles[targetKey] || "popin 87%";
        if (typeof value !== "string" || value.length === 0)
            return fallback;
        if (root.customAnimStyles.indexOf(value) >= 0 || value === "default")
            return value;
        const list = targetKey === "workspace"
            ? root.workspaceAnimStyles
            : (targetKey === "layer" ? root.layerAnimStyles
                : root.windowAnimStyles);
        return list.indexOf(value) >= 0 ? value : fallback;
    }

    function animLeafFor(leaf, targetKey, selection) {
        if (targetKey && root.customAnimStyles.indexOf(selection) >= 0) {
            const custom = root.animCustomStyleSpecs[selection][targetKey];
            if (custom) {
                return {
                    leaf: leaf,
                    speed: custom.speed,
                    kind: custom.kind,
                    curve: custom.curve,
                    style: custom.style
                };
            }
        }
        const preset = root.animPresetDefs[root.animEffectivePreset]
            || root.animPresetDefs.classic;
        const base = preset[leaf] || preset.windows;
        let style = "";
        if (targetKey) {
            const resolved = root.resolveAnimStyle(targetKey, selection);
            if (root.customAnimStyles.indexOf(resolved) >= 0)
                style = root.animCustomStyleSpecs[resolved][targetKey].style;
            else if (resolved === "default")
                style = root.animDefaultStyles[targetKey];
            else
                style = resolved;
        }
        return {
            leaf: leaf,
            speed: base.speed,
            kind: base.kind,
            curve: base.curve,
            style: style
        };
    }

    // Lock screen media controller and fingerprint unlock (read live by the
    // lockscreen Theme).
    property bool lockMediaControls: true
    property bool lockFingerprint: true

    // Idle handling (hypridle.conf is generated on Apply)
    property bool idleEnabled: true
    property bool idleDimEnabled: true
    property int idleDimTimeout: 150
    property int idleDimLevel: 10
    property bool idleLockEnabled: true
    property int idleLockTimeout: 300

    // Raw alacritty.toml, kept verbatim so only the opacity line is patched.
    property string alacrittyText: ""

    // Lists
    property var autostart: []
    property bool autostartLoaded: false
    property bool settingsLoaded: false
    property var envVars: []

    // Raw contents of the managed Lua files. Kept verbatim so comments,
    // variables and custom blocks survive an Apply round-trip.
    property string inputText: ""
    property string programsText: ""
    property string monitorsText: ""
    property string keybindingsText: ""
    property string rulesText: ""

    // input.lua
    property string inKbLayout: "us"
    property string inKbVariant: ""
    property string inKbModel: ""
    property string inKbOptions: ""
    property string inKbRules: ""
    property real inFollowMouse: 1
    property real inSensitivity: 0
    property string inAccelProfile: "flat"
    property bool inForceNoAccel: true
    property bool inNaturalScroll: true
    property int gestureFingers: 3
    property string gestureDirection: "horizontal"
    property string gestureAction: "workspace"
    property string deviceName: ""
    property real deviceSensitivity: 0

    // programs.lua (raw Lua value expressions)
    readonly property string filesProgramExpr: "os.getenv(\"HOME\") .. \"/.config/quickshell/files/toggle.sh\""
    readonly property string filesProgramDisplay: "~/.config/quickshell/files/toggle.sh"
    property string progTerminal: "\"alacritty\""
    property string progFileManager: filesProgramExpr
    property string progMenu: "os.getenv(\"HOME\") .. \"/.config/quickshell/launcher/toggle.sh\""
    property string progBrowser: "\"firefox\""
    property string progTextEditor: filesProgramExpr
    property string progImageViewer: filesProgramExpr
    property string progPdfViewer: filesProgramExpr

    // Screen capturing. Paths stay portable (~/...) and scripts expand them.
    property bool captureAppFolders: false
    property int captureDesktopLevel: 100
    property bool captureDesktopMuted: false
    property int captureMicLevel: 100
    property bool captureMicMuted: false
    property string captureRecDir: "~/Videos"
    property string captureRecDisplay: "focused"
    property int captureRecFps: 60
    property string captureRecResolution: "native"
    property bool captureRecAudio: true
    property string captureRecQuality: "balanced"
    property bool captureClipEnabled: true
    property string captureClipDir: "~/Videos"
    property int captureClipSeconds: 60
    property string captureClipDisplay: "focused"
    property int captureClipFps: 30
    property string captureClipResolution: "1280x720"
    property bool captureClipAudio: false
    property string captureClipQuality: "small"
    property string captureShotDir: "~/Pictures"
    property string captureShotFormat: "png"
    property bool captureShotCopy: true

    readonly property var captureDisplayOptions: {
        const out = ["focused"];
        for (let i = 0; i < monitorList.count; i++) {
            const mon = monitorAt(i);
            const name = mon ? (mon.output || mon.name || "") : "";
            if (name && out.indexOf(name) < 0)
                out.push(name);
        }
        if (out.indexOf(captureRecDisplay) < 0)
            out.push(captureRecDisplay);
        if (out.indexOf(captureClipDisplay) < 0)
            out.push(captureClipDisplay);
        return out;
    }
    readonly property var captureDisplayLabels: ({ focused: "Focused monitor" })
    readonly property var captureResolutionOptions: [
        "native", "1920x1080", "1600x900", "1280x720", "960x540", "640x360"
    ]
    readonly property var captureResolutionLabels: ({ native: "Native display resolution" })
    readonly property var captureQualityOptions: ["high", "balanced", "small"]
    readonly property var captureQualityLabels: ({
        high: "High quality", balanced: "Balanced", small: "Smaller files"
    })
    readonly property var captureFormatOptions: ["png", "jpg"]
    readonly property var captureFormatLabels: ({ png: "PNG (lossless)", jpg: "JPG (smaller)" })

    function captureValidResolution(value, fallback) {
        const text = String(value || "");
        return text === "native" || /^[0-9]+x[0-9]+$/.test(text) ? text : fallback;
    }

    function setCapturePath(which, value) {
        const path = portablePath(value);
        switch (which) {
            case "recording": captureRecDir = path; break;
            case "clip": captureClipDir = path; break;
            case "screenshot": captureShotDir = path; break;
        }
        queueSave();
    }

    function openCapturePath(path) {
        const resolved = resolveWallpaperPath(path);
        if (resolved !== "")
            Quickshell.execDetached(["xdg-open", resolved]);
    }

    function previewClipSeconds(seconds) {
        const value = Math.max(10, Math.min(600, Math.round(seconds)));
        root.captureClipSeconds = value;
        root.queueSave();
        Quickshell.execDetached([home + "/.config/quickshell/recorder/replay.sh",
            "preview", String(value)]);
    }

    function restartReplay() {
        Quickshell.execDetached([home + "/.config/quickshell/recorder/replay.sh", "restart"]);
        status = "Restarting replay buffer";
        statusColor = Theme.accent;
    }

    function saveClipNow() {
        Quickshell.execDetached([home + "/.config/quickshell/recorder/replay.sh", "clip"]);
        status = "Saving a replay clip";
        statusColor = Theme.accent;
    }

    // monitors.lua - autodetected outputs and the draggable arrangement.
    // A ListModel keeps Repeater delegates alive when a value changes; a
    // plain JS array made every update destroy the delegate under the cursor
    // and drop the mouse grab mid-drag.
    ListModel { id: monitorModel }
    property alias monitorList: monitorModel
    readonly property int monitorCount: monitorModel.count
    // ListModel.get() returns a snapshot; bump this so bindings that read
    // monitorAt() re-evaluate after a role changes.
    property int monitorRevision: 0

    function monitorAt(index: int): var {
        return (index >= 0 && index < monitorModel.count) ? monitorModel.get(index).mon : null;
    }
    property int selectedMonitor: 0

    // keybindings.lua / rules.lua
    property var keybinds: []
    property string keyFilter: ""
    property var captureOwner: null
    property var bindOptionVars: ({})
    property var rules: []

    // Store wallpapers relative to $HOME so exported configs stay portable.
    function portablePath(path) {
        const value = String(path || "").trim();
        if (value === "" || value.startsWith("~/"))
            return value;
        if (home !== "" && value === home)
            return "~";
        if (home !== "" && value.startsWith(home + "/"))
            return "~" + value.substring(home.length);
        return value;
    }

    function resolveWallpaperPath(path) {
        const value = portablePath(path);
        return value.startsWith("~/") && home !== ""
            ? home + value.substring(1)
            : value;
    }

    // ---------------------------------------------------------------------
    // Defaults & persistence
    // ---------------------------------------------------------------------
    function defaults() {
        return {
            themeMode: "dark",
            uiStyle: "default",
            fonts: {
                family: "JetBrainsMono Nerd Font",
                custom: false
            },
            icons: { auto: true, set: "" },
            themeColors: {
                dark: { surface: "#11141b", pill: "#121722" },
                light: { surface: "#f5f6f8", pill: "#ffffff" }
            },
            wallpaper: "",
            wallpaperSlides: [],
            wallpaperMode: "crop",
            cursor: {
                theme: "default",
                size: 24
            },
            bar: {
                accent: "#7cc7f5",
                surface: "#11141b",
                pill: "#121722",
                pillBorder: "#2b3547",
                text: "#cdd6e6",
                layout: "pills",
                encapsulateSections: true,
                edge: "top",
                display: "all",
                unifiedCorners: false,
                panelHeight: 34,
                pillRadius: 12,
                sideMargin: 10,
                fontSize: 12,
                iconSize: 15,
                pillOpacity: 1.0,
                calendarMedia: true,
                calendarMediaPosition: "bottom",
                calendarNotificationsSide: "right",
                calendarWidth: 700,
                elements: {
                    appMenu: true,
                    workspaces: true,
                    clock: true,
                    tray: true,
                    bluetooth: true,
                    network: true,
                    volume: true,
                    brightness: true,
                    battery: true,
                    power: true
                },
                elementLayout: {
                    left: ["appMenu", "workspaces"],
                    center: ["clock"],
                    right: ["tray", "bluetooth", "network", "volume",
                            "brightness", "battery", "power"]
                },
                pills: {
                    left: 0,
                    center: 0.5,
                    right: 1
                }
            },
            hypr: {
                border1: "#0292e3",
                border2: "#01d6be",
                gradient: true,
                angle: 45,
                inactive: "#0f3246",
                borderSize: 1,
                rounding: 5,
                gapsIn: 5,
                gapsOut: 5,
                blur: true,
                blurSize: 10,
                alacrittyBlur: true,
                alacrittyBlurStrength: 60,
                animPreset: "auto",
                animWindowOpen: "popin 87%",
                animWindowClose: "popin 87%",
                animWorkspace: "slide",
                animLayer: "fade",
                animSpeed: 10
            },
            effects: {
                glass: false,
                glassStrength: 100,
                glassBlur: 14,
                glassTint: 28,
                beatEffects: true,
                beatEdgeWaves: true,
                uiSounds: true,
                uiSoundVolume: 80
            },
            lockscreen: {
                mediaControls: true,
                fingerprint: true
            },
            idle: {
                enabled: true,
                dim: true,
                dimTimeout: 150,
                dimLevel: 10,
                lock: true,
                lockTimeout: 300
            },
            notifications: {
                position: "top-right",
                timeout: 5000,
                maxVisible: 4,
                pauseOnHover: true,
                persistent: false,
                showAppIcon: true,
                showAppName: true,
                calendarNotifications: true,
                lowBatteryEnabled: true,
                lowBatteryThreshold: 20
            },
            capture: {
                appFolders: false,
                desktopLevel: 100,
                desktopMuted: false,
                micLevel: 100,
                micMuted: false,
                recordings: {
                    directory: "~/Videos",
                    display: "focused",
                    framerate: 60,
                    resolution: "native",
                    audio: true,
                    quality: "balanced"
                },
                clips: {
                    enabled: true,
                    directory: "~/Videos",
                    seconds: 60,
                    display: "focused",
                    framerate: 30,
                    resolution: "1280x720",
                    audio: false,
                    quality: "small"
                },
                screenshots: {
                    directory: "~/Pictures",
                    format: "png",
                    copy: true
                }
            }
        };
    }

    function asText(v, fallback) {
        return (typeof v === "string" && v.length > 0) ? v : fallback;
    }

    function asInt(v, fallback) {
        return (typeof v === "number" && isFinite(v)) ? Math.round(v) : fallback;
    }

    function asReal(v, fallback) {
        return (typeof v === "number" && isFinite(v)) ? v : fallback;
    }

    function asFraction(v, fallback) {
        const n = asReal(v, fallback);
        return Math.min(1, Math.max(0, n));
    }

    function barPillFraction(which) {
        if (which === "left") return barPillLeft;
        if (which === "center") return barPillCenter;
        if (which === "right") return barPillRight;
        return 0;
    }

    function assignBarPillFraction(which, value) {
        if (which === "left") barPillLeft = value;
        else if (which === "center") barPillCenter = value;
        else if (which === "right") barPillRight = value;
    }

    // Always returns the nearest of the three fixed slots. Pills are never
    // allowed to sit anywhere else. The preview uses this for its guides.
    function barPillSnapSlot(value) {
        const v = asFraction(value, barPillSlots[0]);
        let best = barPillSlots[0];
        let bestDist = Math.abs(v - best);
        for (let i = 1; i < barPillSlots.length; i++) {
            const slot = barPillSlots[i];
            const dist = Math.abs(v - slot);
            if (dist < bestDist) {
                bestDist = dist;
                best = slot;
            }
        }
        return best;
    }

    // Repair stale settings that placed two pills in the same slot.
    function normalizeBarPillSlots() {
        const names = ["left", "center", "right"]
        const used = []
        for (let i = 0; i < names.length; i++) {
            const which = names[i]
            let slot = barPillSnapSlot(barPillFraction(which))
            if (used.indexOf(slot) >= 0) {
                for (let j = 0; j < barPillSlots.length; j++) {
                    const candidate = barPillSlots[j]
                    if (used.indexOf(candidate) < 0) {
                        slot = candidate
                        break
                    }
                }
            }
            assignBarPillFraction(which, slot)
            used.push(slot)
        }
    }

    function asBool(v, fallback) {
        return (typeof v === "boolean") ? v : fallback;
    }

    function defaultBarElementSection(key) {
        if (key === "appMenu" || key === "workspaces") return "left";
        if (key === "clock") return "center";
        return "right";
    }

    // Keep saved layouts complete and free of duplicates. Unknown keys are
    // ignored and anything missing returns to its original section.
    function normalizeBarElementLayout(layout) {
        const fallback = defaults().bar.elementLayout;
        const out = { left: [], center: [], right: [] };
        const seen = {};
        for (let s = 0; s < root.barSectionKeys.length; s++) {
            const section = root.barSectionKeys[s];
            const list = layout && Array.isArray(layout[section])
                ? layout[section] : fallback[section];
            for (let i = 0; i < list.length; i++) {
                const key = list[i];
                if (root.barElementKeys.indexOf(key) < 0 || seen[key])
                    continue;
                out[section].push(key);
                seen[key] = true;
            }
        }
        for (let i = 0; i < root.barElementKeys.length; i++) {
            const key = root.barElementKeys[i];
            if (!seen[key])
                out[defaultBarElementSection(key)].push(key);
        }
        return out;
    }

    function moveBarElement(key, section, index) {
        if (root.barElementKeys.indexOf(key) < 0
            || root.barSectionKeys.indexOf(section) < 0)
            return;
        const next = { left: [], center: [], right: [] };
        for (let s = 0; s < root.barSectionKeys.length; s++) {
            const name = root.barSectionKeys[s];
            const list = barElementLayout[name] || [];
            for (let i = 0; i < list.length; i++) {
                if (list[i] !== key)
                    next[name].push(list[i]);
            }
        }
        const target = next[section];
        const at = (typeof index === "number")
            ? Math.max(0, Math.min(index, target.length)) : target.length;
        target.splice(at, 0, key);
        barElementLayout = normalizeBarElementLayout(next);
        queueSave();
    }

    function applySettings(s) {
        const d = defaults();
        const b = (s && s.bar) || ({});
        const p = b.pills || ({});
        const e = b.elements || ({});
        const h = (s && s.hypr) || ({});
        const fx = (s && s.effects) || ({});
        const idle = (s && s.idle) || ({});
        const locker = (s && s.lockscreen) || ({});
        const n = (s && s.notifications) || ({});
        const c = (s && s.cursor) || ({});
        const cap = (s && s.capture) || ({});
        const cr = cap.recordings || ({});
        const cc = cap.clips || ({});
        const cs = cap.screenshots || ({});

        captureAppFolders = asBool(cap.appFolders, d.capture.appFolders);
        captureDesktopLevel = Math.max(0, Math.min(200,
            asInt(cap.desktopLevel, d.capture.desktopLevel)));
        captureDesktopMuted = asBool(cap.desktopMuted, d.capture.desktopMuted);
        captureMicLevel = Math.max(0, Math.min(200,
            asInt(cap.micLevel, d.capture.micLevel)));
        captureMicMuted = asBool(cap.micMuted, d.capture.micMuted);

        wallpaperPath = asText(s && s.wallpaper, d.wallpaper);
        wallpaperMode = (s && s.wallpaperMode === "fit")
            || (s && s.wallpaperMode === "stretch")
            || (s && s.wallpaperMode === "crop")
            ? s.wallpaperMode : d.wallpaperMode;
        themeMode = (s && s.themeMode === "light") ? "light" : d.themeMode;
        uiStyle = (s && s.uiStyle === "m3_expressive")
            ? "m3_expressive" : d.uiStyle;
        const savedFonts = (s && s.fonts && typeof s.fonts === "object")
            ? s.fonts : ({});
        const presetFamily = uiStyle === "m3_expressive"
            ? "Google Sans" : "JetBrainsMono Nerd Font";
        fontFamily = asText(savedFonts.family, presetFamily);
        fontCustom = asBool(savedFonts.custom, d.fonts.custom);
        const savedIcons = (s && s.icons && typeof s.icons === "object")
            ? s.icons : ({});
        iconSetAuto = asBool(savedIcons.auto, d.icons.auto);
        iconSet = savedIcons.set === "regular" || savedIcons.set === "pixel"
            ? savedIcons.set : d.icons.set;
        cursorTheme = asText(c.theme, d.cursor.theme);
        cursorSize = Math.max(8, Math.min(96,
            asInt(c.size, d.cursor.size)));

        const savedColors = (s && s.themeColors) || ({});
        const savedDark = savedColors.dark || ({});
        const savedLight = savedColors.light || ({});
        themeColors = {
            dark: {
                surface: asText(savedDark.surface, asText(b.surface, d.themeColors.dark.surface)),
                pill: asText(savedDark.pill, asText(b.pill, d.themeColors.dark.pill))
            },
            light: {
                surface: asText(savedLight.surface, d.themeColors.light.surface),
                pill: asText(savedLight.pill, d.themeColors.light.pill)
            }
        };

        barAccent = asText(b.accent, d.bar.accent);
        barSurface = themeColors[themeMode].surface;
        barPill = themeColors[themeMode].pill;
        barPillBorder = asText(b.pillBorder, d.bar.pillBorder);
        barText = asText(b.text, d.bar.text);
        const layoutOptions = ["pills", "unified", "unifiedCorners",
            "unifiedWrap", "island"];
        const legacyCorners = asBool(b.unifiedCorners, d.bar.unifiedCorners);
        barLayout = (b.layout === "unifiedRamp")
            ? "unifiedWrap"
            : ((b.layout === "unified" && legacyCorners)
                ? "unifiedCorners"
                : (layoutOptions.indexOf(b.layout) >= 0
                    ? b.layout : d.bar.layout));
        barEncapsulateSections = asBool(b.encapsulateSections,
            d.bar.encapsulateSections !== false);
        barEdge = ["top", "bottom", "left", "right"].indexOf(b.edge) >= 0
            ? b.edge : d.bar.edge;
        barDisplay = asText(b.display, d.bar.display);
        // Old configs stored the visible pill thickness under pillHeight.
        // The new panelHeight value is that same thickness for every layout.
        barPanelHeight = Math.max(30, Math.min(56,
            b.panelHeight !== undefined
                ? asInt(b.panelHeight, d.bar.panelHeight)
                : asInt(b.pillHeight, d.bar.panelHeight)));
        barPillRadius = asInt(b.pillRadius, d.bar.pillRadius);
        barSideMargin = asInt(b.sideMargin, d.bar.sideMargin);
        barFontSize = asInt(b.fontSize, d.bar.fontSize);
        barIconSize = asInt(b.iconSize, d.bar.iconSize);
        barPillOpacity = asReal(b.pillOpacity, d.bar.pillOpacity);
        calendarMedia = asBool(b.calendarMedia, d.bar.calendarMedia);
        calendarMediaPosition = ["top", "bottom"].indexOf(b.calendarMediaPosition) >= 0
            ? b.calendarMediaPosition : d.bar.calendarMediaPosition;
        calendarNotificationsSide = ["left", "right"].indexOf(b.calendarNotificationsSide) >= 0
            ? b.calendarNotificationsSide : d.bar.calendarNotificationsSide;
        calendarWidth = Math.max(700, Math.min(1100,
            asInt(b.calendarWidth, d.bar.calendarWidth)));
        barShowAppMenu = asBool(e.appMenu, d.bar.elements.appMenu);
        barShowWorkspaces = asBool(e.workspaces, d.bar.elements.workspaces);
        barShowClock = asBool(e.clock, d.bar.elements.clock);
        barShowTray = asBool(e.tray, d.bar.elements.tray);
        barShowBluetooth = asBool(e.bluetooth, d.bar.elements.bluetooth);
        barShowNetwork = asBool(e.network, d.bar.elements.network);
        barShowVolume = asBool(e.volume, d.bar.elements.volume);
        barShowBrightness = asBool(e.brightness, d.bar.elements.brightness);
        barShowBattery = asBool(e.battery, d.bar.elements.battery);
        barShowPower = asBool(e.power, d.bar.elements.power);
        barElementLayout = normalizeBarElementLayout(b.elementLayout);
        barPillLeft = barPillSnapSlot(asFraction(p.left, d.bar.pills.left));
        barPillCenter = barPillSnapSlot(asFraction(p.center, d.bar.pills.center));
        barPillRight = barPillSnapSlot(asFraction(p.right, d.bar.pills.right));
        normalizeBarPillSlots();

        hyprBorder1 = asText(h.border1, d.hypr.border1);
        hyprBorder2 = asText(h.border2, d.hypr.border2);
        hyprGradient = asBool(h.gradient, d.hypr.gradient);
        hyprAngle = asInt(h.angle, d.hypr.angle);
        hyprInactive = asText(h.inactive, d.hypr.inactive);
        hyprBorderSize = asInt(h.borderSize, d.hypr.borderSize);
        hyprRounding = asInt(h.rounding, d.hypr.rounding);
        hyprGapsIn = asInt(h.gapsIn, d.hypr.gapsIn);
        hyprGapsOut = asInt(h.gapsOut, d.hypr.gapsOut);
        hyprBlur = asBool(h.blur, d.hypr.blur);
        hyprBlurSize = Math.max(1, Math.min(20,
            asInt(h.blurSize, d.hypr.blurSize)));
        alacrittyBlur = asBool(h.alacrittyBlur, d.hypr.alacrittyBlur);
        alacrittyBlurStrength = Math.max(0, Math.min(100,
            asInt(h.alacrittyBlurStrength, d.hypr.alacrittyBlurStrength)));

        glassEnabled = asBool(fx.glass, d.effects.glass);
        glassStrength = Math.max(25, Math.min(200,
            asInt(fx.glassStrength, d.effects.glassStrength)));
        glassBlur = Math.max(2, Math.min(48,
            asInt(fx.glassBlur, d.effects.glassBlur)));
        glassTint = Math.max(0, Math.min(80,
            asInt(fx.glassTint, d.effects.glassTint)));
        beatEffects = asBool(fx.beatEffects, d.effects.beatEffects);
        const legacyEdgeWaves = fx.spotifyEdgeWaves !== undefined
            ? asBool(fx.spotifyEdgeWaves, true)
            : d.effects.beatEdgeWaves;
        beatEdgeWaves = asBool(fx.beatEdgeWaves, legacyEdgeWaves);
        uiSounds = asBool(fx.uiSounds, d.effects.uiSounds);
        uiSoundVolume = Math.max(0, Math.min(100,
            asInt(fx.uiSoundVolume, d.effects.uiSoundVolume)));

        animPreset = (typeof h.animPreset === "string"
            && animPresetOptions.indexOf(h.animPreset) >= 0)
            ? h.animPreset : d.hypr.animPreset;
        animWindowOpen = root.resolveAnimStyle("open", h.animWindowOpen);
        animWindowClose = root.resolveAnimStyle("close", h.animWindowClose);
        animWorkspace = root.resolveAnimStyle("workspace", h.animWorkspace);
        animLayer = root.resolveAnimStyle("layer", h.animLayer);
        const legacySpeed = h.animPreset === undefined;
        const rawSpeed = Math.max(1, Math.min(20,
            asInt(h.animSpeed, d.hypr.animSpeed)));
        // Older builds scaled durations as base * animSpeed / 10 (larger =
        // slower). The UI now treats larger as faster (duration base * 10 /
        // animSpeed); convert legacy values so the saved feel is preserved.
        animSpeed = legacySpeed
            ? Math.max(1, Math.min(20, Math.round(100 / rawSpeed)))
            : rawSpeed;

        lockMediaControls = asBool(locker.mediaControls, d.lockscreen.mediaControls);
        lockFingerprint = asBool(locker.fingerprint, d.lockscreen.fingerprint);
        idleEnabled = asBool(idle.enabled, d.idle.enabled);
        idleDimEnabled = asBool(idle.dim, d.idle.dim);
        idleDimTimeout = Math.max(30, Math.min(1800,
            asInt(idle.dimTimeout, d.idle.dimTimeout)));
        idleDimLevel = Math.max(1, Math.min(100,
            asInt(idle.dimLevel, d.idle.dimLevel)));
        idleLockEnabled = asBool(idle.lock, d.idle.lock);
        idleLockTimeout = Math.max(60, Math.min(1800,
            asInt(idle.lockTimeout, d.idle.lockTimeout)));

        notifyPosition = ["top-left", "top-right", "bottom-left", "bottom-right"]
            .indexOf(n.position) >= 0 ? n.position : d.notifications.position;
        notifyTimeout = Math.max(1000, asInt(n.timeout, d.notifications.timeout));
        notifyMaxVisible = Math.min(8, Math.max(1, asInt(n.maxVisible, d.notifications.maxVisible)));
        notifyPauseOnHover = asBool(n.pauseOnHover, d.notifications.pauseOnHover);
        notifyPersistent = asBool(n.persistent, d.notifications.persistent);
        notifyShowAppIcon = asBool(n.showAppIcon, d.notifications.showAppIcon);
        notifyShowAppName = asBool(n.showAppName, d.notifications.showAppName);
        calendarNotifications = asBool(n.calendarNotifications, d.notifications.calendarNotifications);
        lowBatteryEnabled = asBool(n.lowBatteryEnabled, d.notifications.lowBatteryEnabled);
        lowBatteryThreshold = Math.max(5, Math.min(50,
            asInt(n.lowBatteryThreshold, d.notifications.lowBatteryThreshold)));

        captureRecDir = portablePath(asText(cr.directory, d.capture.recordings.directory));
        captureRecDisplay = captureDisplayOptions.indexOf(cr.display) >= 0
            ? cr.display : d.capture.recordings.display;
        captureRecFps = Math.max(0, Math.min(240,
            asInt(cr.framerate, d.capture.recordings.framerate)));
        captureRecResolution = root.captureValidResolution(
            cr.resolution, d.capture.recordings.resolution);
        captureRecAudio = asBool(cr.audio, d.capture.recordings.audio);
        captureRecQuality = captureQualityOptions.indexOf(cr.quality) >= 0
            ? cr.quality : d.capture.recordings.quality;

        captureClipEnabled = asBool(cc.enabled, d.capture.clips.enabled);
        captureClipDir = portablePath(asText(cc.directory, d.capture.clips.directory));
        captureClipSeconds = Math.max(10, Math.min(600,
            asInt(cc.seconds, d.capture.clips.seconds)));
        captureClipDisplay = captureDisplayOptions.indexOf(cc.display) >= 0
            ? cc.display : d.capture.clips.display;
        captureClipFps = Math.max(1, Math.min(240,
            asInt(cc.framerate, d.capture.clips.framerate)));
        captureClipResolution = root.captureValidResolution(
            cc.resolution, d.capture.clips.resolution);
        captureClipAudio = asBool(cc.audio, d.capture.clips.audio);
        captureClipQuality = captureQualityOptions.indexOf(cc.quality) >= 0
            ? cc.quality : d.capture.clips.quality;

        captureShotDir = portablePath(asText(cs.directory, d.capture.screenshots.directory));
        captureShotFormat = captureFormatOptions.indexOf(cs.format) >= 0
            ? cs.format : d.capture.screenshots.format;
        captureShotCopy = asBool(cs.copy, d.capture.screenshots.copy);
    }

    function buildSettings() {
        return {
            themeMode: themeMode,
            uiStyle: uiStyle,
            fonts: {
                family: fontFamily,
                custom: fontCustom
            },
            icons: { auto: iconSetAuto, set: iconSet },
            themeColors: themeColors,
            wallpaper: wallpaperPath,
            wallpaperMode: wallpaperMode,
            cursor: {
                theme: cursorTheme,
                size: cursorSize
            },
            bar: {
                accent: barAccent,
                surface: barSurface,
                pill: barPill,
                pillBorder: barPillBorder,
                text: barText,
                layout: barLayout,
                encapsulateSections: barEncapsulateSections,
                edge: barEdge,
                display: barDisplay,
                unifiedCorners: barUnifiedCorners,
                panelHeight: barPanelHeight,
                pillRadius: barPillRadius,
                sideMargin: barSideMargin,
                fontSize: barFontSize,
                iconSize: barIconSize,
                pillOpacity: Math.round(barPillOpacity * 100) / 100,
                calendarMedia: calendarMedia,
                calendarMediaPosition: calendarMediaPosition,
                calendarNotificationsSide: calendarNotificationsSide,
                calendarWidth: calendarWidth,
                elements: {
                    appMenu: barShowAppMenu,
                    workspaces: barShowWorkspaces,
                    clock: barShowClock,
                    tray: barShowTray,
                    bluetooth: barShowBluetooth,
                    network: barShowNetwork,
                    volume: barShowVolume,
                    brightness: barShowBrightness,
                    battery: barShowBattery,
                    power: barShowPower
                },
                elementLayout: barElementLayout,
                pills: {
                    left: Math.round(barPillLeft * 1000) / 1000,
                    center: Math.round(barPillCenter * 1000) / 1000,
                    right: Math.round(barPillRight * 1000) / 1000
                }
            },
            hypr: {
                border1: hyprBorder1,
                border2: hyprBorder2,
                gradient: hyprGradient,
                angle: hyprAngle,
                inactive: hyprInactive,
                borderSize: hyprBorderSize,
                rounding: hyprRounding,
                gapsIn: hyprGapsIn,
                gapsOut: hyprGapsOut,
                blur: hyprBlur,
                blurSize: hyprBlurSize,
                alacrittyBlur: alacrittyBlur,
                alacrittyBlurStrength: alacrittyBlurStrength,
                animPreset: animPreset,
                animWindowOpen: animWindowOpen,
                animWindowClose: animWindowClose,
                animWorkspace: animWorkspace,
                animLayer: animLayer,
                animSpeed: animSpeed
            },
            effects: {
                glass: glassEnabled,
                glassStrength: glassStrength,
                glassBlur: glassBlur,
                glassTint: glassTint,
                beatEffects: beatEffects,
                beatEdgeWaves: beatEdgeWaves,
                uiSounds: uiSounds,
                uiSoundVolume: uiSoundVolume
            },
            lockscreen: {
                mediaControls: lockMediaControls,
                fingerprint: lockFingerprint
            },
            idle: {
                enabled: idleEnabled,
                dim: idleDimEnabled,
                dimTimeout: idleDimTimeout,
                dimLevel: idleDimLevel,
                lock: idleLockEnabled,
                lockTimeout: idleLockTimeout
            },
            notifications: {
                position: notifyPosition,
                timeout: notifyTimeout,
                maxVisible: notifyMaxVisible,
                pauseOnHover: notifyPauseOnHover,
                persistent: notifyPersistent,
                showAppIcon: notifyShowAppIcon,
                showAppName: notifyShowAppName,
                calendarNotifications: calendarNotifications,
                lowBatteryEnabled: lowBatteryEnabled,
                lowBatteryThreshold: lowBatteryThreshold
            },
            capture: {
                appFolders: captureAppFolders,
                desktopLevel: captureDesktopLevel,
                desktopMuted: captureDesktopMuted,
                micLevel: captureMicLevel,
                micMuted: captureMicMuted,
                recordings: {
                    directory: captureRecDir,
                    display: captureRecDisplay,
                    framerate: captureRecFps,
                    resolution: captureRecResolution,
                    audio: captureRecAudio,
                    quality: captureRecQuality
                },
                clips: {
                    enabled: captureClipEnabled,
                    directory: captureClipDir,
                    seconds: captureClipSeconds,
                    display: captureClipDisplay,
                    framerate: captureClipFps,
                    resolution: captureClipResolution,
                    audio: captureClipAudio,
                    quality: captureClipQuality
                },
                screenshots: {
                    directory: captureShotDir,
                    format: captureShotFormat,
                    copy: captureShotCopy
                }
            }
        };
    }

    function saveSettings() {
        const text = JSON.stringify(buildSettings(), null, 2) + "\n";
        settingsWriter.setText(text);
        Theme.reload(text);
    }

    function queueSave() {
        saveDebounce.restart();
    }

    // Glass sliders update the shader properties live; save with a short
    // debounce and refresh Theme promptly so every surface picks it up.
    function queueGlassSettings() {
        // Throttle during drags so glass updates stay live without writing the
        // settings file on every single motion event.
        if (!glassDebounce.running)
            glassDebounce.restart();
    }

    function saveGlassSettings() {
        saveDebounce.stop();
        saveSettings();
        themeRefreshTimer.restart();
        refreshGlassSurface();
    }

    // Layout, edge, display and outer-gap changes must refresh the generated
    // gaps right away. The panel updates from settings.json, but Hyprland reads
    // ui_overrides.lua, so leaving that file stale keeps wrap-only gaps alive
    // after switching away from unified + wrap. Only this managed file is
    // rewritten; other Hyprland files may contain live user edits.
    function queueManaged() {
        if (!shown)
            return;
        saveDebounce.restart();
        managedDebounce.restart();
    }

    function applyManaged() {
        if (!shown)
            return;
        const encoded = b64Utf8(generateManaged());
        Quickshell.execDetached(["sh", "-c",
            "printf '%s' '" + encoded + "' | base64 -d > '" + hyprDir
                + "/ui_overrides.lua' && hyprctl reload >/dev/null 2>&1"]);
        status = "Window gaps updated";
        statusColor = Theme.green;
        statusTimer.restart();
    }

    function themeGtkName(mode) {
        return mode === "light" ? "cyan1de-light" : "cyan1de-dark";
    }

    function themeScheme(mode) {
        return mode === "light" ? "prefer-light" : "prefer-dark";
    }

    // GTK4/libadwaita only accept one of nine named accents. Pick the closest
    // match to the exact panel accent; GTK3 and Qt get the exact colour through
    // the generated themes below.
    function gtkAccentName(value) {
        const accents = ({
            blue: "#3584e4", teal: "#2190a4", green: "#3a944a",
            yellow: "#c88800", orange: "#ed5b00", red: "#e62d42",
            pink: "#d56199", purple: "#9141ac", slate: "#6f8396"
        });
        const names = Object.keys(accents);
        const raw = String(value || "").trim();
        let hex = raw.replace("#", "");
        if (hex.length === 3)
            hex = hex[0] + hex[0] + hex[1] + hex[1] + hex[2] + hex[2];
        if (hex.length !== 6 || !/^[0-9a-fA-F]+$/.test(hex))
            return "blue";

        const rgb = [parseInt(hex.slice(0, 2), 16),
            parseInt(hex.slice(2, 4), 16), parseInt(hex.slice(4, 6), 16)];
        const weights = [0.30, 0.59, 0.11];
        let best = names[0];
        let bestDistance = Infinity;
        for (let i = 0; i < names.length; i++) {
            const candidate = hexToRgb(accents[names[i]]);
            let distance = 0;
            for (let c = 0; c < 3; c++)
                distance += weights[c] * (rgb[c] - candidate[c]) * (rgb[c] - candidate[c]);
            if (distance < bestDistance) {
                bestDistance = distance;
                best = names[i];
            }
        }
        return best;
    }

    function isThemedAutostartCommand(command) {
        return command.indexOf(root.gtkAccentHelper) === 0
            || command.indexOf("~/.config/quickshell/settings/apply-gtk-accent.sh") === 0
            || command.indexOf("gsettings set org.gnome.desktop.interface gtk-theme") === 0
            || command.indexOf("gsettings set org.gnome.desktop.interface color-scheme") === 0
            || command.indexOf("gsettings set org.gnome.desktop.interface accent-color") === 0;
    }

    function themedAutostart(mode) {
        const helper = root.gtkAccentHelper + " '" + barAccent + "' '" + mode + "'";
        const out = [];
        let inserted = false;
        for (let i = 0; i < autostart.length; i++) {
            const command = autostart[i];
            if (isThemedAutostartCommand(command)) {
                if (!inserted) {
                    out.push(helper);
                    inserted = true;
                }
                continue;
            }
            out.push(command);
        }
        if (!inserted)
            out.push(helper);
        return out;
    }

    function applyGtkTheme(mode) {
        const nextMode = mode === "light" ? "light" : "dark";
        const key = String(barAccent) + "|" + nextMode;
        if (key === root.gtkAppliedKey)
            return;
        root.gtkAppliedKey = key;
        Quickshell.execDetached([root.gtkAccentHelper, barAccent, nextMode]);
    }

    function reloadAutostart() {
        reloadFile(autostartFile);
        parseAutostart();
    }

    function updateAutostartTheme(mode) {
        // A theme toggle can arrive before the UI has ever opened. Never write
        // autostart.lua from the empty default list in that case, or the
        // generated file silently loses every launch entry.
        if (!root.shown || !root.autostartLoaded)
            root.reloadAutostart();
        autostart = themedAutostart(mode);
        const encoded = b64Utf8(generateAutostart());
        Quickshell.execDetached(["sh", "-c",
            "printf '%s' '" + encoded + "' | base64 -d > '" + hyprDir + "/autostart.lua'"]);
    }

    function setThemeMode(mode) {
        // IPC calls can reach this before the UI has ever loaded settings.json.
        // Populate from disk first, otherwise saving the toggle would replace
        // every user preference with the in-memory defaults.
        if (!root.shown && !root.settingsLoaded)
            root.loadAll();
        const next = (mode === "light") ? "light" : "dark";
        if (themeMode === next)
            return;
        themeColors[themeMode].surface = barSurface;
        themeColors[themeMode].pill = barPill;
        themeMode = next;
        barSurface = themeColors[next].surface;
        barPill = themeColors[next].pill;
        saveSettings();
        updateAutostartTheme(next);
        applyGtkTheme(next);
        status = next === "light" ? "Light theme enabled" : "Dark theme enabled";
        statusColor = Theme.green;
        statusTimer.restart();
    }

    // ---------------------------------------------------------------------
    // Material 3 Expressive style toggle + font switcher
    // ---------------------------------------------------------------------
    function presetFontFor(style) {
        return style === "m3_expressive" ? "Google Sans"
            : "JetBrainsMono Nerd Font";
    }

    function isStylePresetFont(family) {
        const value = String(family || "");
        if (value === root.presetFontFor(root.uiStyle))
            return true;
        if (root.uiStyle === "m3_expressive"
                && root.fontGoogleSans.length > 0
                && value === root.fontGoogleSans)
            return true;
        return false;
    }

    function showFontStatus(message, color) {
        root.fontStatus = String(message || "");
        root.fontStatusColor = color || Theme.dim;
    }

    function handleFontList(raw) {
        let data = null;
        try {
            data = JSON.parse(String(raw || "").trim());
        } catch (e) {
            data = null;
        }
        if (!data || !data.ok) {
            root.showFontStatus("Could not read installed fonts", Theme.red);
            return;
        }
        const list = Array.isArray(data.families) ? data.families : [];
        root.fontFamilies = list;
        root.fontGoogleSans = String(data.googleSans || "");
        root.fontM3Fallback = String(data.fallbackM3 || "Noto Sans");
        root.fontsLoaded = true;
        if (root.fontFamily.length === 0)
            root.fontFamily = root.presetFontFor(root.uiStyle);
    }

    function refreshFonts(force) {
        if (!force && root.fontsLoaded)
            return;
        if (fontListProc.running) {
            root.fontListQueued = true;
            return;
        }
        fontListProc.command = ["python3", root.fontManagerPath, "list"];
        fontListProc.running = true;
    }

    function setUiStyle(value) {
        if (!root.shown && !root.settingsLoaded)
            root.loadAll();
        const next = value === "m3_expressive" ? "m3_expressive" : "default";
        if (root.uiStyle === next)
            return;
        root.uiStyle = next;
        if (!root.fontCustom) {
            const preset = root.presetFontFor(next);
            root.fontFamily = preset;
            root.saveSettings();
            if (next === "m3_expressive") {
                if (root.fontGoogleSans.length > 0) {
                    root.fontFamily = root.fontGoogleSans;
                    root.saveSettings();
                    root.applySystemFont(root.fontFamily);
                    root.showFontStatus(root.fontGoogleSans
                        + " active for M3 Expressive", Theme.green);
                } else {
                    root.showFontStatus("Preparing Google Sans…",
                        Theme.yellow);
                    root.provisionGoogleSans(true);
                }
            } else {
                root.applySystemFont(root.fontFamily);
                root.showFontStatus("Default style — JetBrainsMono Nerd Font",
                    Theme.green);
            }
        } else {
            root.saveSettings();
            root.showFontStatus("Style: " + (next === "m3_expressive"
                ? "M3 Expressive" : "Default")
                + " · custom font kept: " + root.fontFamily, Theme.subtext);
        }
        themeRefreshTimer.restart();
        root.status = next === "m3_expressive"
            ? "M3 Expressive enabled" : "Default style enabled";
        root.statusColor = Theme.green;
        statusTimer.restart();
    }

    function setIconSetAuto(value) {
        // Without an earlier choice, keep what is on screen.
        if (!value && root.iconSet === "")
            root.iconSet = Theme.pixelIcons ? "pixel" : "regular";
        root.iconSetAuto = value;
        root.saveSettings();
        themeRefreshTimer.restart();
    }

    function setIconSet(value) {
        root.iconSet = value;
        root.saveSettings();
        themeRefreshTimer.restart();
    }

    function setFontFamily(value) {
        if (!root.shown && !root.settingsLoaded)
            root.loadAll();
        const next = String(value || "").trim();
        if (next.length === 0)
            return;
        root.fontFamily = next;
        root.fontCustom = !root.isStylePresetFont(next);
        root.saveSettings();
        themeRefreshTimer.restart();
        root.applySystemFont(next);
        root.showFontStatus("Applying " + next + " across Quickshell, "
            + "fontconfig, GTK, Qt, Alacritty and Firefox…", Theme.subtext);
        root.status = "Font: " + next
            + (root.fontCustom ? " (custom override)" : "");
        root.statusColor = Theme.green;
        statusTimer.restart();
    }

    function usePresetFont() {
        const preset = root.presetFontFor(root.uiStyle);
        root.fontCustom = false;
        root.fontFamily = preset;
        root.saveSettings();
        if (root.uiStyle === "m3_expressive"
                && root.fontGoogleSans.length === 0) {
            root.provisionGoogleSans(true);
            return;
        }
        if (root.uiStyle === "m3_expressive"
                && root.fontGoogleSans.length > 0)
            root.fontFamily = root.fontGoogleSans;
        root.saveSettings();
        root.applySystemFont(root.fontFamily);
        root.showFontStatus("Using " + root.fontFamily
            + " for " + (root.uiStyle === "m3_expressive"
                ? "M3 Expressive" : "Default"), Theme.green);
    }

    function applySystemFont(family) {
        const value = String(family || "").trim();
        if (value.length === 0)
            return;
        root.pendingFontApply = value;
        if (!root.fontApplyRunning)
            root.startNextFontApply();
    }

    function startNextFontApply() {
        if (root.pendingFontApply.length === 0) {
            root.fontApplyRunning = false;
            root.fontBusy = root.fontProvisionBusy;
            return;
        }
        const next = root.pendingFontApply;
        root.pendingFontApply = "";
        root.fontApplyRunning = true;
        root.fontBusy = true;
        fontApplyProc.command = ["python3", root.fontManagerPath, "apply", next];
        fontApplyProc.running = true;
    }

    function handleFontApply(raw) {
        let data = null;
        try {
            data = JSON.parse(String(raw || "").trim());
        } catch (e) {
            data = null;
        }
        if (data && data.ok) {
            root.reloadFile(alacrittyFile);
            root.alacrittyText = alacrittyFile.text() || "";
            root.showFontStatus(data.message || "Font applied", Theme.green);
            root.status = data.message || "Font applied";
            root.statusColor = Theme.green;
            statusTimer.restart();
        } else if (data && data.error) {
            root.showFontStatus("Font apply failed: " + data.error, Theme.red);
        } else {
            root.showFontStatus("Font apply returned no result", Theme.yellow);
        }
    }

    function provisionGoogleSans(forStyle) {
        if (fontProvisionProc.running) {
            root.fontProvisionForStyle = root.fontProvisionForStyle || forStyle;
            return;
        }
        root.fontProvisionForStyle = forStyle === true;
        root.fontProvisionBusy = true;
        root.fontBusy = true;
        root.showFontStatus("Checking for Google Sans…", Theme.yellow);
        fontProvisionProc.command = ["python3", root.fontManagerPath,
            "provision-google-sans"];
        fontProvisionProc.running = true;
    }

    function handleFontProvision(raw) {
        let data = null;
        try {
            data = JSON.parse(String(raw || "").trim());
        } catch (e) {
            data = null;
        }
        const forStyle = root.fontProvisionForStyle;
        root.fontProvisionForStyle = false;
        root.fontProvisionBusy = false;
        root.fontBusy = root.fontApplyRunning;
        root.refreshFonts(true);
        if (data && data.ok) {
            const family = String(data.family || "Google Sans");
            root.fontGoogleSans = family;
            if (root.uiStyle === "m3_expressive" && !root.fontCustom) {
                root.fontFamily = family;
                root.saveSettings();
                root.applySystemFont(family);
            }
            root.showFontStatus(data.message || (family + " ready"), Theme.green);
            root.status = data.message || (family + " ready");
            root.statusColor = Theme.green;
            statusTimer.restart();
            return;
        }
        const fallback = String((data && data.fallback) || root.fontM3Fallback
            || "Noto Sans");
        root.fontM3Fallback = fallback;
        if (root.uiStyle === "m3_expressive" && !root.fontCustom) {
            root.fontFamily = fallback;
            root.saveSettings();
            root.applySystemFont(fallback);
        }
        const detail = data && data.message
            ? data.message
            : "Google Sans is unavailable; using " + fallback;
        root.showFontStatus(detail, Theme.yellow);
        root.status = detail;
        root.statusColor = Theme.yellow;
        statusTimer.restart();
    }

    function fontPathFromUrl(value) {
        let text = String(value || "").trim();
        if (text.indexOf("file://") === 0) {
            try {
                text = decodeURIComponent(text.substring(7));
            } catch (e) {
                text = text.substring(7);
            }
        }
        return text;
    }

    function importFontFile(value) {
        const path = root.fontPathFromUrl(value);
        if (path.length === 0) {
            root.showFontStatus("No font file selected", Theme.red);
            return;
        }
        const lower = path.toLowerCase();
        if (!lower.endsWith(".ttf") && !lower.endsWith(".otf")) {
            root.showFontStatus("Only .ttf and .otf font files are supported",
                Theme.red);
            return;
        }
        if (root.fontImportBusy)
            return;
        root.fontImportBusy = true;
        root.showFontStatus("Validating " + path.split("/").pop() + "…",
            Theme.yellow);
        fontImportProc.command = ["python3", root.fontManagerPath,
            "validate", path];
        fontImportProc.running = true;
    }

    function handleFontImport(raw) {
        root.fontImportBusy = false;
        let data = null;
        try {
            data = JSON.parse(String(raw || "").trim());
        } catch (e) {
            data = null;
        }
        if (!data || !data.ok) {
            root.showFontStatus((data && data.error)
                ? data.error : "Could not import that font file", Theme.red);
            return;
        }
        const family = String(data.family || "");
        root.refreshFonts(true);
        if (family.length === 0) {
            root.showFontStatus("Font imported, but no family name was found",
                Theme.yellow);
            return;
        }
        root.setFontFamily(family);
        root.showFontStatus("Imported " + family + " into "
            + String(data.path || "the user font folder"), Theme.green);
    }

    function resetFontDrop() {
        root.fontDragActive = false;
    }

    function openFontDialog() {
        root.refreshFonts();
        fontFileDialog.open();
    }

    function isManagedEnvKey(key) {
        return ["QSG_RENDER_LOOP", "XCURSOR_THEME", "HYPRCURSOR_THEME",
            "XCURSOR_SIZE", "HYPRCURSOR_SIZE"].indexOf(key) >= 0;
    }

    function cursorThemeLabel(value) {
        if (value === "default")
            return "System default";
        return String(value).replace(/_/g, " ").replace(/-/g, " ");
    }

    function applyCursor() {
        Quickshell.execDetached(["hyprctl", "setcursor", cursorTheme, String(cursorSize)]);
        Quickshell.execDetached(["gsettings", "set", "org.gnome.desktop.interface",
            "cursor-theme", cursorTheme]);
        Quickshell.execDetached(["gsettings", "set", "org.gnome.desktop.interface",
            "cursor-size", String(cursorSize)]);
    }

    function setCursorTheme(value) {
        const theme = String(value).trim();
        if (theme.length === 0 || theme === cursorTheme)
            return;
        cursorTheme = theme;
        if (cursorThemes.indexOf(theme) < 0)
            cursorThemes = cursorThemes.concat([theme]);
        applyCursor();
        saveSettings();
        status = "Cursor theme: " + cursorThemeLabel(theme);
        statusColor = Theme.green;
        statusTimer.restart();
    }

    function setCursorSize(value) {
        const size = Math.max(8, Math.min(96,
            Math.round(asInt(value, cursorSize))));
        if (size === cursorSize)
            return;
        cursorSize = size;
        applyCursor();
        queueSave();
        status = "Cursor size: " + size + "px";
        statusColor = Theme.green;
        statusTimer.restart();
    }

    function setBarColor(which, value) {
        const mode = (themeMode === "light") ? "light" : "dark";
        if (which === "surface") {
            barSurface = value;
            themeColors[mode].surface = value;
        } else if (which === "pill") {
            barPill = value;
            themeColors[mode].pill = value;
        } else {
            return;
        }
        queueSave();
    }

    function clampByte(value) {
        return Math.max(0, Math.min(255, Math.round(Number(value) || 0)));
    }

    function hexToRgb(value) {
        const h = String(value || "").replace("#", "");
        if (h.length === 3)
            return [parseInt(h[0] + h[0], 16), parseInt(h[1] + h[1], 16),
                parseInt(h[2] + h[2], 16)];
        if (h.length < 6) return [0, 0, 0];
        return [parseInt(h.slice(0, 2), 16), parseInt(h.slice(2, 4), 16),
            parseInt(h.slice(4, 6), 16)];
    }

    function rgbToHex(rgb) {
        const part = function (value) {
            const h = clampByte(value).toString(16);
            return h.length === 1 ? "0" + h : h;
        };
        return "#" + part(rgb[0]) + part(rgb[1]) + part(rgb[2]);
    }

    function mixRgb(a, b, amount) {
        const t = Math.max(0, Math.min(1, amount));
        return [
            a[0] + (b[0] - a[0]) * t,
            a[1] + (b[1] - a[1]) * t,
            a[2] + (b[2] - a[2]) * t
        ];
    }

    function rgbLuma(rgb) {
        return (0.2126 * rgb[0] + 0.7152 * rgb[1] + 0.0722 * rgb[2]) / 255;
    }

    function saturateRgb(rgb, amount) {
        const luma = rgbLuma(rgb) * 255;
        return [
            clampByte(luma + (rgb[0] - luma) * amount),
            clampByte(luma + (rgb[1] - luma) * amount),
            clampByte(luma + (rgb[2] - luma) * amount)
        ];
    }

    function brightenRgb(rgb, factor) {
        return [
            clampByte(rgb[0] * factor),
            clampByte(rgb[1] * factor),
            clampByte(rgb[2] * factor)
        ];
    }

    function setAccent(value) {
        const next = asText(value, barAccent);
        if (String(next).toLowerCase() === String(barAccent).toLowerCase())
            return;
        barAccent = next;
        saveDebounce.stop();
        saveSettings();
        themeRefreshTimer.restart();
    }

    function applyWallpaperAverage(r, g, b) {
        const avg = saturateRgb([clampByte(r), clampByte(g), clampByte(b)], 1.12);
        const light = themeMode === "light";

        let accent = saturateRgb(mixRgb(avg, hexToRgb("#7cc7f5"), 0.28), 1.06);
        if (light) {
            if (rgbLuma(accent) > 0.80)
                accent = mixRgb(accent, [20, 40, 60], 0.28);
            else if (rgbLuma(accent) < 0.32)
                accent = brightenRgb(accent, 1.16);
        } else {
            if (rgbLuma(accent) < 0.46)
                accent = brightenRgb(accent, 1.20);
            else if (rgbLuma(accent) > 0.88)
                accent = mixRgb(accent, [17, 20, 27], 0.10);
        }

        const textAnchor = light ? [20, 28, 40] : [255, 255, 255];
        const surfaceAnchor = light ? [245, 246, 248] : [17, 20, 27];
        const pillAnchor = light ? [255, 255, 255] : [23, 27, 36];
        const borderAnchor = light ? [184, 192, 204] : [43, 53, 71];

        barAccent = rgbToHex(accent);
        // M3 Expressive derives surfaces, borders and text from Accent only;
        // leave the stored manual colors untouched so Default still has them.
        if (uiStyle !== "m3_expressive") {
            barText = rgbToHex(mixRgb(avg, textAnchor, light ? 0.66 : 0.64));
            setBarColor("surface", rgbToHex(mixRgb(avg, surfaceAnchor, light ? 0.74 : 0.72)));
            setBarColor("pill", rgbToHex(mixRgb(avg, pillAnchor, light ? 0.62 : 0.60)));
            barPillBorder = rgbToHex(mixRgb(avg, borderAnchor, light ? 0.48 : 0.42));
        }
        saveDebounce.stop();
        saveSettings();
        themeRefreshTimer.restart();

        status = "Applied wallpaper colors";
        statusColor = Theme.green;
        statusTimer.restart();
    }

    function applyWallpaperColors() {
        if (!root.resolvedWallpaperPath || root.resolvedWallpaperPath.length === 0) {
            status = "Choose a wallpaper first";
            statusColor = Theme.yellow;
            statusTimer.restart();
            return;
        }

        wallpaperColorProcess.command = ["sh", "-c", root.wallpaperColorScript,
            "cyan1de-wallpaper-color", root.b64Utf8(root.resolvedWallpaperPath)];
        wallpaperColorProcess.running = false;
        wallpaperColorProcess.running = true;
        status = "Sampling wallpaper…";
        statusColor = Theme.subtext;
        statusTimer.restart();
    }

    function sanitizeThemeName(value) {
        return String(value || "").trim().replace(/\s+/g, " ").substring(0, 60);
    }

    function readThemeStore() {
        try {
            reloadFile(themesFile);
            const raw = themesFile.text();
            if (!raw || !raw.trim())
                return {};
            const parsed = JSON.parse(raw);
            return parsed && typeof parsed === "object" && !Array.isArray(parsed)
                ? parsed : {};
        } catch (e) {
            return {};
        }
    }

    function persistThemeStore(store) {
        themesWriter.setText(JSON.stringify(store, null, 2) + "\n");
        themesWriter.waitForJob();
    }

    function captureThemeSnapshot() {
        const current = buildSettings();
        return JSON.parse(JSON.stringify({
            themeMode: current.themeMode,
            themeColors: current.themeColors,
            wallpaper: current.wallpaper,
            wallpaperMode: current.wallpaperMode,
            cursor: current.cursor,
            bar: current.bar,
            hypr: current.hypr
        }));
    }

    function reloadThemes() {
        const store = readThemeStore();
        const previews = {};
        themeNames = Object.keys(store).sort();

        for (let i = 0; i < themeNames.length; i++) {
            const name = themeNames[i];
            const snapshot = store[name] || {};
            const bar = snapshot.bar || {};
            const colors = snapshot.themeColors || {};
            const dark = colors.dark || {};
            const hypr = snapshot.hypr || {};

            previews[name] = {
                accent: bar.accent || "#7cc7f5",
                surface: bar.surface || dark.surface || "#11141b",
                pill: bar.pill || dark.pill || "#121722",
                text: bar.text || "#cdd6e6",
                border1: hypr.border1 || "#0292e3"
            };
        }

        themePreviews = previews;
        if (themeNames.indexOf(selectedTheme) < 0)
            selectedTheme = themeNames.length > 0 ? themeNames[0] : "";
    }

    function saveTheme(value) {
        const name = sanitizeThemeName(value);
        if (name.length === 0) {
            status = "Enter a theme name";
            statusColor = Theme.yellow;
            statusTimer.restart();
            return;
        }

        const store = readThemeStore();
        const existed = Object.prototype.hasOwnProperty.call(store, name);
        store[name] = captureThemeSnapshot();
        persistThemeStore(store);
        reloadThemes();
        selectedTheme = name;
        newThemeName = name;
        status = (existed ? "Updated theme: " : "Saved theme: ") + name;
        statusColor = Theme.green;
        statusTimer.restart();
    }

    function loadTheme(value) {
        const name = sanitizeThemeName(value);
        const store = readThemeStore();
        const snapshot = store[name];

        if (!snapshot || typeof snapshot !== "object") {
            status = "Saved theme not found";
            statusColor = Theme.yellow;
            statusTimer.restart();
            return;
        }

        const merged = Object.assign({}, buildSettings(),
            JSON.parse(JSON.stringify(snapshot)));
        applySettings(merged);
        updateAutostartTheme(themeMode);
        applyGtkTheme(themeMode);
        applyCursor();
        saveSettings();
        status = "Loading theme: " + name;
        statusColor = Theme.subtext;
        statusTimer.restart();
        applyAll();
    }

    function deleteTheme(value) {
        const name = sanitizeThemeName(value);
        const store = readThemeStore();
        if (!Object.prototype.hasOwnProperty.call(store, name)) {
            status = "Saved theme not found";
            statusColor = Theme.yellow;
            statusTimer.restart();
            return;
        }

        delete store[name];
        persistThemeStore(store);
        reloadThemes();
        status = "Deleted theme: " + name;
        statusColor = Theme.green;
        statusTimer.restart();
    }

    function setBarPillPosition(which, value) {
        const target = barPillSnapSlot(value);
        const previous = barPillFraction(which);

        if (target !== previous) {
            // Any pill may occupy any slot. If the target is taken, the
            // current occupant moves to this pill's old slot.
            const names = ["left", "center", "right"];
            for (let i = 0; i < names.length; i++) {
                const other = names[i];
                if (other !== which && barPillFraction(other) === target) {
                    assignBarPillFraction(other, previous);
                    break;
                }
            }
            assignBarPillFraction(which, target);
            queueSave();
        }
    }

    // ---------------------------------------------------------------------
    // Loading
    // ---------------------------------------------------------------------
    function reloadFile(file) {
        file.reload();
        // reload() can be asynchronous. Block until it finishes so the text()
        // calls below always see the file as it exists on disk right now.
        file.waitForJob();
    }

    function loadAll() {
        // FileView caches text between reads; refresh from disk before parsing
        // so externally edited files (or a previous Apply) are never stale.
        reloadFile(settingsFile);
        reloadThemes();
        reloadFile(autostartFile);
        reloadFile(envFile);
        reloadFile(inputFile);
        reloadFile(programsFile);
        reloadFile(monitorsFile);
        reloadFile(keybindingsFile);
        reloadFile(rulesFile);
        reloadFile(alacrittyFile);

        let parsed = null;
        let rawSettings = "";
        try {
            rawSettings = settingsFile.text();
            if (rawSettings && rawSettings.trim().length > 0)
                parsed = JSON.parse(rawSettings);
        } catch (e) {
            console.log("settings: unable to read settings.json:", e);
        }
        applySettings(parsed || defaults());
        settingsLoaded = true;
        Theme.reload(rawSettings);
        if (parsed && parsed.bar && Number(parsed.bar.calendarWidth) < 700)
            root.saveSettings();
        parseAutostart();
        autostart = themedAutostart(themeMode);
        parseEnv();

        inputText = inputFile.text() || "";
        programsText = programsFile.text() || "";
        monitorsText = monitorsFile.text() || "";
        keybindingsText = keybindingsFile.text() || "";
        rulesText = rulesFile.text() || "";
        alacrittyText = alacrittyFile.text() || "";
        parseInput();
        parsePrograms();
        detectMonitors(false);
        parseKeybindings();
        parseRules();

        scanWallpapers(false);
        scanCursors(false);
        root.refreshFonts(false);
        root.fontDragActive = false;
        status = statusIdle;
        statusColor = Theme.dim;
    }

    function scanWallpapers(force) {
        if (!force && root.wallpapersScanned)
            return;
        root.wallpapersScanned = true;
        if (!wallpaperScan.running)
            wallpaperScan.running = true;
    }

    function scanCursors(force) {
        if (!force && root.cursorsScanned)
            return;
        root.cursorsScanned = true;
        if (!cursorScan.running)
            cursorScan.running = true;
    }

    function escLua(s) {
        return String(s).replace(/\\/g, "\\\\").replace(/"/g, "\\\"");
    }

    function colorToLua(hex) {
        let v = String(hex).trim();
        if (v.startsWith("#"))
            v = v.substring(1);
        if (v.length !== 6)
            v = "ffffff";
        return "rgb(" + v.toLowerCase() + ")";
    }

    function normalizeAutostartCommand(command) {
        const value = String(command || "").trim();
        // Migrate older sessions from standalone Quickshell app daemons to the
        // single topbar process and the first-run welcome/lockscreen wrappers.
        const legacy = /^(?:env\s+(?:\S+=\S+\s+)*)?qs\s+-c\s+([a-z0-9_-]+)(?:\s+(?:-n|-d))*$/i.exec(value);
        if (legacy) {
            const config = legacy[1].toLowerCase();
            if (config === "topbar")
                return "~/.config/quickshell/shared/qs-run.sh -c topbar -d";
            if (config === "welcome")
                return "~/.config/quickshell/welcome/autostart.sh";
            if (config === "lockscreen")
                return "~/.config/quickshell/lockscreen/lock.sh";
            if (["osd", "launcher", "emoji", "background", "settings", "notifications"].indexOf(config) >= 0)
                return "";
        }
        return value;
    }

    function parseAutostart() {
        const t = autostartFile.text() || "";
        const list = [];
        const re = /hl\s*\.\s*exec_cmd\s*\(\s*"((?:[^"\\]|\\.)*)"\s*\)/g;
        let m;
        while ((m = re.exec(t)) !== null) {
            const raw = m[1].replace(/\\"/g, "\"").replace(/\\\\/g, "\\");
            const command = root.normalizeAutostartCommand(raw);
            if (command === "" || list.indexOf(command) >= 0)
                continue;
            list.push(command);
        }
        autostart = list;
        autostartLoaded = true;
    }

    function parseEnv() {
        const t = envFile.text() || "";
        const list = [];
        const re = /hl\s*\.\s*env\s*\(\s*"((?:[^"\\]|\\.)*)"\s*,\s*"((?:[^"\\]|\\.)*)"\s*\)/g;
        let m;
        while ((m = re.exec(t)) !== null) {
            const key = m[1].replace(/\\"/g, "\"").replace(/\\\\/g, "\\");
            if (root.isManagedEnvKey(key))
                continue;
            list.push({
                key: key,
                value: m[2].replace(/\\"/g, "\"").replace(/\\\\/g, "\\")
            });
        }
        envVars = list;
    }

    // ---------------------------------------------------------------------
    // Quote-aware Lua helpers. Values are patched in place so comments,
    // formatting and user-authored blocks in the config files are preserved.
    // ---------------------------------------------------------------------
    function escapeRe(s) {
        return String(s).replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
    }

    function luaCommentIndex(s) {
        let quote = "";
        for (let i = 0; i < s.length - 1; i++) {
            const c = s.charAt(i);
            if (quote !== "") {
                if (c === "\\") { i++; continue; }
                if (c === quote) quote = "";
                continue;
            }
            if (c === '"' || c === "'") { quote = c; continue; }
            if (c === "-" && s.charAt(i + 1) === "-") return i;
        }
        return -1;
    }

    function luaFieldRaw(text, name, occurrence) {
        const lines = String(text || "").split("\n");
        const re = new RegExp("^\\s*" + escapeRe(name) + "\\s*=\\s*(.*)$");
        let count = -1;
        for (let i = 0; i < lines.length; i++) {
            const m = re.exec(lines[i]);
            if (!m) continue;
            count++;
            if (count !== (occurrence || 0)) continue;
            let v = m[1];
            const ci = luaCommentIndex(v);
            if (ci >= 0) v = v.substring(0, ci);
            return v.trim().replace(/,\s*$/, "");
        }
        return "";
    }

    function patchLuaField(text, name, rawValue, occurrence) {
        const lines = String(text || "").split("\n");
        const re = new RegExp("^(\\s*" + escapeRe(name) + "\\s*=\\s*)(.*)$");
        let count = -1;
        for (let i = 0; i < lines.length; i++) {
            const m = re.exec(lines[i]);
            if (!m) continue;
            count++;
            if (count !== (occurrence || 0)) continue;
            const rest = m[2];
            let comment = "", gap = "", valuePart = rest;
            const ci = luaCommentIndex(rest);
            if (ci >= 0) {
                comment = rest.substring(ci);
                const before = rest.substring(0, ci);
                valuePart = before.replace(/\s+$/, "");
                gap = before.substring(valuePart.length);
            } else {
                valuePart = rest.replace(/\s+$/, "");
            }
            const comma = /,\s*$/.test(valuePart) ? "," : "";
            if (comma) valuePart = valuePart.replace(/,\s*$/, "");
            lines[i] = m[1] + rawValue + comma + gap + comment;
            break;
        }
        return lines.join("\n");
    }

    function unquoteLua(v, fallback) {
        const s = String(v == null ? "" : v).trim();
        if (s.length >= 2) {
            const a = s.charAt(0), b = s.charAt(s.length - 1);
            if ((a === '"' && b === '"') || (a === "'" && b === "'"))
                return s.substring(1, s.length - 1);
        }
        return s.length > 0 ? s : fallback;
    }

    function luaStr(v) {
        return "\"" + escLua(String(v == null ? "" : v)) + "\"";
    }

    function luaBool(v) {
        return v ? "true" : "false";
    }

    function luaNum(v, fallback) {
        const n = parseFloat(v);
        return isFinite(n) ? String(n) : String(fallback);
    }

    function programValue(v) {
        const s = String(v).trim();
        if (s.length === 0) return "\"\"";
        if (s.indexOf('"') >= 0 || s.indexOf("'") >= 0 || s.indexOf("..") >= 0)
            return s;
        return "\"" + escLua(s) + "\"";
    }

    // ---------------------------------------------------------------------
    // Human-readable display for raw Lua expressions
    // ---------------------------------------------------------------------
    function displayProgram(raw) {
        const s = String(raw == null ? "" : raw).trim();
        const h = s.match(/os\.getenv\("HOME"\)\s*\.\.\s*"(.*)"$/);
        if (h) return "~" + h[1];
        const q = s.match(/^"(.*)"$/);
        if (q) return q[1];
        return s;
    }

    function isFilesProgram(raw) {
        return root.displayProgram(raw) === root.filesProgramDisplay;
    }
    function setFilesProgram(field) {
        root[field] = root.filesProgramExpr;
    }
    function setProgram(field, value) {
        const raw = String(root[field] == null ? "" : root[field]);
        const homeExpr = /os\.getenv\("HOME"\)/.test(raw);
        const v = String(value == null ? "" : value).trim();
        if (homeExpr && v.indexOf("~/") === 0)
            root[field] = "os.getenv(\"HOME\") .. \"" + escLua(v.substring(1)) + "\"";
        else
            root[field] = programValue(v);
    }

    function friendlyKey(expr) {
        let s = String(expr == null ? "" : expr).trim();
        s = s.replace(/\bmainMod\b/g, "SUPER");
        s = s.replace(/\s*\.\.\s*/g, "");
        s = s.replace(/["']/g, "");
        s = s.replace(/\+\s*\+\s*key\b/g, "+ <key>");
        return s.replace(/\s+/g, " ").trim();
    }

    function friendlyAction(expr) {
        let s = String(expr == null ? "" : expr).trim();

        // Named program variables first.
        if (/^hl\.dsp\.exec_cmd\(menu\)$/.test(s)) return "Open launcher";
        if (/^hl\.dsp\.exec_cmd\(terminal\)$/.test(s)) return "Open terminal";
        if (/^hl\.dsp\.exec_cmd\(fileManager\)$/.test(s)) return "Open file manager";
        if (/^hl\.dsp\.exec_cmd\(browser\)$/.test(s)) return "Open browser";
        if (/^hl\.dsp\.exec_cmd\(os\.getenv\("HOME"\)\s*\.\.\s*"\/\.config\/quickshell\/calculator\/toggle\.sh"\)$/.test(s)) return "Open calculator";
        if (/^hl\.dsp\.exec_cmd\(os\.getenv\("HOME"\)\s*\.\.\s*"\/\.config\/quickshell\/processes\/toggle\.sh"\)$/.test(s)) return "Open processes";

        const exec = s.match(/^hl\.dsp\.exec_cmd\((.*)\)$/);
        if (exec) {
            const inner = exec[1].trim();
            const q = inner.match(/^"(.*)"$/);
            if (q) return "Run: " + q[1];
            const h = inner.match(/os\.getenv\("HOME"\)\s*\.\.\s*"(.*)"$/);
            if (h) return "Run: ~" + h[1];
            return "Run: " + inner;
        }

        const bare = s.replace(/^hl\.dsp\./, "");
        const pairs = [
            [/window\.close\(\)/, "Close window"],
            [/window\.float\(\{[^}]*toggle[^}]*\}\)/, "Toggle floating"],
            [/window\.pseudo\(\)/, "Toggle pseudo-tiling"],
            [/window\.drag\(\)/, "Drag floating window"],
            [/window\.resize\(\)/, "Resize floating window"],
            [/window\.move\(\{[^}]*workspace\s*=\s*"?([^" }]+)"?[^}]*\}\)/, "Move to workspace $1"],
            [/focus\(\{\s*direction\s*=\s*"([^"]+)"\s*\}\)/, "Focus $1"],
            [/focus\(\{\s*workspace\s*=\s*"([^"]+)"\s*\}\)/, "Workspace $1"],
            [/focus\(\{\s*workspace\s*=\s*([^ }]+)\s*\}\)/, "Workspace $1"],
            [/layout\("([^"]+)"\)/, "Layout: $1"],
            [/toggle_special\("([^"]+)"\)/, "Toggle scratchpad: $1"]
        ];
        for (let i = 0; i < pairs.length; i++) {
            if (pairs[i][0].test(bare))
                return bare.replace(pairs[i][0], pairs[i][1]);
        }
        return s;
    }

    // Group shortcuts into readable boxes on the Keybindings page. The order
    // matters: hardware keys are checked before the broader capture/window
    // rules so their specific commands win.
    function keybindCategory(bind) {
        const item = bind || {};
        const label = String(item.label || "").toLowerCase();
        const command = String(item.command || "").toLowerCase();
        const key = root.friendlyKey(item.bind || "").toLowerCase();

        if (/xf86/.test(key) || /wpctl|brightnessctl|playerctl/.test(command))
            return "MEDIA & HARDWARE";

        if (/recorder\/toggle|replay\.sh|hyprpicker|input\/layout\.sh|power\/inhibit\.sh|toggletheme|qs ipc -c topbar|call screenshot|takescreenshot|performance\/toggle|calculator\/toggle/.test(command)
            || /record|clip|color|keyboard layout|idle|theme|popup|calendar|power\/session|performance|calculator|screenshot|screen ?shot/.test(label))
            return "CAPTURE & UTILITIES";

        if (/hl\.dsp\.focus|hl\.dsp\.window\.move|hl\.dsp\.workspace|hl\.dsp\.window\.drag|hl\.dsp\.window\.resize/.test(command)
            || /focus|workspace|scratchpad|drag floating|resize floating/.test(label))
            return "NAVIGATION & WORKSPACES";

        if (/hl\.dsp\.exec_cmd\(terminal\)|hl\.dsp\.exec_cmd\(filemanager\)|hl\.dsp\.exec_cmd\(browser\)|hl\.dsp\.exec_cmd\(menu\)|hl\.dsp\.window\.close|hl\.dsp\.window\.float|hl\.dsp\.window\.pseudo|togglefullscreen|lockscreen\/lock|settings\/toggle|emoji\/toggle|processes\/toggle|hl\.dsp\.layout/.test(command)
            || /terminal|file manager|browser|launcher|close window|floating|fullscreen|pseudo|split direction|lock screen|desktop settings|emoji picker/.test(label))
            return "APPLICATIONS & WINDOWS";

        return "CUSTOM";
    }

    // UTF-8 safe base64 (Qt.btoa assumes Latin-1, which breaks on unicode paths).
    function b64Utf8(str) {
        const s = String(str == null ? "" : str);
        let out = "", i = 0;
        while (i < s.length) {
            const c = s.charCodeAt(i++);
            if (c < 0x80) {
                out += String.fromCharCode(c);
            } else if (c < 0x800) {
                out += String.fromCharCode(0xC0 | (c >> 6));
                out += String.fromCharCode(0x80 | (c & 0x3F));
            } else if (c >= 0xD800 && c <= 0xDBFF && i < s.length) {
                const c2 = s.charCodeAt(i++);
                const cp = 0x10000 + ((c - 0xD800) << 10) + (c2 - 0xDC00);
                out += String.fromCharCode(0xF0 | (cp >> 18));
                out += String.fromCharCode(0x80 | ((cp >> 12) & 0x3F));
                out += String.fromCharCode(0x80 | ((cp >> 6) & 0x3F));
                out += String.fromCharCode(0x80 | (cp & 0x3F));
            } else {
                out += String.fromCharCode(0xE0 | (c >> 12));
                out += String.fromCharCode(0x80 | ((c >> 6) & 0x3F));
                out += String.fromCharCode(0x80 | (c & 0x3F));
            }
        }
        return Qt.btoa(out);
    }

    // Downscale the current wallpaper to one pixel and print its RGB bytes.
    // The path is base64-encoded so spaces and quotes cannot break the shell.
    readonly property string wallpaperColorScript: [
        "path=$(printf %s \"$1\" | base64 -d)",
        "[ -f \"$path\" ] || exit 1",
        "if command -v ffmpeg >/dev/null 2>&1; then",
        "  ffmpeg -v error -i \"$path\" -vf 'scale=1:1:flags=area' -frames:v 1 -f rawvideo -pix_fmt rgb24 pipe:1 | od -An -v -tu1",
        "elif command -v python3 >/dev/null 2>&1; then",
        "  python3 -c 'import sys; from PIL import Image; im = Image.open(sys.argv[1]).convert(\"RGB\").resize((1, 1)); p = im.getpixel((0, 0)); print(p[0], p[1], p[2])' \"$path\"",
        "else",
        "  exit 1",
        "fi"
    ].join("\n")

    function parseInput() {
        const t = inputText;
        inKbLayout = unquoteLua(luaFieldRaw(t, "kb_layout"), "us");
        inKbVariant = unquoteLua(luaFieldRaw(t, "kb_variant"), "");
        inKbModel = unquoteLua(luaFieldRaw(t, "kb_model"), "");
        inKbOptions = unquoteLua(luaFieldRaw(t, "kb_options"), "");
        inKbRules = unquoteLua(luaFieldRaw(t, "kb_rules"), "");
        inFollowMouse = parseFloat(luaFieldRaw(t, "follow_mouse")) || 0;
        inSensitivity = parseFloat(luaFieldRaw(t, "sensitivity", 0)) || 0;
        inAccelProfile = unquoteLua(luaFieldRaw(t, "accel_profile"), "flat");
        inForceNoAccel = luaFieldRaw(t, "force_no_accel") === "true";
        inNaturalScroll = luaFieldRaw(t, "natural_scroll") === "true";
        gestureFingers = parseInt(luaFieldRaw(t, "fingers"), 10) || 3;
        gestureDirection = unquoteLua(luaFieldRaw(t, "direction"), "horizontal");
        gestureAction = unquoteLua(luaFieldRaw(t, "action"), "workspace");
        deviceName = unquoteLua(luaFieldRaw(t, "name"), "");
        deviceSensitivity = parseFloat(luaFieldRaw(t, "sensitivity", 1)) || 0;
    }

    function parsePrograms() {
        const t = programsText;
        progTerminal = luaFieldRaw(t, "M.terminal") || "\"alacritty\"";
        progFileManager = luaFieldRaw(t, "M.fileManager") || root.filesProgramExpr;
        progMenu = luaFieldRaw(t, "M.menu") || "os.getenv(\"HOME\") .. \"/.config/quickshell/launcher/toggle.sh\"";
        progBrowser = luaFieldRaw(t, "M.browser") || "\"firefox\"";
        progTextEditor = luaFieldRaw(t, "M.textEditor") || root.filesProgramExpr;
        progImageViewer = luaFieldRaw(t, "M.imageViewer") || root.filesProgramExpr;
        progPdfViewer = luaFieldRaw(t, "M.pdfViewer") || root.filesProgramExpr;
    }

    // Autodetect outputs and their supported modes from Hyprland itself.
    function detectMonitors(force) {
        if (!force && root.monitorsScanned)
            return;
        root.monitorsScanned = true;
        if (!monitorScan.running)
            monitorScan.running = true;
    }

    function onMonitorData(text: string): void {
        try {
            const arr = JSON.parse(text);
            if (!arr || arr.length === 0) return;
            monitorModel.clear();
            for (let i = 0; i < arr.length; i++) {
                const m = arr[i];
                const refresh = Math.round(Number(m.refreshRate) * 100) / 100;
                // One role object avoids role names like "x"/"width"
                // colliding with the Rectangle's own geometry properties.
                monitorModel.append({
                    mon: {
                        id: m.id,
                        name: m.name || ("output" + i),
                        description: m.description || m.model || m.name || "",
                        width: Number(m.width) || 0,
                        height: Number(m.height) || 0,
                        refresh: refresh,
                        mode: String(m.width) + "x" + String(m.height) + "@" + refresh.toFixed(2) + "Hz",
                        x: Number(m.x) || 0,
                        y: Number(m.y) || 0,
                        scale: Number(m.scale) || 1,
                        transform: Number(m.transform) || 0,
                        disabled: !!m.disabled,
                        modes: (m.availableModes || []).slice()
                    }
                });
            }
            if (selectedMonitor < 0 || selectedMonitor >= monitorModel.count)
                selectedMonitor = 0;
            monitorRevision++;
        } catch (e) {
            console.log("settings: unable to parse monitor data:", e);
        }
    }

    function updateMonitor(index: int, field: string, value: var): void {
        if (index < 0 || index >= monitorModel.count) return;
        const m = Object.assign({}, monitorModel.get(index).mon);
        const oldTransform = Number(m.transform) || 0;
        m[field] = value;
        monitorModel.setProperty(index, "mon", m);
        if (field === "transform" && (Number(m.transform) || 0) !== oldTransform) {
            const resolved = resolveMonitorPos(index, m.x, m.y);
            if (resolved.x !== m.x || resolved.y !== m.y) {
                const moved = Object.assign({}, monitorModel.get(index).mon);
                moved.x = resolved.x;
                moved.y = resolved.y;
                monitorModel.setProperty(index, "mon", moved);
            }
        }
        monitorRevision++;
    }

    function setMonitorMode(index: int, mode: string): void {
        if (index < 0 || index >= monitorModel.count) return;
        const parts = String(mode).split("@");
        const wh = parts[0].split("x");
        const m = Object.assign({}, monitorModel.get(index).mon);
        m.mode = mode;
        m.width = parseInt(wh[0], 10) || m.width;
        m.height = parseInt(wh[1], 10) || m.height;
        m.refresh = parseFloat(parts[1]) || m.refresh;
        monitorModel.setProperty(index, "mon", m);
        monitorRevision++;
    }

    // Hyprland keeps the native mode size in width/height even for rotated
    // outputs. Arrangement and hit-testing need the on-screen size instead.
    function monitorRotated(m): bool {
        const t = Number(m && m.transform) || 0;
        return t === 1 || t === 3;
    }

    function monitorWidth(m): real {
        if (!m) return 0;
        return monitorRotated(m) ? (Number(m.height) || 0) : (Number(m.width) || 0);
    }

    function monitorHeight(m): real {
        if (!m) return 0;
        return monitorRotated(m) ? (Number(m.width) || 0) : (Number(m.height) || 0);
    }

    // Keep outputs from overlapping. Each pass nudges the dragged monitor
    // out along the shallowest axis, snapping outward to the 10px grid so a
    // resolved position cannot reintroduce the overlap.
    function resolveMonitorPos(index: int, x: real, y: real): var {
        const self = monitorModel.get(index).mon;
        const selfW = monitorWidth(self);
        const selfH = monitorHeight(self);
        let px = Math.round(x / 10) * 10;
        let py = Math.round(y / 10) * 10;
        for (let pass = 0; pass < 8; pass++) {
            let moved = false;
            for (let i = 0; i < monitorModel.count; i++) {
                if (i === index) continue;
                const o = monitorModel.get(i).mon;
                const ow = monitorWidth(o);
                const oh = monitorHeight(o);
                const ox = Math.min(px + selfW, o.x + ow) - Math.max(px, o.x);
                const oy = Math.min(py + selfH, o.y + oh) - Math.max(py, o.y);
                if (ox <= 0 || oy <= 0) continue;
                if (ox < oy) {
                    if (px + selfW / 2 <= o.x + ow / 2)
                        px = Math.floor((o.x - selfW) / 10) * 10;
                    else
                        px = Math.ceil((o.x + ow) / 10) * 10;
                } else {
                    if (py + selfH / 2 <= o.y + oh / 2)
                        py = Math.floor((o.y - selfH) / 10) * 10;
                    else
                        py = Math.ceil((o.y + oh) / 10) * 10;
                }
                moved = true;
            }
            if (!moved) break;
        }
        return { x: px, y: py };
    }

    function setMonitorPos(index: int, x: real, y: real): void {
        if (index < 0 || index >= monitorModel.count) return;
        const resolved = resolveMonitorPos(index, x, y);
        const nx = resolved.x, ny = resolved.y;
        const m = Object.assign({}, monitorModel.get(index).mon);
        if (m.x === nx && m.y === ny) return;
        m.x = nx;
        m.y = ny;
        monitorModel.setProperty(index, "mon", m);
        monitorRevision++;
    }

    function monitorModeOptions(index: int): var {
        if (index < 0 || index >= monitorModel.count) return [];
        const seen = {};
        const out = [];
        const modes = monitorModel.get(index).mon.modes || [];
        for (let i = 0; i < modes.length; i++) {
            const res = String(modes[i]).split("@")[0];
            if (seen[res]) continue;
            seen[res] = true;
            out.push(res);
        }
        return out;
    }

    function monitorRefreshOptions(index: int, resolution: string): var {
        if (index < 0 || index >= monitorModel.count) return [];
        const out = [];
        const modes = monitorModel.get(index).mon.modes || [];
        for (let i = 0; i < modes.length; i++) {
            const parts = String(modes[i]).split("@");
            if (parts[0] !== resolution) continue;
            const hz = parseFloat(parts[1]);
            if (isFinite(hz)) out.push((Math.round(hz * 100) / 100) + " Hz");
        }
        out.sort((a, b) => parseFloat(b) - parseFloat(a));
        return out;
    }

    // Keeps each argument's surrounding whitespace so column alignment in
    // keybindings.lua survives an Apply round-trip unchanged.
    function splitLuaArgsRaw(s) {
        const out = [];
        let depth = 0, start = 0, quote = "";
        for (let i = 0; i < s.length; i++) {
            const c = s.charAt(i);
            if (quote !== "") {
                if (c === "\\") { i++; continue; }
                if (c === quote) quote = "";
                continue;
            }
            if (c === '"' || c === "'") { quote = c; continue; }
            if (c === "(" || c === "[" || c === "{") depth++;
            else if (c === ")" || c === "]" || c === "}") depth--;
            else if (c === "," && depth === 0) {
                out.push(s.substring(start, i));
                start = i + 1;
            }
        }
        out.push(s.substring(start));
        return out;
    }

    function luaArgPiece(piece) {
        const lead = (piece.match(/^\s*/) || [""])[0];
        const trail = (piece.match(/\s*$/) || [""])[0];
        return {
            lead: lead,
            text: piece.substring(lead.length, piece.length - trail.length),
            trail: trail
        };
    }

    function renderLuaArgs(pieces) {
        const out = [];
        for (let i = 0; i < pieces.length; i++)
            out.push(pieces[i].lead + pieces[i].text + pieces[i].trail);
        return out.join(",");
    }

    // Hyprland's label is the `description` field of the bind options table.
    function luaStringField(text: string, names: var): string {
        const source = String(text || "");
        for (let i = 0; i < names.length; i++) {
            const re = new RegExp("\\b" + names[i] + "\\s*=\\s*\"((?:[^\"\\\\]|\\\\.)*)\"");
            const m = re.exec(source);
            if (m)
                return m[1].replace(/\\"/g, "\"").replace(/\\\\/g, "\\");
        }
        return "";
    }

    function labelFromComment(comment: string): string {
        const c = String(comment || "").replace(/^\s*--\s*/, "").trim();
        if (c.length === 0) return "";
        const m = /(?:^|\|\s*)label\s*:\s*(.*)$/i.exec(c);
        return m ? m[1].trim() : c;
    }

    function bindOptionsOf(b): string {
        if (!b || !b.pieces || b.pieces.length < 3) return "";
        return b.pieces[2].text;
    }

    function bindCanInjectLabel(b): bool {
        const label = String(b && b.label || "").trim();
        if (label.length === 0) return false;
        const opts = bindOptionsOf(b).trim();
        if (opts.length === 0) return true;
        const resolved = bindOptionVars[opts] || opts;
        return resolved.charAt(0) === "{" && resolved.charAt(resolved.length - 1) === "}";
    }

    function luaBindOptions(b): string {
        const label = String(b && b.label || "").trim();
        if (label.length === 0) return bindOptionsOf(b);

        const desc = "description = " + luaStr(label);
        let opts = bindOptionsOf(b).trim();
        if (opts.length === 0) return "{ " + desc + " }";

        const resolved = bindOptionVars[opts] || opts;
        if (resolved.charAt(0) === "{" && resolved.charAt(resolved.length - 1) === "}") {
            let inner = resolved.substring(1, resolved.length - 1).trim();
            inner = inner.replace(/,?\s*(?:description|desc)\s*=\s*(?:"(?:[^"\\]|\\.)*"|'[^']*')/g, "");
            inner = inner.replace(/^\s*,\s*/, "").replace(/\s*,\s*$/, "").trim();
            return inner.length > 0 ? "{ " + inner + ", " + desc + " }" : "{ " + desc + " }";
        }
        return bindOptionsOf(b);
    }

    function luaBindComment(b): string {
        const comment = String(b && b.comment || "");
        const label = String(b && b.label || "").trim();
        if (label.length === 0 || bindCanInjectLabel(b))
            return comment;
        const marker = "label: " + label;
        if (comment.toLowerCase().indexOf(marker.toLowerCase()) >= 0)
            return comment;
        return comment.length > 0 ? comment + " | " + marker : " -- " + marker;
    }

    // Options without the label, for the compact summary chip.
    function bindFlags(b): string {
        const opts = bindOptionsOf(b).trim();
        if (opts.length === 0) return "";
        const resolved = bindOptionVars[opts] || opts;
        if (resolved.charAt(0) === "{" && resolved.charAt(resolved.length - 1) === "}") {
            let inner = resolved.substring(1, resolved.length - 1).trim();
            inner = inner.replace(/,?\s*(?:description|desc)\s*=\s*(?:"(?:[^"\\]|\\.)*"|'[^']*')/g, "");
            inner = inner.replace(/^\s*,\s*/, "").replace(/\s*,\s*$/, "").trim();
            return inner.length > 0 ? "{ " + inner + " }" : "";
        }
        return opts;
    }

    function parseKeybindings() {
        const lines = keybindingsText.split("\n");

        // Remember local option tables so `{ locked = true }` aliases can be
        // expanded when a label is added without losing their flags.
        const vars = {};
        const varRe = /^\s*local\s+([A-Za-z_]\w*)\s*=\s*(\{.*\})\s*$/;
        for (let i = 0; i < lines.length; i++) {
            const vm = varRe.exec(lines[i]);
            if (vm) vars[vm[1]] = vm[2];
        }
        bindOptionVars = vars;

        const list = [];
        const re = /^(\s*(?:local\s+\w+\s*=\s*)?)hl\.bind\((.*)\)(\s*--.*)?$/;
        for (let i = 0; i < lines.length; i++) {
            const m = re.exec(lines[i]);
            if (!m) continue;
            const pieces = splitLuaArgsRaw(m[2]).map(function (p) { return luaArgPiece(p); });
            if (pieces.length < 2) continue;
            const options = [];
            for (let j = 2; j < pieces.length; j++) options.push(pieces[j].text);
            const opts = pieces.length > 2 ? pieces[2].text : "";
            let label = luaStringField(opts, ["description", "desc"]);
            if (label.length === 0 && bindOptionVars[opts])
                label = luaStringField(bindOptionVars[opts], ["description", "desc"]);
            if (label.length === 0)
                label = labelFromComment(m[3] || "");
            if (label.length === 0)
                label = friendlyAction(pieces[1].text);
            list.push({
                line: i,
                prefix: m[1],
                pieces: pieces,
                bind: pieces[0].text,
                command: pieces[1].text,
                label: label,
                options: options.join(", "),
                comment: m[3] || "",
                removed: false
            });
        }
        keybinds = list;
    }

    function parseRules() {
        const blocks = rulesText.split("hl.window_rule(");
        const list = [];
        for (let i = 1; i < blocks.length; i++) {
            const b = blocks[i];
            const nameMatch = b.match(/name\s*=\s*"([^"]+)"/);
            const name = nameMatch ? nameMatch[1] : "rule " + i;
            let match = "";
            const mi = b.indexOf("match");
            if (mi >= 0) {
                const tail = b.substring(mi);
                const brace = tail.indexOf("{");
                if (brace >= 0) {
                    let depth = 0, end = -1;
                    for (let j = brace; j < tail.length; j++) {
                        const c = tail.charAt(j);
                        if (c === "{") depth++;
                        else if (c === "}") {
                            depth--;
                            if (depth === 0) { end = j + 1; break; }
                        }
                    }
                    if (end > 0)
                        match = tail.substring(brace, end).replace(/\s+/g, " ").trim();
                }
            }
            list.push({ name: name, match: match });
        }
        rules = list;
    }

    // ---------------------------------------------------------------------
    // Autostart / environment list editing
    // ---------------------------------------------------------------------
    function setAutostart(index, value) {
        // Mutate in place: reassigning the array would rebuild the Repeater
        // and steal focus while the user is still typing.
        if (index < 0 || index >= autostart.length)
            return;
        autostart[index] = value;
    }

    function addAutostart(value) {
        const command = String(value).trim();
        if (command.length === 0)
            return;
        autostart = autostart.concat([command]);
    }

    function removeAutostart(index) {
        const copy = autostart.slice();
        copy.splice(index, 1);
        autostart = copy;
    }

    function setEnv(index, field, value) {
        if (index < 0 || index >= envVars.length)
            return;
        envVars[index][field] = value;
    }

    function addEnv(key, value) {
        const k = String(key).trim();
        if (k.length === 0)
            return;
        envVars = envVars.concat([{ key: k, value: String(value) }]);
    }

    function removeEnv(index) {
        const copy = envVars.slice();
        copy.splice(index, 1);
        envVars = copy;
    }

    function setKeybind(index, field, value) {
        if (index < 0 || index >= keybinds.length) return;
        // In-place mutation keeps the text field focused while typing.
        keybinds[index][field] = value;
    }

    function removeKeybind(index) {
        if (index < 0 || index >= keybinds.length) return;
        const copy = keybinds.slice();
        const b = {};
        for (const k in copy[index]) b[k] = copy[index][k];
        b.removed = true;
        copy[index] = b;
        keybinds = copy;
    }

    function addKeybind(bind, command, label) {
        const b = String(bind).trim();
        const c = String(command).trim();
        if (b.length === 0 || c.length === 0) return;
        keybinds = keybinds.concat([{
            line: -1, prefix: "", pieces: [],
            bind: b, command: c, label: String(label || "").trim(),
            options: "", comment: "", removed: false
        }]);
    }

    // ---------------------------------------------------------------------
    // Generated Lua files
    // ---------------------------------------------------------------------
    function generateAutostart() {
        // hypridle is managed by the idle setting, not by the raw list: filter
        // any older copy out so toggling never leaves duplicate launches.
        const commands = autostart.filter(c => String(c).indexOf("hypridle") < 0);
        if (idleEnabled)
            commands.push("command -v hypridle >/dev/null 2>&1 && hypridle -c \"$HOME/.config/hypr/hypridle.conf\"");
        const lines = commands.map(c => "    hl.exec_cmd(\"" + escLua(c) + "\")").join("\n");
        return "--------------------------------------------------------------------------------\n"
            + "-- AUTOSTART & SYSTEM INITIALIZATION\n"
            + "-- Managed by Quickshell Settings - regenerated when you press Apply.\n"
            + "--------------------------------------------------------------------------------\n\n"
            + "hl.on(\"hyprland.start\", function ()\n"
            + lines + "\n"
            + "end)\n";
    }

    // Idle behaviour lives in ~/.config/hypr/hypridle.conf. DPMS and suspend
    // keep their existing 330s/900s schedule as a safe follow-up to locking.
    function generateHypridle() {
        const head = "general {\n"
            + "    lock_cmd = ~/.config/quickshell/lockscreen/lock.sh   # Quickshell lockscreen with crash watchdog\n"
            + "    before_sleep_cmd = loginctl lock-session    # lock before suspend\n"
            + "    after_sleep_cmd = hyprctl dispatch dpms on  # avoid having to press a key twice to turn on display\n"
            + "}\n\n";
        if (!idleEnabled)
            return head + "# Idle actions are disabled in Settings > Monitors.\n";

        let out = head;
        if (idleDimEnabled) {
            out += "# Dim screen after " + idleDimTimeout + "s\n"
                + "listener {\n"
                + "    timeout = " + idleDimTimeout + "\n"
                + "    on-timeout = brightnessctl -s set " + idleDimLevel + "\n"
                + "    on-resume = brightnessctl -r\n"
                + "}\n\n";
        }
        if (idleLockEnabled) {
            out += "# Lock screen after " + idleLockTimeout + "s\n"
                + "listener {\n"
                + "    timeout = " + idleLockTimeout + "\n"
                + "    on-timeout = loginctl lock-session\n"
                + "}\n\n";
        }
        out += "# Turn off screen after 5.5 minutes (330s)\n"
            + "listener {\n"
            + "    timeout = 330\n"
            + "    on-timeout = hyprctl dispatch dpms off\n"
            + "    on-resume = hyprctl dispatch dpms on\n"
            + "}\n\n"
            + "# Suspend laptop after 15 minutes (900s)\n"
            + "listener {\n"
            + "    timeout = 900\n"
            + "    on-timeout = systemctl suspend\n"
            + "}\n";
        return out;
    }

    function generateEnv() {
        const managed = [
            { key: "QSG_RENDER_LOOP", value: "threaded" },
            { key: "XCURSOR_THEME", value: cursorTheme },
            { key: "HYPRCURSOR_THEME", value: cursorTheme },
            { key: "XCURSOR_SIZE", value: String(cursorSize) },
            { key: "HYPRCURSOR_SIZE", value: String(cursorSize) }
        ];
        const lines = envVars
            .filter(e => !root.isManagedEnvKey(e.key))
            .concat(managed)
            .map(e => "hl.env(\"" + escLua(e.key) + "\", \"" + escLua(e.value) + "\")")
            .join("\n");
        return "--------------------------------------------------------------------------------\n"
            + "-- ENVIRONMENT VARIABLES\n"
            + "-- Managed by Quickshell Settings - regenerated when you press Apply.\n"
            + "--------------------------------------------------------------------------------\n\n"
            + lines + "\n";
    }


    // The wrap is a fixed 7px display border; Outer gaps only set the space
    // between that border and the window area. The bar edge uses the gap
    // directly, while the frame edges add the fixed frame thickness. With a
    // single-display filter the gaps stay uniform because the other screens
    // have no bar or frame to align with.
    function managedGapsOut() {
        if (barLayout !== "unifiedWrap"
                || (barDisplay !== "all" && barDisplay !== ""))
            return String(hyprGapsOut);

        const wrapThickness = 7;
        const sides = {
            top: wrapThickness + hyprGapsOut,
            right: wrapThickness + hyprGapsOut,
            bottom: wrapThickness + hyprGapsOut,
            left: wrapThickness + hyprGapsOut
        };
        if (sides[barEdge] !== undefined)
            sides[barEdge] = hyprGapsOut;
        return "{ top = " + sides.top + ", right = " + sides.right
            + ", bottom = " + sides.bottom + ", left = " + sides.left + " }";
    }

    function generateManaged() {
        const active = hyprGradient
            ? "{ colors = { \"" + colorToLua(hyprBorder1) + "\", \"" + colorToLua(hyprBorder2) + "\" }, angle = " + hyprAngle + " }"
            : "\"" + colorToLua(hyprBorder1) + "\"";

        return "--------------------------------------------------------------------------------\n"
            + "-- LOOK & FEEL OVERRIDES\n"
            + "-- Managed by Quickshell Settings - regenerated when you press Apply.\n"
            + "-- This file is loaded last, so it wins over look_and_feel.lua.\n"
            + "--------------------------------------------------------------------------------\n\n"
            + "hl.config({\n"
            + "    general = {\n"
            + "        gaps_in = " + hyprGapsIn + ",\n"
            + "        gaps_out = " + managedGapsOut() + ",\n"
            + "        border_size = " + hyprBorderSize + ",\n"
            + "        col = {\n"
            + "            active_border = " + active + ",\n"
            + "            inactive_border = \"" + colorToLua(hyprInactive) + "\",\n"
            + "        },\n"
            + "    },\n"
            + "    decoration = {\n"
            + "        rounding = " + hyprRounding + ",\n"
            + "        blur = {\n"
            + "            enabled = " + luaBool(hyprBlur) + ",\n"
            + "            size = " + hyprBlurSize + ",\n"
            + "        },\n"
            + "    },\n"
            + "})\n";
    }

    // The whole animation tree is generated here from the selected motion
    // preset and per-target style choices. Hyprland's speed value is a duration
    // in deciseconds, so the UI speed slider (higher = faster) scales every
    // leaf with base * 10 / animSpeed.
    function generateAnimations() {
        const presetId = root.animPresetDefs[root.animEffectivePreset]
            ? root.animEffectivePreset : "classic";
        const preset = root.animPresetDefs[presetId];
        const speed = Math.max(1, Math.min(20, animSpeed));
        const durationScale = 10 / speed;
        const spd = base => {
            const v = Math.max(0.1, Math.round(base * durationScale * 100) / 100);
            return String(v);
        };
        const leaves = [];
        function addLeaf(spec) {
            const kind = spec.kind === "spring" ? "spring" : "bezier";
            let line = "hl.animation({ leaf = \"" + spec.leaf
                + "\", enabled = true, speed = " + spd(spec.speed)
                + ", " + kind + " = \"" + spec.curve + "\"";
            if (spec.style && spec.style.length > 0)
                line += ", style = \"" + escLua(spec.style) + "\"";
            line += " })";
            leaves.push(line);
        }
        function addBaseLeaf(leaf) {
            const base = preset[leaf] || preset.windows;
            addLeaf({
                leaf: leaf,
                speed: base.speed,
                kind: base.kind,
                curve: base.curve,
                style: ""
            });
        }

        addBaseLeaf("global");
        addBaseLeaf("border");
        const openLeaf = root.animLeafFor("windowsIn", "open", animWindowOpen);
        const closeLeaf = root.animLeafFor("windowsOut", "close", animWindowClose);
        const customOpen = root.customAnimStyles.indexOf(animWindowOpen) >= 0;
        addLeaf({
            leaf: "windows",
            speed: preset.windows.speed,
            kind: customOpen ? openLeaf.kind : preset.windows.kind,
            curve: customOpen ? openLeaf.curve : preset.windows.curve,
            style: ""
        });
        addLeaf(openLeaf);
        addLeaf(closeLeaf);
        addBaseLeaf("windowsMove");
        addBaseLeaf("fadeIn");
        addBaseLeaf("fadeOut");
        addBaseLeaf("fade");
        const layerIn = root.animLeafFor("layersIn", "layer", animLayer);
        const layerOut = root.animLeafFor("layersOut", "layer", animLayer);
        const customLayer = root.customAnimStyles.indexOf(animLayer) >= 0;
        addLeaf({
            leaf: "layers",
            speed: preset.layers.speed,
            kind: customLayer ? layerIn.kind : preset.layers.kind,
            curve: customLayer ? layerIn.curve : preset.layers.curve,
            style: ""
        });
        addLeaf(layerIn);
        addLeaf(layerOut);
        addBaseLeaf("fadeLayersIn");
        addBaseLeaf("fadeLayersOut");
        const workspaceLeaves = [
            "workspaces", "workspacesIn", "workspacesOut",
            "specialWorkspace", "specialWorkspaceIn", "specialWorkspaceOut"
        ];
        for (let i = 0; i < workspaceLeaves.length; i++)
            addLeaf(root.animLeafFor(workspaceLeaves[i], "workspace", animWorkspace));
        addBaseLeaf("zoomFactor");

        let out = "--------------------------------------------------------------------------------\n"
            + "-- ANIMATIONS\n"
            + "-- Managed by Quickshell Settings - regenerated when you press Apply.\n"
            + "-- Styles and speed: Settings -> Effects -> Animations.\n"
            + "-- Preset: " + root.animPresetLabels[presetId]
            + (root.animPreset === "auto"
                ? " (auto, UI style: " + root.uiStyle + ")" : "") + "\n"
            + "-- Speed: " + speed + " (higher = faster; durations scale by 10 / speed)\n"
            + "--------------------------------------------------------------------------------\n\n"
            + "-- Curves used by the animation leaves below\n";

        for (let c = 0; c < root.animCurveDefs.length; c++) {
            const curve = root.animCurveDefs[c];
            if (curve.kind === "spring") {
                out += "hl.curve(\"" + curve.name
                    + "\", { type = \"spring\", mass = " + curve.mass
                    + ", stiffness = " + curve.stiffness
                    + ", damping = " + curve.damping + " })\n";
            } else {
                const p = curve.points;
                out += "hl.curve(\"" + curve.name
                    + "\", { type = \"bezier\", points = { {"
                    + p[0][0] + ", " + p[0][1] + "}, {"
                    + p[1][0] + ", " + p[1][1] + "} } })\n";
            }
        }
        out += "\n";
        for (let l = 0; l < leaves.length; l++)
            out += leaves[l] + "\n";
        return out;
    }

    // Alacritty has no blur of its own: transparency lets Hyprland's blur
    // show through. Strength 0 keeps the terminal opaque; 100 is the most
    // transparent (and therefore the most visibly blurred) setting.
    function alacrittyOpacity() {
        const strength = Math.max(0, Math.min(100, alacrittyBlurStrength));
        return alacrittyBlur ? (1 - strength / 200) : 1;
    }

    function generateAlacritty() {
        let text = String(alacrittyText || "");
        if (text.trim().length === 0)
            text = "[font]\n"
                + "normal = { family = \"JetBrainsMono Nerd Font\", style = \"Regular\" }\n"
                + "bold = { family = \"JetBrainsMono Nerd Font\", style = \"Bold\" }\n"
                + "italic = { family = \"JetBrainsMono Nerd Font\", style = \"Italic\" }\n"
                + "size = 11.0\n"
                + "[window]\n";

        const opacity = alacrittyOpacity().toFixed(2);
        const re = /^([ \t]*opacity[ \t]*=[ \t]*)([^\n]*)$/m;
        if (re.test(text)) {
            text = text.replace(re, "$1" + opacity);
        } else if (/^[ \t]*\[window\][ \t]*$/m.test(text)) {
            text = text.replace(/^([ \t]*\[window\][ \t]*)$/m, "$1\nopacity = " + opacity);
        } else {
            text = text.replace(/\s*$/, "\n\n[window]\nopacity = " + opacity + "\n");
        }
        return text;
    }

    // Machine-owned files are regenerated in full from the in-memory state.
    // No regex patching: one canonical definition per parameter, predictable
    // formatting, and no stale FileView text can corrupt an edit.
    function generateInput() {
        return "--------------------------------------------------------------------------------\n"
            + "-- INPUT DEVICES & GESTURES\n"
            + "-- Managed by Quickshell Settings - regenerated when you press Apply.\n"
            + "--------------------------------------------------------------------------------\n\n"
            + "hl.config({\n"
            + "    input = {\n"
            + "        kb_layout = " + luaStr(inKbLayout) + ",\n"
            + "        kb_variant = " + luaStr(inKbVariant) + ",\n"
            + "        kb_model = " + luaStr(inKbModel) + ",\n"
            + "        kb_options = " + luaStr(inKbOptions) + ",\n"
            + "        kb_rules = " + luaStr(inKbRules) + ",\n"
            + "        follow_mouse = " + luaNum(inFollowMouse, 1) + ",\n"
            + "        sensitivity = " + luaNum(inSensitivity, 0) + ",\n"
            + "        accel_profile = " + luaStr(inAccelProfile) + ",\n"
            + "        force_no_accel = " + luaBool(inForceNoAccel) + ",\n"
            + "        touchpad = {\n"
            + "            natural_scroll = " + luaBool(inNaturalScroll) + ",\n"
            + "        },\n"
            + "    },\n"
            // Required on Hyprland 0.57 with rotated outputs: hardware
            // cursors leave an unreachable strip along the rotated edge.
            + "    cursor = {\n"
            + "        no_hardware_cursors = true,\n"
            + "    },\n"
            + "})\n\n"
            + "hl.gesture({\n"
            + "    fingers = " + String(Math.round(gestureFingers)) + ",\n"
            + "    direction = " + luaStr(gestureDirection) + ",\n"
            + "    action = " + luaStr(gestureAction) + ",\n"
            + "})\n\n"
            + "hl.device({\n"
            + "    name = " + luaStr(deviceName) + ",\n"
            + "    sensitivity = " + luaNum(deviceSensitivity, 0) + ",\n"
            + "})\n";
    }

    function generatePrograms() {
        return "--------------------------------------------------------------------------------\n"
            + "-- DEFAULT APPLICATIONS\n"
            + "-- Managed by Quickshell Settings - regenerated when you press Apply.\n"
            + "--------------------------------------------------------------------------------\n\n"
            + "local M = {}\n\n"
            + "M.terminal = " + programValue(progTerminal) + "\n"
            + "M.fileManager = " + programValue(progFileManager) + "\n"
            + "M.menu = " + programValue(progMenu) + "\n"
            + "M.browser = " + programValue(progBrowser) + "\n"
            + "M.textEditor = " + programValue(progTextEditor) + "\n"
            + "M.imageViewer = " + programValue(progImageViewer) + "\n"
            + "M.pdfViewer = " + programValue(progPdfViewer) + "\n\n"
            + "return M\n";
    }

    function generateMonitors() {
        const header = "--------------------------------------------------------------------------------\n"
            + "-- MONITORS CONFIGURATION\n"
            + "-- Managed by Quickshell Settings - regenerated when you press Apply.\n"
            + "-- One rule per detected output; positions are the top-left corner in pixels.\n"
            + "--------------------------------------------------------------------------------\n\n";

        if (monitorModel.count === 0) {
            return header + "-- No outputs detected yet; Hyprland auto-configures displays.\n";
        }

        let out = header;
        for (let i = 0; i < monitorModel.count; i++) {
            const m = monitorModel.get(i).mon;
            out += "hl.monitor({\n"
                + "    output = " + luaStr(m.name) + ",\n"
                + "    mode = " + luaStr(m.mode) + ",\n"
                + "    position = " + luaStr(String(m.x) + "x" + String(m.y)) + ",\n"
                + "    scale = " + luaStr(String(m.scale)) + ",\n";
            if (Number(m.transform) !== 0)
                out += "    transform = " + String(Math.round(m.transform)) + ",\n";
            if (m.disabled)
                out += "    disabled = true,\n";
            out += "})\n\n";
        }
        return out;
    }

    function generateKeybindings() {
        const lines = keybindingsText.split("\n");
        for (let i = keybinds.length - 1; i >= 0; i--) {
            const b = keybinds[i];
            if (b.line < 0 || b.line >= lines.length) continue;
            if (b.removed) {
                lines[b.line] = "";
                continue;
            }
            if (!b.pieces || b.pieces.length < 2) continue;
            const pieces = [];
            for (let j = 0; j < b.pieces.length; j++) {
                const p = b.pieces[j];
                let text = p.text;
                if (j === 0)
                    text = b.bind;
                else if (j === 1)
                    text = b.command;
                else if (j === 2 && b.label)
                    text = luaBindOptions(b);
                pieces.push({ lead: p.lead, text: text, trail: p.trail });
            }
            if (b.label && pieces.length === 2)
                pieces.push({ lead: " ", text: luaBindOptions(b), trail: "" });
            lines[b.line] = b.prefix + "hl.bind(" + renderLuaArgs(pieces) + ")" + luaBindComment(b);
        }
        let out = lines.join("\n");
        for (let i = 0; i < keybinds.length; i++) {
            const b = keybinds[i];
            if (b.line !== -1 || b.removed) continue;
            const args = [b.bind, b.command];
            if (b.label)
                args.push(luaBindOptions(b));
            else if (b.options.length > 0)
                args.push(b.options);
            out += "hl.bind(" + args.join(", ") + ")" + luaBindComment(b) + "\n";
        }
        return out;
    }

    // ---------------------------------------------------------------------
    // Actions
    // ---------------------------------------------------------------------
    function selectWallpaper(path) {
        const p = String(path).trim();
        if (p.length === 0)
            return;
        wallpaperPath = portablePath(p);
        saveSettings();
        status = "Wallpaper updated";
        statusColor = Theme.green;
        statusTimer.restart();
    }

    function setWallpaperMode(mode) {
        wallpaperMode = mode;
        saveSettings();
    }

    function openPictures() {
        Quickshell.execDetached(["xdg-open", home + "/Pictures"]);
    }

    function openHyprFolder() {
        Quickshell.execDetached(["xdg-open", hyprDir]);
    }

    function openFile(path) {
        Quickshell.execDetached(["xdg-open", String(path)]);
    }

    function resetAll() {
        applySettings(defaults());
        applyCursor();
        saveDebounce.stop();
        saveSettings();
        updateAutostartTheme("dark");
        applyGtkTheme("dark");
        status = "Defaults restored — press Apply for Hyprland";
        statusColor = Theme.yellow;
        statusTimer.restart();
    }

    function applyAll() {
        if (applying)
            return;
        saveDebounce.stop();

        // Apply can also be called over IPC without opening the UI first. In
        // that case nothing has populated the parsed file state yet, so reload
        // from disk before writing any managed files back out.
        if (!shown)
            loadAll();

        // Clicking Apply does not necessarily pull focus out of a TextField
        // (SettingsButton is a plain MouseArea), so flush any pending edit.
        if (window.activeFocusItem && window.activeFocusItem !== window)
            window.activeFocusItem.focus = false;

        const files = [
            [settingsPath, JSON.stringify(buildSettings(), null, 2) + "\n"],
            [hyprDir + "/autostart.lua", generateAutostart()],
            [hyprDir + "/env.lua", generateEnv()],
            [hyprDir + "/ui_overrides.lua", generateManaged()],
            [hyprDir + "/animations.lua", generateAnimations()],
            [hyprDir + "/input.lua", generateInput()],
            [hyprDir + "/programs.lua", generatePrograms()],
            [hyprDir + "/monitors.lua", generateMonitors()],
            [hyprDir + "/keybindings.lua", generateKeybindings()],
            [home + "/.config/hypr/hypridle.conf", generateHypridle()],
            [home + "/.config/alacritty/alacritty.toml", generateAlacritty()]
        ];

        let script = "mkdir -p '" + home + "/.config/alacritty' '" + home + "/.config/hypr'\n";
        for (let i = 0; i < files.length; i++) {
            const encoded = b64Utf8(files[i][1]);
            script += "printf '%s' '" + encoded + "' | base64 -d > '" + files[i][0] + "'\n";
        }
        const filesMimes = [];
        if (root.isFilesProgram(root.progFileManager))
            filesMimes.push("inode/directory");
        if (root.isFilesProgram(root.progImageViewer))
            filesMimes.push("image/png", "image/jpeg", "image/webp", "image/gif", "image/bmp", "image/tiff", "image/svg+xml", "image/avif", "image/heic");
        if (root.isFilesProgram(root.progPdfViewer))
            filesMimes.push("application/pdf");
        if (root.isFilesProgram(root.progTextEditor))
            filesMimes.push("text/plain", "text/markdown", "text/x-markdown");
        if (filesMimes.length > 0)
            script += "command -v xdg-mime >/dev/null 2>&1 && xdg-mime default cyan1de-files.desktop " + filesMimes.join(" ") + " >/dev/null 2>&1\n";
        script += "command -v python3 >/dev/null 2>&1 && python3 '$HOME/.config/quickshell/files/browser_file_handlers.py' >/dev/null 2>&1\n";
        script += "hyprctl reload >/dev/null 2>&1\n";
        // Cursor env vars only reach a fresh session, so set the live cursor
        // after the reload as well. Base64 keeps odd theme names shell-safe.
        const cursorThemeB64 = b64Utf8(cursorTheme);
        script += "cursor_theme=$(printf '%s' '" + cursorThemeB64 + "' | base64 -d)\n";
        script += "hyprctl setcursor \"$cursor_theme\" " + cursorSize + " >/dev/null 2>&1\n";
        script += "command -v gsettings >/dev/null 2>&1 && "
            + "gsettings set org.gnome.desktop.interface cursor-theme \"$cursor_theme\" >/dev/null 2>&1\n";
        script += "command -v gsettings >/dev/null 2>&1 && "
            + "gsettings set org.gnome.desktop.interface cursor-size " + cursorSize + " >/dev/null 2>&1\n";
        // autostart only runs at Hyprland start, so restart hypridle here to
        // make a freshly applied idle config take effect immediately.
        script += "if command -v hypridle >/dev/null 2>&1; then\n";
        script += "  pkill -x hypridle 2>/dev/null || true\n";
        if (idleEnabled)
            script += "  nohup hypridle -c '" + home
                + "/.config/hypr/hypridle.conf' >/dev/null 2>&1 &\n";
        script += "fi\n";

        pendingApplyScript = script;
        applying = true;
        status = "Applying…";
        statusColor = Theme.subtext;
        applyProc.running = true;
    }

    // ---------------------------------------------------------------------
    // Window plumbing
    // ---------------------------------------------------------------------
    function open() {
        if (shown && !closing)
            return;
        hideTimer.stop();
        loadAll();
        applyGtkTheme(themeMode);
        root.clearSearch();
        revealTimer.stop();

        // A warm daemon must still feel like a fresh panel: always return to
        // the first page with the first appearance section selected.
        outgoingTimer.stop();
        outgoingPageIndex = -1;
        outgoingPageActive = false;
        navHighlightAnimate = false;
        navHighlightVisible = false;
        page = 0;
        renderedPage = 0;
        pageDirection = 1;
        loadedPageMask = 1;
        appearanceSection = "panel";
        confirmReset = false;
        scroller.contentItem.contentY = 0;
        Qt.callLater(root.syncNavHighlight);

        closing = false;
        shown = true;
        SoundFX.openCloseApplet();
        // The live backdrop is available as soon as the window maps.
        reveal = 1;
        Qt.callLater(root.focusInitial);
    }

    // Keep the daemon warm so the next open is instant. open() always calls
    // loadAll(), which reloads every managed file from disk first, so a hidden
    // process can never show stale settings.
    // A Quickshell window can sit idle after a property change; request a
    // frame explicitly so toggling glass does not wait for the next key.
    function repaintGlassNow() {
        if (!window)
            return;
        if (window.contentItem)
            window.contentItem.update();
        if (window._backingWindow) {
            window._backingWindow.update();
            window._backingWindow.requestUpdate();
        }
    }

    function refreshGlassSurface() {
        root.repaintGlassNow();
    }

    // Quickshell's window only renders on demand, so the first mapped frame
    // (and the frame right after a glass toggle) can use stale state until
    // something else asks for a redraw. Keep the window ticking while the
    // panel is open so the correct frame appears without any input.
    Timer {
        id: glassRepaintTimer
        interval: 100
        repeat: true
        // Only needed while the live glass shader is actually on screen.
        running: root.shown && root.glassEnabled && root.reveal > 0.001
        onTriggered: root.repaintGlassNow()
    }

    function close() {
        if (closing)
            return;
        if (applying) {
            pendingCloseAfterApply = true;
            status = "Finishing Apply…";
            statusColor = Theme.subtext;
            return;
        }
        closing = true;
        reveal = 0;
        SoundFX.openCloseApplet();
        hideTimer.restart();
    }

    Timer {
        id: hideTimer
        interval: Theme.motionFast + 20
        onTriggered: {
            // Flush pending debounced edits before the transient process exits.
            if (saveDebounce.running) {
                saveDebounce.stop();
                root.saveSettings();
            }
            if (glassDebounce.running) {
                glassDebounce.stop();
                root.saveGlassSettings();
            }
            if (managedDebounce.running) {
                managedDebounce.stop();
                root.applyManaged();
            }
            if (gtkAccentDebounce.running) {
                gtkAccentDebounce.stop();
                root.applyGtkTheme(themeMode);
                root.updateAutostartTheme(themeMode);
            }
            shown = false;
            closing = false;
            outgoingTimer.stop();
            outgoingPageIndex = -1;
            outgoingPageActive = false;
            navHighlightAnimate = false;
            // Cached visited tabs stay alive only while Settings is open.
            loadedPageMask = 0;
            scroller.contentItem.contentY = 0;
            quitTimer.restart();
        }
    }

    Timer {
        id: quitTimer
        interval: 80
        onTriggered: Qt.quit()
    }

    Timer {
        id: outgoingTimer
        interval: Theme.motionBase + 30
        onTriggered: {
            root.outgoingPageActive = false;
            root.outgoingPageIndex = -1;
        }
    }

    Timer {
        id: resetConfirmTimer
        interval: 3200
        onTriggered: {
            confirmReset = false;
            status = statusIdle;
            statusColor = Theme.dim;
        }
    }

    Timer {
        id: revealTimer
        interval: Theme.motionBase + 40
        onTriggered: {
            if (!root.shown)
                return;
            const loader = root.currentPageLoader;
            if (!loader || loader.status === Loader.Loading
                    || !loader.item) {
                revealTimer.restart();
                return;
            }
            const target = root.findSettingItem(loader.item, root.pendingSearchLabel);
            if (target && scroller) {
                const pos = target.mapToItem(scroller.contentItem, 0, 0);
                const maxY = Math.max(0,
                    scroller.contentItem.contentHeight - scroller.height);
                scroller.contentItem.contentY = Math.max(0,
                    Math.min(maxY, pos.y - 72));
            }
            root.pendingSearchLabel = "";
        }
    }

    function toggle() {
        if (shown && !closing)
            close();
        else
            open();
    }

    function clearSearch() {
        searchQuery = "";
        pendingSearchLabel = "";
    }

    function toggleTheme(): void {
        root.setThemeMode(root.themeMode === "light" ? "dark" : "light");
    }

    function focusSearch() {
        if (!searchField || !searchField.input)
            return;
        searchField.input.forceActiveFocus();
        searchField.input.selectAll();
    }

    function focusKeybindingsFilter() {
        if (root.page !== 4)
            return false;
        const loader = root.currentPageLoader;
        const item = loader && loader.item ? loader.item : null;
        if (item && typeof item.focusFilter === "function") {
            item.focusFilter();
            return true;
        }
        return false;
    }

    function firstFocusable(item, depth) {
        if (!item || (depth || 0) > 12 || item.visible === false
                || item.enabled === false)
            return null;
        let ok = false;
        try { ok = item.activeFocusOnTab === true; } catch (e) { ok = false; }
        if (ok && item.forceActiveFocus)
            return item;
        const kids = item.children || [];
        for (let i = 0; i < kids.length; i++) {
            const found = root.firstFocusable(kids[i], (depth || 0) + 1);
            if (found)
                return found;
        }
        return null;
    }

    function focusInitial() {
        if (!root.shown)
            return;
        if (root.page === 4 && root.focusKeybindingsFilter())
            return;
        const loader = root.currentPageLoader;
        const page = loader && loader.item ? root.firstFocusable(loader.item, 0) : null;
        if (page) {
            page.forceActiveFocus(Qt.TabFocusReason);
            return;
        }
        root.focusSearch();
    }

    function setPage(index) {
        if (root.searchActive)
            root.clearSearch();
        const next = Math.max(0, Math.min(pages.length - 1, index));
        if (next === page)
            return;
        root.pageDirection = next > root.page ? 1 : -1;
        root.markPageLoaded(next);
        page = next;
        confirmReset = false;
        Qt.callLater(function () {
            if (root.shown && root.page === next && !root.searchActive)
                root.focusInitial();
        });
    }

    function setAppearanceSection(value) {
        if (root.searchActive)
            root.clearSearch();
        if (value === appearanceSection)
            return;
        appearanceSection = value;
        confirmReset = false;
        scroller.contentItem.contentY = 0;
    }

    function findSettingItem(item, label) {
        if (!item || !item.children)
            return null;
        for (let i = 0; i < item.children.length; i++) {
            const child = item.children[i];
            let childLabel = "";
            try {
                if (typeof child.label === "string")
                    childLabel = child.label;
                else if (typeof child.text === "string")
                    childLabel = child.text;
            } catch (e) {
                childLabel = "";
            }
            if (childLabel === label && child.visible)
                return child;
            const nested = root.findSettingItem(child, label);
            if (nested)
                return nested;
        }
        return null;
    }

    function revealSearchResult(entry) {
        if (!entry)
            return;
        root.clearSearch();
        root.setPage(entry.pageIndex);
        if (entry.pageIndex === 0 && entry.section)
            root.setAppearanceSection(entry.section);
        pendingSearchLabel = entry.label;
        scroller.contentItem.contentY = 0;
        revealTimer.restart();
    }

    function markPageLoaded(index) {
        if (index < 0 || index >= root.pages.length)
            return;
        const bit = 1 << index;
        if ((root.loadedPageMask & bit) === 0)
            root.loadedPageMask = root.loadedPageMask | bit;
    }

    function componentForPage(index) {
        switch (index) {
            case 0: return barPage;
            case 1: return windowsPage;
            case 2: return effectsPage;
            case 3: return inputPage;
            case 4: return keybindingsPage;
            case 5: return monitorsPage;
            case 6: return lockscreenPage;
            case 7: return notificationsPage;
            case 8: return autostartPage;
            case 9: return programsPage;
            case 10: return environmentPage;
            case 11: return rulesPage;
            case 12: return screenCapturingPage;
        }
        return barPage;
    }

    function handleReset() {
        if (!confirmReset) {
            confirmReset = true;
            status = "Click Reset again to restore defaults";
            statusColor = Theme.yellow;
            resetConfirmTimer.restart();
            return;
        }
        confirmReset = false;
        resetConfirmTimer.stop();
        resetAll();
    }

    IpcHandler {
        target: "settings"

        function open(): void { root.open() }
        function close(): void { root.close() }
        function toggle(): void { root.toggle() }
        function apply(): void { root.applyAll() }
        function reset(): void { root.resetAll() }
        function theme(mode: string): void { root.setThemeMode(mode) }
        function toggleTheme(): void { root.toggleTheme() }
        function style(mode: string): void { root.setUiStyle(mode) }
        function font(family: string): void { root.setFontFamily(family) }
        function importFont(path: string): void { root.importFontFile(path) }
        function section(index: int): void {
            root.open();
            root.setPage(index);
        }
        function appearance(name: string): void {
            root.open();
            if (root.searchActive)
                root.clearSearch();
            root.setPage(0);
            root.setAppearanceSection(name);
        }
        // Alias for existing scripts: this selects a top-level page by index.
        function hsection(index: int): void {
            root.open();
            root.setPage(index);
        }
    }

    Timer {
        id: saveDebounce
        interval: 180
        onTriggered: root.saveSettings()
    }

    Timer {
        id: glassDebounce
        interval: 60
        onTriggered: root.saveGlassSettings()
    }

    Timer {
        id: themeRefreshTimer
        interval: 80
        onTriggered: Theme.reload()
    }

    Timer {
        id: gtkAccentDebounce
        interval: 180
        onTriggered: {
            root.applyGtkTheme(themeMode);
            root.updateAutostartTheme(themeMode);
        }
    }

    Timer {
        id: managedDebounce
        interval: 250
        onTriggered: root.applyManaged()
    }

    Timer {
        id: statusTimer
        interval: 2600
        onTriggered: {
            root.status = statusIdle;
            root.statusColor = Theme.dim;
        }
    }

    FileView {
        id: settingsFile
        path: root.settingsPath
        preload: true
        blockLoading: true
        printErrors: false
    }

    FileView {
        id: settingsWriter
        path: root.settingsPath
        blockWrites: false
        atomicWrites: false
        printErrors: true
    }

    FileView {
        id: themesFile
        path: root.themesPath
        preload: true
        blockLoading: true
        printErrors: false
    }

    FileView {
        id: themesWriter
        path: root.themesPath
        blockWrites: false
        atomicWrites: false
        printErrors: true
    }

    FileView {
        id: autostartFile
        path: root.hyprDir + "/autostart.lua"
        preload: true
        blockLoading: true
        printErrors: false
    }

    FileView {
        id: envFile
        path: root.hyprDir + "/env.lua"
        preload: true
        blockLoading: true
        printErrors: false
    }

    FileView {
        id: inputFile
        path: root.hyprDir + "/input.lua"
        preload: true
        blockLoading: true
        printErrors: false
    }

    FileView {
        id: programsFile
        path: root.hyprDir + "/programs.lua"
        preload: true
        blockLoading: true
        printErrors: false
    }

    FileView {
        id: monitorsFile
        path: root.hyprDir + "/monitors.lua"
        preload: true
        blockLoading: true
        printErrors: false
    }

    FileView {
        id: keybindingsFile
        path: root.hyprDir + "/keybindings.lua"
        preload: true
        blockLoading: true
        printErrors: false
    }

    FileView {
        id: rulesFile
        path: root.hyprDir + "/rules.lua"
        preload: true
        blockLoading: true
        printErrors: false
    }

    FileView {
        id: alacrittyFile
        path: root.home + "/.config/alacritty/alacritty.toml"
        preload: true
        blockLoading: true
        printErrors: false
    }

    Process {
        id: applyProc
        running: false
        command: ["sh", "-c", root.pendingApplyScript]

        onExited: function (exitCode) {
            root.applying = false;
            if (exitCode === 0) {
                root.status = "Applied — Hyprland reloaded";
                root.statusColor = Theme.green;
            } else {
                root.status = "Apply failed (" + exitCode + ")";
                root.statusColor = Theme.red;
            }
            statusTimer.restart();

            if (root.pendingCloseAfterApply) {
                root.pendingCloseAfterApply = false;
                root.close();
            }
        }
    }

    FileDialog {
        id: fontFileDialog
        title: "Choose a .ttf or .otf font file"
        nameFilters: ["Font files (*.ttf *.otf)", "TrueType fonts (*.ttf)", "All files (*)"]
        onAccepted: root.importFontFile(selectedFile)
    }

    Process {
        id: fontListProc
        running: false
        command: []
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: root.handleFontList(text)
        }
        onExited: function(code, status) {
            if (root.fontListQueued) {
                root.fontListQueued = false;
                root.refreshFonts();
            }
        }
    }

    Process {
        id: fontApplyProc
        running: false
        command: []
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: root.handleFontApply(text)
        }
        onExited: function(code, status) {
            root.fontApplyRunning = false;
            if (root.pendingFontApply.length > 0)
                root.startNextFontApply();
            else
                root.fontBusy = root.fontProvisionBusy;
        }
    }

    Process {
        id: fontProvisionProc
        running: false
        command: []
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: root.handleFontProvision(text)
        }
        onExited: function(code, status) {
            if (root.fontProvisionBusy) {
                root.fontProvisionBusy = false;
                if (root.uiStyle === "m3_expressive" && !root.fontCustom) {
                    const fallback = root.fontM3Fallback || "Noto Sans";
                    root.fontFamily = fallback;
                    root.saveSettings();
                    root.applySystemFont(fallback);
                }
                root.showFontStatus("Google Sans is unavailable; using "
                    + (root.fontM3Fallback || "Noto Sans"), Theme.yellow);
            }
            root.fontBusy = root.fontApplyRunning;
        }
    }

    Process {
        id: fontImportProc
        running: false
        command: []
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: root.handleFontImport(text)
        }
        onExited: function(code, status) {
            if (root.fontImportBusy) {
                root.fontImportBusy = false;
                root.showFontStatus("Font import did not complete", Theme.red);
            }
        }
    }

    Process {
        id: wallpaperScan
        running: false

        command: ["sh", "-c", "find \"$HOME/Pictures\" -maxdepth 3 -type f 2>/dev/null | grep -iE '\\.(png|jpg|jpeg|webp|gif)$' | sort"]

        stdout: StdioCollector {
            onStreamFinished: {
                const t = text.trim();
                const paths = t.length > 0 ? t.split("\n") : [];
                root.wallpapers = paths
                    .map(function(path) { return root.portablePath(path); })
                    .filter(function(path) { return path.length > 0; });
            }
        }
    }

    Process {
        id: cursorScan
        running: false

        command: ["sh", "-c",
            "find \"$HOME/.icons\" \"$HOME/.local/share/icons\" \"$HOME/.local/share/hyprcursor\" "
            + "/usr/local/share/icons /usr/local/share/hyprcursor /usr/share/icons /usr/share/hyprcursor "
            + "-mindepth 1 -maxdepth 3 -type d \\( -name cursors -o -name hyprcursor \\) "
            + "-printf '%h\\n' 2>/dev/null | sed 's#.*/##' | sort -u; "
            + "[ -f /usr/share/icons/default/index.theme ] && echo default"]

        stdout: StdioCollector {
            onStreamFinished: {
                const themes = text.split("\n")
                    .map(function(value) { return value.trim(); })
                    .filter(function(value) { return value.length > 0; });
                if (themes.indexOf("default") < 0)
                    themes.unshift("default");
                if (root.cursorTheme && themes.indexOf(root.cursorTheme) < 0)
                    themes.push(root.cursorTheme);
                root.cursorThemes = themes;
            }
        }
    }

    Process {
        id: monitorScan
        running: false

        command: ["hyprctl", "monitors", "all", "-j"]

        stdout: StdioCollector {
            onStreamFinished: root.onMonitorData(text)
        }
    }

    Process {
        id: wallpaperColorProcess
        running: false
        command: []

        stdout: StdioCollector {
            onStreamFinished: {
                const match = String(text).match(/(\d{1,3})\s+(\d{1,3})\s+(\d{1,3})/);
                if (!match) {
                    root.status = "Could not sample wallpaper";
                    root.statusColor = Theme.red;
                    statusTimer.restart();
                    return;
                }
                root.applyWallpaperAverage(Number(match[1]), Number(match[2]), Number(match[3]));
            }
        }
    }

    PanelWindow {
        id: window

        visible: root.shown
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        exclusiveZone: 0
        color: "transparent"
        focusable: true

        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "quickshell-settings-surface"

        Loader {
            anchors.fill: card
            opacity: root.reveal
            z: 1000
            active: root.shown
            source: "SoftwareDimOverlay.qml"
            onLoaded: item.radius = Qt.binding(function() { return card.radius; })
        }

        // Live desktop behind the panel: the wallpaper plus the windows on
        // this workspace. Kept separate from the glass so the glass can be
        // recreated on each open.
        DesktopBackdrop {
            id: glassCapture
            screen: window.screen
            wallpaperSource: Theme.resolvedWallpaper.length > 0
                ? "file://" + Theme.resolvedWallpaper : ""
            wallpaperMode: Theme.wallpaperMode
            backgroundColor: Theme.bg
            active: root.glassEnabled && root.shown
            opacity: 0.001
        }

        WlrLayershell.keyboardFocus: root.shown
            ? WlrKeyboardFocus.OnDemand
            : WlrKeyboardFocus.None

        MouseArea {
            anchors.fill: parent
            onClicked: root.close()
        }

        Rectangle {
            id: card

            readonly property real fitScale: Math.max(0.1, Math.min(1,
                (parent.width - 80) / root.settingsBaseWidth,
                (parent.height - 60) / root.settingsBaseHeight))

            width: root.settingsBaseWidth
            height: root.settingsBaseHeight
            anchors.centerIn: parent
            radius: Theme.m3Expressive ? Theme.dialogRadius : Theme.panelRadius
            color: root.glassEnabled ? "transparent" : Theme.surface
            border.width: root.glassEnabled || Theme.m3Expressive ? 0 : 1
            border.color: Theme.border

            Loader {
                anchors.fill: parent
                // A fresh shader/FBO per open: a panel window drops its scene-graph
                // textures when it is unmapped, and an old source can then look stuck.
                active: root.glassEnabled && root.shown
                sourceComponent: Component {
    GlassSurface {
                    anchors.fill: parent
                    radius: card.radius
                    active: root.glassEnabled
                    backdrop: glassCapture
                    liveBackdrop: false
                    hideBackdrop: false
                    sourceRect: {
                        const p = card.mapToItem(window.contentItem, 0, 0);
                        const s = card.scale;
                        return Qt.rect(p.x, p.y, card.width * s, card.height * s);
                    }
                    margin: 48
                    pad: 10
                    blur: Theme.glassPaneBlur
                    tint: Theme.glassPaneTint
                    tintColor: Theme.surface
                    lighten: 0
                    grain: 0
                    lift: Theme.glassPaneLift
                    strength: Theme.glassPaneStrength
                    dark: !Theme.lightMode
                    fallbackColor: Qt.rgba(Theme.surface.r, Theme.surface.g, Theme.surface.b, 0.9)
                    z: -1
                }
                }
            }

            opacity: root.reveal
            scale: fitScale * (Theme.motionEnterScale + (1 - Theme.motionEnterScale) * root.reveal)
            transform: Translate {
                y: -(1 - root.reveal) * Theme.motionEnterOffset * card.fitScale
            }

            Behavior on border.color { ColorAnimation { duration: Theme.motionFast } }

            MouseArea {
                anchors.fill: parent
            }

            // Shortcuts must live inside the window's item tree. Declaring them
            // under ShellRoot (a plain QObject) never registers them with a
            // window, so Ctrl+F and Escape would do nothing.
            Shortcut {
                sequence: "Ctrl+F"
                enabled: root.shown && root.captureOwner === null
                onActivated: {
                    if (root.page === 4 && root.focusKeybindingsFilter())
                        return;
                    root.focusSearch();
                }
            }

            Shortcut {
                sequence: "Escape"
                enabled: root.shown && root.captureOwner === null
                onActivated: {
                    const focusItem = window ? window.activeFocusItem : null;
                    const inText = focusItem
                        && typeof focusItem.cursorPosition === "number";
                    if (inText) {
                        if (focusItem.text && focusItem.text.length > 0) {
                            focusItem.text = "";
                            if (focusItem === searchInput)
                                root.clearSearch();
                            if (root.page === 4)
                                root.keyFilter = "";
                            return;
                        }
                        root.close();
                        return;
                    }
                    if (root.page === 4 && root.keyFilter.length > 0) {
                        const loader = root.currentPageLoader;
                        const item = loader && loader.item ? loader.item : null;
                        if (item && typeof item.clearFilter === "function")
                            item.clearFilter();
                        else
                            root.keyFilter = "";
                        return;
                    }
                    if (root.searchActive) {
                        root.clearSearch();
                        return;
                    }
                    root.close();
                }
            }

            // Window-level keyboard shortcuts. Attached to the card so key
            // events bubble up from focused descendants; text entry keeps its
            // own keys except global Ctrl shortcut combinations.
            Keys.onPressed: function (event) {
                const focusItem = window ? window.activeFocusItem : null;
                const typing = focusItem
                    && (typeof focusItem.cursorPosition === "number"
                        || typeof focusItem.echoMode === "number");
                if (event.key === Qt.Key_F
                        && (event.modifiers & Qt.ControlModifier)
                        && !(event.modifiers & Qt.AltModifier)) {
                    if (!(root.page === 4 && root.focusKeybindingsFilter()))
                        root.focusSearch();
                    event.accepted = true;
                    return;
                }
                if (event.key === Qt.Key_Tab
                        && (event.modifiers & Qt.ControlModifier)) {
                    const dir = (event.modifiers & Qt.ShiftModifier) ? -1 : 1;
                    SoundFX.tab();
                    root.setPage((root.page + dir + root.pages.length)
                        % root.pages.length);
                    event.accepted = true;
                    return;
                }
                if (typing)
                    return;
                if ((event.key === Qt.Key_Slash || event.text === "/")
                        && !(event.modifiers & (Qt.ControlModifier
                            | Qt.AltModifier | Qt.MetaModifier))) {
                    if (!(root.page === 4 && root.focusKeybindingsFilter()))
                        root.focusSearch();
                    event.accepted = true;
                    return;
                }
                if ((event.modifiers & Qt.AltModifier)
                        && event.key >= Qt.Key_1 && event.key <= Qt.Key_9) {
                    SoundFX.tab();
                    root.setPage(event.key - Qt.Key_1);
                    event.accepted = true;
                }
            }

            // Soft shadow
            Rectangle {
                anchors.fill: parent
                anchors.margins: -2
                radius: parent.radius + 2
                color: "#66000000"
                z: -1
            }

            M3AnimatedShape {
                visible: Theme.m3Expressive
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.rightMargin: 24
                anchors.topMargin: 20
                width: 150
                height: 150
                opacity: 0.38
                kinds: ["cookie", "flower", "clover", "daisy", "scallop",
                    "blob"]
                cycleInterval: 7400
                animate: Theme.m3Expressive && root.shown && !Theme.motionOff
                color: Theme.withAlpha(Theme.primary, 0.06)
                line: Theme.withAlpha(Theme.primary, 0.12)
                lineWidth: 1.5
                spinDuration: 130000
                spinning: Theme.m3Expressive && root.shown
                    && !Theme.motionOff
            }

            M3AnimatedShape {
                visible: Theme.m3Expressive
                anchors.left: parent.left
                anchors.bottom: parent.bottom
                anchors.leftMargin: 26
                anchors.bottomMargin: 24
                width: 88
                height: 88
                opacity: 0.30
                kinds: ["clover8", "star4", "sun8", "daisy"]
                cycleInterval: 8200
                animate: Theme.m3Expressive && root.shown && !Theme.motionOff
                color: Theme.withAlpha(Theme.accentAlt, 0.07)
                line: Theme.withAlpha(Theme.accentAlt, 0.13)
                lineWidth: 1.3
                spinDuration: -150000
                spinning: Theme.m3Expressive && root.shown
                    && !Theme.motionOff
            }

            ColumnLayout {
                id: settingsLayout

                anchors.fill: parent
                anchors.margins: 18
                spacing: 14

                // Header
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12

                    CyanIcon {
                        icon: "cyan1de-settings"
                        size: 38
                        Layout.preferredWidth: 38
                        Layout.preferredHeight: 38
                        Layout.alignment: Qt.AlignVCenter
                    }

                    ColumnLayout {
                        Layout.maximumWidth: 330
                        spacing: 0

                        M3AnimatedText {
                            Layout.fillWidth: true
                            text: root.searchActive
                                ? "Settings / Search" : "Settings / " + root.currentPage.title
                            font.family: Theme.mono
                            font.pixelSize: Theme.m3Expressive ? 17 : 15
                            font.weight: Theme.m3Expressive ? Font.Bold : Font.DemiBold
                            font.letterSpacing: Theme.m3Expressive ? 0.15 : 0.0
                            color: Theme.text
                            elide: Text.ElideRight
                            m3Expressive: Theme.m3Expressive
                            reducedMotion: Theme.reducedMotion
                            performanceMode: Theme.performanceMode
                        }

                        M3AnimatedText {
                            Layout.fillWidth: true
                            text: root.searchActive
                                ? root.searchResults.length
                                    + (root.searchResults.length === 1
                                        ? " matching control" : " matching controls")
                                : root.currentPage.subtitle
                            font.family: Theme.mono
                            font.pixelSize: 10
                            color: Theme.dim
                            elide: Text.ElideRight
                            m3Expressive: Theme.m3Expressive
                            reducedMotion: Theme.reducedMotion
                            performanceMode: Theme.performanceMode
                        }
                    }

                    Item { Layout.fillWidth: true }

                    // Default | M3 Expressive segmented toggle, directly left
                    // of the search input in the existing header flow.
                    Segmented {
                        id: styleToggle
                        Layout.alignment: Qt.AlignVCenter
                        Layout.preferredHeight: 34
                        Layout.rightMargin: 6
                        segmentHeight: 32
                        segmentHorizontalPadding: 38
                        segmentMinWidth: 100
                        spacing: 4
                        options: [
                            { label: "Default", value: "default" },
                            { label: "M3 Expressive", value: "m3_expressive" }
                        ]
                        value: root.uiStyle
                        baseColor: Theme.surfaceAlt
                        onSelected: value => root.setUiStyle(value)
                    }

                    Rectangle {
                        id: searchField

                        property alias input: searchInput

                        Layout.preferredWidth: 270
                        Layout.minimumWidth: 200
                        Layout.maximumWidth: 300
                        implicitHeight: 32
                        radius: Theme.m3Expressive ? height / 2 : Theme.controlRadius
                        color: Theme.m3Expressive ? Theme.surfaceContainerHigh : Theme.bg
                        border.width: Theme.m3Expressive ? 0 : 1
                        border.color: searchInput.activeFocus ? Theme.accent : Theme.border

                        Behavior on border.color {
                            ColorAnimation { duration: Theme.motionFast }
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.topMargin: Theme.m3Expressive ? 4 : 7
                            anchors.bottomMargin: Theme.m3Expressive ? 4 : 7
                            anchors.leftMargin: Theme.m3Expressive ? 8 : 14
                            anchors.rightMargin: Theme.m3Expressive ? 10 : 14
                            spacing: Theme.m3Expressive ? 8 : 6

                            M3IconBadge {
                                visible: Theme.m3Expressive
                                Layout.preferredWidth: 24
                                Layout.preferredHeight: 24
                                Layout.alignment: Qt.AlignVCenter
                                glyph: "\uf002"
                                kinds: ["cookie", "scallop", "clover", "blob"]
                                cycleInterval: 4200
                                animate: Theme.m3Expressive && root.shown
                                    && !Theme.motionOff
                                spinDuration: 34000
                                color: Theme.withAlpha(Theme.primary, 0.20)
                                line: Theme.withAlpha(Theme.primary, 0.42)
                                lineWidth: 1
                                iconColor: Theme.primary
                                iconSize: 12
                                fontFamily: Theme.font
                                iconFont: Theme.iconFont
                                pixelArt: Theme.pixelIcons
                            }

                            PixelGlyph {
                                visible: !Theme.m3Expressive
                                glyph: "\uf002"
                                fontFamily: Theme.iconFont
                                pixelSize: 13
                                pixelIconSize: 18
                                pixelArt: Theme.pixelIcons
                                color: Theme.dim
                            }

                            TextField {
                                id: searchInput

                                Layout.fillWidth: true
                                text: root.searchQuery
                                color: Theme.text
                                font.family: Theme.mono
                                font.pixelSize: 11
                                selectByMouse: true
                                activeFocusOnTab: true
                                leftPadding: 0
                                rightPadding: 0
                                topPadding: 0
                                bottomPadding: 0
                                background: null
                                onTextEdited: root.searchQuery = text
                            }

                            Rectangle {
                                id: clearSearchButton

                                Layout.preferredWidth: 16
                                Layout.preferredHeight: 16
                                radius: 8
                                opacity: searchInput.text.length > 0 ? 1 : 0
                                scale: searchInput.text.length > 0 ? 1 : 0.35
                                visible: opacity > 0.01
                                activeFocusOnTab: searchInput.text.length > 0
                                color: clearSearchMouse.containsMouse || activeFocus
                                    ? Theme.hover : "transparent"

                                Behavior on opacity {
                                    NumberAnimation {
                                        duration: Theme.motionFast
                                        easing.type: Easing.OutCubic
                                    }
                                }
                                Behavior on scale {
                                    NumberAnimation {
                                        duration: Theme.m3Expressive
                                            ? Theme.motionSpringFast : Theme.motionFast
                                        easing.type: Theme.m3Expressive
                                            ? Theme.springEasing : Easing.OutCubic
                                        easing.overshoot: Theme.m3Expressive ? 1.28 : 1.0
                                    }
                                }

                                PixelGlyph {
                                    anchors.centerIn: parent
                                    glyph: "✕"
                                    fontFamily: Theme.iconFont
                                    pixelSize: 9
                                    pixelIconSize: 14
                                    pixelArt: Theme.pixelIcons
                                    color: Theme.dim
                                }

                                MouseArea {
                                    id: clearSearchMouse
                                    anchors.fill: parent
                                    enabled: searchInput.text.length > 0
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        SoundFX.button();
                                        searchInput.text = "";
                                        root.clearSearch();
                                        searchInput.forceActiveFocus();
                                    }
                                }

                                Keys.onReturnPressed: {
                                    event.accepted = true;
                                    SoundFX.enter();
                                    searchInput.text = "";
                                    root.clearSearch();
                                    root.focusSearch();
                                }
                                Keys.onSpacePressed: {
                                    event.accepted = true;
                                    SoundFX.button();
                                    searchInput.text = "";
                                    root.clearSearch();
                                    root.focusSearch();
                                }
                            }
                        }

                        TypingFeedback {
                            anchors.fill: parent
                            z: 20
                            input: searchInput
                            container: searchField
                            accentColor: Theme.accent
                            placeholderColor: Theme.dim
                            placeholderText: "Search settings  (Ctrl+F)"
                            showRing: !Theme.m3Expressive
                            cornerRadius: searchField.radius
                            m3Expressive: Theme.m3Expressive
                            reducedMotion: Theme.reducedMotion
                            performanceMode: Theme.performanceMode
                        }
                    }

                    SettingsButton {
                        icon: "󰅖"
                        tooltip: "Close Settings"
                        sound: "none"
                        onClicked: root.close()
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    height: 1
                    color: Theme.border
                }

                // Body
                RowLayout {
                    id: bodyRow

                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 14

                    ColumnLayout {
                        Layout.preferredWidth: 190
                        Layout.fillHeight: true
                        spacing: 3

                        Item {
                            id: navList

                            Layout.fillWidth: true
                            Layout.preferredHeight: navColumn.implicitHeight

                            Rectangle {
                                x: root.navHighlightRect.x
                                y: root.navHighlightRect.y
                                width: root.navHighlightRect.width
                                height: root.navHighlightRect.height
                                radius: Theme.m3Expressive ? height / 2 : Theme.controlRadius
                                color: Theme.active
                                visible: root.navHighlightVisible

                                Behavior on y {
                                    enabled: root.navHighlightAnimate
                                        && Theme.m3Expressive && !Theme.motionOff
                                    SpringAnimation {
                                        spring: Theme.m3eSpring
                                        damping: Theme.m3eDamping
                                        mass: Theme.m3eMass
                                        epsilon: Theme.m3ePixelEpsilon
                                    }
                                }
                            }

                            Column {
                                id: navColumn

                                anchors.fill: parent
                                spacing: 3

                                Repeater {
                                    id: navRepeater
                                    model: root.pages

                                    NavItem {
                                        width: navColumn.width
                                        height: 36
                                        icon: modelData.icon
                                        label: modelData.title
                                        shapeOffset: index
                                        active: root.page === index
                                        onClicked: root.setPage(index)
                                    }
                                }
                            }
                        }

                        Item { Layout.fillHeight: true }

                        Rectangle {
                            Layout.fillWidth: true
                            height: 1
                            color: Theme.border
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            Layout.topMargin: 4
                            spacing: 8
                            CyanIcon {
                                icon: "cyan1de-logo"
                                size: 26
                                Layout.preferredWidth: 26
                                Layout.preferredHeight: 26
                                Layout.alignment: Qt.AlignTop
                            }
                            Text {
                                Layout.fillWidth: true
                                text: "cyan1de\npowered by Quickshell + Hyprland"
                                font.family: Theme.mono
                                font.pixelSize: 9
                                color: Theme.dim
                                lineHeight: 1.35
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillHeight: true
                        width: 1
                        color: Theme.border
                    }

                    ScrollView {
                        id: scroller

                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        contentWidth: availableWidth
                        contentHeight: contentWrapper.implicitHeight
                        Component.onCompleted: contentItem.boundsBehavior = Flickable.StopAtBounds
                        ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                        ScrollBar.vertical.policy: ScrollBar.AsNeeded

                        Item {
                            id: contentWrapper
                            width: scroller.availableWidth
                            height: implicitHeight
                            implicitHeight: root.currentPageLoader
                                ? root.currentPageLoader.y
                                    + (root.currentPageLoader.item
                                        ? root.currentPageLoader.item.implicitHeight
                                        : 0) + 16
                                : 16

                            // Cached tab Loader pool. Only the active Loader is
                            // visible; hidden tabs stay cached but do not repaint
                            // or relayout when another tab's height changes.
                            Repeater {
                                id: pageLoaderRepeater
                                model: root.pages.length

                                delegate: Loader {
                                    id: cachedPageLoader

                                    required property int index
                                    readonly property bool isCurrent:
                                        root.renderedPage === index
                                        && !root.searchActive
                                    readonly property bool isAnimatingOut:
                                        root.outgoingPageActive
                                        && root.outgoingPageIndex === index
                                        && !root.searchActive

                                    property real slideOffset: 0
                                    property real pageOpacity: 0
                                    property real pageScale: 1

                                    Component.onCompleted: {
                                        slideOffset = 0;
                                        pageScale = 1;
                                        pageOpacity = isCurrent ? 1 : 0;
                                    }

                                    // Whole pixels: sub-pixel spring steps would repaint the
                                    // page without moving it visibly.
                                    x: 16 + Math.round(slideOffset)
                                    y: 16 + (index === 0 && !root.searchActive
                                        ? 50 : 0)
                                    width: contentWrapper.width - 32
                                    active: root.shown
                                        && ((root.loadedPageMask
                                            & (1 << index)) !== 0)
                                    asynchronous: true
                                    sourceComponent: root.componentForPage(index)
                                    visible: isCurrent || isAnimatingOut
                                    enabled: isCurrent
                                    opacity: pageOpacity
                                    scale: pageScale
                                    transformOrigin: Item.Center

                                    onIsCurrentChanged: {
                                        if (isCurrent) {
                                            exitAnim.stop();
                                            enterAnim.stop();
                                            if (!root.pageMotionOn
                                                    || !root.outgoingPageActive) {
                                                slideOffset = 0;
                                                pageOpacity = 1;
                                                pageScale = 1;
                                                return;
                                            }
                                            slideOffset = root.pageDirection < 0
                                                ? -root.pageSlideDistance
                                                : root.pageSlideDistance;
                                            pageOpacity = 0;
                                            pageScale = 0.98;
                                            enterAnim.restart();
                                        } else {
                                            enterAnim.stop();
                                            if (!isAnimatingOut) {
                                                slideOffset = 0;
                                                pageOpacity = 0;
                                                pageScale = 1;
                                            }
                                        }
                                    }

                                    onIsAnimatingOutChanged: {
                                        if (isAnimatingOut) {
                                            if (!root.pageMotionOn) {
                                                enterAnim.stop();
                                                slideOffset = 0;
                                                pageOpacity = 0;
                                                pageScale = 1;
                                                return;
                                            }
                                            enterAnim.stop();
                                            exitAnim.restart();
                                        } else {
                                            exitAnim.stop();
                                            if (!isCurrent) {
                                                slideOffset = 0;
                                                pageOpacity = 0;
                                                pageScale = 1;
                                            }
                                        }
                                    }

                                    // Only GPU-friendly transforms animate:
                                    // x/opacity/scale. No layers or effects.
                                    ParallelAnimation {
                                        id: enterAnim

                                        SpringAnimation {
                                            target: cachedPageLoader
                                            property: "slideOffset"
                                            to: 0
                                            spring: Theme.m3eSpring
                                            damping: Theme.m3eDamping
                                            mass: Theme.m3eMass
                                            epsilon: Theme.m3ePixelEpsilon
                                        }
                                        NumberAnimation {
                                            target: cachedPageLoader
                                            property: "pageOpacity"
                                            to: 1
                                            duration: Theme.motionFast
                                            easing.type: Easing.OutCubic
                                        }
                                        NumberAnimation {
                                            target: cachedPageLoader
                                            property: "pageScale"
                                            to: 1
                                            duration: Theme.motionBase
                                            easing.type: Theme.springEasing
                                            easing.overshoot: Theme.m3eOvershootSoft
                                        }
                                    }

                                    ParallelAnimation {
                                        id: exitAnim

                                        NumberAnimation {
                                            target: cachedPageLoader
                                            property: "slideOffset"
                                            to: (root.pageDirection < 0 ? 1 : -1)
                                                * root.pageSlideDistance
                                            duration: Theme.motionBase
                                            easing.type: Easing.OutCubic
                                        }
                                        NumberAnimation {
                                            target: cachedPageLoader
                                            property: "pageOpacity"
                                            to: 0
                                            duration: Theme.motionBase
                                            easing.type: Easing.OutCubic
                                        }
                                    }
                                }
                            }

                            Loader {
                                id: searchPageLoader

                                x: 16
                                y: 16
                                width: contentWrapper.width - 32
                                active: root.shown && root.searchActive
                                asynchronous: true
                                sourceComponent: searchResultsPage
                                visible: root.searchActive
                                enabled: root.searchActive
                            }
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    height: 1
                    color: Theme.border
                }

                // Footer
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Rectangle {
                        width: 6
                        height: 6
                        radius: 3
                        color: root.statusColor
                    }

                    Text {
                        Layout.fillWidth: true
                        text: root.status
                        font.family: Theme.mono
                        font.pixelSize: 10
                        color: root.statusColor
                        elide: Text.ElideRight
                    }

                    SettingsButton {
                        icon: "󰄲"
                        text: root.confirmReset ? "Confirm reset" : "Reset"
                        danger: true
                        tooltip: "Restore the shipped defaults (requires a second click)"
                        onClicked: root.handleReset()
                    }

                    SettingsButton {
                        icon: "󰄬"
                        text: "Apply"
                        primary: true
                        tooltip: "Write Hyprland settings and reload the compositor"
                        sound: "apply"
                        onClicked: root.applyAll()
                    }
                }
            }

            // Appearance section bar floats over page content only. It is
            // positioned from the scroll view so the section tabs stay clear.
            Rectangle {
                id: appearanceTabs

                x: settingsLayout.x + bodyRow.x + scroller.x
                y: settingsLayout.y + bodyRow.y + scroller.y
                width: scroller.width
                height: 40
                z: 5
                visible: root.page === 0 && !root.searchActive
                radius: Theme.m3Expressive ? Theme.rowRadius : Theme.panelRadius
                color: Theme.surfaceAlt
                border.width: 1
                border.color: Theme.border

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 6
                    spacing: 10

                    Text {
                        text: "SECTION"
                        font.family: Theme.mono
                        font.pixelSize: 9
                        font.weight: Font.DemiBold
                        color: Theme.dim
                    }

                    Segmented {
                        options: root.appearanceSections
                        value: root.appearanceSection
                        onSelected: value => root.setAppearanceSection(value)
                    }

                    Item { Layout.fillWidth: true }

                    Text {
                        Layout.fillWidth: true
                        Layout.maximumWidth: 240
                        horizontalAlignment: Text.AlignRight
                        text: String(root.appearanceSectionHints[root.appearanceSection] || "")
                        font.family: Theme.mono
                        font.pixelSize: 9
                        color: Theme.dim
                        elide: Text.ElideRight
                    }
                }
            }
        }

        // The panel preview lifts its drag ghost into this full-screen layer
        // so it can follow the pointer outside the settings card.
        Item {
            id: dragOverlayLayer
            anchors.fill: parent
            enabled: false
            z: 100

            Component.onCompleted: root.dragOverlayHost = dragOverlayLayer
        }
    }

    Component {
        id: searchResultsPage

        ColumnLayout {
            spacing: 14

            Text {
                Layout.fillWidth: true
                text: "MATCHING CONTROLS"
                font.family: Theme.mono
                font.pixelSize: 10
                font.weight: Font.DemiBold
                color: Theme.dim
            }

            Text {
                Layout.fillWidth: true
                visible: root.searchResults.length === 0
                text: "No settings match “" + root.searchQuery + "”."
                font.family: Theme.mono
                font.pixelSize: 11
                color: Theme.subtext
                wrapMode: Text.WordWrap
            }

            Repeater {
                model: root.groupedSearchResults

                SectionCard {
                    Layout.fillWidth: true
                    title: String(modelData.pageTitle).toUpperCase()
                    subtitle: (modelData.sectionTitle
                            ? modelData.sectionTitle + " · " : "")
                        + modelData.items.length
                        + (modelData.items.length === 1 ? " control" : " controls")

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Repeater {
                            model: modelData.items

                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: resultRow.implicitHeight + 12
                                radius: Theme.controlRadius
                                color: resultMouse.containsMouse
                                    ? Theme.hover : Theme.surface
                                border.width: 1
                                border.color: Theme.border

                                RowLayout {
                                    id: resultRow

                                    anchors.fill: parent
                                    anchors.margins: 6
                                    spacing: 8

                                    PixelGlyph {
                                        glyph: "\uf002"
                                        fontFamily: Theme.iconFont
                                        pixelSize: 13
                                        pixelIconSize: 18
                                        pixelArt: Theme.pixelIcons
                                        color: Theme.accent
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 1

                                        Text {
                                            Layout.fillWidth: true
                                            text: modelData.label
                                            font.family: Theme.mono
                                            font.pixelSize: 11
                                            font.weight: Font.DemiBold
                                            color: Theme.text
                                            elide: Text.ElideRight
                                        }

                                        Text {
                                            Layout.fillWidth: true
                                            visible: modelData.detail !== ""
                                            text: modelData.detail
                                            font.family: Theme.mono
                                            font.pixelSize: 9
                                            color: Theme.dim
                                            elide: Text.ElideRight
                                        }
                                    }

                                    Text {
                                        text: modelData.sectionTitle || modelData.pageTitle
                                        font.family: Theme.mono
                                        font.pixelSize: 9
                                        color: Theme.dim
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        text: "→"
                                        font.family: Theme.font
                                        font.pixelSize: 13
                                        color: Theme.accent
                                    }
                                }

                                MouseArea {
                                    id: resultMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        SoundFX.tab();
                                        root.revealSearchResult(modelData);
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    Component {
        id: barPage
        BarPage {
            app: root
            section: root.appearanceSection
        }
    }

    Component {
        id: windowsPage
        WindowsPage { app: root }
    }

    Component {
        id: effectsPage
        EffectsPage { app: root }
    }

    Component {
        id: inputPage
        InputPage { app: root }
    }

    Component {
        id: keybindingsPage
        KeybindingsPage { app: root }
    }

    Component {
        id: autostartPage
        AutostartPage { app: root }
    }

    Component {
        id: programsPage
        ProgramsPage { app: root }
    }

    Component {
        id: environmentPage
        EnvironmentPage { app: root }
    }

    Component {
        id: monitorsPage
        MonitorsPage { app: root }
    }

    Component {
        id: lockscreenPage
        LockscreenPage { app: root }
    }

    Component {
        id: rulesPage
        RulesPage { app: root }
    }

    Component {
        id: notificationsPage
        NotificationsPage { app: root }
    }

    Component {
        id: screenCapturingPage
        ScreenCapturingPage { app: root }
    }
}
