pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Shared UI sound effects for every cyan1de native app.
//
// The clips live in ~/.config/quickshell/shared/sfx and are played through
// PipeWire's lightweight `pw-play` client. Avoiding QtMultimedia here is
// deliberate: importing QtMultimedia pulls the FFmpeg plugin and the GPU
// driver stack (NVIDIA/LLVM/Mesa) into every Quickshell process, adding
// hundreds of megabytes of RSS before a window even opens. pw-play is a short
// detached process, mixes overlapping sounds naturally and costs no resident
// memory between clicks.
Item {
    id: root

    readonly property string home: Quickshell.env("HOME") || ""
    readonly property string soundDir: root.home
        + "/.config/quickshell/shared/sfx/"
    readonly property string player: "pw-play"

    property var settings: ({})
    property bool enabled: true
    property real volume: 0.8
    property real lastKeyMs: 0
    property real lastBackspaceMs: 0
    property real lastWorkspaceMs: 0

    function loadSettings() {
        let text = "";
        try {
            text = settingsFile.text();
        } catch (e) {
            text = "";
        }
        try {
            const parsed = text ? JSON.parse(text) : ({});
            root.settings = parsed && typeof parsed === "object" ? parsed : ({});
        } catch (e) {
            root.settings = ({});
        }

        const fx = root.settings.effects || ({});
        root.enabled = fx.uiSounds !== false;
        const rawVolume = fx.uiSoundVolume;
        const parsedVolume = rawVolume === undefined || rawVolume === null
            || rawVolume === ""
            ? 80 : Number(rawVolume);
        root.volume = isFinite(parsedVolume)
            ? Math.max(0, Math.min(1, parsedVolume / 100)) : 0.8;
    }

    property FileView settingsFile: FileView {
        id: settingsReader
        path: root.home + "/.config/quickshell/settings.json"
        watchChanges: true
        preload: true
        blockLoading: true
        printErrors: false
        onFileChanged: settingsReader.reload()
        onLoaded: root.loadSettings()
        onLoadFailed: root.loadSettings()
    }

    function fileFor(name) {
        switch (String(name)) {
        case "genericbuttonpress": return "genericbuttonpress.wav";
        case "type": return "type.wav";
        case "backspace": return "backspace.wav";
        case "tabselect": return "tabselect.wav";
        case "toggleon": return "toggleon-and-enter.wav";
        case "toggleoff": return "toggleoff.wav";
        case "checkuncheck": return "checkuncheck.wav";
        case "apply": return "apply.wav";
        case "topbarpopupopen": return "topbarpopupopen.wav";
        case "calendartimetable": return "calendartimetable.wav";
        case "notification": return "notification.wav";
        case "lowbattery": return "lowbattery.mp3";
        case "lock": return "lock.wav";
        case "unlock": return "unlock.wav";
        case "passwordwrong": return "passwordwrong.wav";
        case "passwordprompt": return "passwordprompt.wav";
        case "devicein": return "devicein.wav";
        case "deviceout": return "deviceout.wav";
        case "opencloseqsapplet": return "opencloseqsapplet.wav";
        case "slidersnap": return "slidersnap.wav";
        case "workspaceswitch": return "workspaceswitch.wav";
        }
        return "";
    }

    function playFile(name, forceVolume) {
        if (!root.enabled)
            return;
        const vol = forceVolume === undefined ? root.volume : forceVolume;
        if (vol <= 0.0001)
            return;
        const file = root.fileFor(name);
        if (file.length === 0)
            return;
        Quickshell.execDetached([
            root.player,
            "--latency", "25ms",
            "--volume", String(Math.max(0, Math.min(1, vol))),
            root.soundDir + file
        ]);
    }

    // Kept for API compatibility; nothing needs pre-decoding now.
    function preload() {
        return root.enabled;
    }

    function play(name) {
        root.playFile(name);
    }

    function playSliderSnap() {
        root.playFile("slidersnap");
    }

    function button() {
        root.play("genericbuttonpress");
    }

    function key() {
        const now = Date.now();
        if (root.lastKeyMs > 0 && now - root.lastKeyMs < 22)
            return;
        root.lastKeyMs = now;
        root.play("type");
    }

    function backspace() {
        const now = Date.now();
        if (root.lastBackspaceMs > 0 && now - root.lastBackspaceMs < 22)
            return;
        root.lastBackspaceMs = now;
        root.play("backspace");
    }

    // Enter/Return confirmation shares the toggle-on clip.
    function enter() {
        root.play("toggleon");
    }

    function tab() {
        root.play("tabselect");
    }

    function toggle(checked) {
        root.play(checked ? "toggleon" : "toggleoff");
    }

    function radio() {
        root.play("checkuncheck");
    }

    function apply() {
        root.play("apply");
    }

    function topbarPopupOpen() {
        root.play("topbarpopupopen");
    }

    function timetable() {
        root.play("calendartimetable");
    }

    function lock() {
        root.play("lock");
    }

    function unlock() {
        root.play("unlock");
    }

    function wrongPassword() {
        root.play("passwordwrong");
    }

    function passwordPrompt() {
        root.play("passwordprompt");
    }

    function openCloseApplet() {
        root.play("opencloseqsapplet");
    }

    function sliderSnap() {
        root.play("slidersnap");
    }

    function workspaceSwitch() {
        const now = Date.now();
        if (root.lastWorkspaceMs > 0 && now - root.lastWorkspaceMs < 60)
            return;
        root.lastWorkspaceMs = now;
        root.play("workspaceswitch");
    }

    // Notification sounds are chosen by app/source:
    // Battery low warnings get lowbattery, calendar/timetable events get
    // calendartimetable, everything else gets the generic notification chime.
    function notify(appName, summary) {
        const app = String(appName || "").toLowerCase();
        const text = String(summary || "").toLowerCase();
        if (app === "cyan1de devices")
            root.play(text.indexOf("removed") !== -1 ? "deviceout" : "devicein");
        else if (app.indexOf("battery") !== -1 || text.indexOf("low battery") !== -1)
            root.play("lowbattery");
        else if (app.indexOf("calendar") !== -1 || app.indexOf("timetable") !== -1)
            root.play("calendartimetable");
        else
            root.play("notification");
    }
}
