pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris

// Shared live audio-beat service.
//
// Watches MPRIS for a *playing* Spotify or Apple Music player. The topbar
// shell marks this singleton as `owner`, which runs a single tiny raw-output
// cava reader against the default PipeWire monitor and publishes the smoothed
// envelope to a runtime state file. Other cyan1de processes (settings, OSD,
// store) only watch that file, so there is never more than one capture
// process. The reader is killed immediately when playback pauses/stops,
// motion is disabled, or the topbar reloads.
//
// cava emits 16 mono frequency bands at 30 Hz as `a;b;c;...;` lines. We fold
// those into bass/mid/high levels plus a fast-attack, smooth-decay beat
// envelope and a beat-driven wave phase shared by every M3E wavy control.
QtObject {
    id: root

    readonly property string home: Quickshell.env("HOME") || ""
    readonly property string cavaConfig: home
        + "/.config/quickshell/shared/cava-beat.conf"
    readonly property string statePath: {
        const runtime = Quickshell.env("XDG_RUNTIME_DIR") || "";
        return runtime
            ? runtime + "/cyan1de-audio-beat.json"
            : "/tmp/cyan1de-audio-beat.json";
    }

    // Only the topbar shell sets this true so one cava process is shared by
    // every config process instead of one reader per panel.
    property bool owner: false
    // Non-owner processes only watch the shared state file while a visible
    // wavy control actually needs live beat values.
    property int stateObservers: 0
    property bool sharedActive: false

    // --- Reduced motion / performance settings ---------------------------
    property var settings: ({})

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

    readonly property bool reducedMotion: !!(root.settings.reducedMotion === true
        || (root.settings.effects
            && root.settings.effects.reducedMotion === true)
        || (root.settings.accessibility
            && (root.settings.accessibility.reducedMotion === true
                || root.settings.accessibility.reduceMotion === true)))
    readonly property bool performanceMode:
        !!(root.settings.performanceMode === true
            || (root.settings.effects
                && root.settings.effects.performanceMode === true)
            || (root.settings.accessibility
                && root.settings.accessibility.performanceMode === true))
    readonly property bool motionOff: root.reducedMotion || root.performanceMode

    // Settings > Effects > Beat effects. The main switch gates every beat
    // reaction (progress bars, M3 shapes and edge ribbons); the second switch
    // only gates the optional edge ribbons. Legacy spotifyEdgeWaves is honored
    // as the edge-wave value when the new key is absent.
    // Beat effects belong to the M3 Expressive design. Until settings load,
    // assume Expressive so the initial capture decision is harmless.
    readonly property bool expressiveStyle: {
        const style = root.settings ? root.settings.uiStyle : "";
        return style === undefined || style === ""
            || style === "m3_expressive";
    }
    readonly property bool beatEffectsEnabled: {
        const fx = root.settings.effects;
        return !(fx && fx.beatEffects === false);
    }
    readonly property bool edgeWavesEnabled: {
        const fx = root.settings.effects || ({});
        if (fx.beatEdgeWaves !== undefined)
            return fx.beatEdgeWaves !== false;
        return fx.spotifyEdgeWaves !== false;
    }
    readonly property bool beatActive: root.isBeatSourcePlaying
        && root.expressiveStyle && root.beatEffectsEnabled && !root.motionOff

    // --- MPRIS source detection ------------------------------------------
    readonly property var playerValues: {
        const model = Mpris.players;
        return model ? model.values : [];
    }

    function classifyPlayer(player) {
        if (!player)
            return "";
        const identity = String(player.identity || "").toLowerCase();
        const desktop = String(player.desktopEntry || "").toLowerCase();
        const dbus = String(player.dbusName || "").toLowerCase();
        const track = String(player.trackTitle || "").toLowerCase();
        const app = [identity, desktop, dbus].join(" ");
        const browser = /firefox|chrome|chromium|brave|edge|vivaldi|opera|zen|librewolf/.test(app);

        // Spotify family: spotify, spotifyd, ncspot, or any MPRIS identity /
        // desktop entry containing spotify.
        if (/spotify|ncspot/.test(app))
            return "spotify";

        // Browsers expose the active page in MPRIS metadata (xesam:url), so
        // Firefox/Chrome playing the Spotify web player is detected as
        // Spotify without mistaking other browser tabs for it.
        let metadata = ({});
        try {
            metadata = player.metadata || ({});
        } catch (e) {
            metadata = ({});
        }
        const pageUrl = String(metadata["xesam:url"] || "").toLowerCase();
        if (browser) {
            if (/^https?:\/\/(open\.)?spotify\.com([/:?#]|$)/.test(pageUrl))
                return "spotify";
            if (/^https?:\/\/(geo\.)?music\.apple\.com([/:?#]|$)/.test(pageUrl))
                return "applemusic";
        }

        // Apple Music family: Apple Music, AppleMusic, Cider, apple-music.
        // For browsers only the application identity counts, so a YouTube
        // video whose title mentions Apple Music is never mistaken for it.
        const appleHay = browser ? app : (app + " " + track);
        if (/apple[-_ ]?music|applemusic|cider/.test(appleHay))
            return "applemusic";

        return "";
    }

    readonly property string activeBeatSource: {
        if (!root.owner)
            return root.sharedActive ? "shared" : "";
        const players = root.playerValues || [];
        let spotify = false;
        let apple = false;
        for (let i = 0; i < players.length; i++) {
            const p = players[i];
            if (!p || p.isPlaying !== true)
                continue;
            const kind = root.classifyPlayer(p);
            if (kind === "spotify")
                spotify = true;
            else if (kind === "applemusic")
                apple = true;
        }
        return spotify ? "spotify" : (apple ? "applemusic" : "");
    }

    readonly property bool isSpotifyPlaying: root.activeBeatSource === "spotify"
    readonly property bool isAppleMusicPlaying: root.activeBeatSource === "applemusic"
    readonly property bool isBeatSourcePlaying: root.activeBeatSource !== ""

    readonly property bool captureWanted: root.owner
        && root.beatActive && !root.cavaProcessFailed

    // --- Real-time envelope ----------------------------------------------
    property real beatLevel: 0
    property real bass: 0
    property real mid: 0
    property real high: 0
    property real kick: 0
    property real phase: 0
    property real lowFast: 0
    property real slowBaseline: 0
    property real prevLowFast: 0
    property real fluxPeak: 0.12
    property real energyPeak: 0.35
    property real lastFrameMs: 0
    property real lastPublishMs: 0
    property bool cavaProcessFailed: false
    property int restartAttempts: 0

    function clamp01(v) {
        return Math.max(0, Math.min(1, Number(v) || 0));
    }

    function resetBeat() {
        root.beatLevel = 0;
        root.bass = 0;
        root.mid = 0;
        root.high = 0;
        root.kick = 0;
        root.phase = 0;
        root.lowFast = 0;
        root.slowBaseline = 0;
        root.prevLowFast = 0;
        root.fluxPeak = 0.12;
        root.energyPeak = 0.35;
        root.lastFrameMs = 0;
    }

    // Shared state written by the owning topbar process and watched by the
    // other panel processes. The file is tiny (~150 bytes) and only touched
    // while a Spotify/Apple Music track is actually playing.
    function stateText(active) {
        return JSON.stringify({
            active: active === true,
            beat: Math.round(root.beatLevel * 10000) / 10000,
            bass: Math.round(root.bass * 10000) / 10000,
            mid: Math.round(root.mid * 10000) / 10000,
            high: Math.round(root.high * 10000) / 10000,
            kick: Math.round(root.kick * 10000) / 10000,
            phase: Math.round(root.phase * 10000) / 10000
        });
    }

    function publishState(force) {
        if (!root.owner)
            return;
        const now = Date.now();
        if (!force && now - root.lastPublishMs < 30)
            return;
        root.lastPublishMs = now;
        root.stateWriter.setText(root.stateText(root.captureWanted));
    }

    function consumeSharedState() {
        if (root.owner)
            return;
        let text = "";
        try {
            text = stateReader.text();
        } catch (e) {
            return;
        }
        if (!text)
            return;
        try {
            const d = JSON.parse(text);
            if (!d || d.active !== true) {
                root.sharedActive = false;
                root.resetBeat();
                return;
            }
            root.sharedActive = true;
            root.beatLevel = root.clamp01(d.beat);
            root.bass = root.clamp01(d.bass);
            root.mid = root.clamp01(d.mid);
            root.high = root.clamp01(d.high);
            root.kick = root.clamp01(d.kick);
            root.phase = Number(d.phase) || 0;
        } catch (e) {
            // Mid-write read: wait for the next frame to overwrite cleanly.
        }
    }

    property FileView stateReader: FileView {
        id: stateReader
        path: root.statePath
        // The owning topbar process writes this file; watching it there would
        // wake the owner on every frame it publishes. Other processes only
        // subscribe while a visible WavyProgress requests live beat data.
        watchChanges: !root.owner && root.stateObservers > 0
        preload: true
        blockLoading: true
        printErrors: false
        onFileChanged: {
            stateReader.reload();
            root.consumeSharedState();
        }
        onLoaded: if (!root.owner) root.consumeSharedState()
        onLoadFailed: if (!root.owner) {
            root.sharedActive = false;
            root.resetBeat();
        }
    }

    function addBeatObserver() {
        root.stateObservers++;
        if (!root.owner && root.stateObservers === 1) {
            stateReader.reload();
            stateReader.waitForJob();
            root.consumeSharedState();
        }
    }

    function removeBeatObserver() {
        root.stateObservers = Math.max(0, root.stateObservers - 1);
        if (!root.owner && root.stateObservers === 0) {
            root.sharedActive = false;
            root.resetBeat();
        }
    }
    onStateObserversChanged: {
        if (!root.owner && root.stateObservers > 0) {
            stateReader.reload();
            root.consumeSharedState();
        }
    }

    property FileView stateWriter: FileView {
        id: stateWriter
        path: root.statePath
        blockWrites: false
        atomicWrites: false
        printErrors: false
    }

    function averageRange(values, start, end) {
        if (end <= start)
            return 0;
        let sum = 0;
        for (let i = start; i < end; i++)
            sum += values[i] || 0;
        return sum / (end - start);
    }

    function consumeFrame(line) {
        if (!root.captureWanted)
            return;

        const raw = String(line || "").trim();
        if (!raw)
            return;

        const parts = raw.split(";");
        const values = [];
        for (let i = 0; i < parts.length; i++) {
            const token = parts[i].trim();
            if (!token.length)
                continue;
            const v = Number(token);
            if (isFinite(v))
                values.push(root.clamp01(v / 100));
        }
        if (values.length < 4)
            return;

        // A valid frame means the reader recovered; allow future restarts.
        root.restartAttempts = 0;

        const n = values.length;
        // The first four bands span roughly 35-155 Hz, i.e. the kick/sub
        // range where heavy tracks pile up energy.
        const lowEnd = Math.min(n, Math.max(3, Math.round(n * 0.25)));
        const midEnd = Math.min(n, Math.max(lowEnd + 2, Math.round(n * 0.56)));

        let lowSum = 0;
        let lowWeight = 0;
        for (let i = 0; i < lowEnd; i++) {
            const w = 1.0 - (i / (lowEnd * 1.7));
            lowSum += values[i] * w;
            lowWeight += w;
        }
        const lowAvg = lowWeight > 0 ? lowSum / lowWeight : 0;
        const lowMax = Math.max(values[0] || 0,
            (values[1] || 0) * 0.95,
            (values[2] || 0) * 0.85,
            (values[3] || 0) * 0.7);
        const bassRaw = root.clamp01(lowAvg * 0.58 + lowMax * 0.54);
        const midRaw = root.clamp01(root.averageRange(values, lowEnd, midEnd));
        const highRaw = root.clamp01(root.averageRange(values, midEnd, n));

        const now = Date.now();
        const dt = root.lastFrameMs > 0
            ? Math.max(0.004, Math.min(0.1, (now - root.lastFrameMs) / 1000))
            : 1 / 33;
        root.lastFrameMs = now;

        // Smooth band readings for the ribbon/noise visuals.
        root.bass += (bassRaw - root.bass) * Math.min(1, dt * 20);
        root.mid += (midRaw - root.mid) * Math.min(1, dt * 18);
        root.high += (highRaw - root.high) * Math.min(1, dt * 16);

        // Fast low-end follower (~35 ms) with a rolling slow baseline
        // (~1.1 s). delta/flux isolates rhythmic kicks even when a dense track
        // keeps the low end loud continuously.
        root.lowFast += (bassRaw - root.lowFast) * (1 - Math.exp(-dt * 26));
        root.slowBaseline += (root.lowFast - root.slowBaseline)
            * (1 - Math.exp(-dt * 0.85));
        const delta = Math.max(0, root.lowFast - root.slowBaseline);
        const rise = Math.max(0, root.lowFast - root.prevLowFast);
        root.prevLowFast = root.lowFast;
        const flux = delta + rise * 0.42;

        // Responsive rolling flux peak with gradual decay gives dense/loud
        // tracks adaptive headroom instead of pegging against a fixed ceiling.
        root.fluxPeak = Math.max(flux, root.fluxPeak * Math.exp(-dt * 0.34));
        root.fluxPeak = Math.max(0.04, Math.min(1.0, root.fluxPeak));

        // Gentle noise gate + rolling-peak normalization -> 0..1 transient.
        const pulse = root.clamp01(
            (flux - root.fluxPeak * 0.055)
            / (root.fluxPeak * 0.88 + 0.025));
        const shapedPulse = Math.pow(pulse, 0.86);

        // Separate rolling energy peak gives a controlled non-saturated floor
        // so the groove keeps breathing room between hits instead of maxing.
        root.energyPeak = Math.max(root.lowFast,
            root.energyPeak * Math.exp(-dt * 0.22));
        root.energyPeak = Math.max(0.16, Math.min(1.0, root.energyPeak));
        const energyNorm = root.clamp01(root.lowFast / root.energyPeak);
        const floor = 0.12 + 0.18 * energyNorm;
        const target = root.clamp01(floor
            + shapedPulse * (0.94 - floor));

        const previousLevel = root.beatLevel;
        if (target > previousLevel) {
            // Fast attack on kicks/accents.
            root.beatLevel += (target - previousLevel) * Math.min(1, dt * 40);
            root.kick = Math.max(root.kick,
                root.clamp01(shapedPulse * 1.08
                    + (target - previousLevel) * 0.35));
        } else {
            // Smooth decay back toward the controlled energy floor so waves
            // visibly dip between beats on densely mixed tracks.
            root.beatLevel += (target - previousLevel) * Math.min(1, dt * 8.6);
        }
        root.beatLevel = root.clamp01(root.beatLevel);
        root.kick = root.clamp01(root.kick * Math.exp(-dt * 10.5));
        root.phase = (root.phase
            + dt * (3.8 + root.beatLevel * 6.4)) % (Math.PI * 2);

        if (root.owner)
            root.publishState(false);
    }

    function syncCapture() {
        if (root.captureWanted) {
            if (!root.cavaProcess.running) {
                root.restartAttempts = 0;
                root.cavaProcess.running = true;
            }
        } else {
            if (root.cavaProcess.running)
                root.cavaProcess.running = false;
            root.resetBeat();
            if (root.owner)
                root.publishState(true);
            if (!root.isBeatSourcePlaying)
                root.cavaProcessFailed = false;
        }
    }

    onCaptureWantedChanged: root.syncCapture()
    onOwnerChanged: {
        if (root.owner)
            root.sharedActive = false;
        root.syncCapture();
        if (root.owner) {
            root.loadSettings();
            root.publishState(true);
        }
    }

    Component.onCompleted: {
        root.loadSettings();
        if (root.owner)
            root.publishState(true);
        root.syncCapture();
    }

    Component.onDestruction: {
        if (root.owner)
            root.stateWriter.setText(root.stateText(false));
    }

    property Process cavaProcess: Process {
        command: ["cava", "-p", root.cavaConfig]
        running: false

        stdout: SplitParser {
            onRead: function(line) {
                root.consumeFrame(line);
            }
        }

        stderr: SplitParser {
            onRead: function(line) {
                // cava prints diagnostics to stderr; keep them out of stdout.
                if (line && line.indexOf("No such") >= 0)
                    root.cavaProcessFailed = true;
            }
        }

        onExited: function(exitCode, exitStatus) {
            if (!root.captureWanted)
                return;
            // Unexpected exit while capture is still wanted: try a couple of
            // times, then settle idle instead of spinning up processes.
            if (root.restartAttempts < 2) {
                root.restartAttempts++;
                Qt.callLater(function() {
                    if (root.captureWanted && !root.cavaProcess.running)
                        root.cavaProcess.running = true;
                });
            } else {
                root.cavaProcessFailed = true;
                root.resetBeat();
                if (root.owner)
                    root.publishState(true);
            }
        }
    }
}
