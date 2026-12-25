import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import "shared"

// Compact MPRIS controller shown at the bottom of the calendar popup.
// Any player publishing MPRIS metadata works: local files in VLC/mpv,
// YouTube tabs in the browser, Spotify, etc.
ColumnLayout {
    id: root

    property bool active: true
    property var player: null
    property string title: ""
    property string subtitle: ""
    readonly property string artworkHelper: (Quickshell.env("HOME") || "")
        + "/.config/quickshell/topbar/artwork-cache.sh"
    property string artUrl: ""
    property string artSource: ""
    property string artResolvedKey: ""
    property string artTrackKey: ""
    property string artTrackTitle: ""
    property string artTrackArtist: ""
    property string artStaleDirectUrl: ""
    property string artLastDirectUrl: ""
    property int artRevision: 0
    property string artDownloadUrl: ""
    property int artDownloadRevision: -1
    property int artSearchRevision: -1
    property bool playing: false
    property real position: 0
    property real length: 0
    // Some players (notably Firefox for YouTube) claim CanSeek but silently
    // ignore Seek/SetPosition and expose no duration. Only allow scrubbing
    // when a real duration exists, otherwise wheel input just fires no-ops.
    property bool seekEnabled: root.player && root.player.canSeek
        && root.hasDuration
    // Browsers often publish no mpris:length. In that case Quickshell reports
    // length == position, so a plain position/length calculation would pin the
    // bar to the end. Treat that as indeterminate instead.
    property bool hasDuration: root.player && root.player.lengthSupported
        && root.length > 0
    property real progress: 0
    readonly property bool softwareRenderer:
        (Quickshell.env("QT_QUICK_BACKEND") || "") === "software"
    property real wheelRemainder: 0
    property bool dragging: false
    property real dragProgress: 0
    property bool seekHold: false
    property var trackId: null
    property real pressProgress: 0

    spacing: 9
    visible: Theme.calendarMedia

    function normalizeArtUrl(value) {
        const raw = String(value || "").trim();
        if (!raw)
            return "";
        if (/^(https?:|file:|qrc:|data:|image:)/i.test(raw))
            return raw;
        if (raw.charAt(0) === "/")
            return "file://" + raw;
        return raw;
    }

    function artUrlForPlayer(p) {
        if (!p)
            return "";
        let url = "";
        try {
            url = p.trackArtUrl || "";
        } catch (e) {
            url = "";
        }
        if (!url) {
            try {
                const meta = p.metadata || ({});
                url = meta["mpris:artUrl"] || meta["artUrl"]
                    || meta["xesam:artUrl"] || "";
            } catch (e) {
                url = "";
            }
        }
        return root.normalizeArtUrl(url);
    }

    function derivedThumbnailFor(p) {
        if (!p)
            return "";
        try {
            const meta = p.metadata || ({});
            const page = String(meta["xesam:url"] || "");
            const match = page.match(
                /(?:youtube\.com\/watch\?[^#]*?[?&]v=|youtu\.be\/|youtube\.com\/shorts\/|youtube\.com\/embed\/)([A-Za-z0-9_-]{11})/i);
            if (match)
                return "https://i.ytimg.com/vi/" + match[1] + "/hqdefault.jpg";
        } catch (e) {
            return "";
        }
        return "";
    }

    function findArtworkFor(chosen) {
        if (!chosen)
            return "";
        const direct = root.artUrlForPlayer(chosen);
        if (direct)
            return direct;

        const derived = root.derivedThumbnailFor(chosen);
        if (derived)
            return derived;

        // Only borrow artwork from another MPRIS player when it is actively
        // playing the exact same track. Never pull in a paused player's
        // leftover cover during a track transition.
        const players = Mpris.players.values || [];
        const title = String(chosen.trackTitle || "").trim().toLowerCase();
        const artist = String(chosen.trackArtist || "").trim().toLowerCase();
        if (title.length === 0)
            return "";
        for (let i = 0; i < players.length; i++) {
            const p = players[i];
            if (!p || p === chosen || p.isPlaying !== true)
                continue;
            const pTitle = String(p.trackTitle || "").trim().toLowerCase();
            if (pTitle !== title)
                continue;
            const pArtist = String(p.trackArtist || "").trim().toLowerCase();
            if (artist.length > 0 && pArtist.length > 0 && pArtist !== artist)
                continue;
            const url = root.artUrlForPlayer(p);
            if (url)
                return url;
        }
        return "";
    }

    function searchQueryFor(chosen) {
        if (!chosen)
            return { title: "", artist: "" };
        let title = String(chosen.trackTitle || "").trim();
        let artist = String(chosen.trackArtist || "").trim();
        if (!artist && chosen.trackArtists
            && chosen.trackArtists.length > 0)
            artist = String(chosen.trackArtists[0] || "").trim();
        // Firefox Spotify Web packs "Track • Artist, Artist" into xesam:title.
        const separator = title.indexOf(" • ");
        if (separator > 0) {
            const left = title.slice(0, separator).trim();
            const right = title.slice(separator + 3).trim();
            title = left;
            if (!artist)
                artist = right;
        }
        return { title: title, artist: artist };
    }

    function stopArtProcesses() {
        if (artDownloadProcess.running)
            artDownloadProcess.running = false;
        if (artSearchProcess.running)
            artSearchProcess.running = false;
        root.artDownloadRevision = -1;
        root.artSearchRevision = -1;
        root.artDownloadUrl = "";
    }

    function startArtworkFetch(url, revision) {
        if (/^https?:\/\//i.test(url)) {
            Qt.callLater(function () {
                if (!root.active || revision !== root.artRevision
                        || root.artUrl !== url)
                    return;
                root.artDownloadUrl = url;
                root.artDownloadRevision = revision;
                artDownloadProcess.command = ["sh", root.artworkHelper,
                    "url", url, root.artTrackTitle, root.artTrackArtist];
                artDownloadProcess.running = false;
                artDownloadProcess.running = true;
            });
        } else {
            Qt.callLater(function () {
                if (root.active && revision === root.artRevision)
                    root.artSource = url;
            });
        }
    }

    function startArtworkSearch(title, artist, revision) {
        Qt.callLater(function () {
            if (!root.active || revision !== root.artRevision)
                return;
            root.artSearchRevision = revision;
            artSearchProcess.command = ["sh", root.artworkHelper,
                "search", title, artist || "", root.artUrl || ""];
            artSearchProcess.running = false;
            artSearchProcess.running = true;
        });
    }

    function clearArtworkNow() {
        if (artRecheck250)
            artRecheck250.stop();
        if (artRecheck800)
            artRecheck800.stop();
        root.stopArtProcesses();
        root.artRevision++;
        root.artResolvedKey = "";
        root.artUrl = "";
        root.artSource = "";
    }

    function considerCurrentArtwork(acceptStaleUrl) {
        if (!root.player)
            return;
        const trackKey = root.artTrackKey;
        const direct = root.findArtworkFor(root.player);
        if (direct.length > 0) {
            root.artLastDirectUrl = direct;
            const stale = !acceptStaleUrl
                && root.artStaleDirectUrl.length > 0
                && direct === root.artStaleDirectUrl;
            if (!stale) {
                const resolved = trackKey + "|direct|" + direct;
                if (resolved !== root.artResolvedKey) {
                    root.stopArtProcesses();
                    root.artRevision++;
                    root.artResolvedKey = resolved;
                    root.artUrl = direct;
                    root.artSource = "";
                    root.startArtworkFetch(direct, root.artRevision);
                }
                if (acceptStaleUrl)
                    root.artStaleDirectUrl = "";
                return;
            }
        }

        if (root.artResolvedKey === trackKey + "|search")
            return;
        const query = root.searchQueryFor(root.player);
        if (query.title.length > 0) {
            root.stopArtProcesses();
            root.artRevision++;
            root.artResolvedKey = trackKey + "|search";
            root.startArtworkSearch(query.title, query.artist,
                root.artRevision);
        }
    }

    function recheckArtwork(acceptStaleUrl) {
        if (!root.player)
            return;
        const title = String(root.player.trackTitle
            || root.player.identity || "Media");
        const artist = String(root.player.trackArtist
            || (root.player.trackArtists
                && root.player.trackArtists[0]) || "");
        if (title !== root.artTrackTitle || artist !== root.artTrackArtist) {
            root.refresh();
            return;
        }
        root.considerCurrentArtwork(acceptStaleUrl);
    }

    property Process artDownloadProcess: Process {
        id: artDownloadProcess
        command: []
        running: false

        stdout: SplitParser {
            onRead: function (line) {
                const path = String(line || "").trim();
                if (!path || root.artDownloadRevision !== root.artRevision)
                    return;
                root.artSource = path.charAt(0) === "/"
                    ? "file://" + path : path;
            }
        }

        onExited: function (exitCode, exitStatus) {
            if (root.artDownloadRevision !== root.artRevision)
                return;
            if (exitCode !== 0 && root.artSource.length === 0
                && root.artDownloadUrl.length > 0)
                root.artSource = root.artDownloadUrl;
        }
    }

    property Process artSearchProcess: Process {
        id: artSearchProcess
        command: []
        running: false

        stdout: SplitParser {
            onRead: function (line) {
                const path = String(line || "").trim();
                if (!path || root.artSearchRevision !== root.artRevision)
                    return;
                root.artSource = path.charAt(0) === "/"
                    ? "file://" + path : path;
            }
        }
    }

    function refresh() {
        if (!root.active)
            return;
        const players = Mpris.players.values || [];
        let chosen = null;

        // Prefer whatever is currently playing, then any player with a track.
        for (let i = 0; i < players.length; i++) {
            const p = players[i];
            if (p.isPlaying && (p.trackTitle || p.identity)) {
                chosen = p;
                break;
            }
        }
        if (!chosen) {
            for (let i = 0; i < players.length; i++) {
                if (players[i].trackTitle) {
                    chosen = players[i];
                    break;
                }
            }
        }

        const changed = chosen !== root.player
            || (chosen && chosen.uniqueId !== root.trackId);
        if (changed) {
            root.wheelRemainder = 0;
            root.dragging = false;
            root.seekHold = false;
        }
        root.player = chosen;
        root.trackId = chosen ? chosen.uniqueId : null;
        root.title = chosen
            ? (chosen.trackTitle || chosen.identity || "Media")
            : "";

        const artist = chosen
            ? (chosen.trackArtist || (chosen.trackArtists && chosen.trackArtists[0]) || "")
            : "";
        const album = chosen ? (chosen.trackAlbum || "") : "";
        const parts = [artist, album].filter(s => s && s !== root.title);
        root.subtitle = chosen ? parts.join(" — ") : "";

        let sourceUrl = "";
        try {
            const meta = chosen ? (chosen.metadata || ({})) : ({});
            sourceUrl = String(meta["xesam:url"] || "");
        } catch (e) {
            sourceUrl = "";
        }
        const trackIdentity = chosen
            ? [String(chosen.dbusName || chosen.identity || ""),
                root.title, String(artist), sourceUrl].join("\u001f")
            : "";
        if (trackIdentity !== root.artTrackKey) {
            const previousDirect = root.artLastDirectUrl;
            root.clearArtworkNow();
            root.artTrackKey = trackIdentity;
            root.artTrackTitle = chosen ? root.title : "";
            root.artTrackArtist = String(artist);
            root.artLastDirectUrl = "";
            root.artStaleDirectUrl = previousDirect;
            if (artRecheck250)
                artRecheck250.restart();
            if (artRecheck800)
                artRecheck800.restart();
            root.considerCurrentArtwork(false);
        } else if (chosen) {
            root.considerCurrentArtwork(false);
        }

        root.playing = chosen ? chosen.isPlaying : false;
        root.position = chosen ? (chosen.position || 0) : 0;
        root.length = chosen ? (chosen.length || 0) : 0;

        // While dragging or just after a seek, keep the handle where the user
        // put it instead of letting the 500ms poll snap it back.
        if (!root.dragging && !root.seekHold) {
            root.progress = root.hasDuration
                ? Math.max(0, Math.min(1, root.position / root.length))
                : 0;
        }
    }

    function activate(action) {
        if (!root.player)
            return;
        SoundFX.button();
        if (action === "previous")
            root.player.previous();
        else if (action === "toggle")
            root.player.togglePlaying();
        else if (action === "next")
            root.player.next();
    }

    function currentPosition() {
        if (!root.player)
            return 0;
        return root.player.positionSupported ? root.player.position : root.position;
    }

    function holdPosition(target) {
        root.position = target;
        if (root.hasDuration)
            root.progress = Math.max(0, Math.min(1, target / root.length));
        root.seekHold = true;
        seekHoldTimer.restart();
    }

    // Relative Seek is reliable for small steps (wheel). Some players ignore
    // the magnitude of Seek and jump by a fixed amount, so absolute jumps use
    // SetPosition through Quickshell's writable position property instead.
    function seekDelta(delta) {
        if (!root.seekEnabled || Math.abs(delta) < 0.01)
            return;
        const target = Math.max(0, Math.min(root.length,
            currentPosition() + delta));
        root.player.seek(delta);
        holdPosition(target);
    }

    // Absolute seek is only meaningful when the player publishes a duration.
    function seekTo(seconds) {
        if (!root.seekEnabled)
            return;
        const target = Math.max(0, Math.min(root.length, seconds));
        if (root.player.positionSupported) {
            // Uses MPRIS SetPosition with the current track id, which is the
            // spec-compliant way to jump to an exact point.
            root.player.position = target;
        } else {
            root.player.seek(target - root.player.position);
        }
        holdPosition(target);
    }

    function seekBy(seconds) {
        seekDelta(seconds);
    }

    Timer {
        id: seekHoldTimer
        interval: 700
        onTriggered: root.seekHold = false
    }

    Timer {
        interval: 500
        repeat: true
        running: root.active && root.visible
        onTriggered: root.refresh()
    }

    // Re-poll artwork shortly after a track change so an MPRIS player that
    // updates mpris:artUrl slightly after the title/artist is picked up.
    Timer {
        id: artRecheck250
        interval: 250
        repeat: false
        onTriggered: root.recheckArtwork(false)
    }

    Timer {
        id: artRecheck800
        interval: 800
        repeat: false
        onTriggered: root.recheckArtwork(true)
    }

    Connections {
        target: root.player

        function onTrackTitleChanged() { root.refresh(); }
        function onTrackArtistChanged() { root.refresh(); }
        function onTrackAlbumChanged() { root.refresh(); }
        function onTrackArtUrlChanged() { root.refresh(); }
        function onMetadataChanged() { root.refresh(); }
        function onUniqueIdChanged() { root.refresh(); }
        function onIsPlayingChanged() { root.refresh(); }
    }

    onActiveChanged: {
        if (root.active) {
            root.refresh();
        } else {
            root.stopArtProcesses();
            if (artRecheck250)
                artRecheck250.stop();
            if (artRecheck800)
                artRecheck800.stop();
            if (seekHoldTimer)
                seekHoldTimer.stop();
            root.seekHold = false;
            root.dragging = false;
        }
    }

    Component.onCompleted: if (root.active) root.refresh()
    Component.onDestruction: root.stopArtProcesses()

    Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: 1
        color: Theme.border
    }

    Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: Theme.m3Expressive ? 64 : 58
        radius: Theme.panelRadius
        color: Theme.surfaceAlt
        border.width: 1
        border.color: Theme.border

        RowLayout {
            id: inner
            anchors.fill: parent
            anchors.margins: 8
            spacing: 10

            Item {
                Layout.preferredWidth: Theme.m3Expressive ? 48 : 42
                Layout.preferredHeight: Theme.m3Expressive ? 48 : 42
                Layout.alignment: Qt.AlignVCenter

                M3AnimatedShape {
                    anchors.centerIn: parent
                    visible: Theme.m3Expressive
                    width: 48
                    height: 48
                    kinds: root.playing
                        ? ["cookie", "flower", "clover", "daisy", "scallop"]
                        : ["cookie", "blob", "clover"]
                    cycleInterval: root.playing ? 3200 : 7000
                    animate: Theme.m3Expressive && !Theme.motionOff
                    color: Theme.withAlpha(Theme.primary,
                        root.playing ? 0.22 : 0.10)
                    line: Theme.withAlpha(Theme.primary,
                        root.playing ? 0.42 : 0.18)
                    lineWidth: 1.5
                    scale: root.playing ? 1 : 0.88
                    RotationAnimator on rotation {
                        from: 0
                        to: 360
                        duration: root.playing ? 18000 : 52000
                        loops: Animation.Infinite
                        running: Theme.m3Expressive && !Theme.motionOff
                    }
                    Behavior on scale {
                        enabled: Theme.m3Expressive && !Theme.motionOff
                        NumberAnimation {
                            duration: Theme.m3eMorphDuration
                            easing.type: Theme.springEasing
                            easing.overshoot: Theme.m3eOvershootBounce
                        }
                    }
                }

            Rectangle {
                id: artFrame

                anchors.centerIn: parent
                width: Theme.m3Expressive ? 38 : 42
                height: Theme.m3Expressive ? 38 : 42
                radius: Theme.m3Expressive
                    ? (root.playing ? height / 2 : 14) : Theme.controlRadius
                color: Theme.surface
                border.width: 1
                border.color: Theme.border
                clip: true

                Behavior on radius {
                    enabled: Theme.m3Expressive && !Theme.motionOff
                    NumberAnimation {
                        duration: Theme.m3eMorphDuration
                        easing.type: Theme.springEasing
                        easing.overshoot: Theme.m3eMorphOvershoot
                    }
                }

                Image {
                    id: coverImage

                    anchors.fill: parent
                    width: artFrame.width
                    height: artFrame.height
                    source: root.artSource
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    cache: false
                    sourceSize.width: 84
                    sourceSize.height: 84
                    visible: root.softwareRenderer && root.artSource.length > 0
                        && coverImage.status === Image.Ready
                }

                Item {
                    id: artMask

                    anchors.fill: parent
                    visible: false
                    layer.enabled: root.active && root.artSource.length > 0
                        && coverImage.status === Image.Ready

                    Rectangle {
                        anchors.fill: parent
                        radius: artFrame.radius
                        color: "black"
                    }
                }

                MultiEffect {
                    anchors.fill: parent
                    source: coverImage
                    visible: !root.softwareRenderer && root.artSource.length > 0
                        && coverImage.status === Image.Ready
                    autoPaddingEnabled: false
                    maskEnabled: true
                    maskSource: artMask
                }

                PixelGlyph {
                    anchors.centerIn: parent
                    glyph: "󰎇"
                    fontFamily: Theme.iconFont
                    pixelSize: 18

                    pixelIconSize: 22

                    pixelArt: !Theme.m3Expressive
                    color: Theme.subtext
                    visible: coverImage.status !== Image.Ready
                }
            }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                M3AnimatedText {
                    Layout.fillWidth: true
                    text: root.player ? root.title : "No media playing"
                    font.family: Theme.mono
                    font.pixelSize: 12
                    font.weight: Font.Bold
                    color: root.player ? Theme.text : Theme.subtext
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    m3Expressive: Theme.m3Expressive
                    reducedMotion: Theme.reducedMotion
                    performanceMode: Theme.performanceMode
                }

                M3AnimatedText {
                    Layout.fillWidth: true
                    text: root.player
                        ? (root.subtitle || root.title || "Media")
                        : "Local files, YouTube or Spotify"
                    font.family: Theme.mono
                    font.pixelSize: 10
                    color: Theme.dim
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    m3Expressive: Theme.m3Expressive
                    reducedMotion: Theme.reducedMotion
                    performanceMode: Theme.performanceMode
                }

                Item {
                    id: seekControl
                    Layout.fillWidth: true
                    Layout.preferredHeight: Theme.m3Expressive ? 14 : 6
                    visible: root.player !== null
                    activeFocusOnTab: root.seekEnabled
                    property bool keyboardFocused: false

                    function keyboardKey(event) {
                        if (!root.seekEnabled)
                            return false;
                        const fine = event.modifiers & Qt.ShiftModifier ? 1 : 5;
                        if (event.key === Qt.Key_Left) {
                            root.seekBy(-fine);
                            return true;
                        }
                        if (event.key === Qt.Key_Right) {
                            root.seekBy(fine);
                            return true;
                        }
                        if (event.key === Qt.Key_PageDown) {
                            root.seekBy(-30);
                            return true;
                        }
                        if (event.key === Qt.Key_PageUp) {
                            root.seekBy(30);
                            return true;
                        }
                        if (event.key === Qt.Key_Home) {
                            root.seekTo(0);
                            return true;
                        }
                        if (event.key === Qt.Key_End) {
                            root.seekTo(Math.max(0, root.length - 0.1));
                            return true;
                        }
                        return false;
                    }

                    Keys.onPressed: function (event) {
                        if (keyboardKey(event))
                            event.accepted = true;
                    }

                    FocusRing {
                        focused: seekControl.activeFocus || seekControl.keyboardFocused
                        baseRadius: 8
                        ringColor: Theme.accent
                        m3Expressive: Theme.m3Expressive
                        ringInset: 0
                        pill: false
                    }

                    WavyProgress {
                        anchors.fill: parent
                        value: root.hasDuration ? root.progress : 0
                        active: root.playing && root.hasDuration
                            && !root.dragging
                        wave: Theme.m3Expressive
                        reducedMotion: Theme.reducedMotion
                        performanceMode: Theme.performanceMode
                        settleDuration: Theme.motionBase
                        animateValue: Theme.m3Expressive && !root.dragging
                        valueDuration: Theme.motionSlow
                        valueEasing: Easing.OutCubic
                        valueOvershoot: 1.0
                        trackThickness: Theme.m3Expressive ? 4 : 6
                        amplitude: 3
                        wavelength: 18
                        activeColor: Theme.m3Expressive
                            ? Theme.primary : Theme.accent
                        trackColor: Theme.m3Expressive
                            ? Theme.surfaceContainerHighest : Theme.border
                        showEdge: Theme.m3Expressive
                        edgeColor: Theme.outlineVariant
                        showEndStop: Theme.m3Expressive
                    }

                    // The dot is the seek handle. For players with no usable
                    // duration it stays dim at the left edge as an indicator
                    // only; Firefox/YouTube does not implement MPRIS seeking.
                    Rectangle {
                        width: Theme.m3Expressive ? 14 : 9
                        height: width
                        radius: width / 2
                        color: root.hasDuration
                            ? (Theme.m3Expressive ? Theme.primary : Theme.accent)
                            : Theme.dim
                        border.width: Theme.m3Expressive ? 2 : 1
                        border.color: Theme.m3Expressive
                            ? Theme.onPrimary : Theme.surface
                        anchors.verticalCenter: parent.verticalCenter
                        x: Math.max(0, Math.min(parent.width - width,
                            parent.width * root.progress - width / 2))
                        visible: root.player !== null
                    }

                    // Wheel seeks by five seconds per notch. Clicking jumps
                    // straight to that point; dragging previews the dot and
                    // commits the final position on release. The hit area is
                    // taller than the 3px bar so the dot stays comfortable to
                    // grab without changing the layout.
                    MouseArea {
                        id: seekArea
                        anchors.fill: parent
                        anchors.topMargin: -5
                        anchors.bottomMargin: -5
                        hoverEnabled: true
                        enabled: root.seekEnabled
                        cursorShape: root.seekEnabled
                            ? Qt.PointingHandCursor : Qt.ArrowCursor
                        preventStealing: true

                        onWheel: event => {
                            if (!root.seekEnabled)
                                return;
                            let delta = event.angleDelta.y;
                            if (delta === 0)
                                delta = event.angleDelta.x;
                            if (delta === 0)
                                delta = event.pixelDelta.y * 4;
                            if (delta === 0)
                                delta = event.pixelDelta.x * 4;

                            root.wheelRemainder += delta;
                            const notches = Math.trunc(root.wheelRemainder / 120);
                            root.wheelRemainder -= notches * 120;
                            if (notches !== 0) {
                                const step = (event.modifiers & Qt.ShiftModifier)
                                    ? 1 : 5;
                                root.seekBy(notches * step);
                            }
                            event.accepted = true;
                        }

                        onPressed: {
                            if (!root.seekEnabled)
                                return;
                            root.dragging = true;
                            root.dragProgress = Math.max(0, Math.min(1,
                                mouseX / Math.max(1, width)));
                            root.pressProgress = root.dragProgress;
                            root.progress = root.dragProgress;
                            root.seekTo(root.dragProgress * root.length);
                        }

                        onPositionChanged: if (root.dragging) {
                            root.dragProgress = Math.max(0, Math.min(1,
                                mouseX / Math.max(1, width)));
                            root.progress = root.dragProgress;
                        }

                        onReleased: {
                            if (!root.dragging)
                                return;
                            root.dragging = false;
                            if (Math.abs(root.dragProgress - root.pressProgress) > 0.001)
                                root.seekTo(root.dragProgress * root.length);
                        }

                        onCanceled: {
                            root.dragging = false;
                            root.seekHold = false;
                            root.refresh();
                        }
                    }
                }
            }

            RowLayout {
                spacing: Theme.m3Expressive ? 7 : 4

                // Previous
                Rectangle {
                    id: prevButton
                    M3StateLayer {
                        active: Theme.m3Expressive
                        area: prevMouse
                        ink: Theme.text
                    }
                    Layout.preferredWidth: 30
                    Layout.preferredHeight: 30
                    Layout.alignment: Qt.AlignVCenter
                    radius: Theme.m3Expressive
                        ? (prevMouse.containsPress ? 10 : 15) : Theme.controlRadius
                    activeFocusOnTab: prevButtonEnabled
                    property bool keyboardFocused: false
                    color: prevMouse.containsMouse || prevButton.activeFocus
                        || prevButton.keyboardFocused ? Theme.active : Theme.surface
                    border.width: prevButton.activeFocus || prevButton.keyboardFocused ? 2 : 1
                    border.color: prevButton.activeFocus || prevButton.keyboardFocused
                        ? Theme.accent : Theme.border
                    opacity: prevButtonEnabled ? 1 : 0.4

                    function keyboardActivate() {
                        if (prevButton.prevButtonEnabled)
                            root.activate("previous");
                    }

                    FocusRing {
                        focused: prevButton.activeFocus || prevButton.keyboardFocused
                        baseRadius: prevButton.radius
                        ringColor: Theme.accent
                        m3Expressive: Theme.m3Expressive
                        ringInset: 0
                    }

                    scale: prevMouse.containsPress
                        ? Theme.m3ePressScale
                        : (prevMouse.containsMouse && Theme.m3Expressive
                            ? Theme.m3eHoverScale : 1)

                    property bool prevButtonEnabled: root.player
                        && root.player.canGoPrevious

                    Behavior on color { ColorAnimation { duration: Theme.motionFast } }
                    Behavior on radius {
                        enabled: Theme.m3Expressive && !Theme.motionOff
                        NumberAnimation {
                            duration: Theme.m3eMorphDuration
                            easing.type: Theme.springEasing
                            easing.overshoot: Theme.m3eMorphOvershoot
                        }
                    }
                    Behavior on scale {
                        enabled: !Theme.motionOff
                        SpringAnimation {
                            spring: Theme.m3eSpring
                            damping: Theme.m3eDamping
                            mass: Theme.m3eMass
                            epsilon: Theme.m3eEpsilon
                        }
                    }

                    PixelGlyph {
                        anchors.centerIn: parent
                        glyph: "󰒮"
                        fontFamily: Theme.iconFont
                        pixelSize: 15

                        pixelIconSize: 19

                        pixelArt: !Theme.m3Expressive
                        color: Theme.text
                    }

                    MouseArea {
                        id: prevMouse
                        anchors.fill: parent
                        enabled: parent.prevButtonEnabled
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.DefaultCursor
                        onClicked: root.activate("previous")
                    }
                }

                // Center play/pause: Pixel/M3 Expressive filled morphing
                // control in m3_expressive, restrained classic button in default.
                Rectangle {
                    id: toggleButton

                    M3StateLayer {
                        active: Theme.m3Expressive
                        area: toggleMouse
                        ink: Theme.onPrimaryContainer
                    }

                    readonly property bool toggleEnabled: root.player && (
                        root.player.canTogglePlaying || root.player.canPlay
                        || root.player.canPause)
                    readonly property real m3Radius: root.playing ? 13 : 21

                    Layout.preferredWidth: Theme.m3Expressive ? 42 : 30
                    Layout.preferredHeight: Theme.m3Expressive ? 42 : 30
                    Layout.alignment: Qt.AlignVCenter
                    radius: Theme.m3Expressive ? m3Radius : Theme.controlRadius
                    activeFocusOnTab: toggleEnabled
                    property bool keyboardFocused: false
                    color: Theme.m3Expressive
                        ? (toggleEnabled
                            ? (toggleMouse.containsMouse || toggleButton.activeFocus
                                    || toggleButton.keyboardFocused
                                ? Theme.primary : Theme.primaryContainer)
                            : Theme.withAlpha(Theme.surfaceContainerHighest, 0.6))
                        : ((toggleMouse.containsMouse || toggleButton.activeFocus
                                || toggleButton.keyboardFocused)
                            ? Theme.active : Theme.surface)
                    border.width: toggleButton.activeFocus || toggleButton.keyboardFocused
                        ? 2 : (Theme.m3Expressive ? 0 : 1)
                    border.color: toggleButton.activeFocus || toggleButton.keyboardFocused
                        ? Theme.accent : Theme.border

                    function keyboardActivate() {
                        if (toggleButton.toggleEnabled)
                            root.activate("toggle");
                    }

                    FocusRing {
                        focused: toggleButton.activeFocus || toggleButton.keyboardFocused
                        baseRadius: toggleButton.radius
                        ringColor: Theme.accent
                        m3Expressive: Theme.m3Expressive
                        ringInset: 0
                    }

                    opacity: toggleEnabled ? 1 : 0.4
                    scale: toggleMouse.containsPress
                        ? Theme.m3ePressScale
                        : (toggleMouse.containsMouse
                            ? (Theme.m3Expressive ? 1.08 : 1.02) : 1)

                    Behavior on radius {
                        enabled: Theme.m3Expressive && !Theme.motionOff
                        NumberAnimation {
                            duration: Theme.m3eMorphDuration
                            easing.type: Theme.springEasing
                            easing.overshoot: Theme.m3eMorphOvershoot
                        }
                    }
                    Behavior on scale {
                        enabled: !Theme.motionOff
                        SpringAnimation {
                            spring: Theme.m3eSpring
                            damping: Theme.m3eDamping
                            mass: Theme.m3eMass
                            epsilon: Theme.m3eEpsilon
                        }
                    }
                    Behavior on color {
                        ColorAnimation {
                            duration: Theme.m3Expressive
                                ? Theme.m3eMorphDuration : Theme.motionFast
                        }
                    }

                    M3AnimatedText {
                        anchors.centerIn: parent
                        visible: Theme.m3Expressive
                        text: root.playing ? "󰏤" : "󰐊"
                        font.family: Theme.font
                        font.pixelSize: Theme.m3Expressive ? 21 : 15
                        color: Theme.m3Expressive
                            ? (toggleButton.toggleEnabled
                                ? (toggleMouse.containsMouse
                                    ? Theme.onPrimary : Theme.onPrimaryContainer)
                                : Theme.dim)
                            : Theme.text
                        m3Expressive: Theme.m3Expressive
                        reducedMotion: Theme.reducedMotion
                        performanceMode: Theme.performanceMode
                    }

                    PixelGlyph {
                        anchors.centerIn: parent
                        visible: !Theme.m3Expressive
                        glyph: root.playing ? "󰏤" : "󰐊"
                        fontFamily: Theme.iconFont
                        pixelSize: 15
                        pixelIconSize: 22
                        pixelArt: true
                        color: toggleButton.toggleEnabled
                            ? (toggleMouse.containsMouse
                                ? Theme.accent : Theme.text)
                            : Theme.dim
                    }

                    MouseArea {
                        id: toggleMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: toggleButton.toggleEnabled
                        cursorShape: enabled
                            ? Qt.PointingHandCursor : Qt.DefaultCursor
                        onClicked: root.activate("toggle")
                    }
                }

                // Next
                Rectangle {
                    id: nextButton
                    M3StateLayer {
                        active: Theme.m3Expressive
                        area: nextMouse
                        ink: Theme.text
                    }
                    Layout.preferredWidth: 30
                    Layout.preferredHeight: 30
                    Layout.alignment: Qt.AlignVCenter
                    radius: Theme.m3Expressive
                        ? (nextMouse.containsPress ? 10 : 15) : Theme.controlRadius
                    activeFocusOnTab: nextButtonEnabled
                    property bool keyboardFocused: false
                    color: nextMouse.containsMouse || nextButton.activeFocus
                        || nextButton.keyboardFocused ? Theme.active : Theme.surface
                    border.width: nextButton.activeFocus || nextButton.keyboardFocused ? 2 : 1
                    border.color: nextButton.activeFocus || nextButton.keyboardFocused
                        ? Theme.accent : Theme.border
                    opacity: nextButtonEnabled ? 1 : 0.4

                    function keyboardActivate() {
                        if (nextButton.nextButtonEnabled)
                            root.activate("next");
                    }

                    FocusRing {
                        focused: nextButton.activeFocus || nextButton.keyboardFocused
                        baseRadius: nextButton.radius
                        ringColor: Theme.accent
                        m3Expressive: Theme.m3Expressive
                        ringInset: 0
                    }

                    scale: nextMouse.containsPress
                        ? Theme.m3ePressScale
                        : (nextMouse.containsMouse && Theme.m3Expressive
                            ? Theme.m3eHoverScale : 1)

                    property bool nextButtonEnabled: root.player
                        && root.player.canGoNext

                    Behavior on color { ColorAnimation { duration: Theme.motionFast } }
                    Behavior on radius {
                        enabled: Theme.m3Expressive && !Theme.motionOff
                        NumberAnimation {
                            duration: Theme.m3eMorphDuration
                            easing.type: Theme.springEasing
                            easing.overshoot: Theme.m3eMorphOvershoot
                        }
                    }
                    Behavior on scale {
                        enabled: !Theme.motionOff
                        SpringAnimation {
                            spring: Theme.m3eSpring
                            damping: Theme.m3eDamping
                            mass: Theme.m3eMass
                            epsilon: Theme.m3eEpsilon
                        }
                    }

                    PixelGlyph {
                        anchors.centerIn: parent
                        glyph: "󰒭"
                        fontFamily: Theme.iconFont
                        pixelSize: 15

                        pixelIconSize: 19

                        pixelArt: !Theme.m3Expressive
                        color: Theme.text
                    }

                    MouseArea {
                        id: nextMouse
                        anchors.fill: parent
                        enabled: parent.nextButtonEnabled
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.DefaultCursor
                        onClicked: root.activate("next")
                    }
                }
            }
        }
    }
}
