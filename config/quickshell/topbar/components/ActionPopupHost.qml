import QtQuick
import Quickshell

// One persistent window holding all six action-section popups. Everything stays
// loaded at a fixed position; switching is an instant visibility swap because
// any animated surface here makes rendering stutter on this setup.
PopupWindow {
    id: host

    property var bar

    // Unified layouts connect the action popups to the bar. The window grows
    // by the fillet radius on the shared edge so the concave corners can flare
    // out without taking space away from the popup content.
    readonly property bool attached: bar !== null && bar !== undefined
        && Theme.barUnifiedLayout
    readonly property int filletRadius: host.attached
        ? Math.max(0, Theme.panelRadius) : 0
    readonly property bool horizontalAttach: bar ? !bar.vertical : true

    implicitWidth: 400 + (host.attached && host.horizontalAttach
        ? host.filletRadius * 2 : 0)
    implicitHeight: 320 + (host.attached && !host.horizontalAttach
        ? host.filletRadius * 2 : 0)
    color: "transparent"
    visible: false

    anchor.window: bar
    anchor.rect.x: bar ? bar.actionPopupX(width) : 0
    // The overflow dropdown opens after the action icons instead of centred on
    // them, which keeps it clear of the clock on a portrait bar.
    anchor.rect.y: bar
        ? (host.activeContent && host.activeContent.actionKey === "overflow"
            ? bar.overflowPopupY(height)
            : bar.actionPopupY(height))
        : 0

    property string activeKey: ""
    property var activeContent: null
    property string pendingKey: ""
    property var pendingBar: null

    readonly property var contentKeys: [
        "bluetooth", "network", "volume", "brightness", "battery", "power",
        "overflow"
    ]

    // SUPER + A follows the bar's visual action order. Battery is skipped on
    // machines without a detected battery.
    readonly property var cycleKeys: {
        const keys = ["bluetooth", "network", "volume", "brightness", "power"];
        const battery = host.bar ? host.bar.battery : null;
        if (battery && battery.isPresent) {
            keys.splice(4, 0, "battery");
        }
        return keys;
    }

    readonly property var volumePopup: volumeLoader.item
    readonly property var brightnessPopup: brightnessLoader.item
    readonly property var bluetoothPopup: bluetoothLoader.item
    readonly property var networkPopup: networkLoader.item
    readonly property var batteryPopup: batteryLoader.item
    readonly property var powerPopup: powerLoader.item
    readonly property var overflowPopup: overflowLoader.item

    // Every panel is loaded and stays at the same fixed position. Only one is
    // visible at a time; the rounded popup frame itself never moves.
    Loader {
        id: bluetoothLoader
        source: "BluetoothPopup.qml"
        active: false
        anchors.fill: parent
        onLoaded: host.handleLoaded("bluetooth", item)
    }

    Loader {
        id: networkLoader
        source: "NetworkPopup.qml"
        active: false
        anchors.fill: parent
        onLoaded: host.handleLoaded("network", item)
    }

    Loader {
        id: volumeLoader
        source: "VolumePopup.qml"
        active: false
        anchors.fill: parent
        onLoaded: host.handleLoaded("volume", item)
    }

    Loader {
        id: brightnessLoader
        source: "BrightnessPopup.qml"
        active: false
        anchors.fill: parent
        onLoaded: host.handleLoaded("brightness", item)
    }

    Loader {
        id: batteryLoader
        source: "BatteryPopup.qml"
        active: false
        anchors.fill: parent
        onLoaded: host.handleLoaded("battery", item)
    }

    Loader {
        id: powerLoader
        source: "PowerPopup.qml"
        active: false
        anchors.fill: parent
        onLoaded: host.handleLoaded("power", item)
    }

    // The overflow dropdown shares this window with the action panels. A
    // separate popup window mapped on click cleared the bar's focus grab and
    // dismissed the menu as soon as it appeared.
    Loader {
        id: overflowLoader
        source: "ActionOverflowPopup.qml"
        active: false
        anchors.fill: parent
        onLoaded: host.handleLoaded("overflow", item)
    }

    function loaderFor(key) {
        if (key === "bluetooth") return bluetoothLoader;
        if (key === "network") return networkLoader;
        if (key === "volume") return volumeLoader;
        if (key === "brightness") return brightnessLoader;
        if (key === "battery") return batteryLoader;
        if (key === "power") return powerLoader;
        if (key === "overflow") return overflowLoader;
        return null;
    }

    function ensureLoaded(key) {
        const loader = host.loaderFor(key);
        if (!loader)
            return null;
        if (!loader.active)
            loader.active = true;
        return loader.item;
    }

    function openKey(key, ownerBar) {
        if (!ownerBar)
            return;
        const item = host.ensureLoaded(key);
        if (item) {
            ownerBar.togglePopup(item);
            return;
        }
        host.pendingKey = key;
        host.pendingBar = ownerBar;
    }

    function handleLoaded(key, item) {
        if (!item)
            return;
        item.host = host;
        if (host.pendingKey === key && host.pendingBar) {
            const owner = host.pendingBar;
            host.pendingKey = "";
            host.pendingBar = null;
            owner.togglePopup(item);
        }
    }

    function contentFor(key) {
        if (key === "volume") return volumeLoader.item;
        if (key === "brightness") return brightnessLoader.item;
        if (key === "bluetooth") return bluetoothLoader.item;
        if (key === "network") return networkLoader.item;
        if (key === "battery") return batteryLoader.item;
        if (key === "power") return powerLoader.item;
        if (key === "overflow") return overflowLoader.item;
        return null;
    }

    function visibleContentCount() {
        let count = 0;
        for (let i = 0; i < host.contentKeys.length; i++) {
            const content = host.contentFor(host.contentKeys[i]);
            if (content && content.visible)
                count++;
        }
        return count;
    }

    function ensureVisible() {
        host.visible = true;
    }

    function prepareContent(content) {
        if (content && typeof content.prepare === "function")
            content.prepare();
    }

    function cleanupContent(content) {
        if (content && typeof content.cleanup === "function")
            content.cleanup();
    }

    function reanchor() {
        if (!bar)
            return;
        const w = implicitWidth > 0 ? implicitWidth : width;
        const h = implicitHeight > 0 ? implicitHeight : height;
        anchor.rect.x = bar.actionPopupX(w);
        anchor.rect.y = bar.actionPopupY(h);
    }

    function openPopup(content) {
        if (!content || content === host.activeContent)
            return;
        host.reanchor();
        if (host.activeContent && host.activeContent !== content) {
            host.cleanupContent(host.activeContent);
            host.activeContent.popupSurface.close();
        }

        host.activeKey = content.actionKey || "";
        host.activeContent = content;
        content.visible = true;
        host.prepareContent(content);
        content.popupSurface.open();
    }

    function switchPopup(from, to) {
        if (!from || !to || from === to)
            return;

        // Clean the old panel, reset it instantly while hidden, then let the
        // incoming panel play its spring reveal from the bar edge.
        host.cleanupContent(from);
        from.popupSurface.reset();
        from.visible = false;

        host.activeKey = to.actionKey || "";
        host.activeContent = to;
        to.visible = true;
        to.popupSurface.reset();
        host.prepareContent(to);
        to.popupSurface.open();
    }

    function closePopup(content) {
        if (!content)
            return;
        // Switches no longer clean individual popups, so clean every action
        // surface here to avoid leaving Bluetooth discovery or Wi-Fi scanning
        // running after the host is dismissed.
        for (let i = 0; i < host.contentKeys.length; i++) {
            const item = host.contentFor(host.contentKeys[i]);
            if (!item)
                continue;
            host.cleanupContent(item);
            if (item !== content && item.visible) {
                item.popupSurface.reset();
                item.visible = false;
            }
        }
        content.popupSurface.close();
        if (host.activeContent === content) {
            host.activeContent = null;
            host.activeKey = "";
        }
    }

    function surfaceHidden(surface) {
        const owner = surface.owner;
        if (owner)
            owner.visible = false;
        if (owner && owner === host.activeContent) {
            host.activeContent = null;
            host.activeKey = "";
        }
        if (host.visibleContentCount() === 0)
            host.visible = false;
    }

    // A hidden bar cannot map popups, and its surface timers can stop ticking.
    // Clear the shared host explicitly so a later bar reveal cannot show stale
    // popup content that never got its normal hide callback.
    function hideAll() {
        for (let i = 0; i < host.contentKeys.length; i++) {
            const content = host.contentFor(host.contentKeys[i]);
            if (!content)
                continue;
            host.cleanupContent(content);
            content.popupSurface.reset();
            content.visible = false;
        }
        host.activeContent = null;
        host.activeKey = "";
        host.visible = false;
    }
}
