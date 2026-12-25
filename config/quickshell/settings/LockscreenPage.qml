import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import Quickshell
import Quickshell.Io
import "shared"

// Lock screen media controls, fingerprint enrollment/removal and idle dimming.
ColumnLayout {
    id: root

    property var app

    readonly property string userName: Quickshell.env("USER") || ""

    // --- Fingerprint management (fprintd) --------------------------------
    property bool fpDeviceAvailable: false
    property bool fpListLoaded: false
    property bool fpListHandled: false
    property bool fpLoading: false
    property bool fpListAnnounce: false
    property string fpListError: ""
    property var fpFingers: []
    property string fpSelectedFinger: ""
    property string fpHoveredFinger: ""
    property bool fpEnrolling: false
    property bool fpEnrollCompleted: false
    property bool fpEnrollFailed: false
    property bool fpEnrollCancelled: false
    property int fpEnrollStages: 0
    property string fpEnrollFingerName: ""
    property string fpDeletingFinger: ""
    property string fpDeleteError: ""
    property string fpActionStatus: ""
    property string fpActionTone: "info"

    readonly property bool fpBusy: root.fpLoading || root.fpEnrolling
        || root.fpDeletingFinger !== ""

    readonly property var fpFingerLabels: ({
        "": "Automatic",
        "left-thumb": "Left thumb",
        "left-index-finger": "Left index finger",
        "left-middle-finger": "Left middle finger",
        "left-ring-finger": "Left ring finger",
        "left-little-finger": "Left little finger",
        "right-thumb": "Right thumb",
        "right-index-finger": "Right index finger",
        "right-middle-finger": "Right middle finger",
        "right-ring-finger": "Right ring finger",
        "right-little-finger": "Right little finger"
    })
    readonly property string fpEmptyText: {
        if (!root.fpListLoaded)
            return "Checking fingerprint reader…";
        if (!root.fpDeviceAvailable)
            return "No fingerprint reader detected. Connect a supported reader and refresh.";
        if (root.fpFingers.length === 0)
            return "No fingerprints enrolled yet.";
        return "";
    }

    function fpFingerLabel(name) {
        const key = String(name || "");
        if (root.fpFingerLabels[key])
            return root.fpFingerLabels[key];
        return key.replace(/-/g, " ").replace(/\b\w/g, c => c.toUpperCase());
    }

    function fpToneColor() {
        if (root.fpActionTone === "error")
            return Theme.red;
        if (root.fpActionTone === "success")
            return Theme.green;
        if (root.fpActionTone === "warning")
            return Theme.yellow;
        return Theme.subtext;
    }

    function setFpStatus(text, tone) {
        root.fpActionStatus = String(text || "");
        root.fpActionTone = tone || "info";
    }

    function fpPrettyError(text) {
        const s = String(text || "").replace(/^Impossible to enroll:\s*/i, "").trim();
        if (/No devices available/i.test(s))
            return "No fingerprint reader detected";
        if (/already in use|busy/i.test(s))
            return "Fingerprint reader is busy — try again";
        if (/not authorized|permission|polkit/i.test(s))
            return "Fingerprint access was not authorized";
        return s.length > 0 ? s : "Fingerprint operation failed";
    }

    function refreshFingerprints(announce) {
        if (root.fpEnrolling || root.fpDeletingFinger !== "")
            return;
        root.fpLoading = true;
        root.fpListHandled = false;
        root.fpListError = "";
        fpListFallback.stop();
        root.fpListAnnounce = announce === true;
        if (announce === true)
            root.setFpStatus("Refreshing fingerprints…", "info");
        fpListProc.running = false;
        fpListProc.command = ["env", "LC_ALL=C", "fprintd-list", root.userName];
        fpListProc.running = true;
    }

    function handleFingerprintList(text) {
        const raw = String(text || "");
        const lines = raw.split(/\r?\n/);
        const fingers = [];
        let hasHeader = false;
        for (let i = 0; i < lines.length; i++) {
            const line = lines[i].trim();
            if (/^Fingerprints for user/i.test(line))
                hasHeader = true;
            const match = line.match(/^-\s*#\d+:\s*(.+)$/);
            if (match && match[1])
                fingers.push(match[1].trim());
        }
        const error = root.fpListError.trim();
        const noDevice = /No devices available/i.test(raw)
            || /No devices available/i.test(error);
        if (noDevice) {
            root.fpDeviceAvailable = false;
            root.fpFingers = [];
        } else if (raw.trim().length === 0 && error.length > 0) {
            root.fpDeviceAvailable = false;
            root.fpFingers = [];
            root.setFpStatus("Could not read fingerprint data — is fprintd installed?",
                "error");
        } else if (hasHeader || fingers.length > 0 || raw.trim().length > 0) {
            root.fpDeviceAvailable = true;
            root.fpFingers = fingers;
        } else {
            root.fpDeviceAvailable = false;
            root.fpFingers = [];
        }
        root.fpListLoaded = true;
        if (root.fpListAnnounce && root.fpActionStatus === "Refreshing fingerprints…")
            root.setFpStatus("", "info");
        root.fpListAnnounce = false;
    }

    function startEnrollment(finger) {
        const target = String(finger || "").trim();
        if (root.fpBusy || target.length === 0)
            return;
        root.fpSelectedFinger = target;
        root.fpHoveredFinger = "";
        root.fpEnrolling = true;
        root.fpEnrollCompleted = false;
        root.fpEnrollFailed = false;
        root.fpEnrollCancelled = false;
        root.fpEnrollStages = 0;
        root.fpEnrollFingerName = target;
        root.setFpStatus("Complete the password prompt to authorize fingerprint access…",
            "info");
        const command = ["env", "LC_ALL=C", "stdbuf", "-oL", "-eL",
            "fprintd-enroll", "-f", target];
        if (root.userName !== "")
            command.push(root.userName);
        fpEnrollProc.running = false;
        fpEnrollProc.command = command;
        fpEnrollProc.running = true;
    }

    function cancelEnrollment() {
        if (!root.fpEnrolling)
            return;
        root.fpEnrollCancelled = true;
        root.setFpStatus("Cancelling enrollment…", "info");
        fpEnrollProc.running = false;
    }

    function finishEnrollment(exitCode) {
        if (!root.fpEnrolling)
            return;
        cancelGuard.stop();
        root.fpEnrolling = false;
        const cancelled = root.fpEnrollCancelled;
        root.fpEnrollCancelled = false;
        if (cancelled) {
            root.setFpStatus("Enrollment cancelled — choose a finger to try again",
                "info");
        } else if (root.fpEnrollCompleted) {
            root.setFpStatus(root.fpFingerLabel(root.fpEnrollFingerName
                || root.fpSelectedFinger) + " enrolled — click Done to finish.",
                "success");
        } else if (!root.fpEnrollFailed) {
            root.fpEnrollFailed = true;
            root.setFpStatus(exitCode === 0
                ? "Enrollment did not complete — try again"
                : "Fingerprint enrollment failed — try again", "error");
        }
        root.refreshFingerprints(false);
    }

    function handleEnrollLine(line) {
        const text = String(line || "").trim();
        if (text.length === 0)
            return;
        if (/^Using device\b/i.test(text)) {
            if (root.fpActionStatus === "Starting fingerprint enrollment…"
                    || root.fpActionStatus.indexOf("Complete the password prompt") === 0)
                root.setFpStatus("Touch the fingerprint reader", "info");
            return;
        }
        const fingerMatch = text.match(/^Enrolling\s+(.+?)\s+finger\.?$/i);
        if (fingerMatch) {
            root.fpEnrollFingerName = fingerMatch[1];
            root.setFpStatus("Place and lift your "
                + root.fpFingerLabel(root.fpEnrollFingerName)
                + " repeatedly", "info");
            return;
        }
        const resultMatch = text.match(/^Enroll result:\s*(.+)$/i);
        if (resultMatch) {
            const result = resultMatch[1].trim().toLowerCase();
            if (result === "enroll-stage-passed") {
                root.fpEnrollStages++;
                root.setFpStatus("Scan " + root.fpEnrollStages
                    + " recorded — lift your finger and place it again", "info");
            } else if (result === "enroll-completed") {
                root.fpEnrollCompleted = true;
                root.setFpStatus("Fingerprint enrolled", "success");
            } else if (result === "enroll-retry-scan") {
                root.setFpStatus("Could not read that scan — place your finger again",
                    "warning");
            } else if (result === "enroll-swipe-too-short") {
                root.setFpStatus("Swipe was too short — swipe again", "warning");
            } else if (result === "enroll-finger-too-small") {
                root.setFpStatus("Finger too small — center your finger and try again",
                    "warning");
            } else if (result === "enroll-duplicate") {
                root.fpEnrollFailed = true;
                root.setFpStatus("This fingerprint is already enrolled", "error");
            } else if (result === "enroll-data-full") {
                root.fpEnrollFailed = true;
                root.setFpStatus("Fingerprint storage is full — remove a fingerprint first",
                    "error");
            } else if (result === "enroll-failed"
                    || result === "enroll-disconnected"
                    || result === "enroll-unknown-error") {
                root.fpEnrollFailed = true;
                root.setFpStatus("Enrollment failed — try again", "error");
            } else {
                root.setFpStatus("Fingerprint enrollment: " + result, "info");
            }
            return;
        }
        if (/No devices available/i.test(text)) {
            root.fpEnrollFailed = true;
            root.setFpStatus("No fingerprint reader detected", "error");
            return;
        }
        if (/^Impossible to enroll/i.test(text)
                || /^failed to claim device/i.test(text)
                || /^EnrollStart failed/i.test(text)) {
            root.fpEnrollFailed = true;
            root.setFpStatus(root.fpPrettyError(text), "error");
        }
    }

    function handleEnrollErrorLine(line) {
        const text = String(line || "").trim();
        if (text.length === 0)
            return;
        if (/No devices available/i.test(text)) {
            root.fpEnrollFailed = true;
            root.setFpStatus("No fingerprint reader detected", "error");
        } else if (/not authorized|permission|polkit|failed to claim|Impossible/i.test(text)) {
            root.fpEnrollFailed = true;
            root.setFpStatus(root.fpPrettyError(text), "error");
        }
    }

    function openFingerprintPicker() {
        if (root.fpBusy)
            return;
        root.fpSelectedFinger = "";
        root.fpHoveredFinger = "";
        root.fpEnrollCompleted = false;
        root.fpEnrollFailed = false;
        root.fpEnrollCancelled = false;
        root.fpEnrollStages = 0;
        root.fpEnrollFingerName = "";
        root.setFpStatus("", "info");
        fpDialog.open();
    }

    function chooseFinger(finger) {
        if (root.fpEnrolling || root.fpEnrollCompleted)
            return;
        root.startEnrollment(finger);
    }

    function finishFingerprintPicker() {
        fpDialog.close();
    }

    function fpDialogStatusTitle() {
        if (root.fpEnrollCompleted)
            return "Fingerprint ready";
        if (root.fpEnrolling) {
            const name = root.fpEnrollFingerName || root.fpSelectedFinger;
            return "Enrolling " + root.fpFingerLabel(name);
        }
        if (root.fpActionTone === "error")
            return "Couldn't enroll fingerprint";
        if (root.fpActionStatus.toLowerCase().indexOf("cancelled") >= 0)
            return "Enrollment cancelled";
        return "Enrollment";
    }

    function removeFingerprint(finger) {
        if (root.fpBusy || !root.fpDeviceAvailable || !finger)
            return;
        root.fpDeletingFinger = finger;
        root.fpDeleteError = "";
        root.setFpStatus("Removing " + root.fpFingerLabel(finger) + "…", "info");
        root.fpDeleteOutput = "";
        fpDeleteProc.running = false;
        fpDeleteProc.command = ["env", "LC_ALL=C", "fprintd-delete",
            root.userName, "-f", finger];
        fpDeleteProc.running = true;
    }

    property string fpDeleteOutput: ""

    Connections {
        target: root.app
        ignoreUnknownSignals: true
        function onShownChanged() {
            if (root.app && root.app.shown)
                root.refreshFingerprints(false);
        }
    }

    Component.onCompleted: root.refreshFingerprints(false)

    Process {
        id: fpListProc
        running: false
        command: ["env", "LC_ALL=C", "fprintd-list", root.userName]
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                root.fpListHandled = true;
                fpListFallback.stop();
                root.handleFingerprintList(text);
                root.fpLoading = false;
            }
        }
        stderr: StdioCollector {
            waitForEnd: true
            onStreamFinished: root.fpListError = text
        }
        onExited: function (exitCode) {
            root.fpLoading = false;
            if (!root.fpListHandled)
                fpListFallback.restart();
        }
    }

    Timer {
        id: fpListFallback
        interval: 180
        onTriggered: {
            if (root.fpListHandled)
                return;
            root.fpListHandled = true;
            root.fpListLoaded = true;
            root.fpDeviceAvailable = false;
            root.fpFingers = [];
            root.fpLoading = false;
            root.setFpStatus("Could not read fingerprint data — is fprintd installed?",
                "error");
        }
    }

    Process {
        id: fpEnrollProc
        running: false
        command: []
        stdout: SplitParser {
            onRead: function (line) {
                root.handleEnrollLine(line);
            }
        }
        stderr: SplitParser {
            onRead: function (line) {
                root.handleEnrollErrorLine(line);
            }
        }
        onExited: function (exitCode) {
            root.finishEnrollment(exitCode);
        }
    }

    Timer {
        id: cancelGuard
        interval: 700
        onTriggered: {
            if (root.fpEnrolling && root.fpEnrollCancelled) {
                root.fpEnrollCancelled = false;
                root.fpEnrolling = false;
                root.setFpStatus("Enrollment cancelled", "info");
                root.refreshFingerprints(false);
            }
        }
    }
    onFpEnrollCancelledChanged: if (root.fpEnrollCancelled) cancelGuard.restart()

    Process {
        id: fpDeleteProc
        running: false
        command: []
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: root.fpDeleteOutput = text
        }
        stderr: StdioCollector {
            waitForEnd: true
            onStreamFinished: root.fpDeleteError = text
        }
        onExited: function (exitCode) {
            const finger = root.fpDeletingFinger;
            root.fpDeletingFinger = "";
            if (exitCode === 0) {
                root.setFpStatus(root.fpFingerLabel(finger) + " removed", "success");
            } else {
                const detail = root.fpDeleteError.trim() || root.fpDeleteOutput.trim();
                root.setFpStatus("Could not remove "
                    + root.fpFingerLabel(finger)
                    + (detail.length > 0 ? " — " + root.fpPrettyError(detail) : ""),
                    "error");
            }
            root.refreshFingerprints(false);
        }
    }

    spacing: 14

    Text {
        text: "Lockscreen"
        font.family: Theme.mono
        font.pixelSize: 20
        font.weight: Font.DemiBold
        color: Theme.text
    }

    SettingLabel {
        text: "Lock screen controls, fingerprint unlock, idle dimming and screen lock. Press Apply to rewrite hypridle.conf."
    }

    SectionCard {
        Layout.fillWidth: true
        title: "LOCK SCREEN"

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 10

            ToggleRow {
                Layout.fillWidth: true
                label: "Media controller"
                hint: "Show now-playing controls at the bottom of the lock screen"
                checked: root.app.lockMediaControls
                onToggled: value => { root.app.lockMediaControls = value; root.app.queueSave() }
            }

            Text {
                Layout.fillWidth: true
                text: "Uses the active MPRIS player and the same artwork lookup as the calendar media controls."
                font.family: Theme.mono
                font.pixelSize: 10
                color: Theme.dim
                wrapMode: Text.WordWrap
            }
        }
    }

    SectionCard {
        Layout.fillWidth: true
        title: "FINGERPRINT"
        subtitle: "Manage fingerprints for this account with fprintd and control whether the lock screen accepts fingerprint recognition."

        ToggleRow {
            Layout.fillWidth: true
            label: "Fingerprint recognition"
            hint: "Allow unlocking the lock screen with an enrolled fingerprint"
            tooltip: SettingHelp.textFor("Fingerprint recognition")
            checked: root.app.lockFingerprint
            onToggled: value => {
                root.app.lockFingerprint = value
                root.app.queueSave()
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            SettingLabel {
                Layout.fillWidth: true
                text: "Enrolled fingerprints"
                tooltipText: SettingHelp.textFor("Enrolled fingerprints")
            }

            SettingsButton {
                icon: "󰑐"
                text: "Refresh"
                tooltip: "Check fprintd for fingerprint readers and enrolled fingerprints"
                enabled: !root.fpEnrolling && root.fpDeletingFinger === ""
                onClicked: root.refreshFingerprints(true)
            }
        }

        Text {
            Layout.fillWidth: true
            visible: root.fpEmptyText !== ""
            text: root.fpEmptyText
            font.family: Theme.mono
            font.pixelSize: 10
            color: Theme.dim
            wrapMode: Text.WordWrap
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 6
            visible: root.fpFingers.length > 0

            Repeater {
                model: root.fpFingers

                delegate: Rectangle {
                    id: fingerRow
                    required property string modelData

                    Layout.fillWidth: true
                    implicitHeight: 38
                    radius: Theme.m3Expressive ? 14 : Theme.controlRadius
                    color: Theme.m3Expressive
                        ? Theme.surfaceContainerHighest : Theme.surfaceAlt
                    border.width: 1
                    border.color: Theme.m3Expressive
                        ? Theme.outlineVariant : Theme.border

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 5
                        spacing: 8

                        PixelGlyph {
                            glyph: "󰈷"
                            fontFamily: Theme.iconFont
                            pixelSize: 13
                            pixelIconSize: 20
                            pixelArt: !Theme.m3Expressive
                            color: Theme.accent
                        }

                        Text {
                            Layout.fillWidth: true
                            text: root.fpFingerLabel(fingerRow.modelData)
                            font.family: Theme.mono
                            font.pixelSize: 11
                            color: Theme.text
                            elide: Text.ElideRight
                        }

                        SettingsButton {
                            text: root.fpDeletingFinger === fingerRow.modelData
                                ? "Removing…" : "Remove"
                            tooltip: SettingHelp.textFor("Remove fingerprint")
                            danger: true
                            enabled: !root.fpBusy
                            onClicked: root.removeFingerprint(fingerRow.modelData)
                        }
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            SettingsButton {
                icon: "󰈷"
                text: "Add fingerprint"
                tooltip: SettingHelp.textFor("Add fingerprint")
                primary: true
                enabled: !root.fpBusy
                onClicked: root.openFingerprintPicker()
            }

            Item { Layout.fillWidth: true }
        }

        Rectangle {
            Layout.fillWidth: true
            visible: root.fpActionStatus !== ""
            implicitHeight: fpActionRow.implicitHeight + 20
            radius: Theme.m3Expressive ? 16 : Theme.controlRadius
            color: Theme.m3Expressive
                ? Theme.surfaceContainerHighest : Theme.surfaceAlt
            border.width: 1
            border.color: root.fpActionTone === "error"
                ? Theme.withAlpha(Theme.red, 0.50)
                : (root.fpActionTone === "success"
                    ? Theme.withAlpha(Theme.green, 0.45)
                    : (root.fpActionTone === "warning"
                        ? Theme.withAlpha(Theme.yellow, 0.45)
                        : (Theme.m3Expressive
                            ? Theme.outlineVariant : Theme.border)))

            RowLayout {
                id: fpActionRow
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 10
                spacing: 8

                PixelGlyph {
                    glyph: root.fpEnrolling ? "󰈷" : "󰋼"
                    fontFamily: Theme.iconFont
                    pixelSize: 13
                    pixelIconSize: 20
                    pixelArt: !Theme.m3Expressive
                    color: root.fpToneColor()
                }

                Text {
                    Layout.fillWidth: true
                    text: root.fpActionStatus
                    font.family: Theme.mono
                    font.pixelSize: 10
                    color: root.fpToneColor()
                    wrapMode: Text.WordWrap
                }
            }
        }

        Text {
            Layout.fillWidth: true
            text: "Clicking Add fingerprint opens the hand picker. Choosing a finger opens the password prompt, then the reader shows scan progress until you click Done."
            font.family: Theme.mono
            font.pixelSize: 10
            color: Theme.dim
            wrapMode: Text.WordWrap
        }
    }

    SectionCard {
        Layout.fillWidth: true
        title: "IDLE & LOCK"

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 10

            ToggleRow {
                Layout.fillWidth: true
                label: "Auto dim and lock"
                hint: "Generate ~/.config/hypr/hypridle.conf on Apply"
                checked: root.app.idleEnabled
                onToggled: value => { root.app.idleEnabled = value; root.app.queueSave() }
            }

            ToggleRow {
                Layout.fillWidth: true
                label: "Dim screen"
                hint: "Lower brightness when idle"
                checked: root.app.idleDimEnabled
                onToggled: value => { root.app.idleDimEnabled = value; root.app.queueSave() }
            }

            SliderField {
                Layout.fillWidth: true
                label: "Dim after"
                from: 30
                to: 900
                stepSize: 30
                suffix: "s"
                value: root.app.idleDimTimeout
                onMoved: value => { root.app.idleDimTimeout = Math.round(value); root.app.queueSave() }
            }

            SliderField {
                Layout.fillWidth: true
                label: "Dim brightness"
                from: 1
                to: 50
                stepSize: 1
                suffix: "%"
                value: root.app.idleDimLevel
                onMoved: value => { root.app.idleDimLevel = Math.round(value); root.app.queueSave() }
            }

            ToggleRow {
                Layout.fillWidth: true
                label: "Lock screen"
                hint: "Lock the session when idle"
                checked: root.app.idleLockEnabled
                onToggled: value => { root.app.idleLockEnabled = value; root.app.queueSave() }
            }

            SliderField {
                Layout.fillWidth: true
                label: "Lock after"
                from: 60
                to: 1800
                stepSize: 30
                suffix: "s"
                value: root.app.idleLockTimeout
                onMoved: value => { root.app.idleLockTimeout = Math.round(value); root.app.queueSave() }
            }

            Text {
                Layout.fillWidth: true
                text: "Display-off (330s) and suspend (900s) are kept as power-saving follow-ups. Press Apply to rewrite hypridle.conf."
                font.family: Theme.mono
                font.pixelSize: 10
                color: Theme.dim
                wrapMode: Text.WordWrap
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 10

        SettingsButton {
            icon: "󰉋"
            text: "Open config folder"
            onClicked: root.app.openHyprFolder()
        }

        Item { Layout.fillWidth: true }

        SettingsButton {
            icon: "󰄬"
            text: "Apply all settings"
            primary: true
            sound: "apply"
            onClicked: root.app.applyAll()
        }
    }

    Popup {
        id: fpDialog

        parent: Overlay.overlay
        x: parent ? Math.round((parent.width - width) / 2) : 0
        y: parent ? Math.round((parent.height - height) / 2) : 0
        width: Math.min(620, parent ? parent.width - 40 : 580)
        height: Math.min(parent ? parent.height - 40 : 720,
            fpBody.implicitHeight + 40)
        padding: 20
        modal: true
        focus: true
        closePolicy: root.fpEnrolling
            ? Popup.NoAutoClose : Popup.CloseOnEscape

        background: Rectangle {
            radius: Theme.m3Expressive ? 28 : Theme.panelRadius
            color: Theme.surface
            border.width: 1
            border.color: Theme.m3Expressive
                ? Theme.outlineVariant : Theme.border
        }

        Overlay.modal: Rectangle {
            color: "#99000000"
        }

        onClosed: {
            const finger = root.fpEnrollFingerName || root.fpSelectedFinger;
            const completed = root.fpEnrollCompleted;
            if (root.fpEnrolling)
                root.cancelEnrollment();
            root.fpSelectedFinger = "";
            root.fpHoveredFinger = "";
            if (completed && finger.length > 0) {
                root.setFpStatus(root.fpFingerLabel(finger)
                    + " is ready for lock screen unlock.", "success");
                root.refreshFingerprints(false);
            }
        }

        contentItem: ColumnLayout {
            id: fpBody

            width: fpDialog.availableWidth
            spacing: 14

            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Item {
                    width: 36
                    height: 36

                    M3WavyRing {
                        anchors.fill: parent
                        visible: Theme.m3Expressive
                        value: 0.72
                        wavy: true
                        thick: 2
                        color: Theme.primary
                        track: Theme.surfaceContainerHighest
                        running: false
                    }

                    PixelGlyph {
                        anchors.centerIn: parent
                        glyph: "󰈷"
                        fontFamily: Theme.iconFont
                        pixelSize: 16
                        pixelIconSize: 24
                        pixelArt: !Theme.m3Expressive
                        color: Theme.m3Expressive
                            ? Theme.primary : Theme.accent
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1

                    Text {
                        Layout.fillWidth: true
                        text: "Add fingerprint"
                        font.family: Theme.mono
                        font.pixelSize: 16
                        font.weight: Font.DemiBold
                        color: Theme.text
                    }

                    Text {
                        Layout.fillWidth: true
                        text: "Click a finger to enroll. The password prompt opens next, then follow the scan prompts."
                        font.family: Theme.mono
                        font.pixelSize: 10
                        color: Theme.subtext
                        wrapMode: Text.WordWrap
                    }
                }

                SettingsButton {
                    icon: "󰅙"
                    tooltip: "Close"
                    enabled: !root.fpEnrolling
                    opacity: enabled ? 1 : 0.45
                    onClicked: fpDialog.close()
                }
            }

            Text {
                Layout.fillWidth: true
                visible: !root.fpDeviceAvailable
                text: "No fingerprint reader detected. Connect a supported reader and refresh the page before enrolling."
                font.family: Theme.mono
                font.pixelSize: 10
                color: Theme.yellow
                wrapMode: Text.WordWrap
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 2
                spacing: 16

                Item { Layout.fillWidth: true }

                ColumnLayout {
                    spacing: 2

                    FingerprintHand {
                        side: "left"
                        enabled: !root.fpEnrolling && !root.fpEnrollCompleted
                        opacity: enabled ? 1 : 0.78
                        enrolledFingers: root.fpFingers
                        activeFinger: root.fpSelectedFinger
                        interactive: !root.fpEnrolling
                            && !root.fpEnrollCompleted
                        onFingerChosen: finger => root.chooseFinger(finger)
                        onFingerHovered: function (finger, hovered) {
                            if (hovered)
                                root.fpHoveredFinger = finger;
                            else if (root.fpHoveredFinger === finger)
                                root.fpHoveredFinger = "";
                        }
                    }

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: "Left hand"
                        font.family: Theme.mono
                        font.pixelSize: 9
                        color: Theme.dim
                    }
                }

                ColumnLayout {
                    spacing: 2

                    FingerprintHand {
                        side: "right"
                        enabled: !root.fpEnrolling && !root.fpEnrollCompleted
                        opacity: enabled ? 1 : 0.78
                        enrolledFingers: root.fpFingers
                        activeFinger: root.fpSelectedFinger
                        interactive: !root.fpEnrolling
                            && !root.fpEnrollCompleted
                        onFingerChosen: finger => root.chooseFinger(finger)
                        onFingerHovered: function (finger, hovered) {
                            if (hovered)
                                root.fpHoveredFinger = finger;
                            else if (root.fpHoveredFinger === finger)
                                root.fpHoveredFinger = "";
                        }
                    }

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: "Right hand"
                        font.family: Theme.mono
                        font.pixelSize: 9
                        color: Theme.dim
                    }
                }

                Item { Layout.fillWidth: true }
            }

            Text {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: {
                    if (root.fpSelectedFinger !== "")
                        return root.fpFingerLabel(root.fpSelectedFinger)
                            + (root.fpEnrollCompleted ? " · ready" : "");
                    if (root.fpHoveredFinger !== "") {
                        const enrolled = root.fpFingers.indexOf(
                            root.fpHoveredFinger) >= 0;
                        return root.fpFingerLabel(root.fpHoveredFinger)
                            + (enrolled ? " · already enrolled" : "");
                    }
                    return "Click a finger to enroll";
                }
                font.family: Theme.mono
                font.pixelSize: 11
                font.weight: root.fpSelectedFinger !== ""
                    ? Font.DemiBold : Font.Normal
                color: root.fpSelectedFinger !== ""
                    ? Theme.text : Theme.subtext
            }

            Rectangle {
                Layout.fillWidth: true
                visible: root.fpSelectedFinger !== ""
                    || root.fpActionStatus !== ""
                implicitHeight: fpStatusRow.implicitHeight + 24
                radius: Theme.m3Expressive ? 18 : Theme.controlRadius
                color: Theme.m3Expressive
                    ? Theme.surfaceContainerLow : Theme.surfaceAlt
                border.width: 1
                border.color: root.fpEnrollCompleted
                    ? Theme.withAlpha(Theme.green, 0.55)
                    : (root.fpActionTone === "error"
                        ? Theme.withAlpha(Theme.red, 0.50)
                        : (root.fpActionTone === "warning"
                            ? Theme.withAlpha(Theme.yellow, 0.45)
                            : (Theme.m3Expressive
                                ? Theme.outlineVariant : Theme.border)))

                RowLayout {
                    id: fpStatusRow

                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 12
                    spacing: 12

                    Item {
                        Layout.preferredWidth: 46
                        Layout.preferredHeight: 46

                        M3WavyRing {
                            anchors.fill: parent
                            visible: Theme.m3Expressive
                                && (root.fpEnrolling || root.fpEnrollCompleted)
                            value: root.fpEnrollCompleted ? 1 : -1
                            wavy: true
                            thick: 2
                            color: root.fpEnrollCompleted
                                ? Theme.green : root.fpToneColor()
                            track: Theme.surfaceContainerHighest
                            running: root.fpEnrolling
                                && !Theme.reducedMotion
                                && !Theme.performanceMode
                        }

                        PixelGlyph {
                            anchors.centerIn: parent
                            glyph: root.fpEnrollCompleted
                                ? "󰄬" : "󰈷"
                            fontFamily: Theme.iconFont
                            pixelSize: 17
                            pixelIconSize: root.fpEnrollCompleted ? 26 : 24
                            pixelArt: !Theme.m3Expressive
                            color: root.fpToneColor()
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        Text {
                            Layout.fillWidth: true
                            text: root.fpDialogStatusTitle()
                            font.family: Theme.mono
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                            color: root.fpToneColor()
                            wrapMode: Text.WordWrap
                        }

                        Text {
                            Layout.fillWidth: true
                            text: root.fpActionStatus
                            font.family: Theme.mono
                            font.pixelSize: 10
                            color: Theme.subtext
                            wrapMode: Text.WordWrap
                        }

                        Text {
                            Layout.fillWidth: true
                            visible: root.fpEnrolling || root.fpEnrollCompleted
                            text: root.fpEnrollCompleted
                                ? "Fingerprint ready — click Done and it is ready for lock screen unlock."
                                : "Scans recorded: " + root.fpEnrollStages
                            font.family: Theme.mono
                            font.pixelSize: 9
                            color: Theme.dim
                        }
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Item { Layout.fillWidth: true }

                SettingsButton {
                    visible: !root.fpEnrollCompleted
                    text: root.fpEnrolling
                        ? "Cancel enrollment" : "Cancel"
                    danger: root.fpEnrolling
                    sound: "button"
                    onClicked: {
                        if (root.fpEnrolling)
                            root.cancelEnrollment();
                        else
                            fpDialog.close();
                    }
                }

                SettingsButton {
                    visible: root.fpEnrollCompleted
                    icon: "󰄬"
                    text: "Done"
                    primary: true
                    sound: "apply"
                    onClicked: root.finishFingerprintPicker()
                }
            }
        }
    }
}
