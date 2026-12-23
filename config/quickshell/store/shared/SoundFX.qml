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
        id: buttonpressEffect
        source: root.soundDir + "buttonpress.mp3"
        volume: root.volume
    }

    SoundEffect {
        id: eventtimetableEffect
        source: root.soundDir + "eventtimetable.mp3"
        volume: root.volume
    }

    SoundEffect {
        id: keypressEffect
        source: root.soundDir + "keypress.mp3"
        volume: root.volume
    }

    SoundEffect {
        id: lowbatteryEffect
        source: root.soundDir + "lowbattery.mp3"
        volume: root.volume
    }

    SoundEffect {
        id: notificationEffect
        source: root.soundDir + "notification.mp3"
        volume: root.volume
    }

    SoundEffect {
        id: radiotoggleEffect
        source: root.soundDir + "radiotoggle.mp3"
        volume: root.volume
    }

    SoundEffect {
        id: tabselectEffect
        source: root.soundDir + "tabselect.mp3"
        volume: root.volume
    }

    SoundEffect {
        id: toggleoffEffect
        source: root.soundDir + "toggleoff.mp3"
        volume: root.volume
    }

    SoundEffect {
        id: toggleonEffect
        source: root.soundDir + "toggleon.mp3"
        volume: root.volume
    }

    function effectFor(name) {
        switch (String(name)) {
        case "buttonpress": return buttonpressEffect;
        case "eventtimetable": return eventtimetableEffect;
        case "keypress": return keypressEffect;
        case "lowbattery": return lowbatteryEffect;
        case "notification": return notificationEffect;
        case "radiotoggle": return radiotoggleEffect;
        case "tabselect": return tabselectEffect;
        case "toggleoff": return toggleoffEffect;
        case "toggleon": return toggleonEffect;
        }
        return null;
    }

    // Instantiating the singleton and touching every effect lets QSoundEffect
    // decode the clips before the first user interaction.
    function preload() {
        return root.enabled;
    }

    function play(name) {
        if (!root.enabled || root.volume <= 0.0001)
            return;
        const effect = root.effectFor(name);
        if (!effect || effect.status === SoundEffect.Error)
            return;
        effect.stop();
        effect.play();
    }

    function button() {
        root.play("buttonpress");
    }

    function key() {
        const now = Date.now();
        if (root.lastKeyMs > 0 && now - root.lastKeyMs < 22)
            return;
        root.lastKeyMs = now;
        root.play("keypress");
    }

    function tab() {
        root.play("tabselect");
    }

    function toggle(checked) {
        root.play(checked ? "toggleon" : "toggleoff");
    }

    function radio() {
        root.play("radiotoggle");
    }

    // Notification sounds are chosen by app/source:
    // Battery low warnings get lowbattery, calendar events/timetable reminders
    // get eventtimetable, everything else gets the generic notification chime.
    function notify(appName, summary) {
        const app = String(appName || "").toLowerCase();
        const text = String(summary || "").toLowerCase();
        if (app.indexOf("battery") !== -1 || text.indexOf("low battery") !== -1)
            root.play("lowbattery");
        else if (app.indexOf("calendar") !== -1)
            root.play("eventtimetable");
        else
            root.play("notification");
    }
}
