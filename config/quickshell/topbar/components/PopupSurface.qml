import QtQuick
import QtQuick.Layouts
import QtQuick.Window
import Quickshell.Wayland
import "shared"

Rectangle {
    id: root

    property int padding: 16
    default property alias content: column.data

    // PopupWindow visibility is a hard cut, so the surface owns a short
    // reveal animation and delays the actual window hide until it finishes.
    property var window: null
    // Action popups live inside one persistent PopupWindow. The host controls
    // that window's visibility so one surface's hide timer cannot close another.
    property var controller: null
    property var owner: null
    property bool manageWindow: true
    property real reveal: 0
    property bool closing: false
    // The frame appears first; content is revealed once the opening animation
    // is nearly finished.
    readonly property bool contentRevealed: root.reveal > (Theme.m3Expressive ? 0.72 : 0.8)

    // A switch snaps the frame instead of replaying the opening scale/fade on
    // the incoming panel. Fresh opens keep the normal reveal animation.
    property bool instantReveal: false
    property int hideDelay: Theme.motionFast + 20

    // Keyboard navigation lives here so every popup gets the same Tab/arrow
    // behaviour without each popup owning its own key handling.
    property bool keyboardNavigation: true
    property bool keyboardPassthrough: false
    property var keyboardScope: null
    property var lastCandidates: []
    property int keyboardIndex: -1
    // Focus rings are a keyboard-navigation affordance. Opening a popup preps
    // the first target for Enter, but must not paint an outline until the user
    // actually navigates with Tab/Backtab or the arrow keys.
    property bool showFocusOutline: false
    focus: true
    activeFocusOnTab: false

    readonly property string attachEdge: root.window && root.window.bar
        ? root.window.bar.edge : ""
    // Unified layouts attach their popups to the bar. The window is widened by
    // the fillet radius on the shared edge so the concave corners can flare
    // out to meet the bar without shrinking the content, and the popup is
    // wrapped in the same panel-coloured rim the wrap frame uses.
    readonly property bool attached: Theme.unifiedSectionPills
        && root.window !== null && root.window.bar !== undefined
        && root.window.bar !== null
    readonly property int filletRadius: root.attached
        ? Math.max(0, Theme.panelRadius) : 0
    readonly property bool attachHorizontal: root.attachEdge === "top"
        || root.attachEdge === "bottom"
    readonly property int wrapWidth: 2
    readonly property int contentPadX: root.padding
        + (root.attached && root.attachHorizontal ? root.filletRadius : 0)
    readonly property int contentPadY: root.padding
        + (root.attached && !root.attachHorizontal ? root.filletRadius : 0)

    // Screen capture behind the popup. A popup window is small, so the
    // capture item is made screen-sized and moved by its global position:
    // GlassSurface then reads a crop of it. The surface is kept invisible
    // until the first frame arrives, so the capture never contains the popup
    // itself; the live capture is then stopped and the clean frame is frozen
    // under the glass.
    readonly property var popupScreen: root.window
        ? root.window.screen : (root.window && root.window.bar
            ? root.window.bar.screen : null)
    // The popup position. anchor.rect does not emit change notifications for
    // its x/y, so a binding to it can stay at its startup value of 0 and every
    // popup samples the top-left of the wallpaper. Poll it instead.
    property real popupScreenX: 0
    property real popupScreenY: 0

    // Quickshell windows render on demand, so a popup that is just sitting
    // open would keep displaying the frame it captured when it opened. Keep
    // asking for frames while the glass is visible so the live backdrop
    // (windows moving or closing behind the popup) stays in sync.
    function repaintGlassNow() {
        const w = root.window;
        if (!w)
            return;
        if (w.contentItem)
            w.contentItem.update();
        if (w._backingWindow) {
            w._backingWindow.update();
            w._backingWindow.requestUpdate();
        }
    }

    Timer {
        interval: 100
        repeat: true
        running: Theme.glassEnabled && root.reveal > 0.001
        onTriggered: root.repaintGlassNow()
    }

    function syncPopupOrigin() {
        const w = root.window;
        if (!w || !w.anchor || !w.anchor.rect)
            return;
        const bar = w.bar || (w.ownerWindow || null);
        const ox = bar && bar.screenOriginX !== undefined
            ? bar.screenOriginX : 0;
        const oy = bar && bar.screenOriginY !== undefined
            ? bar.screenOriginY : 0;
        const nx = ox + w.anchor.rect.x;
        const ny = oy + w.anchor.rect.y;
        if (root.popupScreenX !== nx)
            root.popupScreenX = nx;
        if (root.popupScreenY !== ny)
            root.popupScreenY = ny;
    }

    Timer {
        interval: 50
        repeat: true
        // Every action popup shares one host window and stays loaded; only
        // track anchor geometry while this surface is actually revealed.
        running: root.reveal > 0.001
        onTriggered: root.syncPopupOrigin()
    }

    // Attached popups flare their fillets along the shared bar edge. Top and
    // bottom bars need horizontal inset; left/right bars need vertical inset.
    readonly property int glassX: root.attached
        ? (root.attachHorizontal
            ? root.filletRadius + root.wrapWidth : root.wrapWidth)
        : 0
    readonly property int glassY: root.attached
        ? (root.attachHorizontal
            ? root.wrapWidth : root.filletRadius + root.wrapWidth)
        : 0
    readonly property int glassWidth: Math.max(0, root.width - glassX * 2)
    readonly property int glassHeight: Math.max(0, root.height - glassY * 2)
    readonly property int glassRadius: root.attached
        ? Math.max(0, Theme.panelRadius - root.wrapWidth) : Theme.panelRadius

    readonly property int enterOffset: Theme.m3Expressive
        ? 12 : Theme.motionEnterOffset
    readonly property int enterX: root.attachEdge === "left"
        ? -root.enterOffset
        : (root.attachEdge === "right" ? root.enterOffset : 0)
    readonly property int enterY: root.attachEdge === "top"
        ? -root.enterOffset
        : (root.attachEdge === "bottom" ? root.enterOffset : 0)
    readonly property real enterScale: Theme.m3Expressive
        ? 0.90 : Theme.motionEnterScale

    radius: root.attached ? 0 : Theme.panelRadius
    color: root.attached ? "transparent" : Theme.popupFill(Theme.surface)
    border.width: (root.attached || Theme.glassEnabled) ? 0 : 1
    border.color: Theme.m3Expressive ? Theme.outlineVariant : Theme.border

    opacity: root.reveal
    scale: root.enterScale + (1 - root.enterScale) * root.reveal
    transform: Translate {
        x: root.enterX * (1 - root.reveal)
        y: root.enterY * (1 - root.reveal)
    }

    Behavior on reveal {
        enabled: !root.instantReveal
        NumberAnimation {
            duration: root.closing
                ? Theme.motionFast
                : (Theme.m3Expressive ? Theme.m3eSpringBase : Theme.motionBase)
            easing.type: root.closing
                ? Easing.OutCubic
                : (Theme.m3Expressive ? Theme.springEasing : Easing.OutCubic)
            easing.overshoot: root.closing
                ? 1.0 : Theme.m3eOvershootFast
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

    function focusedItem() {
        const list = root.sortedCandidates();
        if (root.keyboardIndex >= 0 && root.keyboardIndex < list.length)
            return list[root.keyboardIndex];
        const active = Window.window ? Window.window.activeFocusItem : null;
        return active && list.indexOf(active) >= 0 ? active : null;
    }

    function isTextEntry(item) {
        if (!item)
            return false;
        try {
            return typeof item.cursorPosition === "number"
                || typeof item.echoMode === "number";
        } catch (e) {
            return false;
        }
    }

    function isActuallyVisible(item) {
        let cur = item;
        while (cur && cur !== root) {
            if (!cur.visible || cur.enabled === false || cur.opacity <= 0.001)
                return false;
            cur = cur.parent;
        }
        return true;
    }

    function collectFocusable(item, out) {
        const children = item.children || [];
        for (let i = 0; i < children.length; i++) {
            const child = children[i];
            if (child.activeFocusOnTab === true
                && child.enabled !== false
                && root.isActuallyVisible(child))
                out.push(child);
            root.collectFocusable(child, out);
        }
    }

    function focusCandidates() {
        const out = [];
        root.collectFocusable(root.keyboardScope || root, out);
        return out;
    }

    function setKeyboardScope(scope) {
        root.keyboardScope = scope;
        root.keyboardIndex = -1;
        root.showFocusOutline = false;
        root.applyKeyboardFocus();
        if (scope)
            Qt.callLater(root.focusFirst);
    }

    function rectOf(item) {
        const p = item.mapToItem(root, 0, 0);
        return {
            x: p.x, y: p.y,
            w: item.width, h: item.height,
            cx: p.x + item.width / 2,
            cy: p.y + item.height / 2
        };
    }

    function readingOrder(a, b) {
        const ra = root.rectOf(a);
        const rb = root.rectOf(b);
        if (Math.abs(ra.y - rb.y) > 8)
            return ra.y - rb.y;
        return ra.x - rb.x;
    }

    function sortedCandidates() {
        return root.focusCandidates().sort(root.readingOrder);
    }

    function applyKeyboardFocus() {
        for (let j = 0; j < root.lastCandidates.length; j++) {
            const old = root.lastCandidates[j];
            if (old && typeof old.keyboardFocused !== "undefined")
                old.keyboardFocused = false;
        }
        const list = root.sortedCandidates();
        root.lastCandidates = list;
        for (let i = 0; i < list.length; i++) {
            const item = list[i];
            if (typeof item.keyboardFocused !== "undefined")
                item.keyboardFocused = root.showFocusOutline
                    && i === root.keyboardIndex
                    && !root.isTextEntry(item);
        }
    }

    function clearKeyboardFocus() {
        root.keyboardIndex = -1;
        root.showFocusOutline = false;
        root.applyKeyboardFocus();
    }

    function focusItem(item) {
        if (!item)
            return false;
        const list = root.sortedCandidates();
        const index = list.indexOf(item);
        if (index < 0)
            return false;
        root.keyboardIndex = index;
        if (root.isTextEntry(item))
            item.forceActiveFocus(Qt.TabFocusReason);
        if (typeof item.keyboardEnsureVisible === "function")
            item.keyboardEnsureVisible();
        root.applyKeyboardFocus();
        return true;
    }

    function focusFirst() {
        const list = root.sortedCandidates();
        if (list.length)
            root.focusItem(list[0]);
        else
            root.clearKeyboardFocus();
    }

    function moveFocus(delta) {
        const list = root.sortedCandidates();
        if (!list.length)
            return;
        let index = root.keyboardIndex;
        if (index < 0 || index >= list.length)
            index = delta > 0 ? -1 : 0;
        index = (index + delta + list.length) % list.length;
        root.focusItem(list[index]);
    }

    function moveFocusDirection(key) {
        const list = root.sortedCandidates();
        if (!list.length)
            return;

        const current = root.focusedItem();
        if (!current) {
            root.focusItem(key === Qt.Key_Left || key === Qt.Key_Up
                ? list[list.length - 1] : list[0]);
            return;
        }

        const origin = root.rectOf(current);
        let best = null;
        let bestScore = Infinity;

        for (let i = 0; i < list.length; i++) {
            const item = list[i];
            if (item === current)
                continue;
            const r = root.rectOf(item);
            let primary = 0;
            let cross = 0;

            if (key === Qt.Key_Right) {
                primary = r.cx - origin.cx;
                cross = Math.abs(r.cy - origin.cy);
            } else if (key === Qt.Key_Left) {
                primary = origin.cx - r.cx;
                cross = Math.abs(r.cy - origin.cy);
            } else if (key === Qt.Key_Down) {
                primary = r.cy - origin.cy;
                cross = Math.abs(r.cx - origin.cx);
            } else {
                primary = origin.cy - r.cy;
                cross = Math.abs(r.cx - origin.cx);
            }
            if (primary <= 1)
                continue;

            const score = primary + cross * 2;
            if (score < bestScore) {
                bestScore = score;
                best = item;
            }
        }

        if (!best)
            best = (key === Qt.Key_Left || key === Qt.Key_Up)
                ? list[list.length - 1] : list[0];
        root.focusItem(best);
    }

    function activateFocused() {
        const item = root.focusedItem();
        if (!item)
            return;
        if (typeof item.keyboardActivate === "function")
            item.keyboardActivate();
        else if (typeof item.clicked === "function")
            item.clicked();
    }

    function closeOwner() {
        if (root.owner && typeof root.owner.close === "function")
            root.owner.close();
    }

    function handleKey(event) {
        if (!root.keyboardNavigation || event.accepted)
            return;
        if (!root.keyboardPassthrough && root.owner
                && typeof root.owner.handlePopupKey === "function"
                && root.owner.handlePopupKey(event)) {
            event.accepted = true;
            return;
        }
        if (root.keyboardPassthrough)
            return;

        // Text fields keep their own cursor keys and Escape behaviour.
        if (root.isTextEntry(root.focusedItem()))
            return;

        if (event.key === Qt.Key_Escape) {
            if (root.owner && typeof root.owner.handleEscape === "function"
                    && root.owner.handleEscape()) {
                event.accepted = true;
                return;
            }
            root.closeOwner();
            event.accepted = true;
            return;
        }

        const active = root.focusedItem();
        if (active && typeof active.keyboardKey === "function"
                && active.keyboardKey(event)) {
            event.accepted = true;
            return;
        }

        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter
            || event.key === Qt.Key_Space) {
            const item = root.focusedItem();
            if (item && typeof item.keyboardPress === "function") {
                if (!event.isAutoRepeat)
                    item.keyboardPress();
            } else if (!event.isAutoRepeat) {
                root.activateFocused();
            }
            event.accepted = true;
            return;
        }

        if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) {
            root.showFocusOutline = true;
            root.moveFocus(event.key === Qt.Key_Backtab
                || (event.modifiers & Qt.ShiftModifier) ? -1 : 1);
            event.accepted = true;
            return;
        }

        const plain = !(event.modifiers & (Qt.ControlModifier
            | Qt.AltModifier | Qt.MetaModifier));
        let directional = event.key;
        if (plain && event.key === Qt.Key_J) directional = Qt.Key_Down;
        else if (plain && event.key === Qt.Key_K) directional = Qt.Key_Up;
        else if (plain && event.key === Qt.Key_H) directional = Qt.Key_Left;
        else if (plain && event.key === Qt.Key_L) directional = Qt.Key_Right;

        if (directional === Qt.Key_Left || directional === Qt.Key_Right
                || directional === Qt.Key_Up || directional === Qt.Key_Down) {
            root.showFocusOutline = true;
            root.moveFocusDirection(directional);
            event.accepted = true;
            return;
        }

        if (event.key === Qt.Key_Home || event.key === Qt.Key_End) {
            const list = root.sortedCandidates();
            if (list.length) {
                root.showFocusOutline = true;
                root.focusItem(event.key === Qt.Key_Home
                    ? list[0] : list[list.length - 1]);
            }
            event.accepted = true;
            return;
        }

        if (event.key === Qt.Key_PageUp || event.key === Qt.Key_PageDown) {
            const list = root.sortedCandidates();
            if (list.length) {
                root.showFocusOutline = true;
                root.moveFocus(event.key === Qt.Key_PageDown ? 5 : -5);
            }
            event.accepted = true;
        }
    }

    function handleKeyRelease(event) {
        if (!root.keyboardNavigation || root.keyboardPassthrough
            || event.accepted)
            return;
        if (root.isTextEntry(root.focusedItem()))
            return;
        if (event.key !== Qt.Key_Return && event.key !== Qt.Key_Enter
            && event.key !== Qt.Key_Space)
            return;
        if (!event.isAutoRepeat) {
            const item = root.focusedItem();
            if (item && typeof item.keyboardRelease === "function")
                item.keyboardRelease();
        }
        event.accepted = true;
    }

    Keys.onPressed: function (event) {
        root.handleKey(event);
    }

    Keys.onReleased: function (event) {
        root.handleKeyRelease(event);
    }

    // Wait for the frame to finish opening before rebuilding keyboard focus.
    Timer {
        id: openFocusTimer
        interval: Theme.motionBase + 20
        onTriggered: root.focusFirst()
    }

    Timer {
        id: hideTimer
        interval: root.hideDelay
        onTriggered: {
            if (root.controller)
                root.controller.surfaceHidden(root);
            else {
                if (root.owner)
                    root.owner.visible = false;
                if (root.manageWindow && root.window)
                    root.window.visible = false;
            }
            root.closing = false;
            root.instantReveal = false;
            root.showFocusOutline = false;
            root.z = 1;
            // The window is gone, so the frozen frame is no longer needed.
        }
    }

    function ensureVisible() {
        if (root.controller)
            root.controller.ensureVisible();
        else if (root.manageWindow && root.window)
            root.window.visible = true;
    }

    function refreshWallpaper() {
        const path = Theme.resolvedWallpaper.length > 0
            ? "file://" + Theme.resolvedWallpaper : "";
        root.backdropWallpaper = "";
        Qt.callLater(function () { root.backdropWallpaper = path; });
    }

    function open() {
        hideTimer.stop();
        root.closing = false;
        root.instantReveal = false;
        root.showFocusOutline = false;
        root.z = 1;
        root.hideDelay = Theme.motionFast + 20;
        root.ensureVisible();
        root.syncPopupOrigin();
        root.reveal = 1;
        root.refreshWallpaper();
        SoundFX.topbarPopupOpen();
        openFocusTimer.restart();
    }

    function close() {
        if (!root.window || !root.window.visible || root.closing)
            return;
        openFocusTimer.stop();
        root.closing = true;
        root.hideDelay = Theme.motionFast + 20;
        root.reveal = 0;
        root.clearKeyboardFocus();
        SoundFX.openCloseApplet();
        hideTimer.start();
    }

    // Used when the PopupWindow is hidden outside of close(), for example by
    // the compositor dismissing it. Keeps the next open animated.
    function reset() {
        hideTimer.stop();
        openFocusTimer.stop();
        root.closing = false;
        root.instantReveal = true;
        root.showFocusOutline = false;
        root.z = 1;
        root.reveal = 0;
        root.instantReveal = false;
        root.keyboardScope = null;
        root.clearKeyboardFocus();
    }

    AttachedPopupShape {
        anchors.fill: parent
        z: -2
        visible: root.attached
        edge: root.attachEdge
        filletRadius: root.filletRadius
        // Follow the same corner radius as the panel and every other surface.
        cornerRadius: Theme.panelRadius
        fillColor: Theme.popupFill(Theme.surface)
        // Thin rim in the panel colour, wrapping the popup like the frame
        // wraps the screen in unified wrap mode.
        wrapColor: Theme.pillFill
        wrapWidth: root.wrapWidth
    }

    // Soft drop shadow, drawn inside the transparent popup surface. Attached
    // popups sit flush against the bar, so a drop shadow would draw a dark
    // seam where the two surfaces meet.
    Rectangle {
        anchors.fill: parent
        anchors.margins: -1
        z: -1
        visible: !root.attached
        radius: parent.radius + 1
        color: "#55000000"
    }

    // Reloaded on every open: a popup window is unmapped between opens and its
    // scene-graph textures are dropped, so the wallpaper must be re-decoded.
    property string backdropWallpaper: Theme.resolvedWallpaper.length > 0
        ? "file://" + Theme.resolvedWallpaper : ""

    // Live desktop behind the popup: the wallpaper plus every window on this
    // workspace. Toplevel captures never include layer surfaces, so neither
    // the popup nor the bar is ever sampled back into its own glass. The
    // backdrop stays mounted while the popup is open and the glass samples it
    // through a loader that is rebuilt for every open.
    DesktopBackdrop {
        id: wallpaperBackdrop
        screen: root.popupScreen
        originX: root.popupScreenX
        originY: root.popupScreenY
        wallpaperSource: root.reveal > 0.001 ? root.backdropWallpaper : ""
        wallpaperMode: Theme.wallpaperMode
        backgroundColor: Theme.bg
        active: Theme.glassEnabled && root.reveal > 0.001
        opacity: 0.001
    }

    Loader {
        x: root.glassX
        y: root.glassY
        width: root.glassWidth
        height: root.glassHeight
        active: Theme.glassEnabled && root.reveal > 0.001
        sourceComponent: Component {
            GlassSurface {
                anchors.fill: parent
                radius: root.glassRadius
                active: Theme.glassEnabled
                backdrop: wallpaperBackdrop
                hideBackdrop: false
                sourceRect: Qt.rect(root.popupScreenX + root.glassX,
                    root.popupScreenY + root.glassY,
                    root.glassWidth, root.glassHeight)
                margin: 48
                pad: 10
                blur: Theme.glassPaneBlur
                tint: Theme.glassPaneTint
                tintColor: Theme.surface
                lighten: 0
                grain: 0
                lift: Theme.glassPaneLift
                strength: Theme.glassPaneStrength
                shadow: root.attached ? 0 : 1
                dark: !Theme.lightMode
                fallbackColor: Qt.rgba(Theme.surface.r, Theme.surface.g, Theme.surface.b, 0.9)
                z: -1
            }

        }
    }

    // Decorative shapes live inside the visible popup fill (excluding the
    // attached-edge fillet padding). Their margins leave room for the full
    // rotated shape plus the shape-cycler's spring overshoot, so they cannot
    // be clipped by the window edge when the bar is on the left or right.
    Item {
        id: decorLayer
        x: root.glassX
        y: root.glassY
        width: root.glassWidth
        height: root.glassHeight
        clip: true

        M3AnimatedShape {
            visible: Theme.m3Expressive && root.reveal > 0.01
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.rightMargin: 34
            anchors.topMargin: 34
            width: 96
            height: 96
            opacity: 0.46 * Math.min(1, root.reveal)
            kinds: ["cookie", "flower", "clover", "daisy", "scallop",
                "blob", "star4"]
            cycleInterval: 6800
            animate: Theme.m3Expressive && root.reveal > 0.01
                && !Theme.motionOff
            color: Theme.withAlpha(Theme.primary, 0.08)
            line: Theme.withAlpha(Theme.primary, 0.15)
            lineWidth: 1.3
            RotationAnimator on rotation {
                from: 0
                to: 360
                duration: 110000
                loops: Animation.Infinite
                running: Theme.m3Expressive && root.reveal > 0.01
                    && !Theme.motionOff
            }
        }

        M3AnimatedShape {
            visible: Theme.m3Expressive && root.reveal > 0.01
            anchors.left: parent.left
            anchors.bottom: parent.bottom
            anchors.leftMargin: 26
            anchors.bottomMargin: 26
            width: 60
            height: 60
            opacity: 0.38 * Math.min(1, root.reveal)
            kinds: ["clover8", "star4", "sun8", "puffy", "diamond"]
            cycleInterval: 7600
            animate: Theme.m3Expressive && root.reveal > 0.01
                && !Theme.motionOff
            color: Theme.withAlpha(Theme.accentAlt, 0.08)
            line: Theme.withAlpha(Theme.accentAlt, 0.15)
            lineWidth: 1.1
            RotationAnimator on rotation {
                from: 360
                to: 0
                duration: 140000
                loops: Animation.Infinite
                running: Theme.m3Expressive && root.reveal > 0.01
                    && !Theme.motionOff
            }
        }
    }

    Flickable {
        id: flick
        visible: root.reveal > 0.35
        opacity: Math.max(0, Math.min(1, (root.reveal - 0.3) / 0.6))
        scale: 0.965 + 0.035 * opacity
        transformOrigin: Item.Center
        anchors {
            fill: parent
            leftMargin: root.contentPadX
            rightMargin: root.contentPadX
            topMargin: root.contentPadY
            bottomMargin: root.contentPadY
        }
        clip: true
        flickableDirection: Flickable.VerticalFlick
        boundsBehavior: Flickable.StopAtBounds
        contentWidth: column.width
        contentHeight: Math.max(flick.height, column.implicitHeight)

        ColumnLayout {
            id: column
            width: flick.width
            height: Math.max(flick.height, implicitHeight)
            spacing: 12
        }
    }

    PopupDimOverlay {
        anchors.fill: parent
        radius: parent.radius
        reveal: root.reveal
        active: root.reveal > 0 && (!root.window || root.window.visible)
        attached: root.attached
        attachEdge: root.attachEdge
        filletRadius: root.filletRadius
        cornerRadius: Theme.panelRadius
        wrapWidth: root.wrapWidth
    }
}
