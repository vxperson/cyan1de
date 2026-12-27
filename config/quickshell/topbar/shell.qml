//@ pragma UseQApplication
// Required: system-tray right-click menus use QtWidgets QMenu.
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import "components"
import "components/shared"

ShellRoot {
    id: root

    readonly property string replayScript: (Quickshell.env("HOME") || "")
        + "/.config/quickshell/recorder/replay.sh"
    readonly property string discordPresenceScript: (Quickshell.env("HOME") || "")
        + "/.config/quickshell/discord/game-presence.py"
    readonly property string edgeWaveScript: (Quickshell.env("HOME") || "")
        + "/.config/quickshell/edgewave/run.sh"

    // The default software renderer cannot draw ShaderEffect, so the beat
    // edge waves run in a tiny on-demand OpenGL helper process instead. When
    // the topbar itself runs OpenGL (Liquid glass on), BeatEdgeSpikes renders
    // the shader directly and no helper is spawned.
    readonly property bool softwareRenderer:
        (Quickshell.env("QT_QUICK_BACKEND") || "") === "software"
            || (Quickshell.env("QSG_RHI_BACKEND") || "") === "software"
    readonly property bool externalEdgeWaves: root.softwareRenderer
        && AudioBeat.beatActive && AudioBeat.edgeWavesEnabled
        && Theme.m3Expressive && !Theme.motionOff
    property bool edgeWaveKeepAlive: false
    function syncEdgeWaveProcess() {
        const want = root.externalEdgeWaves || root.edgeWaveKeepAlive;
        if (want) {
            if (!edgeWaveHelper.running)
                edgeWaveHelper.running = true;
        } else if (edgeWaveHelper.running) {
            edgeWaveHelper.running = false;
        }
    }
    onEdgeWaveKeepAliveChanged: root.syncEdgeWaveProcess()
    onExternalEdgeWavesChanged: {
        if (root.externalEdgeWaves) {
            root.edgeWaveKeepAlive = true;
            edgeWaveStopTimer.stop();
        } else if (root.edgeWaveKeepAlive) {
            edgeWaveStopTimer.restart();
        }
        root.syncEdgeWaveProcess();
    }

    Timer {
        id: edgeWaveStopTimer
        interval: 1400
        onTriggered: {
            root.edgeWaveKeepAlive = false;
            root.syncEdgeWaveProcess();
        }
    }

    // Periodically make sure the helper is alive while edge waves are
    // wanted; also covers an unexpected helper exit.
    Timer {
        interval: 2000
        repeat: true
        running: true
        onTriggered: root.syncEdgeWaveProcess()
    }

    Process {
        id: edgeWaveHelper
        running: false
        command: [root.edgeWaveScript]
    }

    // Apply the font required by the saved UI style once per session:
    // JetBrains Mono Nerd Font in Default mode, Google Sans in M3 Expressive.
    // The helper exits immediately when the style font is already active.
    Process {
        id: styleFontSync
        command: ["python3", Quickshell.env("HOME")
            + "/.config/quickshell/settings/font_manager.py", "ensure-style"]
        running: true
        stdout: StdioCollector {
            waitForEnd: true
        }
    }

    // Persistent calendar events/marks and the notification scheduler live
    // once for the whole shell so they survive popup closure.
    CalendarStore { id: calendarEvents }

    // Persistent desktop services hosted in the same Quickshell process as
    // the bar. They keep their own windows and state but share one QML engine
    // and one driver footprint instead of spawning four resident processes.
    BackgroundLayer { id: backgroundLayer }
    NotificationsLayer { id: notificationsLayer }
    OsdLayer { id: osdLayer }
    // Preloaded, hidden until Super+Space: opening only flips visibility/focus.
    LauncherLayer { id: launcherLayer }

    // Global cursor position from Hyprland, used only by the island layout's
    // edge-reveal behaviour. -1 means unknown, which keeps the bar visible.
    property int cursorX: -1
    property int cursorY: -1

    Process {
        id: cursorProbe
        command: ["hyprctl", "cursorpos"]

        stdout: StdioCollector {
            onStreamFinished: {
                const parts = text.trim().split(",");
                if (parts.length < 2)
                    return;
                const x = parseInt(parts[0], 10);
                const y = parseInt(parts[1], 10);
                if (!isNaN(x) && !isNaN(y)) {
                    root.cursorX = x;
                    root.cursorY = y;
                }
            }
        }
    }

    // Singleton timers do not tick on 0.3.2, so poll from the shell root.
    // Only island needs cursor tracking, so the process stays idle otherwise.
    Timer {
        interval: 120
        repeat: true
        running: Theme.barLayout === "island"
        onTriggered: {
            if (!cursorProbe.running)
                cursorProbe.running = true;
        }
    }

    // Singleton Timers do not tick on 0.3.2, so refresh PPD availability here.
    Timer {
        interval: 5000
        repeat: true
        running: true
        onTriggered: PowerProfileControl.refresh()
    }

    // State files can be deleted without a watcher event, so poll both capture
    // indicators from the shell root. The pill should follow the shortcut
    // immediately, not wait for the next ensure cycle.
    Timer {
        interval: 500
        repeat: true
        running: true
        onTriggered: {
            ReplayState.refresh();
            IdleState.refresh();
            // Keep window geometry fresh for maximized-game detection. The
            // event socket can freeze, and Hyprland does not signal every move.
            Hyprland.refreshToplevels();

            // Tray icons, transient status chips and screen size all affect
            // whether the action section needs its overflow menu.
            for (let i = 0; i < root.bars.length; i++)
                root.bars[i].refreshActionOverflow();
        }
    }

    // Controller hotplug does not emit a QML signal. Watch udev for joystick
    // events so the status chip changes on the same event that creates the
    // device node, without grabbing the controller.
    Process {
        id: controllerMonitor
        command: ["stdbuf", "-oL", "udevadm", "monitor",
            "--subsystem-match=input", "--property"]

        stdout: SplitParser {
            onRead: function (line) {
                if (line.indexOf("joystick") >= 0
                    || line.indexOf("/js") >= 0
                    || line.indexOf("ID_INPUT_JOYSTICK") >= 0)
                    ControllerState.refresh();
            }
        }

        onExited: controllerRestartTimer.start()
    }

    Timer {
        id: controllerRestartTimer
        interval: 1000
        onTriggered: controllerMonitor.running = true
    }

    // Cheap fallback for events emitted before the monitor starts.
    Timer {
        interval: 500
        repeat: true
        running: true
        onTriggered: ControllerState.refresh()
    }

    // The rolling replay buffer is a detached process so it survives bar
    // restarts. The helper is idempotent and restarts only when capture
    // settings change.
    Timer {
        interval: 10000
        repeat: true
        running: true
        onTriggered: Quickshell.execDetached([root.replayScript, "ensure"]);
    }

    // One-shot-per-cycle low battery warnings, independent of any screen.
    BatteryMonitor { id: batteryMonitor }

    // Hyprland draws the software cursor after every layer surface, so the
    // dim overlay cannot cover it. The helper switches a dimmed Xcursor theme
    // when the cursor is over a software-brightness monitor.
    // Notifications for USB and storage devices being plugged in or removed.
    Process {
        running: true
        command: ["python3", Quickshell.env("HOME") + "/.config/quickshell/topbar/device-watch.py"]
    }

    Process {
        id: cursorDimProcess
        command: [Brightness.cursorDimScript]
    }

    Timer {
        interval: 600
        repeat: true
        running: true
        onTriggered: {
            if (!cursorDimProcess.running)
                cursorDimProcess.running = true;
        }
    }

    // Mirror the running game into Discord activity. The helper uses local RPC
    // IPC and exits its activity when no game window remains, so it follows
    // games that Discord cannot detect on its own.
    Process {
        id: discordPresenceProcess
        command: [root.discordPresenceScript]
    }

    Timer {
        interval: 5000
        repeat: true
        running: true
        onTriggered: {
            if (!discordPresenceProcess.running)
                discordPresenceProcess.running = true;
        }
    }

    Component.onCompleted: {
        AudioBeat.owner = true;
        if (root.externalEdgeWaves)
            root.edgeWaveKeepAlive = true;
        cursorDimProcess.running = true;
        discordPresenceProcess.running = true;
        Quickshell.execDetached([root.replayScript, "ensure"]);
        ReplayState.refresh();
        IdleState.refresh();
        ControllerState.refresh();
        controllerMonitor.running = true;
    }

    Component.onDestruction: AudioBeat.owner = false

    readonly property var panelScreens: {
        const screens = Quickshell.screens;
        const want = Theme.barDisplay;
        if (!want || want === "all")
            return screens;
        const matched = [];
        for (let i = 0; i < screens.length; i++) {
            if (screens[i].name === want)
                matched.push(screens[i]);
        }
        // Keep a panel visible if the saved display is disconnected.
        return matched.length > 0 ? matched : screens;
    }

    // Keyboard shortcuts are dispatched over IPC to the bar on the focused
    // monitor, or to whichever bar already owns an open popup.
    property var bars: []

    function registerBar(bar) {
        if (root.bars.indexOf(bar) < 0)
            root.bars.push(bar);
    }

    function unregisterBar(bar) {
        const index = root.bars.indexOf(bar);
        if (index >= 0)
            root.bars.splice(index, 1);
    }

    function targetBar() {
        for (let i = 0; i < root.bars.length; i++) {
            if (root.bars[i].activePopup !== null)
                return root.bars[i];
        }

        const monitor = Hyprland.focusedMonitor;
        const focusedName = monitor ? monitor.name : "";
        for (let i = 0; i < root.bars.length; i++) {
            const bar = root.bars[i];
            if (bar.visible && (!focusedName
                || (bar.screen && bar.screen.name === focusedName)))
                return bar;
        }

        for (let i = 0; i < root.bars.length; i++) {
            if (root.bars[i].visible)
                return root.bars[i];
        }
        return root.bars.length ? root.bars[0] : null;
    }

    IpcHandler {
        target: "screenshot"

        function take(): void {
            ScreenshotEditor.close();
            ScreenshotService.take();
        }

        function cancel(): void {
            ScreenshotService.clear();
        }
    }

    IpcHandler {
        target: "topbar"

        function cycleAction(): void {
            const bar = root.targetBar();
            if (bar)
                bar.cycleActionPopup();
        }

        function calendar(): void {
            const bar = root.targetBar();
            if (bar)
                bar.toggleCalendar();
        }

        function power(): void {
            const bar = root.targetBar();
            if (bar)
                bar.toggleAction("power");
        }

        function close(): void {
            const bar = root.targetBar();
            if (bar)
                bar.closePopup();
        }

    }

    // Spotify-only beat spikes hug the left/right edges on a click-through
    // overlay below the bar and popups so controls stay readable and usable.
    Variants {
        model: Quickshell.screens

        BeatEdgeSpikes {
            property var modelData
            screen: modelData
        }
    }

    // Solid wrap frames are painted by BackgroundLayer in the compositor gap.
    // Only glass mode needs a full-screen overlay surface (mask + blur).
    Variants {
        model: root.panelScreens

        WrapFrame {
            property var modelData
            screen: modelData
        }
    }

    Variants {
        model: root.panelScreens

        Bar {
            property var modelData
            shellRoot: root
            calendarStore: calendarEvents
            screen: modelData
            cursorX: root.cursorX
            cursorY: root.cursorY
        }
    }

    // Created last so the overlay-layer dimmer paints above the bar and wrap.
    Variants {
        model: Quickshell.screens

        SoftwareDim {
            property var modelData
            screen: modelData
        }
    }

    // Native screenshots get their own overlay-layer surface above everything.
    Variants {
        model: Quickshell.screens

        ScreenshotOverlay {
            property var modelData
            screen: modelData
            request: ScreenshotService.request
        }
    }

    // The editor card is created last so it paints above the capture surface.
    Variants {
        model: Quickshell.screens

        ScreenshotEditorOverlay {
            property var modelData
            screen: modelData
            request: ScreenshotEditor.request
        }
    }
}
