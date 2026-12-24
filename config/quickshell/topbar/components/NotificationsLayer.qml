import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications
import Quickshell.Wayland
import "shared"

// Desktop notification daemon with stacked popups. State and look are shared
// with the rest of the desktop through ~/.config/quickshell/settings.json.
Item {
    id: root


    readonly property bool atTop: Theme.notifyPosition.startsWith("top")
    readonly property bool atBottom: Theme.notifyPosition.startsWith("bottom")
    readonly property bool atLeft: Theme.notifyPosition.endsWith("left")
    readonly property bool atRight: Theme.notifyPosition.endsWith("right")

    readonly property int cardWidth: 380
    readonly property int edgeMargin: 12

    property int nextKey: 1

    readonly property string historyPath: Quickshell.env("HOME") + "/.config/quickshell/notification-history.json"
    readonly property int historyLimit: 40
    property var history: []
    property int nextHistoryId: 1

    NotificationServer {
        id: server

        actionsSupported: true
        bodySupported: true
        bodyMarkupSupported: false
        keepOnReload: false

        onNotification: notif => root.receive(notif)
    }

    ListModel { id: popupModel }
    readonly property int count: popupModel.count

    property bool windowShown: false
    property real reveal: 0
    property bool closing: false
    property bool glassCaptured: false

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

    Timer {
        id: windowExitTimer
        interval: Theme.motionFast + 20
        onTriggered: {
            windowShown = false;
            closing = false;
            glassCapture.release();
        }
    }

    function syncWindow(): void {
        if (popupModel.count > 0) {
            windowExitTimer.stop();
            closing = false;
            const wasShown = windowShown && reveal > 0.001;
            windowShown = true;
            // Wait for one clean backdrop frame before the first card is
            // drawn, so the glass never contains the notification itself.
            if (Theme.glassEnabled && !wasShown) {
                reveal = 0;
                root.beginGlass();
            } else {
                reveal = 1;
            }
        } else if (windowShown && !closing) {
            closing = true;
            glassSettleTimer.stop();
            glassCapture.end();
            root.glassCaptured = false;
            reveal = 0;
            windowExitTimer.restart();
        }
    }

    function beginGlass(): void {
        if (!Theme.glassEnabled) {
            reveal = 1;
            return;
        }
        const wasVisible = reveal > 0.01;
        reveal = 0;
        glassSettleTimer.stop();
        glassCapture.end();
        root.glassCaptured = false;
        // A fresh open can capture immediately; the window is still
        // hidden. Only a surface that was already visible needs one
        // presented frame with the old content cleared first, or the
        // capture would contain the surface itself.
        // 50 ms lets the compositor map the transparent surface; an
        // already-visible surface needs a little longer to clear.
        glassSettleTimer.interval = wasVisible ? 100 : 50;
        glassSettleTimer.restart();
    }

    function startGlassCapture(): void {
        glassSettleTimer.stop();
        glassCapture.begin();
    }

    function primeGlass(): void {
        glassSettleTimer.stop();
        if (closing || popupModel.count === 0)
            return;
        root.glassCaptured = true;
        reveal = 1;
    }

    function loadHistory(): void {
        historyFile.reload();
        let list = [];
        try {
            const parsed = JSON.parse(historyFile.text());
            if (Array.isArray(parsed))
                list = parsed.slice(0, root.historyLimit);
        } catch (e) {
            list = [];
        }

        // Older history files have no id. Give each entry a stable one and
        // rewrite the file so per-entry removal works after a daemon restart.
        let nextId = 1;
        let migrated = false;
        for (let i = 0; i < list.length; i++) {
            const entry = list[i];
            const id = Number(entry && entry.id);
            if (typeof id === "number" && isFinite(id)
                && Math.floor(id) === id && id > 0) {
                if (id >= nextId)
                    nextId = id + 1;
            } else {
                entry.id = nextId++;
                migrated = true;
            }
        }
        root.nextHistoryId = nextId;
        root.history = list;
        if (migrated)
            root.writeHistory();
    }

    function writeHistory(): void {
        historyWriter.setText(JSON.stringify(root.history, null, 2) + "\n");
    }

    function clearHistory(): void {
        root.history = [];
        root.writeHistory();
    }

    function removeHistory(id): void {
        const target = Number(id);
        const next = root.history.filter(entry => Number(entry && entry.id) !== target);
        if (next.length === root.history.length)
            return;
        root.history = next;
        root.writeHistory();
    }

    function recordHistory(notif): void {
        if (!notif)
            return;
        const summary = notif.summary || "";
        const body = notif.body || "";
        if (!summary && !body)
            return;

        const entry = {
            id: root.nextHistoryId++,
            time: Math.floor(Date.now() / 1000),
            appName: notif.appName || "",
            appIcon: notif.appIcon || "",
            summary: summary,
            body: body,
            urgency: notif.urgency
        };
        root.history = [entry].concat(root.history).slice(0, root.historyLimit);
        root.writeHistory();
    }

    function indexOfKey(key: int): int {
        for (let i = 0; i < popupModel.count; i++) {
            if (popupModel.get(i).key === key)
                return i;
        }
        return -1;
    }

    function receive(notif): void {
        if (!notif)
            return;

        // Without this the server discards the notification immediately.
        notif.tracked = true;
        root.recordHistory(notif);
        SoundFX.notify(notif.appName, notif.summary);

        const key = root.nextKey++;
        popupModel.insert(root.atBottom ? popupModel.count : 0,
            { key: key, notif: notif, closing: false });

        // The client can close its own notification at any time.
        notif.closed.connect(function () { root.removeKey(key); });

        const limit = Math.max(1, Theme.notifyMaxVisible);
        let active = 0;
        for (let i = 0; i < popupModel.count; i++) {
            if (!popupModel.get(i).closing)
                active++;
        }

        if (active > limit) {
            let oldestIndex = -1;
            if (root.atBottom) {
                for (let i = 0; i < popupModel.count; i++) {
                    if (!popupModel.get(i).closing) {
                        oldestIndex = i;
                        break;
                    }
                }
            } else {
                for (let i = popupModel.count - 1; i >= 0; i--) {
                    if (!popupModel.get(i).closing) {
                        oldestIndex = i;
                        break;
                    }
                }
            }
            if (oldestIndex >= 0)
                root.beginClose(popupModel.get(oldestIndex).key, "expire");
        }
        root.syncWindow();
    }

    // Closing cards stay in the model until their slide-out finishes. The
    // client is told immediately, but a "closed" signal is ignored because the
    // card is already marked as leaving.
    function beginClose(key: int, how: string): void {
        const i = root.indexOfKey(key);
        if (i < 0 || popupModel.get(i).closing)
            return;
        popupModel.setProperty(i, "closing", true);
        const notif = popupModel.get(i).notif;
        if (notif && how === "expire")
            notif.expire();
        else if (notif && how === "dismiss")
            notif.dismiss();
    }

    function finalizeClose(key: int): void {
        const i = root.indexOfKey(key);
        if (i >= 0)
            popupModel.remove(i);
        root.syncWindow();
    }

    function removeKey(key: int): void {
        root.beginClose(key, "closed");
    }

    function closeKey(key: int, how: string): void {
        root.beginClose(key, how);
    }

    function durationFor(notif): int {
        if (Theme.notifyPersistent)
            return -1;
        if (Theme.notifyTimeout > 0)
            return Theme.notifyTimeout;
        if (notif && notif.expireTimeout > 0)
            return notif.expireTimeout * 1000;
        return 5000;
    }

    function clear(): void {
        const keys = [];
        for (let i = 0; i < popupModel.count; i++) {
            if (!popupModel.get(i).closing)
                keys.push(popupModel.get(i).key);
        }
        for (let i = 0; i < keys.length; i++)
            root.beginClose(keys[i], "dismiss");
    }

    Component.onCompleted: root.loadHistory()

    FileView {
        id: historyFile
        path: root.historyPath
        preload: true
        blockLoading: true
        printErrors: false
        onLoadedChanged: if (loaded) root.loadHistory()
    }

    FileView {
        id: historyWriter
        path: root.historyPath
        blockWrites: false
        atomicWrites: true
        printErrors: false
    }

    IpcHandler {
        target: "notifications"

        function clear(): void { root.clear() }
        function historyCount(): int { return root.history.length }
        function clearHistory(): void { root.clearHistory() }
        function removeHistory(id: int): void { root.removeHistory(id) }
        function expireAll(): void {
            const keys = [];
            for (let i = 0; i < popupModel.count; i++) {
                if (!popupModel.get(i).closing)
                    keys.push(popupModel.get(i).key);
            }
            for (let i = 0; i < keys.length; i++)
                root.beginClose(keys[i], "expire");
        }
        function notificationCount(): int { return root.count }
        function debug(): string {
            let s = "persistent=" + Theme.notifyPersistent
                + " timeout=" + Theme.notifyTimeout + " pos=" + Theme.notifyPosition;
            for (let i = 0; i < popupModel.count; i++) {
                const n = popupModel.get(i).notif;
                s += " | key=" + popupModel.get(i).key
                    + " duration=" + root.durationFor(n)
                    + " expireTimeout=" + (n ? n.expireTimeout : -1);
            }
            return s;
        }
    }

    Component {
        id: notificationCard

        Rectangle {
            id: card

            required property int key
            required property var notif
            required property bool closing

            readonly property string appName: card.notif ? (card.notif.appName || "") : ""
            readonly property string appIcon: card.notif ? (card.notif.appIcon || "") : ""
            readonly property string summary: card.notif ? (card.notif.summary || "") : ""
            readonly property string bodyText: card.notif ? (card.notif.body || "") : ""
            readonly property var actions: card.notif ? card.notif.actions : []
            readonly property bool iconIsGlyph: appIcon.length > 0 && appIcon.charCodeAt(0) > 0xd7ff
            readonly property int duration: root.durationFor(card.notif)
            // The card's own opacity drives both entrance and exit. It stays
            // alive in the model until the slide-out animation has finished.
            readonly property real slideProgress: Math.min(card.opacity, root.reveal)
            // Entrance/exit animation only. root.reveal can force the whole
            // card invisible while the glass capture takes its backdrop frame,
            // so this must never be written to opacity directly.
            property real shownOpacity: 0

            readonly property color urgencyColor: !card.notif ? Theme.accent
                : (card.notif.urgency === NotificationUrgency.Critical ? Theme.red
                : (card.notif.urgency === NotificationUrgency.Low ? Theme.dim
                : Theme.accentAlt))

            readonly property real enterScale: Theme.m3Expressive ? 0.9 : Theme.motionEnterScale

            width: root.cardWidth
            implicitHeight: content.implicitHeight + 28
            radius: Theme.m3Expressive ? Theme.dialogRadius : Theme.panelRadius
            color: Theme.glassEnabled
                ? "transparent"
                : (Theme.m3Expressive
                    ? Theme.surfaceContainerHigh : Theme.surface)
            border.width: Theme.glassEnabled ? 0 : 1
            border.color: dismissArea.containsMouse
                ? Theme.withAlpha(card.urgencyColor, 0.45)
                : (Theme.m3Expressive ? Theme.outlineVariant : Theme.border)

            Rectangle {
                anchors.fill: parent
                radius: card.radius
                visible: Theme.glassEnabled && !glassCapture.hasContent
                color: Qt.rgba(Theme.surface.r, Theme.surface.g, Theme.surface.b, 0.9)
                z: -2
            }

            // Urgency rail along the leading edge.
            Rectangle {
                x: 7
                y: 14
                width: 3
                height: parent.height - 28
                radius: 1.5
                color: card.urgencyColor
                opacity: 0.9
                z: 1
            }

            GlassSurface {
                anchors.fill: parent
                radius: card.radius
                active: Theme.glassEnabled && glassCapture.hasContent
                backdrop: glassCapture.view
                sourceRect: {
                    const p = card.mapToItem(window.contentItem, 0, 0);
                    return Qt.rect(window.glassOriginX + p.x,
                        window.glassOriginY + p.y, card.width, card.height);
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

            opacity: Math.min(card.shownOpacity, root.reveal)
            scale: card.enterScale
            transform: Translate {
                x: root.atLeft
                    ? -(1 - card.slideProgress) * root.cardWidth
                    : (root.atRight ? (1 - card.slideProgress) * root.cardWidth : 0)
                y: root.atTop
                    ? -(1 - card.slideProgress) * card.implicitHeight
                    : (root.atBottom ? (1 - card.slideProgress) * card.implicitHeight : 0)
            }

            Behavior on opacity {
                NumberAnimation {
                    duration: Theme.m3Expressive
                        ? Theme.motionSpringFast : Theme.motionBase
                    easing.type: Theme.m3Expressive
                        ? Theme.springEasing : Easing.OutCubic
                    easing.overshoot: Theme.m3Expressive ? 1.05 : 1.0
                }
            }
            Behavior on scale {
                NumberAnimation {
                    duration: Theme.m3Expressive
                        ? Theme.motionSpringBase : Theme.motionBase
                    easing.type: Theme.m3Expressive
                        ? Theme.springEasing : Easing.OutCubic
                    easing.overshoot: Theme.m3Expressive ? 1.18 : 1.0
                }
            }
            Behavior on y {
                NumberAnimation {
                    duration: Theme.m3Expressive
                        ? Theme.motionSpringBase : Theme.motionBase
                    easing.type: Theme.m3Expressive
                        ? Theme.springEasing : Easing.OutCubic
                    easing.overshoot: Theme.m3Expressive ? 1.08 : 1.0
                }
            }
            Behavior on color { ColorAnimation { duration: Theme.motionFast } }
            Behavior on border.color { ColorAnimation { duration: Theme.motionFast } }

            Component.onCompleted: {
                card.shownOpacity = 1;
                card.scale = 1;
            }

            onClosingChanged: {
                if (!card.closing)
                    return;
                card.shownOpacity = 0;
                card.scale = card.enterScale;
                exitRemoveTimer.start();
            }

            Timer {
                id: exitRemoveTimer
                interval: (Theme.m3Expressive ? Theme.motionSpringFast : Theme.motionBase) + 20
                onTriggered: root.finalizeClose(card.key)
            }

            // Soft drop shadow.
            Rectangle {
                anchors.fill: parent
                anchors.margins: -1
                radius: parent.radius + 1
                color: "#55000000"
                z: -2
            }

            // Click anywhere on the card to dismiss it. Hover pauses this
            // card's timer only, avoiding a shared counter that can get stuck
            // when a hovered card is destroyed.
            MouseArea {
                id: dismissArea

                anchors.fill: parent
                enabled: !card.closing
                cursorShape: Qt.PointingHandCursor
                hoverEnabled: true
                onClicked: {
                    SoundFX.button();
                    root.closeKey(card.key, "dismiss");
                }
            }

            RowLayout {
                id: content

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.leftMargin: 18
                anchors.rightMargin: 14
                anchors.topMargin: 14
                anchors.bottomMargin: 14
                spacing: 11

                // Application icon: Nerd Font glyphs render as text, everything
                // else goes through the theme icon provider.
                Item {
                    visible: Theme.notifyShowAppIcon && card.appIcon !== ""
                    Layout.preferredWidth: 30
                    Layout.preferredHeight: 30

                    Rectangle {
                        anchors.fill: parent
                        visible: !Theme.m3Expressive
                        radius: Theme.controlRadius
                        color: "transparent"
                        border.width: 0
                    }

                    M3AnimatedShape {
                        anchors.fill: parent
                        visible: Theme.m3Expressive
                        kinds: ["cookie", "flower", "clover", "daisy",
                            "star4", "scallop"]
                        cycleInterval: 4200
                        animate: Theme.m3Expressive && !Theme.motionOff
                            && card.visible
                        color: Theme.withAlpha(card.urgencyColor, 0.18)
                        line: Theme.withAlpha(card.urgencyColor, 0.35)
                        lineWidth: 1
                        RotationAnimator on rotation {
                            from: 0
                            to: 360
                            duration: 60000
                            loops: Animation.Infinite
                            running: Theme.m3Expressive && !Theme.motionOff
                                && card.visible
                        }
                    }

                    Text {
                        anchors.centerIn: parent
                        visible: card.iconIsGlyph
                        text: card.appIcon
                        font.family: Theme.iconFont
                        font.pixelSize: 19
                        color: card.urgencyColor
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }

                    Image {
                        anchors.centerIn: parent
                        width: 24
                        height: 24
                        visible: !card.iconIsGlyph
                        source: card.appIcon.startsWith("file://") ? card.appIcon
                            : (card.appIcon.startsWith("/") ? "file://" + card.appIcon
                            : Quickshell.iconPath(card.appIcon, "application-x-executable"))
                        sourceSize.width: 48
                        sourceSize.height: 48
                        cache: false
                        fillMode: Image.PreserveAspectFit
                        smooth: true
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Text {
                        Layout.fillWidth: true
                        visible: Theme.notifyShowAppName && card.appName !== ""
                        text: card.appName
                        font.family: Theme.mono
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                        color: card.urgencyColor
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                    }

                    Text {
                        Layout.fillWidth: true
                        text: card.summary
                        font.family: Theme.mono
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        color: Theme.text
                        wrapMode: Text.Wrap
                        textFormat: Text.PlainText
                    }

                    Text {
                        Layout.fillWidth: true
                        visible: card.bodyText !== ""
                        text: card.bodyText
                        font.family: Theme.mono
                        font.pixelSize: 11
                        color: Theme.subtext
                        wrapMode: Text.Wrap
                        maximumLineCount: 4
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        visible: card.actions.length > 0
                        spacing: 6

                        Repeater {
                            model: card.actions

                            delegate: Rectangle {
                                required property var modelData

                                Layout.preferredHeight: 24
                                Layout.preferredWidth: actionText.implicitWidth + 20
                                radius: Theme.m3Expressive ? height / 2 : Theme.controlRadius
                                color: actionMouse.containsMouse
                                    ? (Theme.m3Expressive
                                        ? Theme.secondaryContainer : Theme.hover)
                                    : Theme.active
                                border.width: 1
                                border.color: Theme.m3Expressive
                                    ? Theme.outlineVariant : Theme.border
                                scale: actionMouse.containsPress ? 0.95 : 1

                                Behavior on color { ColorAnimation { duration: Theme.motionFast } }
                                Behavior on scale {
                                    NumberAnimation {
                                        duration: Theme.m3Expressive
                                            ? Theme.motionSpringFast : Theme.motionFast
                                        easing.type: Theme.m3Expressive
                                            ? Theme.springEasing : Easing.OutCubic
                                        easing.overshoot: Theme.m3Expressive ? 1.15 : 1.0
                                    }
                                }

                                Text {
                                    id: actionText
                                    anchors.centerIn: parent
                                    text: modelData.text || ""
                                    font.family: Theme.mono
                                    font.pixelSize: 10
                                    font.weight: Font.DemiBold
                                    color: Theme.accentSoft
                                    textFormat: Text.PlainText
                                }

                                MouseArea {
                                    id: actionMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        SoundFX.button();
                                        modelData.invoke();
                                    }
                                }
                            }
                        }
                    }
                }
            }

            Timer {
                id: expireTimer

                interval: card.duration > 0 ? card.duration : 60000
                repeat: false
                running: !card.closing
                    && card.duration > 0
                    && (!Theme.notifyPauseOnHover || !dismissArea.containsMouse)
                onTriggered: root.closeKey(card.key, "expire")
            }
        }
    }

    PanelWindow {
        id: window

        visible: root.windowShown

        anchors {
            top: root.atTop
            bottom: root.atBottom
            left: root.atLeft
            right: root.atRight
        }

        implicitWidth: root.cardWidth + root.edgeMargin * 2
        implicitHeight: Math.max(1, cards.implicitHeight + root.edgeMargin * 2)
        // Global position of the corner surface, used to line the screen
        // capture up with the real output.
        readonly property int glassOriginX: window.screen
            ? (root.atLeft ? 0 : Math.round(window.screen.width - window.width)) : 0
        readonly property int glassOriginY: window.screen
            ? (root.atTop ? 0 : Math.round(window.screen.height - window.height)) : 0
        Behavior on implicitHeight {
            NumberAnimation {
                duration: Theme.m3Expressive
                    ? Theme.motionSpringBase : Theme.motionBase
                easing.type: Theme.m3Expressive
                    ? Theme.springEasing : Easing.OutCubic
                easing.overshoot: Theme.m3Expressive ? 1.08 : 1.0
            }
        }
        exclusiveZone: 0
        color: "transparent"
        focusable: false

        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "quickshell-notifications"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        Loader {
            anchors.fill: parent
            opacity: root.reveal
            z: 1000
            source: "SoftwareDimOverlay.qml"
        }

        // Screen capture shared by every card in this corner surface. The
        // item is screen-sized and offset by the window origin; each card
        // reads its own rectangle out of it. It is recreated for every batch
        // so the glass tracks the current wallpaper and workspace.
        ScreenCapture {
            id: glassCapture
            screen: window.screen
            originX: window.glassOriginX
            originY: window.glassOriginY
            onCaptured: root.primeGlass()
        }

        Timer {
            id: glassSettleTimer
            interval: 100
            onTriggered: root.startGlassCapture()
        }

        // Turning the setting on while this surface is already open must hide
        // it for one capture frame, otherwise the frozen backdrop would contain
        // the surface itself.
        Connections {
            target: Theme
            function onGlassEnabledChanged() {
                if (Theme.glassEnabled && root.windowShown && popupModel.count > 0 && !root.closing) {
                    root.beginGlass();
                } else if (!Theme.glassEnabled && !root.closing) {
                    glassSettleTimer.stop();
                    glassCapture.release();
                    root.glassCaptured = false;
                    root.reveal = 1;
                }
            }
        }

        Column {
            id: cards

            x: root.edgeMargin
            y: root.edgeMargin
            width: root.cardWidth
            spacing: 8
            opacity: root.reveal

            Repeater {
                model: popupModel
                delegate: notificationCard
            }
        }
    }
}
