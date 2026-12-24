import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import "shared"
import Quickshell.Bluetooth
import Quickshell.Networking
import Quickshell.Services.Pipewire
import Quickshell.Services.SystemTray
import Quickshell.Services.UPower

PanelWindow {
    id: bar

    property var modelData
    property var shellRoot: null
    property var calendarStore: null
    property var activePopup: null
    property bool switchingPopup: false
    // The calendar popup is expensive to build (month grid, event editor,
    // notification history and media controls), so it only exists while open.
    property bool calendarLoaded: false
    property bool calendarNeedOpen: false
    readonly property var calendarPopup: calendarLoader.item

    // A freshly mapped popup can briefly clear the Hyprland focus grab. Ignore
    // that transition so the menu is not dismissed on the same click that
    // opens it, while still allowing normal outside-click dismissal later.
    Timer {
        id: popupSwitchGuard
        interval: 180
        onTriggered: bar.switchingPopup = false
    }

    // HyprlandFocusGrab routes popup keys to this bar. The popup windows stay
    // focusable by pointer, so keyboard navigation is dispatched from here
    // instead of giving the popups an xdg keyboard grab that swallowed clicks.
    Item {
        id: popupKeySink
        focus: true
        activeFocusOnTab: false

        Keys.onPressed: function (event) {
            const popup = bar.activePopup;
            if (!popup || !popup.popupSurface)
                return;
            popup.popupSurface.handleKey(event);
        }

        Keys.onReleased: function (event) {
            const popup = bar.activePopup;
            if (!popup || !popup.popupSurface)
                return;
            popup.popupSurface.handleKeyRelease(event);
        }
    }

    // A fixed grab list avoids tearing down and reacquiring the focus grab on
    // every action-popup switch. Inactive popups are hidden, so they cannot
    // receive input even though they stay in the list.
    readonly property var allPopupWindows: calendarPopup
        ? [bar, calendarPopup, actionPopupHost]
        : [bar, actionPopupHost]

    // Keep the existing bar bindings while the action popups now live inside
    // one persistent host window.
    readonly property var volumePopup: actionPopupHost.volumePopup
    readonly property var brightnessPopup: actionPopupHost.brightnessPopup
    readonly property var bluetoothPopup: actionPopupHost.bluetoothPopup
    readonly property var networkPopup: actionPopupHost.networkPopup
    readonly property var batteryPopup: actionPopupHost.batteryPopup
    readonly property var powerPopup: actionPopupHost.powerPopup
    readonly property var overflowPopup: actionPopupHost.overflowPopup

    readonly property string notificationHistoryPath: Quickshell.env("HOME")
        + "/.config/quickshell/notification-history.json"
    property int notificationHistoryCount: 0

    function syncNotificationHistoryCount() {
        try {
            notificationHistoryFile.reload();
            const parsed = JSON.parse(notificationHistoryFile.text());
            bar.notificationHistoryCount = Array.isArray(parsed) ? parsed.length : 0;
        } catch (e) {
            // Keep the last good count if the file is missing or mid-write.
        }
    }

    // Island visibility is a compositor-level hard cut; this real value lets
    // the bar's contents fade while the window stays mapped for the exit.
    property real islandReveal: 1

    Behavior on islandReveal {
        NumberAnimation {
            duration: Theme.m3Expressive ? Theme.m3eSpringBase : Theme.motionBase
            easing.type: Theme.m3Expressive ? Theme.springEasing : Easing.OutCubic
            easing.overshoot: Theme.m3eOvershootSoft
        }
    }

    // Layout switches cross-fade the previous panel into the new one and slide
    // the shared content into place, instead of snapping between layouts.
    property real pillsFade: bar.pills ? 1 : 0
    property real unifiedFade: bar.unified ? 1 : 0
    property real islandFade: bar.island ? 1 : 0

    Behavior on pillsFade {
        NumberAnimation {
            duration: Theme.m3Expressive ? Theme.m3eSpringBase : Theme.motionBase
            easing.type: Theme.m3Expressive ? Theme.springEasing : Easing.OutCubic
            easing.overshoot: Theme.m3eOvershootSoft
        }
    }
    Behavior on unifiedFade {
        NumberAnimation {
            duration: Theme.m3Expressive ? Theme.m3eSpringBase : Theme.motionBase
            easing.type: Theme.m3Expressive ? Theme.springEasing : Easing.OutCubic
            easing.overshoot: Theme.m3eOvershootSoft
        }
    }
    Behavior on islandFade {
        NumberAnimation {
            duration: Theme.m3Expressive ? Theme.m3eSpringBase : Theme.motionBase
            easing.type: Theme.m3Expressive ? Theme.springEasing : Easing.OutCubic
            easing.overshoot: Theme.m3eOvershootSoft
        }
    }

    Connections {
        target: bar

        function onIslandRevealedChanged() {
            bar.islandReveal = bar.islandRevealed ? 1 : 0;
        }

        function onVisibleChanged() {
            if (!bar.visible) {
                bar.closePopup();
                actionPopupHost.hideAll();
            }
        }
    }

    Component.onCompleted: {
        bar.islandReveal = bar.islandRevealed ? 1 : 0;
        if (bar.shellRoot)
            bar.shellRoot.registerBar(bar);
        Qt.callLater(function () { bar.refreshActionOverflow(); });
    }

    Component.onDestruction: {
        if (bar.shellRoot)
            bar.shellRoot.unregisterBar(bar);
    }

    // Hide only the bar on the monitor whose active workspace is fullscreen.
    function fullscreenOnThisScreen() {
        // Compare by name only. Calling Hyprland.monitorFor() here made this
        // property depend on the window list, which includes this bar, so the
        // visible binding fed back into itself.
        const name = screen ? screen.name : "";
        if (!name)
            return false;

        const workspaces = Hyprland.workspaces.values;
        for (let i = 0; i < workspaces.length; i++) {
            const workspace = workspaces[i];
            if (!workspace || !workspace.active || !workspace.hasFullscreen)
                continue;
            const wsMonitor = workspace.monitor;
            if (wsMonitor && wsMonitor.name === name)
                return true;
        }
        return false;
    }

    readonly property bool fullscreenHere: bar.fullscreenOnThisScreen()
    // A maximized game hides only the bar on the active workspace of its own
    // display. Fullscreen windows are handled by the workspace check above.
    readonly property bool gameMaximizedHere: GameWindows.maximizedOn(bar.screen)
    readonly property bool hiddenHere: bar.fullscreenHere || bar.gameMaximizedHere
    // Animated status glyphs stop their optional loops while the bar is hidden.
    readonly property bool animationsActive: bar.visible && !bar.hiddenHere

    onHiddenHereChanged: {
        if (!bar.hiddenHere)
            return;
        bar.closePopup();
        if (TrayMenuState.current)
            TrayMenuState.current.hide();
    }

    // Global cursor position supplied by the shell root. The island layout
    // uses it to reveal itself only near its chosen screen edge.
    property int cursorX: -1
    property int cursorY: -1

    // Panel placement, mirrored from settings.json by Theme.
    readonly property string edge: Theme.barEdge
    readonly property bool vertical: Theme.barVertical
    readonly property bool island: Theme.barLayout === "island"
    readonly property bool wrap: Theme.barLayout === "unifiedWrap"
    readonly property bool cornersAttached: Theme.barLayout === "unifiedCorners"
        || bar.wrap
    readonly property bool unifiedRounded: Theme.barLayout === "unified"
    readonly property bool unified: bar.unifiedRounded || bar.cornersAttached
    // Unified popups sit flush against the bar so their corners can join it.
    readonly property int popupGap: bar.unified ? 0 : 2
    readonly property bool pills: Theme.barLayout === "pills"
    readonly property bool bottom: edge === "bottom"

    // Bar position inside its monitor, used by the popup placement helpers.
    readonly property int screenOriginX: {
        const s = bar.screen;
        if (!s)
            return 0;
        if (bar.vertical)
            return bar.edge === "right" ? Math.round(s.width - bar.width) : 0;
        return bar.island ? Math.round((s.width - bar.width) / 2) : 0;
    }
    readonly property int screenOriginY: {
        const s = bar.screen;
        if (!s)
            return 0;
        if (!bar.vertical)
            return bar.bottom ? Math.round(s.height - bar.height) : 0;
        return bar.island ? Math.round((s.height - bar.height) / 2) : 0;
    }

    // Island is hidden until the pointer reaches its screen edge. The bar also
    // stays visible while the pointer is over it, an action popup is open, or
    // a tray menu launched from this bar is still showing. The tray menu is a
    // separate window, so without that last check moving into it would look
    // like leaving the island and fade the bar out.
    readonly property int edgeHotZone: 14
    readonly property bool cursorKnown: cursorX >= 0 && cursorY >= 0
    readonly property bool trayMenuOpenHere: TrayMenuState.current !== null
        && TrayMenuState.current.visible
        && TrayMenuState.current.ownerWindow === bar
    readonly property bool islandRevealed: !island
        || !cursorKnown
        || bar.cursorNearEdge()
        || bar.cursorInsideIsland()
        || activePopup !== null
        || trayMenuOpenHere

    // Shared spacing for the unified and island layouts.
    readonly property int pillPad: 7
    readonly property int contentInset: 12
    readonly property int sectionGap: 14
    readonly property int sectionPillThickness: 26

    // Vertical bars flank their stacked sections with short rulers.
    readonly property int rulerGap: 4
    readonly property int rulerLength: Math.max(10, Theme.panelHeight - 12)
    readonly property color rulerColor: Theme.unifiedSectionPills
        ? Theme.barBorder : Theme.pillBorder

    // Popups look up their buttons by element key, so moving an element does
    // not break its popup anchor.
    property var elementButtons: ({})
    readonly property var actionElementKeys: ["bluetooth", "network", "volume",
        "brightness", "battery", "power", "overflow"]

    // The action section can outgrow a narrow screen edge. These are calculated
    // from offscreen measurements so sectionElements() never depends on the
    // size of the Flow it is directly feeding (which would create a loop).
    property bool measureOnly: false
    property var rightBaseKeys: []
    property var rightMeasuredKeys: []
    property var rightVisibleKeys: []
    property var overflowKeys: []
    property bool overflowActive: false

    screen: modelData

    // Non-floating panels span the whole edge. An island only anchors to its
    // edge, which lets the compositor centre it on the other axis.
    anchors.top: edge === "top" || (vertical && !island)
    anchors.bottom: edge === "bottom" || (vertical && !island)
    anchors.left: edge === "left" || (!vertical && !island)
    anchors.right: edge === "right" || (!vertical && !island)

    // Reserved area keeps the original top gap while panelHeight controls the
    // visible bar thickness.
    implicitWidth: vertical
        ? Theme.barHeight
        : (island ? islandWidth : 0)
    implicitHeight: !vertical
        ? Theme.barHeight
        : (island ? islandHeight : 0)
    exclusiveZone: (bar.hiddenHere || island) ? 0 : Theme.barHeight
    color: "transparent"
    visible: !bar.hiddenHere
        && (!island || bar.islandRevealed || bar.islandReveal > 0.001)
    // OnDemand focus lets the QtWidgets tray menu receive keyboard input.
    focusable: true

    // The software dimmer uses this same layer but is created after the bar,
    // so it paints over the bar and the bar dims with the monitor.
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-topbar-" + (screen ? screen.name : "x")
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

    readonly property var wifiDevice: {
        const devices = Networking.devices.values;
        for (let i = 0; i < devices.length; i++) {
            if (devices[i].type === DeviceType.Wifi)
                return devices[i];
        }
        return null;
    }

    readonly property var connectedNetwork: {
        if (!wifiDevice)
            return null;
        const list = wifiDevice.networks.values;
        for (let i = 0; i < list.length; i++) {
            if (list[i].connected)
                return list[i];
        }
        return null;
    }

    // NetworkManager can expose unmanaged virtual interfaces as wired; those
    // should not make the bar claim Ethernet is connected.
    readonly property var wiredDevice: {
        const devices = Networking.devices.values;
        for (let i = 0; i < devices.length; i++) {
            const device = devices[i];
            if (device.type !== DeviceType.Wired || device.nmManaged === false)
                continue;
            if (device.connected || (device.network && device.network.connected))
                return device;
        }
        return null;
    }

    readonly property string networkIcon: {
        if (connectedNetwork)
            return signalIcon(connectedNetwork.signalStrength);
        if (wiredDevice)
            return "󰈀";
        return (wifiDevice && Networking.wifiEnabled) ? "󰤯" : "󰤭";
    }

    readonly property string networkLabel: {
        if (connectedNetwork)
            return shorten(connectedNetwork.name, 20);
        if (wiredDevice)
            return "Ethernet";
        return "Offline";
    }

    readonly property string networkMode: {
        if (connectedNetwork)
            return "wifi";
        if (wiredDevice)
            return "ethernet";
        return wifiDevice ? "wifi" : "offline";
    }

    readonly property real networkSignal: connectedNetwork
        ? connectedNetwork.signalStrength : 0

    readonly property bool networkOn: connectedNetwork !== null
        || wiredDevice !== null
        || (wifiDevice !== null && Networking.wifiEnabled)

    readonly property bool networkBusy: {
        if (wiredDevice !== null && connectedNetwork === null)
            return false;
        if (wifiDevice) {
            if (wifiDevice.state === ConnectionState.Connecting)
                return true;
            const list = wifiDevice.networks.values;
            for (let i = 0; i < list.length; i++) {
                if (list[i].state === ConnectionState.Connecting)
                    return true;
            }
            if (wifiDevice.scannerEnabled)
                return true;
        }
        const devices = Networking.devices.values;
        for (let i = 0; i < devices.length; i++) {
            if (devices[i].state === ConnectionState.Connecting)
                return true;
        }
        return false;
    }

    readonly property var battery: UPower.displayDevice
    readonly property real batteryPercent: battery ? battery.percentage * 100 : 0

    // BlueZ connects asynchronously; these bindings pick the adapter up when
    // it appears rather than caching an empty list on first load.
    readonly property var btAdapter: Bluetooth.defaultAdapter
    readonly property bool btOn: btAdapter && btAdapter.enabled

    readonly property var btConnectedDevices: {
        const all = Bluetooth.devices.values;
        const list = [];
        for (let i = 0; i < all.length; i++) {
            const device = all[i];
            if (device.connected
                && (!btAdapter || !device.adapter || device.adapter === btAdapter))
                list.push(device);
        }
        return list;
    }

    readonly property var btPrimaryDevice: btConnectedDevices.length > 0
        ? btConnectedDevices[0]
        : null

    readonly property string bluetoothLabel: btPrimaryDevice
        ? shorten(btPrimaryDevice.name || btPrimaryDevice.deviceName
                  || btPrimaryDevice.address, 14)
        : ""

    function bluetoothIcon() {
        if (btPrimaryDevice) {
            const icon = (btPrimaryDevice.icon || "").toLowerCase();
            return (icon.indexOf("audio") >= 0 || icon.indexOf("head") >= 0)
                ? "󰂰" : "󰂱";
        }
        if (btOn)
            return (btAdapter && btAdapter.discovering) ? "󰂴" : "󰂯";
        return "󰂲";
    }

    // Bind the audio nodes so their volume/mute state is available.
    PwObjectTracker {
        objects: [Pipewire.defaultAudioSink, Pipewire.defaultAudioSource]
    }

    function togglePopup(popup) {
        if (activePopup === popup) {
            closePopup();
            return;
        }

        // Mapping or changing a popup can briefly clear the focus grab. Keep
        // that from closing the popup we are opening.
        switchingPopup = true;
        popupSwitchGuard.restart();
        const fromKey = bar.popupActionKey(activePopup);
        const toKey = bar.popupActionKey(popup);

        if (fromKey && toKey) {
            actionPopupHost.switchPopup(activePopup, popup);
            activePopup = popup;
        } else {
            if (activePopup)
                activePopup.close();
            activePopup = popup;
            popup.open();
        }
        popupKeySink.forceActiveFocus(Qt.PopupFocusReason);
    }

    function closePopup() {
        if (activePopup)
            activePopup.close();
        activePopup = null;
    }

    // Keyboard entry points used by the shell IPC handler.
    function cycleActionPopup() {
        const keys = actionPopupHost.cycleKeys;
        if (!keys.length)
            return;
        const currentKey = bar.popupActionKey(activePopup);
        const index = keys.indexOf(currentKey);
        const nextKey = keys[(index + 1) % keys.length];
        bar.togglePopup(actionPopupHost.contentFor(nextKey));
    }

    function toggleCalendar() {
        if (bar.calendarPopup) {
            bar.togglePopup(bar.calendarPopup);
            return;
        }
        if (bar.calendarLoaded)
            return;
        bar.calendarLoaded = true;
        bar.calendarNeedOpen = true;
    }

    function calendarVisibilityChanged(popup) {
        if (popup && !popup.visible)
            calendarUnloadTimer.restart();
    }

    function shorten(text, length) {
        if (!text)
            return "";
        return text.length > length ? text.substring(0, length - 1) + "…" : text;
    }

    // Settings store pill placement as 0..1 along the active edge axis. The
    // attached unified bar reaches the screen corners, so it uses the whole
    // edge instead of the detached bar's margin.
    function axisX(fraction, width, inset) {
        const pad = inset === undefined ? 0 : inset;
        const margin = (bar.cornersAttached ? 0 : Theme.sideMargin) + pad;
        const span = Math.max(0, bar.width - margin * 2 - width);
        const f = Math.min(1, Math.max(0, fraction));
        return margin + f * span;
    }

    function axisY(fraction, height, inset) {
        const pad = inset === undefined ? 0 : inset;
        const margin = (bar.cornersAttached ? 0 : Theme.sideMargin) + pad;
        const span = Math.max(0, bar.height - margin * 2 - height);
        const f = Math.min(1, Math.max(0, fraction));
        return margin + f * span;
    }

    function sameKeys(first, second) {
        const a = first || [];
        const b = second || [];
        if (a.length !== b.length)
            return false;
        for (let i = 0; i < a.length; i++) {
            if (a[i] !== b[i])
                return false;
        }
        return true;
    }

    function baseRightKeys() {
        const layout = Theme.elementLayout || ({});
        const list = layout.right || [];
        const out = [];
        for (let i = 0; i < list.length; i++) {
            const key = list[i];
            if (bar.elementVisible(key) && out.indexOf(key) < 0)
                out.push(key);
        }
        return out;
    }

    function statusAxisSize() {
        if (!bar.elementVisible("status"))
            return 0;

        let count = 0;
        let total = 0;
        function add(size, slots) {
            total += size * slots;
            count += slots;
        }

        if (RecordingState.active)
            add(bar.vertical ? 48 : 62, 1);
        if (RecordingState.active && ReplayState.active)
            add(1, 1);
        if (ReplayState.active)
            add(bar.vertical ? 48 : 62, 1);
        if (IdleState.active)
            add(26, 1);
        if (ControllerState.connected)
            add(26, 1);
        if (bar.statusHasTrailing() && count > 0)
            add(1, 1);

        return total + Math.max(0, count - 1) * 2;
    }

    function trayAxisSize() {
        if (!bar.elementVisible("tray"))
            return 0;
        const count = SystemTray.items.values.length;
        return count > 0 ? count * 24 + 1 : 0;
    }

    function measuredAxisSize(item) {
        return bar.vertical ? item.implicitHeight : item.implicitWidth;
    }

    function availableRightSize() {
        const s = bar.screen;
        const axis = bar.vertical
            ? (s ? s.height : bar.height)
            : (s ? s.width : bar.width);
        const margin = (bar.cornersAttached ? 0 : Theme.sideMargin)
            + bar.contentInset;
        const centerSize = bar.vertical
            ? centerContent.implicitHeight
            : centerContent.implicitWidth;

        let centerEnd;
        if (bar.island) {
            // The island is sized from its sections, so use its saved fraction
            // instead of reading a position that depends on the action section.
            const f = Math.min(1, Math.max(0, Theme.pillCenter));
            centerEnd = f * Math.max(0, axis - centerSize) + centerSize;
        } else {
            centerEnd = (bar.vertical ? centerContent.y : centerContent.x)
                + centerSize;
        }
        return Math.max(0, axis - margin - centerEnd - bar.sectionGap);
    }

    // Update offscreen measurements first, then calculate in a later frame so
    // the Loader-created children have their final implicit sizes.
    function refreshActionOverflow() {
        const keys = bar.baseRightKeys();
        if (!bar.sameKeys(keys, bar.rightBaseKeys)) {
            const measured = [];
            for (let i = 0; i < keys.length; i++) {
                if (keys[i] !== "tray" && keys[i] !== "status")
                    measured.push(keys[i]);
            }

            bar.measureOnly = true;
            fullMeasureRepeater.model = measured;
            bar.measureOnly = false;

            bar.rightBaseKeys = keys;
            bar.rightMeasuredKeys = measured;
            Qt.callLater(function () { bar.measureActionOverflow(); });
            return;
        }
        bar.measureActionOverflow();
    }

    function measureActionOverflow() {
        const keys = bar.rightBaseKeys || [];
        const sizes = [];
        const spacing = 2;

        for (let i = 0; i < keys.length; i++) {
            if (keys[i] === "tray") {
                sizes.push(bar.trayAxisSize());
                continue;
            }
            if (keys[i] === "status") {
                sizes.push(bar.statusAxisSize());
                continue;
            }

            const index = bar.rightMeasuredKeys.indexOf(keys[i]);
            const loader = index >= 0 ? fullMeasureRepeater.itemAt(index) : null;
            sizes.push(loader && loader.item
                ? bar.measuredAxisSize(loader.item) : 26);
        }

        let full = Math.max(0, keys.length - 1) * spacing;
        for (let i = 0; i < sizes.length; i++)
            full += sizes[i];

        const available = bar.availableRightSize();
        let visible = keys.slice();
        let hidden = [];
        let active = false;

        if (full > available && keys.length > 0) {
            const moreSize = Math.max(26, bar.measuredAxisSize(overflowProbe));
            let drop = 0;
            for (; drop < keys.length; drop++) {
                let candidate = moreSize;
                const remaining = keys.length - drop - 1;
                if (remaining > 0) {
                    for (let i = drop + 1; i < keys.length; i++)
                        candidate += sizes[i];
                    candidate += remaining * spacing;
                }
                if (candidate <= available)
                    break;
            }

            hidden = keys.slice(0, drop);
            visible = keys.slice(drop);
            active = true;
        }

        if (!bar.sameKeys(visible, bar.rightVisibleKeys)
            || !bar.sameKeys(hidden, bar.overflowKeys)
            || active !== bar.overflowActive) {
            bar.rightVisibleKeys = visible;
            bar.overflowKeys = hidden;
            bar.overflowActive = active;
        }
    }

    function overflowIcon(key) {
        switch (key) {
            case "tray": return "󰀻";
            case "status": return "󰅶";
            case "bluetooth": return bar.bluetoothIcon();
            case "network": return bar.networkIcon;
            case "volume": return bar.volumeIcon();
            case "brightness": return "󰃠";
            case "battery": return bar.batteryIcon();
            case "power": return "⏻";
        }
        return "";
    }

    function overflowLabel(key) {
        switch (key) {
            case "tray": return "System tray";
            case "status": return "Status";
            case "bluetooth": return "Bluetooth";
            case "network": return "Network";
            case "volume": return "Volume";
            case "brightness": return "Brightness";
            case "battery": return "Battery";
            case "power": return "Power";
        }
        return key;
    }

    function activateOverflowKey(key) {
        switch (key) {
            case "bluetooth": bar.togglePopup(bluetoothPopup); break;
            case "network": bar.togglePopup(networkPopup); break;
            case "volume": bar.togglePopup(volumePopup); break;
            case "brightness": bar.togglePopup(brightnessPopup); break;
            case "battery": bar.togglePopup(batteryPopup); break;
            case "power": bar.togglePopup(powerPopup); break;
            default: break;
        }
    }

    // Elements can be reassigned to any section from the Appearance preview.
    // A section is only laid out when at least one of its elements is usable.
    function elementVisible(key) {
        switch (key) {
            case "appMenu": return Theme.showAppMenu;
            case "workspaces": return Theme.showWorkspaces;
            case "clock": return Theme.showClock;
            case "tray": return Theme.showTray && SystemTray.items.values.length > 0;
            case "bluetooth": return Theme.showBluetooth;
            // One status slot before Bluetooth. All active symbols are drawn
            // together: replay, recording, the idle inhibitor and any game
            // controller that is currently plugged in.
            case "status":
                return RecordingState.active || ReplayState.active
                    || IdleState.active || ControllerState.connected;
            case "network": return Theme.showNetwork;
            case "volume": return Theme.showVolume;
            case "brightness":
                return Theme.showBrightness && !!brightnessPopup
                    && brightnessPopup.available;
            case "battery":
                return Theme.showBattery && bar.battery !== null
                    && bar.battery.isPresent;
            case "power": return Theme.showPower;
        }
        return false;
    }

    function sectionElements(which) {
        if (which === "right" && bar.overflowActive) {
            const visible = bar.rightVisibleKeys || [];
            return ["overflow"].concat(visible);
        }

        const layout = Theme.elementLayout || ({});
        const list = layout[which] || [];
        const out = [];
        for (let i = 0; i < list.length; i++) {
            const key = list[i];
            if (bar.elementVisible(key) && out.indexOf(key) < 0)
                out.push(key);
        }
        return out;
    }

    function sectionVisible(which) {
        return bar.sectionElements(which).length > 0;
    }

    function sectionContent(which) {
        return which === "left" ? leftContent
            : (which === "center" ? centerContent : rightContent);
    }

    function sectionRulers(which) {
        const content = bar.sectionContent(which);
        if (!content)
            return [];

        const cx = content.x + content.implicitWidth / 2;
        const cy = content.y + content.implicitHeight / 2;

        // Horizontal bars used to get short ticks above and below each
        // section. They read as stray lines, so only vertical bars keep
        // rulers, where they flank the stack instead.
        if (!bar.vertical)
            return [];

        const half = bar.rulerLength / 2;
        return [
            Qt.rect(cx - content.implicitWidth / 2 - bar.rulerGap,
                cy - half, 1, bar.rulerLength),
            Qt.rect(cx + content.implicitWidth / 2 + bar.rulerGap - 1,
                cy - half, 1, bar.rulerLength)
        ];
    }

    function componentFor(key) {
        if (key === "appMenu") return appMenuComponent;
        if (key === "workspaces") return workspacesComponent;
        if (key === "clock") return bar.vertical ? clockVerticalComponent : clockComponent;
        if (key === "tray") return trayComponent;
        if (key === "bluetooth") return bluetoothComponent;
        if (key === "status") return statusComponent;
        if (key === "overflow") return overflowComponent;
        if (key === "network") return networkComponent;
        if (key === "volume") return volumeComponent;
        if (key === "brightness") return brightnessComponent;
        if (key === "battery") return batteryComponent;
        if (key === "power") return powerComponent;
        return null;
    }

    function registerElement(key, item) {
        if (!item || bar.measureOnly) return;
        const next = {};
        for (const k in elementButtons) next[k] = elementButtons[k];
        next[key] = item;
        elementButtons = next;
    }

    function unregisterElement(key, item) {
        if (bar.measureOnly || elementButtons[key] !== item) return;
        const next = {};
        for (const k in elementButtons) {
            if (k !== key) next[k] = elementButtons[k];
        }
        elementButtons = next;
    }

    function elementButton(key) {
        return elementButtons[key] || null;
    }

    function powerHasLeading() {
        const layout = Theme.elementLayout || ({});
        const sections = ["left", "center", "right"];
        for (let s = 0; s < sections.length; s++) {
            const list = layout[sections[s]] || [];
            const idx = list.indexOf("power");
            if (idx <= 0) continue;
            for (let i = 0; i < idx; i++) {
                if (bar.elementVisible(list[i]))
                    return true;
            }
        }
        return false;
    }

    function statusHasTrailing() {
        const layout = Theme.elementLayout || ({});
        const sections = ["left", "center", "right"];
        for (let s = 0; s < sections.length; s++) {
            const list = layout[sections[s]] || [];
            const idx = list.indexOf("status");
            if (idx < 0) continue;
            for (let i = idx + 1; i < list.length; i++) {
                if (bar.elementVisible(list[i]))
                    return true;
            }
        }
        return false;
    }

    // Island sections keep their compact width but follow the order chosen by
    // the same left/center/right position controls used by the other layouts.

    function visibleSectionCount() {
        let count = 0;
        if (bar.sectionVisible("left")) count++;
        if (bar.sectionVisible("center")) count++;
        if (bar.sectionVisible("right")) count++;
        return count;
    }

    function sectionOrder() {
        const sections = [];
        if (bar.sectionVisible("left"))
            sections.push({ name: "left", fraction: Theme.pillLeft });
        if (bar.sectionVisible("center"))
            sections.push({ name: "center", fraction: Theme.pillCenter });
        if (bar.sectionVisible("right"))
            sections.push({ name: "right", fraction: Theme.pillRight });
        sections.sort((a, b) => a.fraction - b.fraction);
        return sections;
    }

    function sectionAxisSize(which) {
        if (which === "left")
            return bar.vertical ? leftContent.implicitHeight : leftContent.implicitWidth;
        if (which === "center")
            return bar.vertical ? centerContent.implicitHeight : centerContent.implicitWidth;
        return bar.vertical ? rightContent.implicitHeight : rightContent.implicitWidth;
    }

    function islandSectionStart(which) {
        const order = bar.sectionOrder();
        let start = 0;
        for (let i = 0; i < order.length; i++) {
            if (order[i].name === which)
                return start;
            start += bar.sectionAxisSize(order[i].name) + bar.sectionGap;
        }
        return start;
    }

    // hyprctl reports global coordinates, so compare against the screen's
    // global geometry rather than the bar window's local position.
    function cursorNearEdge() {
        if (!bar.cursorKnown || !screen)
            return false;
        const x0 = screen.x;
        const y0 = screen.y;
        const x1 = x0 + screen.width;
        const y1 = y0 + screen.height;
        if (bar.cursorX < x0 || bar.cursorX > x1
            || bar.cursorY < y0 || bar.cursorY > y1)
            return false;
        if (bar.edge === "top")
            return bar.cursorY - y0 <= bar.edgeHotZone;
        if (bar.edge === "bottom")
            return y1 - bar.cursorY <= bar.edgeHotZone;
        if (bar.edge === "left")
            return bar.cursorX - x0 <= bar.edgeHotZone;
        if (bar.edge === "right")
            return x1 - bar.cursorX <= bar.edgeHotZone;
        return false;
    }

    // The revealed island is centred on its edge by the compositor. Recreate
    // that geometry so the pointer can move from the edge onto the bar without
    // it disappearing.
    function islandBounds() {
        if (!screen)
            return { x: -1, y: -1, w: 0, h: 0 };
        const cross = Theme.barHeight;
        const active = bar.vertical ? islandHeight : islandWidth;
        return bar.vertical
            ? {
                x: bar.edge === "left" ? screen.x : screen.x + screen.width - cross,
                y: screen.y + (screen.height - active) / 2,
                w: cross,
                h: active
            }
            : {
                x: screen.x + (screen.width - active) / 2,
                y: bar.edge === "bottom" ? screen.y + screen.height - cross : screen.y,
                w: active,
                h: cross
            };
    }

    function cursorInsideIsland() {
        if (!bar.cursorKnown)
            return false;
        const b = bar.islandBounds();
        const pad = 6;
        return bar.cursorX >= b.x - pad && bar.cursorX <= b.x + b.w + pad
            && bar.cursorY >= b.y - pad && bar.cursorY <= b.y + b.h + pad;
    }

    // Popups attach to the inside of the bar, whichever edge it occupies.
    // align "center" centres on the target; "start" aligns the trailing edge.
    function popupX(item, popupWidth, align) {
        if (!item)
            return 0;
        if (bar.vertical)
            return bar.edge === "left"
                ? bar.width + bar.popupGap : -popupWidth - bar.popupGap;
        const p = item.mapToItem(bar.contentItem, 0, 0);
        const x = align === "center"
            ? p.x + item.width / 2 - popupWidth / 2
            : p.x + item.width - popupWidth;
        return Math.round(Math.max(8, Math.min(x, bar.width - popupWidth - 8)));
    }

    function popupY(item, popupHeight, align) {
        if (!item)
            return 0;
        if (!bar.vertical)
            return bar.bottom
                ? -popupHeight - bar.popupGap : bar.height + bar.popupGap;
        const p = item.mapToItem(bar.contentItem, 0, 0);
        const y = align === "center"
            ? p.y + item.height / 2 - popupHeight / 2
            : p.y + item.height - popupHeight;
        return Math.round(Math.max(8, Math.min(y, bar.height - popupHeight - 8)));
    }

    // All action popups share one anchor point: the middle of the visible
    // action icons. This stays fixed when switching between icons.
    function actionSectionCenter() {
        let min = Infinity;
        let max = -Infinity;

        for (let i = 0; i < bar.actionElementKeys.length; i++) {
            const item = bar.elementButton(bar.actionElementKeys[i]);
            if (!item || !item.visible)
                continue;

            const p = item.mapToItem(bar.contentItem, 0, 0);
            const start = bar.vertical ? p.y : p.x;
            const size = bar.vertical ? item.height : item.width;
            min = Math.min(min, start);
            max = Math.max(max, start + size);
        }

        if (max < min) {
            const p = rightContent.mapToItem(bar.contentItem, 0, 0);
            min = bar.vertical ? p.y : p.x;
            max = min + (bar.vertical ? rightContent.implicitHeight
                                      : rightContent.implicitWidth);
        }

        return (min + max) / 2;
    }

    function actionPopupX(popupWidth) {
        if (bar.vertical)
            return bar.edge === "left"
                ? bar.width + bar.popupGap : -popupWidth - bar.popupGap;

        let x = bar.actionSectionCenter() - popupWidth / 2;
        const screenObj = bar.screen;
        if (screenObj) {
            const min = 8 - bar.screenOriginX;
            const max = screenObj.width - popupWidth - 8 - bar.screenOriginX;
            x = min <= max
                ? Math.max(min, Math.min(x, max))
                : (screenObj.width - popupWidth) / 2 - bar.screenOriginX;
        }
        return Math.round(x);
    }

    function actionPopupY(popupHeight) {
        if (!bar.vertical)
            return bar.bottom
                ? -popupHeight - bar.popupGap : bar.height + bar.popupGap;

        let y = bar.actionSectionCenter() - popupHeight / 2;
        const screenObj = bar.screen;
        if (screenObj) {
            const min = 8 - bar.screenOriginY;
            const max = screenObj.height - popupHeight - 8 - bar.screenOriginY;
            y = min <= max
                ? Math.max(min, Math.min(y, max))
                : (screenObj.height - popupHeight) / 2 - bar.screenOriginY;
        }
        return Math.round(y);
    }

    // End of the visible action icons along the bar's long axis. The overflow
    // dropdown hangs off this edge so it never sits on top of the clock.
    function actionSectionEnd() {
        let end = -Infinity;
        for (let i = 0; i < bar.actionElementKeys.length; i++) {
            const item = bar.elementButton(bar.actionElementKeys[i]);
            if (!item || !item.visible)
                continue;
            const p = item.mapToItem(bar.contentItem, 0, 0);
            const edge = bar.vertical ? p.y + item.height : p.x + item.width;
            end = Math.max(end, edge);
        }

        if (end === -Infinity) {
            const p = rightContent.mapToItem(bar.contentItem, 0, 0);
            end = bar.vertical ? p.y + rightContent.implicitHeight
                               : p.x + rightContent.implicitWidth;
        }
        return end;
    }

    function overflowPopupY(popupHeight) {
        if (!bar.vertical)
            return bar.actionPopupY(popupHeight);

        let y = bar.actionSectionEnd() + 2;
        const screenObj = bar.screen;
        if (screenObj) {
            const min = 8 - bar.screenOriginY;
            const max = screenObj.height - popupHeight - 8 - bar.screenOriginY;
            y = min <= max
                ? Math.max(min, Math.min(y, max))
                : (screenObj.height - popupHeight) / 2 - bar.screenOriginY;
        } else {
            y = Math.min(y, bar.height - popupHeight - 8);
        }
        return Math.round(Math.max(0, y));
    }

    function signalIcon(strength) {
        if (strength > 75) return "󰤨";
        if (strength > 50) return "󰤥";
        if (strength > 25) return "󰤢";
        if (strength > 0) return "󰤟";
        return "󰤯";
    }

    function volumeIcon() {
        const audio = volumePopup.sinkAudio;
        if (!audio)
            return "󰕾";
        if (audio.muted)
            return "󰖁";
        if (audio.volume <= 0.01)
            return "󰕿";
        if (audio.volume < 0.5)
            return "󰖀";
        return "󰕾";
    }

    function batteryIcon() {
        if (!battery || !battery.isPresent)
            return "󰂑";
        if (battery.state === UPowerDeviceState.Charging)
            return batteryPercent >= 95 ? "󰂅" : "󰂄";
        if (batteryPercent >= 90)
            return "󰁹";
        if (batteryPercent >= 70)
            return "󰂂";
        if (batteryPercent >= 50)
            return "󰁾";
        if (batteryPercent >= 30)
            return "󰁼";
        if (batteryPercent >= 15)
            return "󰁻";
        return "󰁺";
    }

    Connections {
        target: bar.activePopup
        ignoreUnknownSignals: true

        function onVisibleChanged() {
            if (bar.activePopup && !bar.activePopup.visible)
                bar.activePopup = null;
        }
    }

    HyprlandFocusGrab {
        id: focusGrab
        active: bar.activePopup !== null
        windows: bar.allPopupWindows
        onCleared: {
            if (!bar.switchingPopup)
                bar.closePopup();
        }
    }

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    // ---- Content sections ---------------------------------------------
    // The same three sections are reused by all layouts. Elements are placed
    // into them from bar.elementLayout; only backgrounds and positions change.

    Flow {
        id: leftContent
        flow: bar.vertical ? Flow.TopToBottom : Flow.LeftToRight
        spacing: 2
        opacity: Math.max(bar.pillsFade, bar.unifiedFade, bar.islandFade)
            * (bar.island ? bar.islandReveal : 1)

        x: {
            if (bar.island)
                return bar.vertical
                    ? islandBg.x + (islandBg.width - leftContent.implicitWidth) / 2
                    : islandBg.x + bar.pillPad + bar.islandSectionStart("left");
            if (bar.unified)
                return bar.vertical
                    ? bar.unifiedX + (bar.unifiedWidth - leftContent.implicitWidth) / 2
                    : bar.axisX(Theme.pillLeft, leftContent.implicitWidth, bar.contentInset);
            return leftPillBg.x + (leftPillBg.width - leftContent.implicitWidth) / 2;
        }
        y: {
            if (bar.island)
                return bar.vertical
                    ? islandBg.y + bar.pillPad + bar.islandSectionStart("left")
                    : islandBg.y + (islandBg.height - leftContent.implicitHeight) / 2;
            if (bar.unified)
                return bar.vertical
                    ? bar.axisY(Theme.pillLeft, leftContent.implicitHeight, bar.contentInset)
                    : bar.unifiedY + (bar.unifiedHeight - leftContent.implicitHeight) / 2;
            return leftPillBg.y + (leftPillBg.height - leftContent.implicitHeight) / 2;
        }

        Repeater {
            model: bar.sectionElements("left")
            delegate: Loader { sourceComponent: bar.componentFor(modelData) }
        }
    }

    Flow {
        id: centerContent
        flow: bar.vertical ? Flow.TopToBottom : Flow.LeftToRight
        spacing: 2
        opacity: Math.max(bar.pillsFade, bar.unifiedFade, bar.islandFade)
            * (bar.island ? bar.islandReveal : 1)

        x: {
            if (bar.island)
                return bar.vertical
                    ? islandBg.x + (islandBg.width - centerContent.implicitWidth) / 2
                    : islandBg.x + bar.pillPad + bar.islandSectionStart("center");
            if (bar.unified)
                return bar.vertical
                    ? bar.unifiedX + (bar.unifiedWidth - centerContent.implicitWidth) / 2
                    : bar.axisX(Theme.pillCenter, centerContent.implicitWidth, bar.contentInset);
            return centerPillBg.x + (centerPillBg.width - centerContent.implicitWidth) / 2;
        }
        y: {
            if (bar.island)
                return bar.vertical
                    ? islandBg.y + bar.pillPad + bar.islandSectionStart("center")
                    : islandBg.y + (islandBg.height - centerContent.implicitHeight) / 2;
            if (bar.unified)
                return bar.vertical
                    ? bar.axisY(Theme.pillCenter, centerContent.implicitHeight, bar.contentInset)
                    : bar.unifiedY + (bar.unifiedHeight - centerContent.implicitHeight) / 2;
            return centerPillBg.y + (centerPillBg.height - centerContent.implicitHeight) / 2;
        }

        Repeater {
            model: bar.sectionElements("center")
            delegate: Loader { sourceComponent: bar.componentFor(modelData) }
        }
    }

    Flow {
        id: rightContent
        flow: bar.vertical ? Flow.TopToBottom : Flow.LeftToRight
        spacing: 2
        opacity: Math.max(bar.pillsFade, bar.unifiedFade, bar.islandFade)
            * (bar.island ? bar.islandReveal : 1)

        x: {
            if (bar.island)
                return bar.vertical
                    ? islandBg.x + (islandBg.width - rightContent.implicitWidth) / 2
                    : islandBg.x + bar.pillPad + bar.islandSectionStart("right");
            if (bar.unified)
                return bar.vertical
                    ? bar.unifiedX + (bar.unifiedWidth - rightContent.implicitWidth) / 2
                    : bar.axisX(Theme.pillRight, rightContent.implicitWidth, bar.contentInset);
            return rightPillBg.x + (rightPillBg.width - rightContent.implicitWidth) / 2;
        }
        y: {
            if (bar.island)
                return bar.vertical
                    ? islandBg.y + bar.pillPad + bar.islandSectionStart("right")
                    : islandBg.y + (islandBg.height - rightContent.implicitHeight) / 2;
            if (bar.unified)
                return bar.vertical
                    ? bar.axisY(Theme.pillRight, rightContent.implicitHeight, bar.contentInset)
                    : bar.unifiedY + (bar.unifiedHeight - rightContent.implicitHeight) / 2;
            return rightPillBg.y + (rightPillBg.height - rightContent.implicitHeight) / 2;
        }

        Repeater {
            model: bar.sectionElements("right")
            delegate: Loader { sourceComponent: bar.componentFor(modelData) }
        }
    }

    // Offscreen copies used only to measure the full action section. Keeping
    // these separate lets the visible section shrink without a binding loop.
    Flow {
        id: fullMeasure
        flow: bar.vertical ? Flow.TopToBottom : Flow.LeftToRight
        spacing: 2
        x: -10000
        y: -10000
        opacity: 0
        enabled: false

        Repeater {
            id: fullMeasureRepeater
            model: []
            delegate: Loader {
                sourceComponent: bar.componentFor(modelData)
                onLoaded: if (item && "animationsActive" in item)
                    item.animationsActive = false
            }
        }
    }

    BarButton {
        id: overflowProbe
        vertical: bar.vertical
        icon: "⋯"
        label: ""
        animationsActive: false
        x: -10000
        y: -10000
        opacity: 0
        enabled: false
    }

    // ---- Element components --------------------------------------------

    Component {
        id: appMenuComponent

        BarButton {
            id: appMenu
            vertical: bar.vertical
            silent: true
            icon: "󰀻"

            Component.onCompleted: bar.registerElement("appMenu", appMenu)
            Component.onDestruction: bar.unregisterElement("appMenu", appMenu)

            onClicked: Quickshell.execDetached([
                Quickshell.env("HOME") + "/.config/quickshell/launcher/toggle.sh"
            ])
        }
    }

    Component {
        id: workspacesComponent

        Workspaces {
            id: ws
            vertical: bar.vertical
            screen: bar.screen

            Component.onCompleted: bar.registerElement("workspaces", ws)
            Component.onDestruction: bar.unregisterElement("workspaces", ws)
        }
    }

    readonly property string clockBadgeText: bar.notificationHistoryCount > 0
        ? (bar.notificationHistoryCount > 9
            ? "9+" : String(bar.notificationHistoryCount))
        : ""

    FileView {
        id: notificationHistoryFile
        path: bar.notificationHistoryPath
        preload: true
        blockLoading: true
        printErrors: false
        onLoadedChanged: if (loaded) bar.syncNotificationHistoryCount()
    }

    Timer {
        interval: 800
        repeat: true
        triggeredOnStart: true
        running: bar.visible && !bar.hiddenHere
        onTriggered: bar.syncNotificationHistoryCount()
    }

    Component {
        id: clockComponent

        BarButton {
            id: clockBtn
            anchors.centerIn: parent
            vertical: bar.vertical
            silent: true
            active: calendarPopup !== null && calendarPopup.visible

            icon: ""
            badgeText: bar.clockBadgeText
            label: bar.vertical
                ? ""
                : Qt.formatDateTime(clock.date, "ddd dd MMM") + "   "
                    + Qt.formatDateTime(clock.date, "HH:mm")

            Component.onCompleted: bar.registerElement("clock", clockBtn)
            Component.onDestruction: bar.unregisterElement("clock", clockBtn)

            onClicked: bar.toggleCalendar()
        }
    }

    // Vertical bars have no room for the horizontal date/time label, and the
    // old invisible icon left the clock blank. Show the date above a small
    // rule and the time as two stacked lines instead.
    Component {
        id: clockVerticalComponent

        Item {
            id: clockBtn
            anchors.centerIn: parent
            width: 26
            height: 74
            implicitWidth: 26
            implicitHeight: 74

            readonly property Item activeIconItem: clockStack
            function iconVisualCenterX() {
                return clockStack.x + clockStack.width / 2;
            }
            function iconVisualWidth() {
                return Math.min(18, Math.max(10, clockStack.width - 2));
            }

            Rectangle {
                anchors.fill: parent
                radius: Theme.controlRadiusFor(width, height)
                color: calendarPopup && calendarPopup.visible
                    ? Theme.barActive
                    : (mouse.containsMouse ? Theme.barHover : "transparent")

                Behavior on color { ColorAnimation { duration: Theme.motionFast } }
            }

            Column {
                id: clockStack
                anchors.centerIn: parent
                spacing: 1

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Qt.formatDateTime(clock.date, "dd")
                    font.family: Theme.mono
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    color: Theme.barInk
                }

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Qt.formatDateTime(clock.date, "MMM").toLowerCase()
                    font.family: Theme.mono
                    font.pixelSize: 9
                    color: Theme.barMutedInk
                }

                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 16
                    height: 1
                    color: Theme.barBorder
                }

                Column {
                    id: timeStack

                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 4

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: Qt.formatDateTime(clock.date, "HH")
                        font.family: Theme.mono
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        color: Theme.barInk
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: Qt.formatDateTime(clock.date, "mm")
                        font.family: Theme.mono
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        color: Theme.barInk
                    }
                }
            }

            Rectangle {
                id: verticalClockBadge

                property real pop: 1
                readonly property bool shown: bar.clockBadgeText !== ""

                visible: opacity > 0.01
                opacity: shown ? 1 : 0
                anchors.bottom: parent.top
                anchors.bottomMargin: 7
                anchors.horizontalCenter: parent.horizontalCenter
                z: 2
                width: 16
                height: 16
                radius: width / 2
                color: Theme.barSurfaceAlt
                border.width: 1
                border.color: Theme.barBorder
                transform: Scale {
                    origin.x: verticalClockBadge.width / 2
                    origin.y: verticalClockBadge.height / 2
                    xScale: verticalClockBadge.pop
                    yScale: verticalClockBadge.pop
                }

                Behavior on opacity {
                    enabled: !Theme.motionOff
                    NumberAnimation {
                        duration: Theme.motionFast
                        easing.type: Easing.OutCubic
                    }
                }

                Connections {
                    target: bar
                    function onClockBadgeTextChanged() {
                        if (bar.clockBadgeText !== "" && !Theme.motionOff)
                            verticalClockBadgePop.restart();
                    }
                }

                SequentialAnimation {
                    id: verticalClockBadgePop
                    NumberAnimation {
                        target: verticalClockBadge
                        property: "pop"
                        from: 1
                        to: Theme.m3Expressive ? 1.14 : 1.06
                        duration: Theme.m3Expressive ? 110 : 60
                        easing.type: Easing.OutCubic
                    }
                    NumberAnimation {
                        target: verticalClockBadge
                        property: "pop"
                        from: Theme.m3Expressive ? 1.14 : 1.06
                        to: 1
                        duration: Theme.m3Expressive
                            ? Theme.motionBase : Theme.motionFast
                        easing.type: Theme.m3Expressive
                            ? Theme.springEasing : Easing.OutCubic
                        easing.overshoot: Theme.m3Expressive ? 1.04 : 1.0
                    }
                }

                Text {
                    anchors.centerIn: parent
                    text: bar.clockBadgeText
                    font.family: Theme.mono
                    font.pixelSize: 9
                    font.weight: Font.DemiBold
                    color: Theme.barInk
                }
            }

            MouseArea {
                id: mouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: bar.toggleCalendar()
            }

            Component.onCompleted: bar.registerElement("clock", clockBtn)
            Component.onDestruction: bar.unregisterElement("clock", clockBtn)
        }
    }

    Component {
        id: trayComponent

        Flow {
            id: trayGroup
            flow: bar.vertical ? Flow.TopToBottom : Flow.LeftToRight
            spacing: 0

            Component.onCompleted: bar.registerElement("tray", trayGroup)
            Component.onDestruction: bar.unregisterElement("tray", trayGroup)

            Repeater {
                model: SystemTray.items

                delegate: TrayIcon {
                    ownerBar: bar
                    item: modelData
                }
            }

            // Flow pins raw children to the group's leading edge, so give the
            // separator a full-height slot and centre the visible line inside
            // it to line up with the 26px buttons beside it.
            Item {
                width: bar.vertical ? 26 : 1
                height: bar.vertical ? 1 : 26

                Rectangle {
                    anchors.centerIn: parent
                    width: bar.vertical ? 16 : 1
                    height: bar.vertical ? 1 : 16
                    color: Theme.barBorder
                }
            }
        }
    }

    Component {
        id: bluetoothComponent

        BarButton {
            id: bluetoothBtn
            silent: true
            externalActiveFill: true
            vertical: bar.vertical
            active: bluetoothPopup.visible
            muted: !bar.btOn && bar.btPrimaryDevice === null
            animationsActive: bar.animationsActive

            iconKind: "bluetooth"
            iconOn: bar.btOn
            iconConnected: bar.btPrimaryDevice !== null
            iconBusy: !!(bar.btAdapter && bar.btAdapter.discovering)

            icon: bar.bluetoothIcon()
            label: bar.bluetoothLabel

            Component.onCompleted: bar.registerElement("bluetooth", bluetoothBtn)
            Component.onDestruction: bar.unregisterElement("bluetooth", bluetoothBtn)

            onClicked: bar.togglePopup(bluetoothPopup)
        }
    }

    Component {
        id: statusComponent

        StatusIndicators {
            vertical: bar.vertical
            showSeparator: bar.statusHasTrailing()
        }
    }

    Component {
        id: networkComponent

        BarButton {
            id: networkBtn
            silent: true
            externalActiveFill: true
            vertical: bar.vertical
            active: networkPopup.visible
            animationsActive: bar.animationsActive

            iconKind: "network"
            iconMode: bar.networkMode
            iconOn: bar.networkOn
            iconConnected: bar.connectedNetwork !== null
                || bar.wiredDevice !== null
            iconBusy: bar.networkBusy
            iconStrength: bar.networkSignal

            icon: bar.networkIcon
            label: bar.networkLabel

            Component.onCompleted: bar.registerElement("network", networkBtn)
            Component.onDestruction: bar.unregisterElement("network", networkBtn)

            onClicked: bar.togglePopup(networkPopup)
        }
    }

    Component {
        id: volumeComponent

        BarButton {
            id: volumeBtn
            silent: true
            externalActiveFill: true
            vertical: bar.vertical
            active: volumePopup.visible
            animationsActive: bar.animationsActive

            iconKind: "volume"
            iconOn: volumePopup.sinkAudio !== null
            iconConnected: volumePopup.sinkAudio !== null
            iconMuted: volumePopup.sinkAudio
                ? volumePopup.sinkAudio.muted : false
            iconValue: volumePopup.sinkAudio
                ? volumePopup.sinkAudio.volume : 0

            icon: bar.volumeIcon()
            label: volumePopup.sinkAudio
                ? Math.round(volumePopup.sinkAudio.volume * 100) + "%"
                : "--"

            hoverExpand: !bar.vertical
            progressValue: volumePopup.sinkAudio
                ? Math.max(0, Math.min(1, volumePopup.sinkAudio.volume || 0))
                : 0
            progressColor: Theme.m3Expressive ? Theme.primary : Theme.accent
            progressMuted: volumePopup.sinkAudio
                ? volumePopup.sinkAudio.muted : true
            wheelAdjustable: true
            onExpansionGeometryChanged: bar.syncActionPill()
            onWheelScrolled: function(direction) {
                const audio = volumePopup.sinkAudio;
                if (!audio)
                    return;
                const current = Math.round((audio.volume || 0) * 100);
                const target = Math.max(0, Math.min(100,
                    current + direction * 5));
                audio.volume = target / 100;
            }

            Component.onCompleted: bar.registerElement("volume", volumeBtn)
            Component.onDestruction: bar.unregisterElement("volume", volumeBtn)

            onClicked: bar.togglePopup(volumePopup)
        }
    }

    Component {
        id: brightnessComponent

        BarButton {
            id: brightnessBtn
            silent: true
            externalActiveFill: true
            vertical: bar.vertical
            active: brightnessPopup.visible
            animationsActive: bar.animationsActive

            iconKind: "brightness"
            iconValue: brightnessPopup.percent

            icon: "󰃠"
            label: brightnessPopup.percent + "%"

            hoverExpand: !bar.vertical
            progressValue: Math.max(0, Math.min(1,
                brightnessPopup.percent / 100))
            progressColor: Theme.yellow
            wheelAdjustable: brightnessPopup.available
            onExpansionGeometryChanged: bar.syncActionPill()
            onWheelScrolled: function(direction) {
                if (!brightnessPopup.available)
                    return;
                const current = Math.round(brightnessPopup.percent);
                const target = Math.max(1, Math.min(100,
                    current + direction * 5));
                Brightness.applyAll(target);
            }

            Component.onCompleted: bar.registerElement("brightness", brightnessBtn)
            Component.onDestruction: bar.unregisterElement("brightness", brightnessBtn)

            onClicked: bar.togglePopup(brightnessPopup)
        }
    }

    Component {
        id: batteryComponent

        BarButton {
            id: batteryBtn
            silent: true
            externalActiveFill: true
            vertical: bar.vertical
            active: batteryPopup.visible
            animationsActive: bar.animationsActive

            iconKind: "battery"
            iconValue: bar.batteryPercent
            iconCharging: bar.battery !== null
                && bar.battery.state === UPowerDeviceState.Charging
            iconLow: bar.batteryPercent < 20

            icon: bar.batteryIcon()
            label: bar.battery && bar.battery.isPresent
                ? Math.round(bar.batteryPercent) + "%"
                : ""

            Component.onCompleted: bar.registerElement("battery", batteryBtn)
            Component.onDestruction: bar.unregisterElement("battery", batteryBtn)

            onClicked: bar.togglePopup(batteryPopup)
        }
    }

    Component {
        id: powerComponent

        // Explicit geometry keeps the leading separator and power button in
        // one centred group on every panel edge. A nested Flow could report a
        // stale implicit size, which left the power pill/icon sitting high and
        // pushed its bottom indicator below the bar.
        Item {
            id: powerGroup

            readonly property bool hasLeading: bar.powerHasLeading()
            implicitWidth: bar.vertical
                ? 26
                : (hasLeading ? 1 : 0) + powerBtn.implicitWidth
            implicitHeight: bar.vertical
                ? (hasLeading ? 1 : 0) + powerBtn.implicitHeight
                : 26
            width: implicitWidth
            height: implicitHeight

            Item {
                visible: powerGroup.hasLeading
                x: 0
                y: 0
                width: bar.vertical ? 26 : 1
                height: bar.vertical ? 1 : 26

                Rectangle {
                    anchors.centerIn: parent
                    width: bar.vertical ? 16 : 1
                    height: bar.vertical ? 1 : 16
                    color: Theme.barBorder
                }
            }

            BarButton {
                id: powerBtn
                silent: true

                width: implicitWidth
                height: implicitHeight
                vertical: bar.vertical
                active: powerPopup.visible
                externalActiveFill: true
                animationsActive: bar.animationsActive
                iconKind: "power"
                icon: "⏻"

                x: bar.vertical
                    ? (powerGroup.width - width) / 2
                    : (powerGroup.hasLeading ? 1 : 0)
                y: bar.vertical
                    ? (powerGroup.hasLeading ? 1 : 0)
                    : Math.round((powerGroup.height - height) / 2)

                Component.onCompleted: bar.registerElement("power", powerBtn)
                Component.onDestruction: bar.unregisterElement("power", powerBtn)

                onClicked: bar.togglePopup(powerPopup)
            }
        }
    }

    Component {
        id: overflowComponent

        BarButton {
            id: overflowBtn
            silent: true
            externalActiveFill: true
            vertical: bar.vertical
            active: overflowPopup && overflowPopup.visible

            icon: "⋯"
            tooltip: "More actions"

            Component.onCompleted: bar.registerElement("overflow", overflowBtn)
            Component.onDestruction: bar.unregisterElement("overflow", overflowBtn)

            onClicked: bar.togglePopup(overflowPopup)
        }
    }

    // ---- Layout geometry ----------------------------------------------

    // Island size is the sum of its sections plus padding and gaps.
    readonly property int islandWidth: bar.visibleSectionCount() === 0 ? 1
        : (leftContent.implicitWidth + centerContent.implicitWidth
            + rightContent.implicitWidth + pillPad * 2
            + Math.max(0, bar.visibleSectionCount() - 1) * sectionGap)
    readonly property int islandHeight: bar.visibleSectionCount() === 0 ? 1
        : (leftContent.implicitHeight + centerContent.implicitHeight
            + rightContent.implicitHeight + pillPad * 2
            + Math.max(0, bar.visibleSectionCount() - 1) * sectionGap)

    // Unified panel target geometry. The background animates toward these and
    // the sections are positioned from them, so a layout swap moves both in
    // step instead of snapping the panel while the content slides.
    // Attached modes still follow panelHeight; they only remove the side
    // margins and rounding, not the thickness control. Detached modes use one
    // outer gap on both sides so the window gap can match the bottom.
    readonly property real unifiedX: bar.cornersAttached
        ? (bar.vertical && bar.edge === "right" ? bar.width - Theme.panelHeight : 0)
        : (bar.vertical
            ? (bar.edge === "right"
                ? bar.width - Theme.barOuterInset - Theme.panelHeight
                : Theme.barOuterInset)
            : Theme.sideMargin)
    readonly property real unifiedY: bar.cornersAttached
        ? (!bar.vertical && bar.bottom ? bar.height - Theme.panelHeight : 0)
        : (bar.vertical
            ? Theme.sideMargin
            : (bar.bottom
                ? bar.height - Theme.barOuterInset - Theme.panelHeight
                : Theme.barOuterInset))
    readonly property real unifiedWidth: bar.cornersAttached
        ? (bar.vertical ? Theme.panelHeight : bar.width)
        : (bar.vertical ? Theme.panelHeight : bar.width - Theme.sideMargin * 2)
    readonly property real unifiedHeight: bar.cornersAttached
        ? (bar.vertical ? bar.height : Theme.panelHeight)
        : (bar.vertical ? bar.height - Theme.sideMargin * 2 : Theme.panelHeight)
    readonly property real unifiedRadius: bar.cornersAttached ? 0 : Theme.m3BarRadius
    readonly property int unifiedBorderWidth: bar.cornersAttached ? 0 : 1

    // Liquid glass reads the wallpaper behind the bar. Windows never sit under
    // an attached bar (its exclusive zone reserves the strip), so the wallpaper
    // is the correct, live backdrop and no screen capture is needed here.
    // The item is hidden but still rendered into the glass shader's texture.
    Item {
        id: glassBackdrop
        visible: true
        opacity: 0
        enabled: false
        x: -bar.screenOriginX
        y: -bar.screenOriginY
        width: bar.screen ? bar.screen.width : 1
        height: bar.screen ? bar.screen.height : 1

        Rectangle {
            anchors.fill: parent
            color: Theme.bg
        }

        Image {
            anchors.fill: parent
            // The glass pane captures this backdrop exactly once, when the
            // shader compiles. An asynchronous image is not decoded by then,
            // so the pane would sample the flat Rectangle below instead of
            // the wallpaper. Load synchronously so the first frame is correct.
            asynchronous: false
            cache: false
            smooth: true
            sourceSize.width: bar.screen ? bar.screen.width : 0
            sourceSize.height: bar.screen ? bar.screen.height : 0
            source: Theme.glassEnabled && bar.visible
                && Theme.resolvedWallpaper.length > 0
                ? "file://" + Theme.resolvedWallpaper : ""
            fillMode: Theme.wallpaperMode === "fit"
                ? Image.PreserveAspectFit
                : (Theme.wallpaperMode === "stretch"
                    ? Image.Stretch : Image.PreserveAspectCrop)
            // The panes sample a hidden texture, so a wallpaper swap only
            // shows up after the source is re-rendered explicitly.
            onStatusChanged: if (status === Image.Ready)
                bar.refreshGlassWallpaper()
        }
    }

    // Map a rectangle in bar-window coordinates to screen coordinates.
    function glassRect(x, y, w, h) {
        return Qt.rect(bar.screenOriginX + x, bar.screenOriginY + y, w, h);
    }

    // Re-render every pane's backdrop after the wallpaper image or its fit
    // mode changes. The shader samples a hidden item, which does not repaint
    // on its own, so without this the bar kept the previous wallpaper.
    function refreshGlassWallpaper() {
        // The image can load while the panes are still being constructed.
        if (leftGlass) leftGlass.refresh();
        if (centerGlass) centerGlass.refresh();
        if (rightGlass) rightGlass.refresh();
        if (unifiedGlass) unifiedGlass.refresh();
        if (islandGlass) islandGlass.refresh();
    }

    Connections {
        target: Theme
        function onWallpaperModeChanged() { bar.refreshGlassWallpaper() }
        function onResolvedWallpaperChanged() { bar.refreshGlassWallpaper() }
        function onLightModeChanged() { bar.refreshGlassWallpaper() }
        function onUiStyleChanged() { bar.refreshGlassWallpaper() }
        function onGlassEnabledChanged() {
            if (Theme.glassEnabled)
                bar.refreshGlassWallpaper();
        }
    }

    // Backgrounds are declared before the sections so content draws on top.
    GlassSurface {
        id: leftGlass
        visible: Theme.glassEnabled && leftPillBg.visible
        active: Theme.glassEnabled && leftPillBg.visible
        opacity: leftPillBg.opacity
        x: leftPillBg.x
        y: leftPillBg.y
        width: leftPillBg.width
        height: leftPillBg.height
        radius: leftPillBg.radius
        backdrop: glassBackdrop
        sourceRect: bar.glassRect(x, y, width, height)
        margin: 20
        pad: 4
        blur: Theme.glassPaneBlur
        tint: Theme.glassPaneTint
        tintColor: Theme.surface
        lighten: 0
        grain: 0
        lift: Theme.glassPaneLift
        strength: Theme.glassPaneStrength
        liveBackdrop: false
        shadow: 0
        dark: !Theme.lightMode
        fallbackColor: Qt.rgba(Theme.surface.r, Theme.surface.g, Theme.surface.b, 0.9)
        z: -1
    }

    Rectangle {
        id: leftPillBg
        visible: (bar.pills || bar.pillsFade > 0.001)
            && bar.sectionVisible("left")
        opacity: bar.pillsFade
        width: bar.vertical
            ? Theme.panelHeight
            : leftContent.implicitWidth + bar.pillPad * 2
        height: bar.vertical
            ? leftContent.implicitHeight + bar.pillPad * 2
            : Theme.panelHeight
        x: bar.vertical
            ? (bar.edge === "left"
                ? Theme.barOuterInset
                : bar.width - Theme.barOuterInset - width)
            : bar.axisX(Theme.pillLeft, width)
        y: bar.vertical
            ? bar.axisY(Theme.pillLeft, height)
            : (bar.bottom
                ? bar.height - Theme.barOuterInset - height
                : Theme.barOuterInset)
        radius: Theme.m3BarRadius
        color: Theme.panelFill(Theme.pillFill, "topbar", 0.78)
        border.width: Theme.glassEnabled ? 0 : 1
        border.color: Theme.pillBorder
        z: -1
    }

    GlassSurface {
        id: centerGlass
        visible: Theme.glassEnabled && centerPillBg.visible
        active: Theme.glassEnabled && centerPillBg.visible
        opacity: centerPillBg.opacity
        x: centerPillBg.x
        y: centerPillBg.y
        width: centerPillBg.width
        height: centerPillBg.height
        radius: centerPillBg.radius
        backdrop: glassBackdrop
        sourceRect: bar.glassRect(x, y, width, height)
        margin: 20
        pad: 4
        blur: Theme.glassPaneBlur
        tint: Theme.glassPaneTint
        tintColor: Theme.surface
        lighten: 0
        grain: 0
        lift: Theme.glassPaneLift
        strength: Theme.glassPaneStrength
        liveBackdrop: false
        shadow: 0
        dark: !Theme.lightMode
        fallbackColor: Qt.rgba(Theme.surface.r, Theme.surface.g, Theme.surface.b, 0.9)
        z: -1
    }

    Rectangle {
        id: centerPillBg
        visible: (bar.pills || bar.pillsFade > 0.001)
            && bar.sectionVisible("center")
        opacity: bar.pillsFade
        width: bar.vertical
            ? Theme.panelHeight
            : centerContent.implicitWidth + bar.pillPad * 2
        height: bar.vertical
            ? centerContent.implicitHeight + bar.pillPad * 2
            : Theme.panelHeight
        x: bar.vertical
            ? (bar.edge === "left"
                ? Theme.barOuterInset
                : bar.width - Theme.barOuterInset - width)
            : bar.axisX(Theme.pillCenter, width)
        y: bar.vertical
            ? bar.axisY(Theme.pillCenter, height)
            : (bar.bottom
                ? bar.height - Theme.barOuterInset - height
                : Theme.barOuterInset)
        radius: Theme.m3BarRadius
        color: Theme.panelFill(Theme.pillFill, "topbar", 0.78)
        border.width: Theme.glassEnabled ? 0 : 1
        border.color: Theme.pillBorder
        z: -1
    }

    GlassSurface {
        id: rightGlass
        visible: Theme.glassEnabled && rightPillBg.visible
        active: Theme.glassEnabled && rightPillBg.visible
        opacity: rightPillBg.opacity
        x: rightPillBg.x
        y: rightPillBg.y
        width: rightPillBg.width
        height: rightPillBg.height
        radius: rightPillBg.radius
        backdrop: glassBackdrop
        sourceRect: bar.glassRect(x, y, width, height)
        margin: 20
        pad: 4
        blur: Theme.glassPaneBlur
        tint: Theme.glassPaneTint
        tintColor: Theme.surface
        lighten: 0
        grain: 0
        lift: Theme.glassPaneLift
        strength: Theme.glassPaneStrength
        liveBackdrop: false
        shadow: 0
        dark: !Theme.lightMode
        fallbackColor: Qt.rgba(Theme.surface.r, Theme.surface.g, Theme.surface.b, 0.9)
        z: -1
    }

    Rectangle {
        id: rightPillBg
        visible: (bar.pills || bar.pillsFade > 0.001)
            && bar.sectionVisible("right")
        opacity: bar.pillsFade
        width: bar.vertical
            ? Theme.panelHeight
            : rightContent.implicitWidth + bar.pillPad * 2
        height: bar.vertical
            ? rightContent.implicitHeight + bar.pillPad * 2
            : Theme.panelHeight
        x: bar.vertical
            ? (bar.edge === "left"
                ? Theme.barOuterInset
                : bar.width - Theme.barOuterInset - width)
            : bar.axisX(Theme.pillRight, width)
        y: bar.vertical
            ? bar.axisY(Theme.pillRight, height)
            : (bar.bottom
                ? bar.height - Theme.barOuterInset - height
                : Theme.barOuterInset)
        radius: Theme.m3BarRadius
        color: Theme.panelFill(Theme.pillFill, "topbar", 0.78)
        border.width: Theme.glassEnabled ? 0 : 1
        border.color: Theme.pillBorder
        z: -1
    }

    GlassSurface {
        id: unifiedGlass
        visible: Theme.glassEnabled && unifiedBg.visible
        active: Theme.glassEnabled && unifiedBg.visible
        opacity: unifiedBg.opacity
        x: unifiedBg.x
        y: unifiedBg.y
        width: unifiedBg.width
        height: unifiedBg.height
        radius: unifiedBg.radius
        backdrop: glassBackdrop
        sourceRect: bar.glassRect(x, y, width, height)
        margin: 20
        pad: 4
        blur: Theme.glassPaneBlur
        tint: Theme.glassPaneTint
        tintColor: Theme.surface
        lighten: 0
        grain: 0
        lift: Theme.glassPaneLift
        strength: Theme.glassPaneStrength
        liveBackdrop: false
        shadow: 0
        dark: !Theme.lightMode
        fallbackColor: Qt.rgba(Theme.surface.r, Theme.surface.g, Theme.surface.b, 0.9)
        z: -1
    }

    Rectangle {
        id: unifiedBg
        visible: (bar.unified || bar.unifiedFade > 0.001)
            && bar.visibleSectionCount() > 0
        opacity: bar.unifiedFade
        x: bar.unifiedX
        y: bar.unifiedY
        width: bar.unifiedWidth
        height: bar.unifiedHeight
        radius: bar.unifiedRadius
        color: Theme.panelFill(Theme.pillFill, "topbar", 0.78)
        border.width: Theme.glassEnabled ? 0 : bar.unifiedBorderWidth
        border.color: Theme.pillBorder
        z: -1

        // Morph between the rounded detached panel and the flush attached one.
        Behavior on x {
            NumberAnimation {
                duration: Theme.m3Expressive ? Theme.m3eSpringBase : Theme.motionBase
                easing.type: Theme.m3Expressive ? Theme.springEasing : Easing.OutCubic
                easing.overshoot: Theme.m3eOvershootSoft
            }
        }
        Behavior on y {
            NumberAnimation {
                duration: Theme.m3Expressive ? Theme.m3eSpringBase : Theme.motionBase
                easing.type: Theme.m3Expressive ? Theme.springEasing : Easing.OutCubic
                easing.overshoot: Theme.m3eOvershootSoft
            }
        }
        Behavior on width {
            NumberAnimation {
                duration: Theme.m3Expressive ? Theme.m3eSpringBase : Theme.motionBase
                easing.type: Theme.m3Expressive ? Theme.springEasing : Easing.OutCubic
                easing.overshoot: Theme.m3eOvershootSoft
            }
        }
        Behavior on height {
            NumberAnimation {
                duration: Theme.m3Expressive ? Theme.m3eSpringBase : Theme.motionBase
                easing.type: Theme.m3Expressive ? Theme.springEasing : Easing.OutCubic
                easing.overshoot: Theme.m3eOvershootSoft
            }
        }
        Behavior on radius {
            NumberAnimation {
                duration: Theme.m3Expressive ? Theme.m3eMorphDuration : Theme.motionBase
                easing.type: Theme.m3Expressive ? Theme.springEasing : Easing.OutCubic
                easing.overshoot: Theme.m3eMorphOvershoot
            }
        }
        Behavior on border.width {
            NumberAnimation {
                duration: Theme.m3Expressive ? Theme.m3eMorphDuration : Theme.motionBase
                easing.type: Easing.OutCubic
            }
        }
    }

    // Unified section backplates. The Repeater is empty outside the three
    // unified layouts, so floating pills and the floating island never render
    // a section backplate. Each SectionBackplate follows its section's live
    // Flow geometry with a continuous mode-aware spring (no timers/chains).
    Repeater {
        id: sectionBackplates
        model: Theme.unifiedSectionPills
            ? ["left", "center", "right"] : []

        SectionBackplate {
            required property string modelData

            section: bar.sectionContent(modelData)
            verticalBar: bar.vertical
            outerX: bar.unifiedX
            outerY: bar.unifiedY
            outerWidth: bar.unifiedWidth
            outerHeight: bar.unifiedHeight
            pad: bar.pillPad
            thickness: bar.sectionPillThickness
            fade: bar.unifiedFade
            active: Theme.unifiedSectionPills
                && bar.unifiedFade > 0.001
                && bar.sectionVisible(modelData)
        }
    }

    GlassSurface {
        id: islandGlass
        visible: Theme.glassEnabled && islandBg.visible
        active: Theme.glassEnabled && islandBg.visible
        opacity: islandBg.opacity
        x: islandBg.x
        y: islandBg.y
        width: islandBg.width
        height: islandBg.height
        radius: islandBg.radius
        backdrop: glassBackdrop
        sourceRect: bar.glassRect(x, y, width, height)
        margin: 20
        pad: 4
        blur: Theme.glassPaneBlur
        tint: Theme.glassPaneTint
        tintColor: Theme.surface
        lighten: 0
        grain: 0
        lift: Theme.glassPaneLift
        strength: Theme.glassPaneStrength
        liveBackdrop: false
        shadow: 0
        dark: !Theme.lightMode
        fallbackColor: Qt.rgba(Theme.surface.r, Theme.surface.g, Theme.surface.b, 0.9)
        z: -1
    }

    Rectangle {
        id: islandBg
        visible: (bar.island || bar.islandFade > 0.001)
            && bar.visibleSectionCount() > 0
        opacity: bar.islandFade * bar.islandReveal
        x: (bar.width - width) / 2
        y: (bar.height - height) / 2
        width: bar.vertical ? Theme.panelHeight : bar.islandWidth
        height: bar.vertical ? bar.islandHeight : Theme.panelHeight
        radius: Theme.m3BarRadius
        color: Theme.panelFill(Theme.pillFill, "topbar", 0.78)
        border.width: Theme.glassEnabled ? 0 : 1
        border.color: Theme.pillBorder
        z: -1
    }

    Repeater {
        model: ["left", "center", "right"]

        Item {
            property bool sectionIsVisible:
                (bar.unified || bar.unifiedFade > 0.001
                    || bar.island || bar.islandFade > 0.001)
                && bar.sectionVisible(modelData)
            readonly property var rects: sectionIsVisible
                ? bar.sectionRulers(modelData)
                : []

            opacity: Math.max(bar.unifiedFade, bar.islandFade)
                * (bar.island ? bar.islandReveal : 1)

            Repeater {
                model: parent.rects

                Rectangle {
                    x: modelData.x
                    y: modelData.y
                    width: modelData.width
                    height: modelData.height
                    color: bar.rulerColor
                }
            }
        }
    }

    ActionPopupHost {
        id: actionPopupHost
        bar: bar
    }

    Loader {
        id: calendarLoader
        active: bar.calendarLoaded
        source: "CalendarPopup.qml"
        onLoaded: {
            const popup = item;
            if (!popup)
                return;
            popup.bar = bar;
            popup.target = bar.elementButton("clock");
            popup.store = bar.calendarStore;
            popup.visibleChanged.connect(function () {
                bar.calendarVisibilityChanged(popup);
            });
            if (bar.calendarNeedOpen) {
                bar.calendarNeedOpen = false;
                bar.togglePopup(popup);
            }
        }
    }

    Timer {
        id: calendarUnloadTimer
        interval: 260
        onTriggered: {
            const popup = bar.calendarPopup;
            if (bar.calendarLoaded && (!popup || !popup.visible)
                    && bar.activePopup !== popup)
                bar.calendarLoaded = false;
        }
    }

    // ---- Active action pill ------------------------------------------

    property rect actionPillRect: Qt.rect(0, 0, 0, 0)
    property bool actionPillVisible: false
    property bool actionPillAnimate: false

    function popupActionKey(popup) {
        if (!popup || popup === calendarPopup)
            return "";
        return popup.actionKey || "";
    }

    function actionPillGeometry() {
        const key = bar.popupActionKey(bar.activePopup);
        if (!key)
            return null;
        const item = bar.elementButton(key);
        if (!item)
            return null;
        const p = item.mapToItem(bar.contentItem, 0, 0);
        return Qt.rect(p.x, p.y, item.width, item.height);
    }

    function syncActionPill() {
        const rect = bar.actionPillGeometry();
        if (!rect) {
            bar.actionPillVisible = false;
            bar.actionPillAnimate = false;
            return;
        }
        if (!bar.actionPillVisible) {
            bar.actionPillAnimate = false;
            bar.actionPillRect = rect;
            bar.actionPillVisible = true;
            Qt.callLater(function () {
                if (bar.actionPillVisible)
                    bar.actionPillAnimate = true;
            });
        } else {
            bar.actionPillRect = rect;
        }
    }

    Connections {
        target: bar
        ignoreUnknownSignals: true

        function onActivePopupChanged() {
            bar.syncActionPill();
        }
        function onElementButtonsChanged() {
            bar.syncActionPill();
        }
    }

    onWidthChanged: bar.syncActionPill()
    onHeightChanged: bar.syncActionPill()

    // Sliding active-container pill behind the action buttons. It glides
    // between controls when switching popups.
    Rectangle {
        z: -0.5
        x: bar.actionPillRect.x
        y: bar.actionPillRect.y
        width: bar.actionPillRect.width
        height: bar.actionPillRect.height
        radius: Theme.m3Expressive ? height / 2 : Theme.controlRadiusFor(width, height)
        color: Theme.barActive
        border.width: Theme.m3Expressive ? 1 : 0
        border.color: Theme.m3Expressive ? Theme.barBorder : "transparent"
        opacity: bar.actionPillVisible ? 1 : 0
        scale: bar.actionPillVisible ? 1 : 0.92

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.motionFast
                easing.type: Easing.OutCubic
            }
        }
        Behavior on scale {
            enabled: !Theme.motionOff
            NumberAnimation {
                duration: Theme.m3Expressive
                    ? Theme.m3eSpringFast : Theme.motionFast
                easing.type: Theme.m3Expressive ? Theme.springEasing : Easing.OutCubic
                easing.overshoot: Theme.m3eOvershootFast
            }
        }
        Behavior on radius {
            enabled: Theme.m3Expressive && !Theme.motionOff
            NumberAnimation {
                duration: Theme.m3eMorphDuration
                easing.type: Theme.springEasing
                easing.overshoot: Theme.m3eMorphOvershoot
            }
        }
        Behavior on x {
            enabled: bar.actionPillAnimate
            NumberAnimation {
                duration: Theme.m3Expressive
                    ? Theme.m3eSpringFast : Theme.motionBase
                easing.type: Theme.m3Expressive
                    ? Theme.springEasing : Easing.OutCubic
                easing.overshoot: Theme.m3eOvershootFast
            }
        }
        Behavior on y {
            enabled: bar.actionPillAnimate
            NumberAnimation {
                duration: Theme.m3Expressive
                    ? Theme.m3eSpringFast : Theme.motionBase
                easing.type: Theme.m3Expressive
                    ? Theme.springEasing : Easing.OutCubic
                easing.overshoot: Theme.m3eOvershootFast
            }
        }
        Behavior on width {
            enabled: bar.actionPillAnimate
            NumberAnimation {
                duration: Theme.m3Expressive
                    ? Theme.m3eSpringFast : Theme.motionBase
                easing.type: Theme.m3Expressive
                    ? Theme.springEasing : Easing.OutCubic
                easing.overshoot: Theme.m3eOvershootFast
            }
        }
        Behavior on height {
            enabled: bar.actionPillAnimate
            NumberAnimation {
                duration: Theme.m3Expressive
                    ? Theme.m3eSpringFast : Theme.motionBase
                easing.type: Theme.m3Expressive
                    ? Theme.springEasing : Easing.OutCubic
                easing.overshoot: Theme.m3eOvershootFast
            }
        }
    }
}
