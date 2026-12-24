pragma Singleton
import QtQuick
import QtMultimedia
import Quickshell
import Quickshell.Io

// Shared UI sound effects for every cyan1de native app.
//
// The clips live in ~/.config/quickshell/shared/sfx and are decoded once per
// process through QtMultimedia SoundEffect, which keeps click feedback
// low-latency and supports simultaneous sounds. Live settings come from
// settings.json -> effects.uiSounds / effects.uiSoundVolume.
Item {
    id: root

    readonly property string home: Quickshell.env("HOME") || ""
    readonly property string soundDir: root.home
        + "/.config/quickshell/shared/sfx/"

    property var settings: ({})
    property bool enabled: true
    property real volume: 0.8
    property real lastKeyMs: 0
    property real lastBackspaceMs: 0
    property real lastWorkspaceMs: 0
    property int sliderSnapVoiceIndex: 0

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

    SoundEffect {
        id: genericButtonPressEffect
        source: root.soundDir + "genericbuttonpress.wav"
        volume: root.volume
    }

    SoundEffect {
        id: typeEffect
        source: root.soundDir + "type.wav"
        volume: root.volume
    }

    SoundEffect {
        id: backspaceEffect
        source: root.soundDir + "backspace.wav"
        volume: root.volume
    }

    SoundEffect {
        id: tabSelectEffect
        source: root.soundDir + "tabselect.wav"
        volume: root.volume
    }

    SoundEffect {
        id: toggleOnEffect
        source: root.soundDir + "toggleon-and-enter.wav"
        volume: root.volume
    }

    SoundEffect {
        id: toggleOffEffect
        source: root.soundDir + "toggleoff.wav"
        volume: root.volume
    }

    SoundEffect {
        id: checkUncheckEffect
        source: root.soundDir + "checkuncheck.wav"
        volume: root.volume
    }

    SoundEffect {
        id: applyEffect
        source: root.soundDir + "apply.wav"
        volume: root.volume
    }

    SoundEffect {
        id: topbarPopupOpenEffect
        source: root.soundDir + "topbarpopupopen.wav"
        volume: root.volume
    }

    SoundEffect {
        id: calendarTimetableEffect
        source: root.soundDir + "calendartimetable.wav"
        volume: root.volume
    }

    SoundEffect {
        id: notificationEffect
        source: root.soundDir + "notification.wav"
        volume: root.volume
    }

    SoundEffect {
        id: lowBatteryEffect
        source: root.soundDir + "lowbattery.mp3"
        volume: root.volume
    }

    SoundEffect {
        id: lockEffect
        source: root.soundDir + "lock.wav"
        volume: root.volume
    }

    SoundEffect {
        id: unlockEffect
        source: root.soundDir + "unlock.wav"
        volume: root.volume
    }

    SoundEffect {
        id: wrongPasswordEffect
        source: root.soundDir + "passwordwrong.wav"
        volume: root.volume
    }

    SoundEffect {
        id: openCloseAppletEffect
        source: root.soundDir + "opencloseqsapplet.wav"
        volume: root.volume
    }

    // A small voice pool for the quick slider tick: snapping while dragging
    // can start a new tick before the previous 88 ms clip has finished. Each
    // voice plays independently so a new snap never cuts the previous one off.
    SoundEffect {
        id: sliderSnapEffect0
        source: root.soundDir + "slidersnap.wav"
        volume: root.volume
    }

    SoundEffect {
        id: sliderSnapEffect1
        source: root.soundDir + "slidersnap.wav"
        volume: root.volume
    }

    SoundEffect {
        id: sliderSnapEffect2
        source: root.soundDir + "slidersnap.wav"
        volume: root.volume
    }

    SoundEffect {
        id: sliderSnapEffect3
        source: root.soundDir + "slidersnap.wav"
        volume: root.volume
    }

    SoundEffect {
        id: sliderSnapEffect4
        source: root.soundDir + "slidersnap.wav"
        volume: root.volume
    }

    SoundEffect {
        id: sliderSnapEffect5
        source: root.soundDir + "slidersnap.wav"
        volume: root.volume
    }

    SoundEffect {
        id: workspaceSwitchEffect
        source: root.soundDir + "workspaceswitch.wav"
        volume: root.volume
    }

    function effectFor(name) {
        switch (String(name)) {
        case "genericbuttonpress": return genericButtonPressEffect;
        case "type": return typeEffect;
        case "backspace": return backspaceEffect;
        case "tabselect": return tabSelectEffect;
        case "toggleon": return toggleOnEffect;
        case "toggleoff": return toggleOffEffect;
        case "checkuncheck": return checkUncheckEffect;
        case "apply": return applyEffect;
        case "topbarpopupopen": return topbarPopupOpenEffect;
        case "calendartimetable": return calendarTimetableEffect;
        case "notification": return notificationEffect;
        case "lowbattery": return lowBatteryEffect;
        case "lock": return lockEffect;
        case "unlock": return unlockEffect;
        case "passwordwrong": return wrongPasswordEffect;
        case "opencloseqsapplet": return openCloseAppletEffect;
        case "slidersnap": return sliderSnapEffect0;
        case "workspaceswitch": return workspaceSwitchEffect;
        }
        return null;
    }

    // Instantiating the singleton and touching every effect lets QSoundEffect
    // decode the clips before the first user interaction.
    function preload() {
        return root.enabled;
    }

    function playSliderSnap() {
        if (!root.enabled || root.volume <= 0.0001)
            return;
        const voices = [
            sliderSnapEffect0, sliderSnapEffect1, sliderSnapEffect2,
            sliderSnapEffect3, sliderSnapEffect4, sliderSnapEffect5
        ];
        const count = voices.length;
        for (let i = 0; i < count; i++) {
            const idx = (root.sliderSnapVoiceIndex + i) % count;
            const voice = voices[idx];
            if (voice && voice.status !== SoundEffect.Error
                    && !voice.playing) {
                root.sliderSnapVoiceIndex = (idx + 1) % count;
                voice.play();
                return;
            }
        }
        // Every voice is busy (an extremely fast drag): recycle the oldest
        // voice in round-robin order rather than stopping all sound.
        const fallback = voices[root.sliderSnapVoiceIndex % count];
        root.sliderSnapVoiceIndex = (root.sliderSnapVoiceIndex + 1) % count;
        if (!fallback || fallback.status === SoundEffect.Error)
            return;
        fallback.stop();
        fallback.play();
    }

    function play(name) {
        if (!root.enabled || root.volume <= 0.0001)
            return;
        if (String(name) === "slidersnap") {
            root.playSliderSnap();
            return;
        }
        const effect = root.effectFor(name);
        if (!effect || effect.status === SoundEffect.Error)
            return;
        effect.stop();
        effect.play();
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
        if (app.indexOf("battery") !== -1 || text.indexOf("low battery") !== -1)
            root.play("lowbattery");
        else if (app.indexOf("calendar") !== -1 || app.indexOf("timetable") !== -1)
            root.play("calendartimetable");
        else
            root.play("notification");
    }
}
