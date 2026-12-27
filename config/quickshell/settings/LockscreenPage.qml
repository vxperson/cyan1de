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
    readonly property string fingerprintHelperPath:
        (Quickshell.env("HOME") || "")
            + "/.config/quickshell/settings/fingerprint_helper.py"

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
    property bool fpPasswordOpen: false
    onFpPasswordOpenChanged: if (fpPasswordOpen) SoundFX.passwordPrompt()
    property string fpPasswordError: ""
    property bool fpSudoActive: false
    property bool fpSudoBusy: false
    property bool fpSudoPasswordOpen: false
    property bool fpSudoPending: false
    property string fpSudoError: ""
    property bool fpPolkitActive: false
    property bool fpPolkitBusy: false
    property bool fpPolkitPasswordOpen: false
    property bool fpPolkitPending: false
    property string fpPolkitError: ""
    property bool fpEnrolling: false
    property bool fpEnrollCompleted: false
    property bool fpEnrollFailed: false
    property bool fpEnrollCancelled: false
    property int fpEnrollStages: 0
    property string fpEnrollFingerName: ""
    property string fpDeletingFinger: ""
    property string fpDeleteError: ""
    property string fpDeletePending: ""
    property bool fpDeletePasswordOpen: false
    property string fpDeletePasswordError: ""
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
        const s = String(text || "").replace(/^Impossible to (?:enroll|delete):\s*/i, "").trim();
        if (/No devices available/i.test(s))
            return "No fingerprint reader detected";
        if (/already in use|busy/i.test(s))
            return "Fingerprint reader is busy — try again";
        if (/incorrect password/i.test(s))
            return "Incorrect password — try again";
        if (/sudo is not available/i.test(s))
            return "sudo is not available";
        if (/cannot use sudo|not in the sudoers/i.test(s))
            return "This account cannot use sudo";
        if (/pam_fprintd\.so is missing/i.test(s))
            return "pam_fprintd.so is missing — install fprintd first";
        if (/No system polkit-1 PAM file was found/i.test(s))
            return "No polkit-1 PAM config found — install polkit first";
        if (/No \/etc\/pam\.d\/sudo file was found/i.test(s))
            return "No sudo PAM configuration found";
        if (/Could not (?:update|create) \/etc\/pam\.d\//i.test(s))
            return "Could not update the PAM configuration";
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

    function startEnrollment(finger, password) {
        const target = String(finger || "").trim();
        if (root.fpBusy || target.length === 0)
            return;
        root.fpSelectedFinger = target;
        root.fpHoveredFinger = "";
        root.fpPasswordOpen = false;
        root.fpPasswordError = "";
        root.fpEnrolling = true;
        root.fpEnrollCompleted = false;
        root.fpEnrollFailed = false;
        root.fpEnrollCancelled = false;
        root.fpEnrollStages = 0;
        root.fpEnrollFingerName = target;
        root.setFpStatus("Authorizing fingerprint enrollment…", "info");
        fpEnrollProc.launchPassword = String(password || "");
        fpEnrollProc.running = false;
        fpEnrollProc.command = ["python3", root.fingerprintHelperPath,
            "enroll", target, root.userName];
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
                    || root.fpActionStatus === "Authorizing fingerprint enrollment…")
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
        if (/^sudo:|not in the sudoers|cannot use sudo|sudo is not available/i.test(text)) {
            root.fpEnrollFailed = true;
            root.setFpStatus(root.fpPrettyError(text), "error");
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
        if (/Incorrect password/i.test(text))
            return; // handled by the exit-code-200 password prompt path
        if (/No devices available/i.test(text)) {
            root.fpEnrollFailed = true;
            root.setFpStatus("No fingerprint reader detected", "error");
        } else if (/sudo is not available|not in the sudoers|cannot use sudo/i.test(text)) {
            root.fpEnrollFailed = true;
            root.setFpStatus(root.fpPrettyError(text), "error");
        } else if (/not authorized|permission|polkit|failed to claim|Impossible/i.test(text)) {
            root.fpEnrollFailed = true;
            root.setFpStatus(root.fpPrettyError(text), "error");
        }
    }

    function handleEnrollWrongPassword() {
        cancelGuard.stop();
        root.fpEnrolling = false;
        root.fpEnrollCancelled = false;
        root.fpEnrollStages = 0;
        root.fpEnrollCompleted = false;
        root.fpEnrollFailed = false;
        root.fpEnrollFingerName = root.fpSelectedFinger;
        root.fpPasswordError = "Incorrect password — try again";
        root.fpPasswordOpen = true;
        root.setFpStatus("", "info");
        fpPasswordFocus.restart();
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
        if (root.fpEnrolling || root.fpEnrollCompleted || root.fpPasswordOpen)
            return;
        root.fpSelectedFinger = String(finger || "");
        root.fpHoveredFinger = "";
        root.fpEnrollCompleted = false;
        root.fpEnrollFailed = false;
        root.fpEnrollStages = 0;
        root.fpEnrollFingerName = root.fpSelectedFinger;
        root.fpPasswordError = "";
        root.setFpStatus("", "info");
        root.fpPasswordOpen = true;
        fpPasswordFocus.restart();
    }

    function submitFingerprintPassword() {
        if (!root.fpPasswordOpen)
            return;
        const password = fpPasswordField.text;
        if (password.length === 0) {
            root.fpPasswordError = "Enter your password";
            fpPasswordField.forceActiveFocus();
            return;
        }
        fpPasswordField.text = "";
        root.fpPasswordError = "";
        root.startEnrollment(root.fpSelectedFinger, password);
    }

    function cancelFingerprintPassword() {
        fpPasswordField.text = "";
        root.fpPasswordOpen = false;
        root.fpPasswordError = "";
        if (!root.fpEnrolling && !root.fpEnrollCompleted) {
            root.fpSelectedFinger = "";
            root.fpHoveredFinger = "";
            root.setFpStatus("", "info");
        }
    }

    function finishFingerprintPicker() {
        fpDialog.close();
    }

    function refreshSudoFingerprintState() {
        try {
            sudoPamFile.reload();
            sudoPamFile.waitForJob();
            const text = sudoPamFile.text() || "";
            root.fpSudoActive = text.indexOf("# BEGIN cyan1de FINGERPRINT SUDO") >= 0
                && text.indexOf("pam_fprintd.so") >= 0;
        } catch (e) {
            root.fpSudoActive = false;
        }
    }

    function requestSudoFingerprintToggle(value) {
        if (root.fpSudoBusy)
            return;
        const wanted = value === true;
        if (wanted === root.fpSudoActive)
            return;
        root.fpSudoPending = wanted;
        root.fpSudoError = "";
        fpSudoField.text = "";
        root.fpSudoPasswordOpen = true;
        fpSudoFocus.restart();
    }

    function submitSudoPassword() {
        if (!root.fpSudoPasswordOpen || root.fpSudoBusy)
            return;
        const password = fpSudoField.text;
        if (password.length === 0) {
            root.fpSudoError = "Enter your password";
            fpSudoField.forceActiveFocus();
            return;
        }
        fpSudoField.text = "";
        root.fpSudoError = "";
        root.fpSudoBusy = true;
        root.fpSudoPasswordOpen = false;
        fpSudoProc.lastLine = "";
        fpSudoProc.launchPassword = password;
        fpSudoProc.running = false;
        fpSudoProc.command = ["python3", root.fingerprintHelperPath,
            root.fpSudoPending ? "pam-enable" : "pam-disable"];
        fpSudoProc.running = true;
    }

    function cancelSudoPasswordPrompt() {
        if (root.fpSudoBusy)
            return;
        fpSudoField.text = "";
        root.fpSudoPasswordOpen = false;
        root.fpSudoError = "";
        root.fpSudoPending = root.fpSudoActive;
    }

    function finishSudoToggle(exitCode) {
        root.fpSudoBusy = false;
        if (exitCode === 0) {
            fpSudoField.text = "";
            root.fpSudoPasswordOpen = false;
            root.fpSudoError = "";
            root.fpSudoActive = root.fpSudoPending;
            root.setFpStatus(root.fpSudoPending
                ? "Fingerprint unlock for sudo enabled."
                : "Fingerprint unlock for sudo disabled.", "success");
            root.refreshSudoFingerprintState();
            return;
        }
        const message = fpSudoProc.lastLine.length > 0
            ? root.fpPrettyError(fpSudoProc.lastLine)
            : (exitCode === 200 ? "Incorrect password — try again"
                : "Could not update sudo fingerprint authentication");
        fpSudoField.text = "";
        root.fpSudoError = message;
        root.fpSudoPasswordOpen = true;
        fpSudoFocus.restart();
    }

    function refreshPolkitFingerprintState() {
        try {
            polkitPamFile.reload();
            polkitPamFile.waitForJob();
            const text = polkitPamFile.text() || "";
            root.fpPolkitActive = text.indexOf("# BEGIN cyan1de FINGERPRINT POLKIT") >= 0
                && text.indexOf("# END cyan1de FINGERPRINT POLKIT") >= 0
                && text.indexOf("pam_fprintd.so") >= 0;
        } catch (e) {
            root.fpPolkitActive = false;
        }
    }

    function requestPolkitFingerprintToggle(value) {
        if (root.fpPolkitBusy)
            return;
        const wanted = value === true;
        if (wanted === root.fpPolkitActive)
            return;
        root.fpPolkitPending = wanted;
        root.fpPolkitError = "";
        fpPolkitField.text = "";
        root.fpPolkitPasswordOpen = true;
        fpPolkitFocus.restart();
    }

    function submitPolkitPassword() {
        if (!root.fpPolkitPasswordOpen || root.fpPolkitBusy)
            return;
        const password = fpPolkitField.text;
        if (password.length === 0) {
            root.fpPolkitError = "Enter your password";
            fpPolkitField.forceActiveFocus();
            return;
        }
        fpPolkitField.text = "";
        root.fpPolkitError = "";
        root.fpPolkitBusy = true;
        root.fpPolkitPasswordOpen = false;
        fpPolkitProc.lastLine = "";
        fpPolkitProc.launchPassword = password;
        fpPolkitProc.running = false;
        fpPolkitProc.command = ["python3", root.fingerprintHelperPath,
            root.fpPolkitPending ? "polkit-enable" : "polkit-disable"];
        fpPolkitProc.running = true;
    }

    function cancelPolkitPasswordPrompt() {
        if (root.fpPolkitBusy)
            return;
        fpPolkitField.text = "";
        root.fpPolkitPasswordOpen = false;
        root.fpPolkitError = "";
        root.fpPolkitPending = root.fpPolkitActive;
    }

    function finishPolkitToggle(exitCode) {
        root.fpPolkitBusy = false;
        if (exitCode === 0) {
            fpPolkitField.text = "";
            root.fpPolkitPasswordOpen = false;
            root.fpPolkitError = "";
            root.fpPolkitActive = root.fpPolkitPending;
            root.setFpStatus(root.fpPolkitPending
                ? "Fingerprint unlock for polkit enabled."
                : "Fingerprint unlock for polkit disabled.", "success");
            root.refreshPolkitFingerprintState();
            return;
        }
        const message = fpPolkitProc.lastLine.length > 0
            ? root.fpPrettyError(fpPolkitProc.lastLine)
            : (exitCode === 200 ? "Incorrect password — try again"
                : "Could not update polkit fingerprint authentication");
        fpPolkitField.text = "";
        root.fpPolkitError = message;
        root.fpPolkitPasswordOpen = true;
        fpPolkitFocus.restart();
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

    function requestRemoveFingerprint(finger) {
        if (root.fpBusy || !root.fpDeviceAvailable || !finger)
            return;
        root.fpDeletePending = finger;
        root.fpDeletePasswordError = "";
        root.fpDeleteError = "";
        fpDeleteField.text = "";
        root.fpDeletePasswordOpen = true;
        fpDeleteFocus.restart();
    }

    function startFingerprintRemoval(finger, password) {
        if (root.fpBusy || !root.fpDeviceAvailable || !finger)
            return;
        root.fpDeletingFinger = finger;
        root.fpDeleteError = "";
        root.setFpStatus("Removing " + root.fpFingerLabel(finger) + "…", "info");
        root.fpDeleteOutput = "";
        fpDeleteProc.launchPassword = String(password || "");
        fpDeleteProc.running = false;
        fpDeleteProc.command = ["python3", root.fingerprintHelperPath,
            "delete", finger, root.userName];
        fpDeleteProc.running = true;
    }

    function submitDeletePassword() {
        if (!root.fpDeletePasswordOpen || root.fpDeletingFinger !== "")
            return;
        const password = fpDeleteField.text;
        if (password.length === 0) {
            root.fpDeletePasswordError = "Enter your password";
            fpDeleteField.forceActiveFocus();
            return;
        }
        const finger = root.fpDeletePending;
        fpDeleteField.text = "";
        root.fpDeletePasswordError = "";
        root.fpDeletePasswordOpen = false;
        root.startFingerprintRemoval(finger, password);
    }

    function cancelDeletePasswordPrompt() {
        if (root.fpDeletingFinger !== "")
            return;
        fpDeleteField.text = "";
        root.fpDeletePasswordError = "";
        root.fpDeletePasswordOpen = false;
        root.fpDeletePending = "";
    }

    function handleDeleteFinished(exitCode) {
        const finger = root.fpDeletingFinger || root.fpDeletePending;
        root.fpDeletingFinger = "";
        if (exitCode === 200) {
            root.fpDeletePasswordError = "Incorrect password — try again";
            root.fpDeletePasswordOpen = true;
            root.setFpStatus("", "info");
            fpDeleteFocus.restart();
            return;
        }
        if (exitCode === 0) {
            root.fpDeletePending = "";
            root.fpDeletePasswordOpen = false;
            root.fpDeletePasswordError = "";
            root.fpDeleteError = "";
            root.setFpStatus(root.fpFingerLabel(finger) + " removed", "success");
        } else {
            const detail = root.fpDeleteError.trim() || root.fpDeleteOutput.trim();
            const message = detail.length > 0
                ? root.fpPrettyError(detail) : "Could not remove fingerprint";
            root.setFpStatus("Could not remove " + root.fpFingerLabel(finger)
                + (detail.length > 0 ? " — " + message : ""), "error");
            root.fpDeletePasswordError = message;
            root.fpDeletePasswordOpen = true;
            fpDeleteFocus.restart();
        }
        root.refreshFingerprints(false);
    }

    property string fpDeleteOutput: ""

    Connections {
        target: root.app
        ignoreUnknownSignals: true
        function onShownChanged() {
            if (root.app && root.app.shown) {
                root.refreshFingerprints(false);
                root.refreshSudoFingerprintState();
                root.refreshPolkitFingerprintState();
            }
        }
    }

    Component.onCompleted: {
        root.refreshFingerprints(false);
        root.refreshSudoFingerprintState();
        root.refreshPolkitFingerprintState();
    }

    onFpSudoPasswordOpenChanged: {
        if (fpSudoPasswordOpen)
            SoundFX.passwordPrompt();
        if (root.fpSudoPasswordOpen) {
            fpSudoAuthDialog.open();
            fpSudoField.text = "";
            fpSudoFocus.restart();
        } else if (fpSudoAuthDialog.opened) {
            fpSudoAuthDialog.close();
        }
    }

    onFpPolkitPasswordOpenChanged: {
        if (fpPolkitPasswordOpen)
            SoundFX.passwordPrompt();
        if (root.fpPolkitPasswordOpen) {
            fpPolkitAuthDialog.open();
            fpPolkitField.text = "";
            fpPolkitFocus.restart();
        } else if (fpPolkitAuthDialog.opened) {
            fpPolkitAuthDialog.close();
        }
    }

    onFpDeletePasswordOpenChanged: {
        if (fpDeletePasswordOpen)
            SoundFX.passwordPrompt();
        if (root.fpDeletePasswordOpen) {
            fpDeleteAuthDialog.open();
            fpDeleteField.text = "";
            fpDeleteFocus.restart();
        } else if (fpDeleteAuthDialog.opened) {
            fpDeleteAuthDialog.close();
        }
    }

    FileView {
        id: sudoPamFile
        path: "/etc/pam.d/sudo"
        preload: true
        blockLoading: true
        watchChanges: true
        printErrors: false
        onLoadedChanged: if (loaded) root.refreshSudoFingerprintState()
        onFileChanged: root.refreshSudoFingerprintState()
    }

    FileView {
        id: polkitPamFile
        path: "/etc/pam.d/polkit-1"
        preload: true
        blockLoading: true
        watchChanges: true
        printErrors: false
        onLoadedChanged: if (loaded) root.refreshPolkitFingerprintState()
        onFileChanged: root.refreshPolkitFingerprintState()
    }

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
        property string launchPassword: ""
        running: false
        stdinEnabled: true
        command: []
        onStarted: {
            if (launchPassword.length > 0)
                write(launchPassword + "\n");
            launchPassword = "";
        }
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
            if (exitCode === 200)
                root.handleEnrollWrongPassword();
            else
                root.finishEnrollment(exitCode);
        }
    }

    Process {
        id: fpSudoProc
        property string launchPassword: ""
        property string lastLine: ""
        running: false
        stdinEnabled: true
        command: []
        onStarted: {
            if (launchPassword.length > 0)
                write(launchPassword + "\n");
            launchPassword = "";
        }
        stdout: SplitParser {
            onRead: function (line) {
                const text = String(line || "").trim();
                if (text.length > 0)
                    fpSudoProc.lastLine = text;
            }
        }
        stderr: SplitParser {
            onRead: function (line) {
                const text = String(line || "").trim();
                if (text.length > 0)
                    fpSudoProc.lastLine = text;
            }
        }
        onExited: function (exitCode) {
            root.finishSudoToggle(exitCode);
        }
    }

    Process {
        id: fpPolkitProc
        property string launchPassword: ""
        property string lastLine: ""
        running: false
        stdinEnabled: true
        command: []
        onStarted: {
            if (launchPassword.length > 0)
                write(launchPassword + "\n");
            launchPassword = "";
        }
        stdout: SplitParser {
            onRead: function (line) {
                const text = String(line || "").trim();
                if (text.length > 0)
                    fpPolkitProc.lastLine = text;
            }
        }
        stderr: SplitParser {
            onRead: function (line) {
                const text = String(line || "").trim();
                if (text.length > 0)
                    fpPolkitProc.lastLine = text;
            }
        }
        onExited: function (exitCode) {
            root.finishPolkitToggle(exitCode);
        }
    }

    Timer {
        id: fpPolkitFocus
        interval: 50
        onTriggered: if (root.fpPolkitPasswordOpen && fpPolkitField)
            fpPolkitField.forceActiveFocus()
    }

    Timer {
        id: fpPasswordFocus
        interval: 50
        onTriggered: if (root.fpPasswordOpen && fpPasswordField)
            fpPasswordField.forceActiveFocus()
    }

    Timer {
        id: fpSudoFocus
        interval: 50
        onTriggered: if (root.fpSudoPasswordOpen && fpSudoField)
            fpSudoField.forceActiveFocus()
    }

    Timer {
        id: fpDeleteFocus
        interval: 50
        onTriggered: if (root.fpDeletePasswordOpen && fpDeleteField)
            fpDeleteField.forceActiveFocus()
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
        property string launchPassword: ""
        running: false
        stdinEnabled: true
        command: []
        onStarted: {
            if (launchPassword.length > 0)
                write(launchPassword + "\n");
            launchPassword = "";
        }
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: root.fpDeleteOutput = text
        }
        stderr: StdioCollector {
            waitForEnd: true
            onStreamFinished: root.fpDeleteError = text
        }
        onExited: function (exitCode) {
            root.handleDeleteFinished(exitCode);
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
        subtitle: "Manage fingerprints for this account with fprintd and control lock screen, sudo and polkit fingerprint authorization."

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

        ToggleRow {
            Layout.fillWidth: true
            label: "Fingerprint for sudo"
            hint: "Let sudo accept an enrolled fingerprint first, then fall back to your password"
            tooltip: SettingHelp.textFor("Fingerprint for sudo")
            checked: root.fpSudoActive
            enabled: !root.fpSudoBusy
            onToggled: value => root.requestSudoFingerprintToggle(value)
        }

        ToggleRow {
            Layout.fillWidth: true
            label: "Fingerprint for polkit"
            hint: "Let polkit authorization prompts accept an enrolled fingerprint first, then fall back to your password"
            tooltip: SettingHelp.textFor("Fingerprint for polkit")
            checked: root.fpPolkitActive
            enabled: !root.fpPolkitBusy
            onToggled: value => root.requestPolkitFingerprintToggle(value)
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
                            pixelArt: Theme.pixelIcons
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
                            onClicked: root.requestRemoveFingerprint(fingerRow.modelData)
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
                    pixelArt: Theme.pixelIcons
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
            text: "Add fingerprint opens the hand picker. Choosing a finger asks for your password in-app, then shows scan progress until you click Done. Fingerprint for sudo writes /etc/pam.d/sudo; Fingerprint for polkit writes /etc/pam.d/polkit-1."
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
            fpPasswordField.text = "";
            root.fpPasswordOpen = false;
            root.fpPasswordError = "";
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
                        pixelArt: Theme.pixelIcons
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
                        text: "Click a finger to enroll. Enter your password in the next step, then follow the scan prompts."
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
                            && !root.fpPasswordOpen
                        opacity: enabled ? 1 : 0.78
                        enrolledFingers: root.fpFingers
                        activeFinger: root.fpSelectedFinger
                        interactive: !root.fpEnrolling
                            && !root.fpEnrollCompleted && !root.fpPasswordOpen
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
                            && !root.fpPasswordOpen
                        opacity: enabled ? 1 : 0.78
                        enrolledFingers: root.fpFingers
                        activeFinger: root.fpSelectedFinger
                        interactive: !root.fpEnrolling
                            && !root.fpEnrollCompleted && !root.fpPasswordOpen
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
                visible: root.fpPasswordOpen
                implicitHeight: fpPasswordColumn.implicitHeight + 24
                radius: Theme.m3Expressive ? 18 : Theme.controlRadius
                color: Theme.m3Expressive
                    ? Theme.surfaceContainerLow : Theme.surfaceAlt
                border.width: 1
                border.color: Theme.m3Expressive
                    ? Theme.outlineVariant : Theme.border

                ColumnLayout {
                    id: fpPasswordColumn
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 12
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        PixelGlyph {
                            glyph: "󰌾"
                            fontFamily: Theme.iconFont
                            pixelSize: 15
                            pixelIconSize: 22
                            pixelArt: Theme.pixelIcons
                            color: Theme.primary
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1

                            Text {
                                Layout.fillWidth: true
                                text: "Password required"
                                font.family: Theme.mono
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                                color: Theme.text
                            }

                            Text {
                                Layout.fillWidth: true
                                text: "Enter your password to authorize enrolling "
                                    + root.fpFingerLabel(root.fpSelectedFinger) + "."
                                font.family: Theme.mono
                                font.pixelSize: 10
                                color: Theme.subtext
                                wrapMode: Text.WordWrap
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 38
                        radius: Theme.m3Expressive ? 19 : Theme.controlRadius
                        color: Theme.m3Expressive
                            ? Theme.surfaceContainerHighest : Theme.surface
                        border.width: 1
                        border.color: fpPasswordField.activeFocus
                            ? Theme.primary : (Theme.m3Expressive
                                ? Theme.outlineVariant : Theme.border)

                        TextInput {
                            id: fpPasswordField
                            anchors.fill: parent
                            leftPadding: 12
                            rightPadding: 12
                            verticalAlignment: TextInput.AlignVCenter
                            font.family: Theme.mono
                            font.pixelSize: 12
                            color: Theme.text
                            selectionColor: Theme.accent
                            selectedTextColor: Theme.bg
                            echoMode: TextInput.Password
                            passwordCharacter: "•"
                            inputMethodHints: Qt.ImhSensitiveData
                                | Qt.ImhNoPredictiveText
                            clip: true
                            activeFocusOnTab: root.fpPasswordOpen
                            onAccepted: root.submitFingerprintPassword()
                            Keys.onEscapePressed: function (event) {
                                event.accepted = true;
                                root.cancelFingerprintPassword();
                            }
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        visible: root.fpPasswordError !== ""
                        text: root.fpPasswordError
                        font.family: Theme.mono
                        font.pixelSize: 10
                        color: Theme.red
                        wrapMode: Text.WordWrap
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Item { Layout.fillWidth: true }

                        SettingsButton {
                            text: "Cancel"
                            onClicked: root.cancelFingerprintPassword()
                        }

                        SettingsButton {
                            icon: "󰄬"
                            text: "Continue"
                            primary: true
                            onClicked: root.submitFingerprintPassword()
                        }
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                visible: !root.fpPasswordOpen && (root.fpSelectedFinger !== ""
                    || root.fpActionStatus !== "")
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
                            pixelArt: Theme.pixelIcons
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
                visible: !root.fpPasswordOpen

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

    Popup {
        id: fpSudoAuthDialog

        parent: Overlay.overlay
        x: parent ? Math.round((parent.width - width) / 2) : 0
        y: parent ? Math.round((parent.height - height) / 2) : 0
        width: Math.min(460, parent ? parent.width - 40 : 420)
        height: Math.min(parent ? parent.height - 40 : 560,
            fpSudoBody.implicitHeight + 40)
        padding: 20
        modal: true
        focus: true
        closePolicy: root.fpSudoBusy
            ? Popup.NoAutoClose : Popup.CloseOnEscape

        background: Rectangle {
            radius: Theme.m3Expressive ? 24 : Theme.panelRadius
            color: Theme.surface
            border.width: 1
            border.color: Theme.m3Expressive
                ? Theme.outlineVariant : Theme.border
        }

        Overlay.modal: Rectangle {
            color: "#99000000"
        }

        onClosed: {
            if (!root.fpSudoBusy && root.fpSudoPasswordOpen) {
                fpSudoField.text = "";
                root.fpSudoError = "";
                root.fpSudoPasswordOpen = false;
                root.fpSudoPending = root.fpSudoActive;
            }
        }

        contentItem: ColumnLayout {
            id: fpSudoBody

            width: fpSudoAuthDialog.availableWidth
            spacing: 12

            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Item {
                    width: 34
                    height: 34

                    PixelGlyph {
                        anchors.centerIn: parent
                        glyph: "󰈷"
                        fontFamily: Theme.iconFont
                        pixelSize: 15
                        pixelIconSize: 22
                        pixelArt: Theme.pixelIcons
                        color: Theme.primary
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1

                    Text {
                        Layout.fillWidth: true
                        text: root.fpSudoPending
                            ? "Enable fingerprint for sudo"
                            : "Disable fingerprint for sudo"
                        font.family: Theme.mono
                        font.pixelSize: 14
                        font.weight: Font.DemiBold
                        color: Theme.text
                    }

                    Text {
                        Layout.fillWidth: true
                        text: "Enter your password to update /etc/pam.d/sudo."
                        font.family: Theme.mono
                        font.pixelSize: 10
                        color: Theme.subtext
                        wrapMode: Text.WordWrap
                    }
                }
            }

            Text {
                Layout.fillWidth: true
                text: root.fpSudoPending
                    ? "sudo will ask for an enrolled fingerprint first and fall back to your password if it fails or times out."
                    : "Removing this stops sudo from asking for a fingerprint."
                font.family: Theme.mono
                font.pixelSize: 10
                color: Theme.dim
                wrapMode: Text.WordWrap
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 38
                radius: Theme.m3Expressive ? 19 : Theme.controlRadius
                color: Theme.m3Expressive
                    ? Theme.surfaceContainerHighest : Theme.surfaceAlt
                border.width: 1
                border.color: fpSudoField.activeFocus
                    ? Theme.primary : (Theme.m3Expressive
                        ? Theme.outlineVariant : Theme.border)

                TextInput {
                    id: fpSudoField
                    anchors.fill: parent
                    leftPadding: 12
                    rightPadding: 12
                    verticalAlignment: TextInput.AlignVCenter
                    font.family: Theme.mono
                    font.pixelSize: 12
                    color: Theme.text
                    selectionColor: Theme.accent
                    selectedTextColor: Theme.bg
                    echoMode: TextInput.Password
                    passwordCharacter: "•"
                    inputMethodHints: Qt.ImhSensitiveData
                        | Qt.ImhNoPredictiveText
                    clip: true
                    activeFocusOnTab: root.fpSudoPasswordOpen
                    onAccepted: root.submitSudoPassword()
                    Keys.onEscapePressed: function (event) {
                        event.accepted = true;
                        root.cancelSudoPasswordPrompt();
                    }
                }
            }

            Text {
                Layout.fillWidth: true
                visible: root.fpSudoError !== ""
                text: root.fpSudoError
                font.family: Theme.mono
                font.pixelSize: 10
                color: Theme.red
                wrapMode: Text.WordWrap
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Item { Layout.fillWidth: true }

                SettingsButton {
                    text: "Cancel"
                    enabled: !root.fpSudoBusy
                    onClicked: root.cancelSudoPasswordPrompt()
                }

                SettingsButton {
                    icon: "󰄬"
                    text: "Continue"
                    primary: true
                    enabled: !root.fpSudoBusy
                    sound: "apply"
                    onClicked: root.submitSudoPassword()
                }
            }
        }
    }

    Popup {
        id: fpPolkitAuthDialog

        parent: Overlay.overlay
        x: parent ? Math.round((parent.width - width) / 2) : 0
        y: parent ? Math.round((parent.height - height) / 2) : 0
        width: Math.min(460, parent ? parent.width - 40 : 420)
        height: Math.min(parent ? parent.height - 40 : 560,
            fpPolkitBody.implicitHeight + 40)
        padding: 20
        modal: true
        focus: true
        closePolicy: root.fpPolkitBusy
            ? Popup.NoAutoClose : Popup.CloseOnEscape

        background: Rectangle {
            radius: Theme.m3Expressive ? 24 : Theme.panelRadius
            color: Theme.surface
            border.width: 1
            border.color: Theme.m3Expressive
                ? Theme.outlineVariant : Theme.border
        }

        Overlay.modal: Rectangle {
            color: "#99000000"
        }

        onClosed: {
            if (!root.fpPolkitBusy && root.fpPolkitPasswordOpen) {
                fpPolkitField.text = "";
                root.fpPolkitError = "";
                root.fpPolkitPasswordOpen = false;
                root.fpPolkitPending = root.fpPolkitActive;
            }
        }

        contentItem: ColumnLayout {
            id: fpPolkitBody

            width: fpPolkitAuthDialog.availableWidth
            spacing: 12

            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Item {
                    width: 34
                    height: 34

                    PixelGlyph {
                        anchors.centerIn: parent
                        glyph: "󰈷"
                        fontFamily: Theme.iconFont
                        pixelSize: 15
                        pixelIconSize: 22
                        pixelArt: Theme.pixelIcons
                        color: Theme.primary
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1

                    Text {
                        Layout.fillWidth: true
                        text: root.fpPolkitPending
                            ? "Enable fingerprint for polkit"
                            : "Disable fingerprint for polkit"
                        font.family: Theme.mono
                        font.pixelSize: 14
                        font.weight: Font.DemiBold
                        color: Theme.text
                    }

                    Text {
                        Layout.fillWidth: true
                        text: "Enter your password to update /etc/pam.d/polkit-1."
                        font.family: Theme.mono
                        font.pixelSize: 10
                        color: Theme.subtext
                        wrapMode: Text.WordWrap
                    }
                }
            }

            Text {
                Layout.fillWidth: true
                text: root.fpPolkitPending
                    ? "Polkit authorization prompts will ask for an enrolled fingerprint first and fall back to your password if it fails or times out."
                    : "Removing this stops polkit authorization prompts from asking for a fingerprint."
                font.family: Theme.mono
                font.pixelSize: 10
                color: Theme.dim
                wrapMode: Text.WordWrap
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 38
                radius: Theme.m3Expressive ? 19 : Theme.controlRadius
                color: Theme.m3Expressive
                    ? Theme.surfaceContainerHighest : Theme.surfaceAlt
                border.width: 1
                border.color: fpPolkitField.activeFocus
                    ? Theme.primary : (Theme.m3Expressive
                        ? Theme.outlineVariant : Theme.border)

                TextInput {
                    id: fpPolkitField
                    anchors.fill: parent
                    leftPadding: 12
                    rightPadding: 12
                    verticalAlignment: TextInput.AlignVCenter
                    font.family: Theme.mono
                    font.pixelSize: 12
                    color: Theme.text
                    selectionColor: Theme.accent
                    selectedTextColor: Theme.bg
                    echoMode: TextInput.Password
                    passwordCharacter: "•"
                    inputMethodHints: Qt.ImhSensitiveData
                        | Qt.ImhNoPredictiveText
                    clip: true
                    activeFocusOnTab: root.fpPolkitPasswordOpen
                    onAccepted: root.submitPolkitPassword()
                    Keys.onEscapePressed: function (event) {
                        event.accepted = true;
                        root.cancelPolkitPasswordPrompt();
                    }
                }
            }

            Text {
                Layout.fillWidth: true
                visible: root.fpPolkitError !== ""
                text: root.fpPolkitError
                font.family: Theme.mono
                font.pixelSize: 10
                color: Theme.red
                wrapMode: Text.WordWrap
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Item { Layout.fillWidth: true }

                SettingsButton {
                    text: "Cancel"
                    enabled: !root.fpPolkitBusy
                    onClicked: root.cancelPolkitPasswordPrompt()
                }

                SettingsButton {
                    icon: "󰄬"
                    text: "Continue"
                    primary: true
                    enabled: !root.fpPolkitBusy
                    sound: "apply"
                    onClicked: root.submitPolkitPassword()
                }
            }
        }
    }

    Popup {
        id: fpDeleteAuthDialog

        parent: Overlay.overlay
        x: parent ? Math.round((parent.width - width) / 2) : 0
        y: parent ? Math.round((parent.height - height) / 2) : 0
        width: Math.min(460, parent ? parent.width - 40 : 420)
        height: Math.min(parent ? parent.height - 40 : 560,
            fpDeleteBody.implicitHeight + 40)
        padding: 20
        modal: true
        focus: true
        closePolicy: Popup.CloseOnEscape

        background: Rectangle {
            radius: Theme.m3Expressive ? 24 : Theme.panelRadius
            color: Theme.surface
            border.width: 1
            border.color: Theme.m3Expressive
                ? Theme.outlineVariant : Theme.border
        }

        Overlay.modal: Rectangle {
            color: "#99000000"
        }

        onClosed: {
            if (root.fpDeletePasswordOpen && root.fpDeletingFinger === "") {
                fpDeleteField.text = "";
                root.fpDeletePasswordError = "";
                root.fpDeletePasswordOpen = false;
                root.fpDeletePending = "";
            }
        }

        contentItem: ColumnLayout {
            id: fpDeleteBody

            width: fpDeleteAuthDialog.availableWidth
            spacing: 12

            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Item {
                    width: 34
                    height: 34

                    PixelGlyph {
                        anchors.centerIn: parent
                        glyph: "󰈷"
                        fontFamily: Theme.iconFont
                        pixelSize: 15
                        pixelIconSize: 22
                        pixelArt: Theme.pixelIcons
                        color: Theme.red
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1

                    Text {
                        Layout.fillWidth: true
                        text: "Remove " + root.fpFingerLabel(root.fpDeletePending) + "?"
                        font.family: Theme.mono
                        font.pixelSize: 14
                        font.weight: Font.DemiBold
                        color: Theme.text
                    }

                    Text {
                        Layout.fillWidth: true
                        text: "Enter your password to delete this fingerprint from your account."
                        font.family: Theme.mono
                        font.pixelSize: 10
                        color: Theme.subtext
                        wrapMode: Text.WordWrap
                    }
                }
            }

            Text {
                Layout.fillWidth: true
                text: "You will need to enroll this finger again to use it for unlock or sudo."
                font.family: Theme.mono
                font.pixelSize: 10
                color: Theme.dim
                wrapMode: Text.WordWrap
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 38
                radius: Theme.m3Expressive ? 19 : Theme.controlRadius
                color: Theme.m3Expressive
                    ? Theme.surfaceContainerHighest : Theme.surfaceAlt
                border.width: 1
                border.color: fpDeleteField.activeFocus
                    ? Theme.primary : (Theme.m3Expressive
                        ? Theme.outlineVariant : Theme.border)

                TextInput {
                    id: fpDeleteField
                    anchors.fill: parent
                    leftPadding: 12
                    rightPadding: 12
                    verticalAlignment: TextInput.AlignVCenter
                    font.family: Theme.mono
                    font.pixelSize: 12
                    color: Theme.text
                    selectionColor: Theme.accent
                    selectedTextColor: Theme.bg
                    echoMode: TextInput.Password
                    passwordCharacter: "•"
                    inputMethodHints: Qt.ImhSensitiveData
                        | Qt.ImhNoPredictiveText
                    clip: true
                    activeFocusOnTab: root.fpDeletePasswordOpen
                    onAccepted: root.submitDeletePassword()
                    Keys.onEscapePressed: function (event) {
                        event.accepted = true;
                        root.cancelDeletePasswordPrompt();
                    }
                }
            }

            Text {
                Layout.fillWidth: true
                visible: root.fpDeletePasswordError !== ""
                text: root.fpDeletePasswordError
                font.family: Theme.mono
                font.pixelSize: 10
                color: Theme.red
                wrapMode: Text.WordWrap
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Item { Layout.fillWidth: true }

                SettingsButton {
                    text: "Cancel"
                    onClicked: root.cancelDeletePasswordPrompt()
                }

                SettingsButton {
                    icon: "󰆴"
                    text: "Remove"
                    danger: true
                    onClicked: root.submitDeletePassword()
                }
            }
        }
    }
}
