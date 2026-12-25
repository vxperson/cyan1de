import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "shared"

// Read-only list of recent notifications recorded by the notifications daemon.
// The daemon owns the history file; removal goes through its IPC so the file is
// never written by two processes at once.
Rectangle {
    id: root

    property var entries: []
    property string lastText: ""
    property bool awaitingChange: false
    // CalendarPopup sets this to the popup window visibility so the panel
    // plays a fresh fade/slide/scale settle on every open.
    property bool active: true
    property real panelReveal: 0
    property real updateSettle: 1
    property bool clearing: false
    property bool ready: false
    property int lastCount: 0
    property bool didInitialSync: false

    readonly property string historyPath: Quickshell.env("HOME") + "/.config/quickshell/notification-history.json"
    readonly property bool m3: Theme.m3Expressive
    readonly property bool motionOff: Theme.motionOff
    readonly property int exitDuration: motionOff ? 1
        : (m3 ? Theme.motionSpringFast : Theme.motionFast)
    readonly property int enterDuration: motionOff ? 1
        : (m3 ? Theme.motionSpringFast : Theme.motionBase)
    readonly property int moveDuration: motionOff ? 1
        : (m3 ? Theme.motionSpringFast : Theme.motionBase)
    readonly property int settleDuration: motionOff ? 1
        : (m3 ? Theme.motionBase : Theme.motionFast)
    readonly property real enterSlide: motionOff ? 0 : (m3 ? 12 : 8)
    readonly property real exitSlide: motionOff ? 0 : (m3 ? 34 : 22)
    readonly property real panelSlide: motionOff ? 0 : (m3 ? 10 : 6)

    visible: Theme.calendarNotifications
    implicitWidth: 280
    implicitHeight: body.implicitHeight + 24
    radius: Theme.m3Expressive ? Theme.rowRadius : Theme.panelRadius
    color: Theme.m3Expressive ? Theme.surfaceContainerHigh : Theme.surfaceAlt
    border.width: 1
    border.color: Theme.m3Expressive ? Theme.outlineVariant : Theme.border

    opacity: Math.max(0, Math.min(1,
        panelReveal * (0.9 + 0.1 * updateSettle)))
    scale: root.motionOff ? 1 : (
        ((root.m3 ? 0.972 : 0.992)
            + (root.m3 ? 0.028 : 0.008) * root.panelReveal)
        * (1 - (1 - root.updateSettle) * (root.m3 ? 0.008 : 0.003)))
    transformOrigin: Item.Top
    transform: Translate {
        y: (1 - root.panelReveal) * root.panelSlide
            + (1 - root.updateSettle) * (root.m3 ? 4 : 2)
    }

    Behavior on panelReveal {
        enabled: !root.motionOff
        NumberAnimation {
            duration: root.m3 ? Theme.m3eSpringBase : Theme.motionBase
            easing.type: root.m3 ? Theme.springEasing : Easing.OutCubic
            easing.overshoot: Theme.m3eOvershootFast
        }
    }

    function beginPanelReveal() {
        if (!root.active)
            return;
        root.updateSettle = 1;
        if (root.motionOff) {
            root.panelReveal = 1;
            return;
        }
        root.panelReveal = 0;
        revealDelay.restart();
    }

    function playPanelUpdate() {
        if (!root.ready || !root.active || root.motionOff
                || root.panelReveal <= 0.01)
            return;
        root.updateSettle = 0;
        updateSettleAnim.restart();
    }

    function normalizeEntry(entry) {
        const id = Number(entry && entry.id);
        const urgencyText = entry && entry.urgency;
        return {
            entryId: isFinite(id) ? id : 0,
            time: Number(entry && entry.time) || 0,
            appName: String((entry && entry.appName) || ""),
            appIcon: String((entry && entry.appIcon) || ""),
            summary: String((entry && entry.summary) || ""),
            body: String((entry && entry.body) || ""),
            urgency: urgencyText !== undefined && urgencyText !== null
                ? Number(urgencyText) || 0 : 1,
            leaving: false
        };
    }

    function modelIndexOf(id) {
        const target = Number(id);
        for (let i = 0; i < displayModel.count; i++) {
            if (Number(displayModel.get(i).entryId) === target)
                return i;
        }
        return -1;
    }

    function activeInsertIndex(sourceIndex) {
        let seenActive = 0;
        let pos = 0;
        while (pos < displayModel.count) {
            if (!displayModel.get(pos).leaving) {
                if (seenActive >= sourceIndex)
                    break;
                seenActive++;
            }
            pos++;
        }
        return Math.min(pos, displayModel.count);
    }

    function syncDisplayModel() {
        if (!root.ready || !displayModel || root.clearing)
            return;
        const src = Array.isArray(root.entries) ? root.entries : [];
        if (src.length === 0) {
            if (displayModel.count > 0)
                root.startClearAnimation();
            return;
        }

        const wanted = {};
        for (let i = 0; i < src.length; i++) {
            const id = Number(src[i] && src[i].id);
            if (isFinite(id))
                wanted[id] = true;
        }
        // Mark removed rows as leaving; they keep their slot while fading and
        // sliding out, then remove themselves so remaining cards never overlap.
        for (let i = displayModel.count - 1; i >= 0; i--) {
            const row = displayModel.get(i);
            if (!wanted[Number(row.entryId)] && !row.leaving)
                displayModel.setProperty(i, "leaving", true);
        }

        let inserted = false;
        for (let idx = 0; idx < src.length; idx++) {
            const entry = src[idx];
            const id = Number(entry && entry.id);
            if (!isFinite(id))
                continue;
            const data = root.normalizeEntry(entry);
            let cur = root.modelIndexOf(id);
            if (cur < 0) {
                displayModel.insert(root.activeInsertIndex(idx), data);
                inserted = true;
                continue;
            }
            if (displayModel.get(cur).leaving)
                continue;
            const row = displayModel.get(cur);
            if (row.time !== data.time || row.appName !== data.appName
                    || row.appIcon !== data.appIcon
                    || row.summary !== data.summary
                    || row.body !== data.body
                    || row.urgency !== data.urgency) {
                displayModel.setProperty(cur, "time", data.time);
                displayModel.setProperty(cur, "appName", data.appName);
                displayModel.setProperty(cur, "appIcon", data.appIcon);
                displayModel.setProperty(cur, "summary", data.summary);
                displayModel.setProperty(cur, "body", data.body);
                displayModel.setProperty(cur, "urgency", data.urgency);
            }
        }

        if (!root.didInitialSync)
            root.didInitialSync = true;
        else if (inserted)
            root.playPanelUpdate();
    }

    function startClearAnimation() {
        if (root.clearing)
            return;
        if (displayModel.count === 0) {
            if (root.entries.length > 0)
                root.syncDisplayModel();
            return;
        }
        root.clearing = true;
        if (root.motionOff) {
            displayModel.clear();
            root.clearing = false;
            root.syncDisplayModel();
            return;
        }
        for (let i = 0; i < displayModel.count; i++) {
            if (!displayModel.get(i).leaving)
                displayModel.setProperty(i, "leaving", true);
        }
        clearFinishTimer.restart();
    }

    function finishClearAnimation() {
        if (!root.clearing)
            return;
        displayModel.clear();
        root.clearing = false;
        root.syncDisplayModel();
    }

    function finalizeRemoval(id) {
        if (root.clearing)
            return;
        const idx = root.modelIndexOf(id);
        if (idx < 0)
            return;
        if (!displayModel.get(idx).leaving)
            return;
        displayModel.remove(idx);
        if (root.entries.length === 0 && displayModel.count > 0)
            root.startClearAnimation();
    }

    function handleEntriesChanged() {
        const count = Array.isArray(root.entries) ? root.entries.length : 0;
        if (root.ready) {
            if (count !== root.lastCount) {
                if (root.active && !root.motionOff)
                    countPulseAnim.restart();
                else if (countBadge)
                    countBadge.scale = 1;
            }
            root.syncDisplayModel();
        }
        root.lastCount = count;
    }

    function reloadHistory() {
        try {
            historyFile.reload();
            historyFile.waitForJob();
            const text = historyFile.text();
            if (!text || text === root.lastText)
                return;
            root.lastText = text;
            const parsed = JSON.parse(text);
            root.entries = Array.isArray(parsed) ? parsed.slice(0, 40) : [];
            root.awaitingChange = false;
        } catch (e) {
            // Keep the previous list if the file is mid-write or missing.
        }
    }

    function clearAll() {
        if (!root.entries || root.entries.length === 0 || root.clearing)
            return;
        root.awaitingChange = true;
        root.entries = [];
        Quickshell.execDetached([
            "qs", "ipc", "-c", "topbar", "call", "notifications", "clearHistory"
        ]);
    }

    function removeEntry(id) {
        if (root.clearing)
            return;
        const next = root.entries.filter(entry => Number(entry && entry.id) !== Number(id));
        if (next.length === root.entries.length)
            return;
        root.awaitingChange = true;
        root.entries = next;
        Quickshell.execDetached([
            "qs", "ipc", "-c", "topbar", "call", "notifications",
            "removeHistory", String(id)
        ]);
    }

    function formatTime(value) {
        const date = new Date(Number(value) * 1000);
        return isNaN(date.getTime()) ? "" : Qt.formatDateTime(date, "HH:mm");
    }

    function urgencyColor(value) {
        if (value === 2)
            return Theme.red;
        if (value === 0)
            return Theme.dim;
        return Theme.accentAlt;
    }

    onEntriesChanged: root.handleEntriesChanged()
    onActiveChanged: {
        if (root.active) {
            root.reloadHistory();
            root.beginPanelReveal();
        } else {
            revealDelay.stop();
            root.updateSettle = 1;
            root.panelReveal = 0;
        }
    }

    Component.onCompleted: {
        root.reloadHistory();
        root.lastCount = Array.isArray(root.entries) ? root.entries.length : 0;
        root.ready = true;
        root.syncDisplayModel();
        if (root.active)
            root.beginPanelReveal();
        else
            root.panelReveal = 0;
    }

    Timer {
        interval: 800
        repeat: true
        running: root.active
        onTriggered: root.reloadHistory()
    }

    // If an IPC removal fails, stop suppressing reloads so the UI resyncs.
    Timer {
        interval: 5000
        repeat: false
        running: root.awaitingChange
        onTriggered: {
            root.awaitingChange = false;
            root.reloadHistory();
        }
    }

    Timer {
        id: revealDelay
        interval: 20
        repeat: false
        onTriggered: {
            if (root.active)
                root.panelReveal = 1;
        }
    }

    Timer {
        id: clearFinishTimer
        interval: root.exitDuration + 30
        repeat: false
        onTriggered: root.finishClearAnimation()
    }

    SequentialAnimation {
        id: updateSettleAnim
        NumberAnimation {
            target: root
            property: "updateSettle"
            from: 0
            to: 1
            duration: root.settleDuration
            easing.type: root.m3 ? Theme.springEasing : Easing.OutCubic
            easing.overshoot: root.m3 ? 1.04 : 1.0
        }
    }

    SequentialAnimation {
        id: countPulseAnim
        NumberAnimation {
            target: countBadge
            property: "scale"
            from: 1
            to: root.m3 ? 1.24 : 1.1
            duration: root.motionOff ? 1 : (root.m3 ? 120 : 70)
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            target: countBadge
            property: "scale"
            from: root.m3 ? 1.24 : 1.1
            to: 1
            duration: root.motionOff ? 1 : (root.m3 ? Theme.motionSpringFast : Theme.motionFast)
            easing.type: root.m3 ? Theme.springEasing : Easing.OutCubic
            easing.overshoot: root.m3 ? 1.18 : 1.0
        }
    }

    ListModel {
        id: displayModel
    }

    FileView {
        id: historyFile
        path: root.historyPath
        preload: true
        blockLoading: true
        printErrors: false
        onLoadedChanged: if (loaded) root.reloadHistory()
    }

    ColumnLayout {
        id: body

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 12
        spacing: 9

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Rectangle {
                Layout.preferredWidth: 26
                Layout.preferredHeight: 26
                radius: Theme.m3Expressive ? width / 2 : Theme.controlRadius
                color: Theme.m3Expressive ? Theme.primaryContainer : Theme.active

                PixelGlyph {
                    anchors.centerIn: parent
                    glyph: "󰂚"
                    fontFamily: Theme.iconFont
                    pixelSize: 13

                    pixelIconSize: 17

                    pixelArt: !Theme.m3Expressive
                    color: Theme.m3Expressive
                        ? Theme.onPrimaryContainer : Theme.accent
                }
            }

            Text {
                text: "NOTIFICATIONS"
                font.family: Theme.mono
                font.pixelSize: 10
                font.weight: Font.DemiBold
                color: Theme.subtext
            }

            Rectangle {
                id: countBadge
                Layout.preferredWidth: Math.max(20, countText.implicitWidth + 12)
                Layout.preferredHeight: 18
                radius: height / 2
                color: Theme.m3Expressive
                    ? Theme.secondaryContainer : Theme.surfaceAlt
                border.width: Theme.m3Expressive ? 0 : 1
                border.color: Theme.border
                scale: 1

                Behavior on color { ColorAnimation { duration: Theme.motionFast } }

                Text {
                    id: countText
                    anchors.centerIn: parent
                    text: String(root.entries.length)
                    font.family: Theme.mono
                    font.pixelSize: 9
                    font.weight: Font.DemiBold
                    color: Theme.m3Expressive
                        ? Theme.onSecondaryContainer : Theme.dim
                }
            }

            Item { Layout.fillWidth: true }

            Rectangle {
                id: clearButton
                Layout.preferredWidth: 24
                Layout.preferredHeight: 24
                radius: height / 2
                readonly property bool shown: root.entries.length > 0 && !root.clearing
                property bool keyboardFocused: false
                opacity: shown ? 1 : 0
                visible: opacity > 0.01
                enabled: shown
                activeFocusOnTab: shown
                color: clearArea.containsMouse
                    ? Theme.withAlpha(Theme.red, 0.16)
                    : (Theme.m3Expressive
                        ? Theme.surfaceContainerHighest : Theme.surfaceAlt)
                border.width: clearButton.activeFocus || clearButton.keyboardFocused ? 1.5 : 1
                border.color: clearButton.activeFocus || clearButton.keyboardFocused
                    ? Theme.red
                    : (clearArea.containsMouse
                        ? Theme.withAlpha(Theme.red, 0.45) : Theme.outlineVariant)
                scale: root.motionOff ? 1 : ((clearArea.containsMouse ? 1.04 : 1)
                    - (clearArea.containsPress ? 0.12 : 0))

                Behavior on opacity {
                    enabled: !root.motionOff
                    NumberAnimation {
                        duration: root.m3 ? Theme.motionBase : Theme.motionFast
                        easing.type: Easing.OutCubic
                    }
                }
                Behavior on color { ColorAnimation { duration: Theme.motionFast } }
                Behavior on border.color { ColorAnimation { duration: Theme.motionFast } }
                Behavior on scale {
                    enabled: !root.motionOff
                    NumberAnimation {
                        duration: Theme.m3Expressive
                            ? Theme.motionSpringFast : Theme.motionFast
                        easing.type: Theme.m3Expressive
                            ? Theme.springEasing : Easing.OutCubic
                        easing.overshoot: Theme.m3Expressive ? 1.15 : 1.0
                    }
                }

                PixelGlyph {
                    anchors.centerIn: parent
                    glyph: "✕"
                    fontFamily: Theme.iconFont
                    pixelSize: 10

                    pixelIconSize: 14

                    pixelArt: !Theme.m3Expressive
                    color: clearArea.containsMouse ? Theme.red : Theme.subtext
                    Behavior on color { ColorAnimation { duration: Theme.motionFast } }
                }

                MouseArea {
                    id: clearArea
                    anchors.fill: parent
                    enabled: clearButton.shown
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        SoundFX.button();
                        root.clearAll();
                    }
                }

                function keyboardActivate() {
                    if (clearButton.shown) {
                        SoundFX.enter();
                        root.clearAll();
                    }
                }
                Keys.onReturnPressed: {
                    event.accepted = true;
                    if (clearButton.shown) {
                        SoundFX.enter();
                        root.clearAll();
                    }
                }
                Keys.onSpacePressed: {
                    event.accepted = true;
                    if (clearButton.shown) {
                        SoundFX.button();
                        root.clearAll();
                    }
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: Theme.m3Expressive ? Theme.outlineVariant : Theme.border
        }

        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 214

            ListView {
                id: list

                anchors.fill: parent
                clip: true
                model: displayModel
                spacing: 8
                boundsBehavior: Flickable.StopAtBounds
                visible: displayModel.count > 0
                add: Transition {
                    ParallelAnimation {
                        NumberAnimation {
                            property: "enterOpacity"
                            from: 0
                            to: 1
                            duration: root.enterDuration
                            easing.type: root.m3
                                ? Theme.springEasing : Easing.OutCubic
                            easing.overshoot: root.m3 ? 1.05 : 1.0
                        }
                        NumberAnimation {
                            property: "enterOffset"
                            from: root.enterSlide
                            to: 0
                            duration: root.enterDuration
                            easing.type: root.m3
                                ? Theme.springEasing : Easing.OutCubic
                            easing.overshoot: root.m3 ? 1.12 : 1.0
                        }
                    }
                }
                displaced: Transition {
                    NumberAnimation {
                        property: "y"
                        duration: root.moveDuration
                        easing.type: Easing.OutCubic
                    }
                }

                delegate: Rectangle {
                    id: entryCard

                    required property int entryId
                    required property double time
                    required property string appName
                    required property string appIcon
                    required property string summary
                    required property string body
                    required property int urgency
                    required property bool leaving

                    readonly property color urgencyTone: root.urgencyColor(urgency)
                    readonly property bool hovered: entryMouse.containsMouse
                        && !root.clearing && !leaving
                    property real enterOpacity: 1
                    property real enterOffset: 0
                    property real exitProgress: leaving ? 1 : 0
                    property real hoverLift: hovered && !root.motionOff
                        ? (root.m3 ? -2 : -1) : 0

                    width: list.width
                    implicitHeight: content.implicitHeight + 18
                    radius: Theme.m3Expressive ? Theme.rowRadius : Theme.controlRadius
                    color: hovered
                        ? (Theme.m3Expressive
                            ? Theme.surfaceContainer : Theme.hover)
                        : (Theme.m3Expressive
                            ? Theme.surfaceContainerHighest : Theme.surface)
                    border.width: 1
                    border.color: hovered
                        ? Theme.withAlpha(urgencyTone, 0.5)
                        : Theme.m3Expressive
                            ? Theme.outlineVariant : Theme.border
                    opacity: Math.max(0, Math.min(1,
                        enterOpacity * (1 - Math.min(1, exitProgress))))
                    scale: root.motionOff ? 1 : (
                        1 + (hovered ? (root.m3 ? 0.012 : 0.006) : 0)
                        - (entryMouse.containsPress ? (root.m3 ? 0.02 : 0.012) : 0))
                    transform: Translate {
                        x: root.exitSlide * Math.min(1, exitProgress)
                        y: enterOffset + hoverLift
                    }

                    Behavior on color { ColorAnimation { duration: Theme.motionFast } }
                    Behavior on border.color { ColorAnimation { duration: Theme.motionFast } }
                    Behavior on hoverLift {
                        enabled: !root.motionOff
                        NumberAnimation {
                            duration: root.m3 ? Theme.motionSpringFast : Theme.motionFast
                            easing.type: root.m3 ? Theme.springEasing : Easing.OutCubic
                            easing.overshoot: root.m3 ? 1.12 : 1.0
                        }
                    }
                    Behavior on exitProgress {
                        enabled: !root.motionOff
                        NumberAnimation {
                            duration: root.exitDuration
                            easing.type: Easing.OutCubic
                        }
                    }
                    Behavior on scale {
                        enabled: !root.motionOff
                        NumberAnimation {
                            duration: Theme.m3Expressive
                                ? Theme.motionSpringFast : Theme.motionFast
                            easing.type: Theme.m3Expressive
                                ? Theme.springEasing : Easing.OutCubic
                            easing.overshoot: Theme.m3Expressive ? 1.12 : 1.0
                        }
                    }

                    // Urgency rail gives each card a clear status edge without
                    // hard colouring the whole tile.
                    Rectangle {
                        x: 6
                        y: 10
                        width: 3
                        height: parent.height - 20
                        radius: 1.5
                        color: parent.urgencyTone
                        opacity: 0.9
                    }

                    MouseArea {
                        id: entryMouse
                        anchors.fill: parent
                        acceptedButtons: Qt.LeftButton
                        hoverEnabled: true
                    }

                    ColumnLayout {
                        id: content
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.leftMargin: 16
                        anchors.rightMargin: 10
                        anchors.topMargin: 9
                        spacing: 3

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            Text {
                                Layout.fillWidth: true
                                text: appName || "Notification"
                                font.family: Theme.mono
                                font.pixelSize: 10
                                font.weight: Font.DemiBold
                                color: root.urgencyColor(urgency)
                                elide: Text.ElideRight
                                maximumLineCount: 1
                                textFormat: Text.PlainText
                            }

                            Text {
                                text: root.formatTime(time)
                                font.family: Theme.mono
                                font.pixelSize: 9
                                color: Theme.dim
                                visible: text !== ""
                            }

                            Rectangle {
                                id: entryCloseButton
                                Layout.preferredWidth: 20
                                Layout.preferredHeight: 20
                                radius: height / 2
                                readonly property bool hovered: entryCloseArea.containsMouse
                                    && !root.clearing
                                property bool keyboardFocused: false
                                activeFocusOnTab: !root.clearing
                                opacity: root.clearing ? 0 : 1
                                color: hovered || activeFocus || keyboardFocused
                                    ? Theme.withAlpha(Theme.red, 0.18)
                                    : "transparent"
                                scale: root.motionOff ? 1 : ((hovered ? 1.06 : 1)
                                    - (entryCloseArea.containsPress ? 0.14 : 0))

                                Behavior on color {
                                    ColorAnimation { duration: Theme.motionFast }
                                }
                                Behavior on opacity {
                                    enabled: !root.motionOff
                                    NumberAnimation {
                                        duration: Theme.motionFast
                                        easing.type: Easing.OutCubic
                                    }
                                }
                                Behavior on scale {
                                    enabled: !root.motionOff
                                    NumberAnimation {
                                        duration: root.m3
                                            ? Theme.motionSpringFast : Theme.motionFast
                                        easing.type: root.m3
                                            ? Theme.springEasing : Easing.OutCubic
                                        easing.overshoot: root.m3 ? 1.18 : 1.0
                                    }
                                }

                                PixelGlyph {
                                    anchors.centerIn: parent
                                    glyph: "✕"
                                    fontFamily: Theme.iconFont
                                    pixelSize: 9

                                    pixelIconSize: 13

                                    pixelArt: !Theme.m3Expressive
                                    color: entryCloseButton.hovered
                                        ? Theme.red : Theme.dim

                                    Behavior on color {
                                        ColorAnimation { duration: Theme.motionFast }
                                    }
                                }

                                MouseArea {
                                    id: entryCloseArea
                                    anchors.fill: parent
                                    enabled: !root.clearing
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        SoundFX.button();
                                        root.removeEntry(entryId);
                                    }
                                }

                                function keyboardActivate() {
                                    if (!root.clearing) {
                                        SoundFX.enter();
                                        root.removeEntry(entryId);
                                    }
                                }
                                Keys.onReturnPressed: {
                                    event.accepted = true;
                                    keyboardActivate();
                                }
                                Keys.onSpacePressed: {
                                    event.accepted = true;
                                    keyboardActivate();
                                }
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            text: summary || ""
                            font.family: Theme.mono
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                            color: Theme.text
                            wrapMode: Text.Wrap
                            maximumLineCount: 2
                            elide: Text.ElideRight
                            textFormat: Text.PlainText
                        }

                        Text {
                            Layout.fillWidth: true
                            text: body || ""
                            font.family: Theme.mono
                            font.pixelSize: 10
                            color: Theme.subtext
                            wrapMode: Text.Wrap
                            maximumLineCount: 2
                            elide: Text.ElideRight
                            visible: text !== ""
                            textFormat: Text.PlainText
                        }
                    }

                    Timer {
                        interval: root.motionOff ? 1 : root.exitDuration + 30
                        repeat: false
                        running: entryCard.leaving && !root.clearing
                        onTriggered: root.finalizeRemoval(entryCard.entryId)
                    }
                }
            }

            ColumnLayout {
                anchors.centerIn: parent
                width: parent.width - 36
                spacing: 6
                visible: displayModel.count === 0
                opacity: displayModel.count === 0 ? 1 : 0
                transform: Translate {
                    y: (1 - opacity) * (root.m3 ? 5 : 2)
                }

                Behavior on opacity {
                    enabled: !root.motionOff
                    NumberAnimation {
                        duration: root.m3 ? Theme.motionBase : Theme.motionFast
                        easing.type: Easing.OutCubic
                    }
                }

                Item {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth: 52
                    Layout.preferredHeight: 52

                    M3AnimatedShape {
                        anchors.fill: parent
                        visible: Theme.m3Expressive
                        kinds: ["cookie", "flower", "clover", "daisy",
                            "scallop", "blob"]
                        cycleInterval: 5200
                        animate: Theme.m3Expressive && !Theme.motionOff
                        color: Theme.primaryContainer
                        line: Theme.withAlpha(Theme.primary, 0.35)
                        lineWidth: 1
                        RotationAnimator on rotation {
                            from: 0
                            to: 360
                            duration: 60000
                            loops: Animation.Infinite
                            running: Theme.m3Expressive && !Theme.motionOff
                        }
                    }

                    Rectangle {
                        visible: !Theme.m3Expressive
                        anchors.fill: parent
                        anchors.margins: 3
                        radius: Theme.controlRadius
                        color: Theme.surface
                    }

                    PixelGlyph {
                        anchors.centerIn: parent
                        glyph: "󰂚"
                        fontFamily: Theme.iconFont
                        pixelSize: 20

                        pixelIconSize: 24

                        pixelArt: !Theme.m3Expressive
                        color: Theme.m3Expressive
                            ? Theme.onPrimaryContainer : Theme.dim
                    }
                }

                Text {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    text: "No notifications yet"
                    font.family: Theme.mono
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                    color: Theme.subtext
                }

                Text {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    text: "New alerts will appear here."
                    font.family: Theme.mono
                    font.pixelSize: 9
                    color: Theme.dim
                }
            }
        }
    }
}
