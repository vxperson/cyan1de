import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pam
import "shared"

Item {
    id: root

    property var lock: null
    property var screen: null
    property string wallpaperPath: ""

    property bool unlocking: false
    property bool fpEnrolled: false
    // Fingerprint verification is only active when the user has an enrolled
    // fingerprint and Fingerprint recognition is enabled in Settings.
    readonly property bool fpAvailable: root.fpEnrolled && Theme.lockFingerprint
    property bool fpWorking: false
    property int fpRetryInterval: 1100
    property string message: "Enter your password"
    property bool messageError: false
    property string queuedPassword: ""
    property string hostname: ""
    property real reveal: 0
    property real shakeX: 0
    property real breath: 1

    signal unlocked()

    SequentialAnimation {
        id: errorShake
        NumberAnimation { target: root; property: "shakeX"; from: 0; to: -10; duration: 45; easing.type: Easing.OutQuad }
        NumberAnimation { target: root; property: "shakeX"; from: -10; to: 9; duration: 55; easing.type: Easing.InOutSine }
        NumberAnimation { target: root; property: "shakeX"; from: 9; to: -7; duration: 55; easing.type: Easing.InOutSine }
        NumberAnimation { target: root; property: "shakeX"; from: -7; to: 5; duration: 55; easing.type: Easing.InOutSine }
        NumberAnimation { target: root; property: "shakeX"; from: 5; to: -2; duration: 55; easing.type: Easing.InOutSine }
        NumberAnimation { target: root; property: "shakeX"; from: -2; to: 0; duration: 65; easing.type: Easing.OutQuad }
    }

    onMessageErrorChanged: {
        if (root.messageError && !Theme.motionOff) {
            errorShake.restart();
        } else if (!root.messageError) {
            errorShake.stop();
            root.shakeX = 0;
        }
    }

    opacity: 0
    Behavior on opacity { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }

    // Let the shared theme finish its first settings read before the reveal,
    // so the lock screen never pops in with the fallback palette.
    Timer {
        id: revealTimer
        interval: 120
        onTriggered: root.reveal = 1
    }

    Timer {
        id: unlockTimer
        interval: Theme.motionBase + 40
        onTriggered: {
            if (lock)
                lock.locked = false;
            else
                console.warn("LockScreen: session lock object is missing; the compositor will unlock only when the process exits");
            unlocked();
        }
    }

    Component.onCompleted: {
        opacity = 1;
        SoundFX.lock();
        revealTimer.start();
        input.forceActiveFocus();
    }

    function unlock() {
        if (unlocking)
            return;

        unlocking = true;
        SoundFX.unlock();
        message = "Unlocking…";
        messageError = false;
        fpProc.running = false;
        pam.abort();
        revealTimer.stop();

        // Play the exit animation first, then release the session lock so the
        // reverse pop is visible instead of being cut short by surface teardown.
        reveal = 0;
        unlockTimer.start();
    }

    function submitPassword() {
        if (unlocking)
            return;

        const password = input.text;
        if (password.length === 0)
            return;

        input.text = "";
        message = "Authenticating…";
        messageError = false;

        if (pam.responseRequired) {
            pam.respond(password);
        } else if (!pam.active) {
            queuedPassword = password;
            if (!pam.start()) {
                message = "Could not start authentication";
                messageError = true;
                queuedPassword = "";
            }
        } else {
            queuedPassword = password;
        }

        input.forceActiveFocus();
    }

    function startFingerprint() {
        if (!fpAvailable || unlocking || fpProc.running)
            return;

        fpWorking = true;
        message = "Touch the fingerprint sensor";
        messageError = false;
        fpProc.running = true;
    }

    function fpVerifyErrorText(detail) {
        const text = String(detail || "");
        if (/already claimed|already in use|AlreadyInUse|already in progress/i.test(text))
            return "Fingerprint reader busy — try again";
        if (/No devices available|NoSuchDevice|No such device/i.test(text))
            return "Fingerprint reader unavailable — use password";
        if (/Not Authorized|PermissionDenied|not authorized|polkit/i.test(text))
            return "Fingerprint not authorized — use password";
        if (/No fingers enrolled|NoEnrolledPrints|No such print/i.test(text))
            return "No fingerprints enrolled — use password";
        if (/failed to claim|Impossible to verify/i.test(text))
            return "Fingerprint reader unavailable — use password";
        return "Fingerprint not recognized — try again";
    }

    // Re-check the reader and enrollment, then start a fresh scan. This runs
    // on its own at startup and whenever the user clicks or presses Escape on
    // the lock screen, so a reader that was busy or absent can recover later.
    function retryFingerprintNow() {
        if (!Theme.lockFingerprint || root.unlocking)
            return;
        if (fpProc.running) {
            root.message = "Touch the fingerprint sensor";
            root.messageError = false;
            return;
        }
        fpRetry.stop();
        if (fpCheck.running)
            return;
        fpCheck.running = true;
    }

    // Check whether the current user has any enrolled fingerprints.
    Process {
        id: fpCheck
        property string output: ""
        running: true
        command: ["env", "LC_ALL=C", "sh", "-c",
            "fprintd-list \"$(id -un)\""]

        stdout: SplitParser {
            onRead: function (line) {
                fpCheck.output += line + "\n";
            }
        }

        stderr: SplitParser {
            onRead: function (line) {
                fpCheck.output += line + "\n";
            }
        }

        onStarted: fpCheck.output = ""

        onExited: function (exitCode) {
            const enrolled = exitCode === 0
                && /^\s*-\s*#\d+:\s*\S+/m.test(fpCheck.output);
            root.fpEnrolled = enrolled;
            if (enrolled) {
                root.fpRetryInterval = 1100;
                if (!root.unlocking && !fpProc.running)
                    root.startFingerprint();
            } else if (!root.unlocking) {
                fpRetry.stop();
                root.message = "Enter your password";
                root.messageError = false;
            }
        }
    }

    onFpAvailableChanged: {
        if (root.fpAvailable) {
            if (!root.unlocking && !fpProc.running)
                root.startFingerprint();
        } else {
            fpRetry.stop();
            if (root.fpWorking || fpProc.running) {
                fpProc.running = false;
                root.fpWorking = false;
            }
            if (!root.unlocking
                    && (root.message === "Touch the fingerprint sensor"
                        || root.message === "Fingerprint not recognized — try again"
                        || root.message === "Fingerprint reader unavailable — use password"
                        || root.message === "Fingerprint reader busy — try again"
                        || root.message === "Fingerprint not authorized — use password"
                        || root.message === "No fingerprints enrolled — use password")) {
                root.message = "Enter your password";
                root.messageError = false;
            }
        }
    }

    // A single fingerprint scan. Re-armed after a failed attempt.
    Process {
        id: fpProc
        property string output: ""
        command: ["env", "LC_ALL=C", "fprintd-verify", "-f", "any"]

        stdout: SplitParser {
            onRead: function (line) {
                fpProc.output += line + "\n";
            }
        }

        stderr: SplitParser {
            onRead: function (line) {
                fpProc.output += line + "\n";
            }
        }

        onStarted: fpProc.output = ""

        onExited: function (exitCode) {
            root.fpWorking = false;
            if (root.unlocking || !root.fpAvailable)
                return;

            if (exitCode === 0) {
                root.unlock();
                return;
            }

            const detail = fpProc.output;
            if (/No fingers enrolled|NoEnrolledPrints|No such print/i.test(detail)) {
                root.fpRetryInterval = 1100;
                root.fpEnrolled = false;
                root.message = "Enter your password";
                root.messageError = false;
                return;
            }

            const busy = /already claimed|already in use|AlreadyInUse|already in progress/i.test(detail);
            const fatal = !busy && /No devices available|NoSuchDevice|No such device|Not Authorized|PermissionDenied|InteractiveAuthorizationRequired|not authorized|polkit|failed to claim|Impossible to verify/i.test(detail);
            root.message = root.fpVerifyErrorText(detail);
            root.messageError = true;
            if (fatal) {
                // Reader missing or authorization denied: let the password
                // work without repeatedly flashing an error. Clicking or
                // pressing Escape re-arms fingerprint verification.
                root.fpRetryInterval = 1100;
                fpRetry.stop();
                return;
            }
            if (busy)
                root.fpRetryInterval = Math.min(5000, root.fpRetryInterval + 900);
            else
                root.fpRetryInterval = 1100;
            fpRetry.interval = root.fpRetryInterval;
            fpRetry.restart();
        }
    }

    Timer {
        id: fpRetry
        interval: 1100
        onTriggered: root.startFingerprint()
    }

    PamContext {
        id: pam
        config: "login"

        onResponseRequiredChanged: {
            if (responseRequired && root.queuedPassword !== "") {
                const password = root.queuedPassword;
                root.queuedPassword = "";
                respond(password);
            }
        }

        onCompleted: function (result) {
            if (result === PamResult.Success) {
                root.unlock();
            } else {
                SoundFX.wrongPassword();
                root.message = "Incorrect password";
                root.messageError = true;
                root.queuedPassword = "";
                input.text = "";
                input.forceActiveFocus();
            }
        }

        onError: function (error) {
            root.message = "Authentication error: " + PamError.toString(error);
            root.messageError = true;
            root.queuedPassword = "";
        }
    }

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    FileView {
        id: hostFile
        path: "/proc/sys/kernel/hostname"
        onLoadedChanged: {
            if (loaded)
                root.hostname = text().trim();
        }
    }

    // Wallpaper. Downscaling the source and letting the smooth filter scale it
    // back up gives a soft blur without shader effects, which render black on
    // some GPU/driver combinations.
    Rectangle {
        anchors.fill: parent
        color: Theme.bg
    }

    Image {
        anchors.fill: parent
        source: wallpaperPath.length > 0 ? "file://" + wallpaperPath : ""
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: true
        sourceSize.width: 128
        sourceSize.height: 72
        smooth: true
        onStatusChanged: {
            if (status === Image.Error)
                console.warn("LockScreen: failed to load wallpaper");
        }
    }

    // Theme-aware readability overlay
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.78) }
            GradientStop { position: 0.55; color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.66) }
            GradientStop { position: 1.0; color: Qt.rgba(Theme.bg.r, Theme.bg.g, Theme.bg.b, 0.85) }
        }
    }

    MouseArea {
        anchors.fill: parent
        onClicked: {
            SoundFX.button();
            input.forceActiveFocus();
            root.retryFingerprintNow();
        }
    }

    // M3 Expressive: morphing Pixel shape-library backdrop behind the clock.
    // Shapes cycle kinds with a spring pop, breathe slowly and bloom outward
    // while unlocking.
    Item {
        id: backdrop
        anchors.fill: parent
        visible: Theme.m3Expressive && root.reveal > 0.01
        opacity: 0.78 * root.reveal
        scale: (0.88 + 0.12 * root.reveal
            + (root.unlocking ? (1 - root.reveal) * 0.36 : 0)) * root.breath

        SequentialAnimation {
            loops: Animation.Infinite
            running: Theme.m3Expressive && root.visible
                && root.reveal > 0.01 && !Theme.motionOff
            NumberAnimation {
                target: root
                property: "breath"
                from: 1
                to: 1.035
                duration: 2600
                easing.type: Easing.InOutSine
            }
            NumberAnimation {
                target: root
                property: "breath"
                from: 1.035
                to: 1
                duration: 2600
                easing.type: Easing.InOutSine
            }
        }

        M3AnimatedShape {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: -70
            width: Math.min(parent.width, parent.height, 780) * 0.74
            height: width
            kinds: ["cookie", "flower", "clover", "daisy", "scallop", "blob"]
            cycleInterval: 5200
            animate: Theme.m3Expressive && root.visible && !Theme.motionOff
            color: Theme.withAlpha(Theme.primary, 0.075)
            line: Theme.withAlpha(Theme.primary, 0.16)
            lineWidth: 2
            RotationAnimator on rotation {
                from: 0
                to: 360
                duration: 140000
                loops: Animation.Infinite
                running: Theme.m3Expressive && root.visible && !Theme.motionOff
                    && root.reveal > 0.01
            }
        }

        M3AnimatedShape {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: 150
            width: Math.min(parent.width, parent.height, 780) * 0.36
            height: width
            kinds: ["flower", "clover8", "star4", "sun8", "puffy", "cookie12"]
            cycleInterval: 6800
            animate: Theme.m3Expressive && root.visible && !Theme.motionOff
            color: Theme.withAlpha(Theme.accentAlt, 0.07)
            RotationAnimator on rotation {
                from: 360
                to: 0
                duration: 180000
                loops: Animation.Infinite
                running: Theme.m3Expressive && root.visible && !Theme.motionOff
                    && root.reveal > 0.01
            }
        }

        M3AnimatedShape {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.horizontalCenterOffset:
                -Math.min(parent.width, parent.height) * 0.27
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset:
                -Math.min(parent.width, parent.height) * 0.22
            width: 46
            height: 46
            kinds: ["star4", "sun8", "daisy", "blob"]
            cycleInterval: 4200
            animate: Theme.m3Expressive && root.visible && !Theme.motionOff
            color: Theme.withAlpha(Theme.primary, 0.16)
            RotationAnimator on rotation {
                from: 360
                to: 0
                duration: 46000
                loops: Animation.Infinite
                running: Theme.m3Expressive && root.visible && !Theme.motionOff
                    && root.reveal > 0.01
            }
        }

        M3AnimatedShape {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.horizontalCenterOffset:
                Math.min(parent.width, parent.height) * 0.29
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset:
                Math.min(parent.width, parent.height) * 0.24
            width: 34
            height: 34
            kinds: ["clover", "scallop", "diamond", "flower"]
            cycleInterval: 3600
            animate: Theme.m3Expressive && root.visible && !Theme.motionOff
            color: Theme.withAlpha(Theme.accentAlt, 0.18)
            RotationAnimator on rotation {
                from: 0
                to: 360
                duration: 38000
                loops: Animation.Infinite
                running: Theme.m3Expressive && root.visible && !Theme.motionOff
                    && root.reveal > 0.01
            }
        }
    }

    Column {
        id: content
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: (1 - root.reveal) * 14
        width: Math.min(parent.width - 48, 480)
        spacing: 0

        opacity: root.reveal
        scale: 0.94 + 0.06 * root.reveal
        transform: Translate { x: root.shakeX }

        Behavior on opacity {
            NumberAnimation {
                duration: root.unlocking ? Theme.motionBase : Theme.motionSlow
                easing.type: root.unlocking ? Easing.InCubic : Easing.OutCubic
            }
        }
        Behavior on scale {
            NumberAnimation {
                duration: root.unlocking ? Theme.motionBase : Theme.motionSlow + 120
                easing.type: root.unlocking ? Easing.InCubic : Easing.OutBack
                easing.overshoot: 1.18
            }
        }
        Behavior on anchors.verticalCenterOffset {
            NumberAnimation {
                duration: root.unlocking ? Theme.motionBase : Theme.motionSlow + 120
                easing.type: root.unlocking ? Easing.InCubic : Easing.OutCubic
            }
        }

        M3RollingClock {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: Theme.m3Expressive
            now: clock.date
            pixelSize: 112
            fontWeight: Font.Black
            fontFamily: Theme.font
            animate: !Theme.motionOff
            hourColor: Theme.primary
            minuteColor: Theme.text
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: !Theme.m3Expressive
            text: Qt.formatDateTime(clock.date, "HH:mm")
            font.family: Theme.mono
            font.pixelSize: 96
            font.weight: Font.Light
            color: Theme.text
            opacity: 0.96
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.formatDateTime(clock.date, "dddd, d MMMM yyyy")
            font.family: Theme.m3Expressive ? Theme.font : Theme.mono
            font.pixelSize: Theme.m3Expressive ? 18 : 17
            font.weight: Theme.m3Expressive ? Font.Medium : Font.Normal
            font.letterSpacing: Theme.m3Expressive ? 0.2 : 0.0
            color: Theme.subtext
        }

        Item { width: 1; height: 46 }

        // Password field
        Rectangle {
            id: field
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.min(parent.width, 360)
            height: 48
            radius: Theme.m3Expressive ? 24 : 12
            color: Theme.m3Expressive
                ? Theme.surfaceContainerHigh
                : Qt.rgba(Theme.pill.r, Theme.pill.g, Theme.pill.b, 0.8)
            border.width: 1
            border.color: input.activeFocus ? Theme.accent : Theme.border

            Behavior on border.color { ColorAnimation { duration: 140 } }

            Item {
                anchors.left: parent.left
                anchors.leftMargin: 14
                anchors.verticalCenter: parent.verticalCenter
                width: 24
                height: 24

                M3Shape {
                    anchors.fill: parent
                    visible: Theme.m3Expressive
                    kind: "cookie"
                    color: input.activeFocus
                        ? Theme.primaryContainer
                        : Theme.surfaceContainerHighest
                    RotationAnimator on rotation {
                        from: 0
                        to: 360
                        duration: 42000
                        loops: Animation.Infinite
                        running: Theme.m3Expressive && root.visible
                            && !Theme.motionOff
                    }
                }

                PixelGlyph {
                    anchors.centerIn: parent
                    glyph: "󰌾"
                    fontFamily: Theme.iconFont
                    pixelSize: 15

                    pixelIconSize: 19

                    pixelArt: !Theme.m3Expressive
                    color: input.activeFocus
                        ? (Theme.m3Expressive
                            ? Theme.onPrimaryContainer : Theme.accent)
                        : Theme.dim
                }
            }

            TextInput {
                id: input
                anchors.fill: parent
                leftPadding: 44
                rightPadding: 16
                verticalAlignment: TextInput.AlignVCenter
                font.family: Theme.mono
                font.pixelSize: 14
                color: Theme.text
                selectionColor: Theme.accent
                selectedTextColor: Theme.bg
                passwordCharacter: "•"
                echoMode: TextInput.Password
                focus: true
                clip: true

                onAccepted: {
                    SoundFX.enter();
                    root.submitPassword();
                }
                Keys.onEscapePressed: {
                    SoundFX.button();
                    input.text = "";
                    if (fpProc.running) {
                        root.message = "Touch the fingerprint sensor";
                        root.messageError = false;
                    } else {
                        root.retryFingerprintNow();
                    }
                }
            }

            TypingFeedback {
                anchors.fill: parent
                z: 20
                input: input
                container: field
                accentColor: Theme.accent
                placeholderColor: Theme.dim
                placeholderText: "Password"
                placeholderPixelSize: 13
                cornerRadius: field.radius
                m3Expressive: Theme.m3Expressive
                reducedMotion: Theme.reducedMotion
                performanceMode: Theme.performanceMode
            }
        }

        Item { width: 1; height: 20 }

        // Authentication status
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 8

            Item {
                visible: root.fpAvailable
                width: Theme.m3Expressive ? 28 : fpIcon.implicitWidth
                height: Theme.m3Expressive ? 28 : fpIcon.implicitHeight
                anchors.verticalCenter: parent.verticalCenter

                M3WavyRing {
                    anchors.fill: parent
                    visible: Theme.m3Expressive
                        && (root.fpWorking || root.unlocking)
                    value: root.fpWorking ? -1 : 0.86
                    wavy: true
                    thick: 2
                    color: root.messageError ? Theme.red : Theme.primary
                    track: Theme.surfaceContainerHighest
                    running: (root.fpWorking || root.unlocking)
                        && !Theme.reducedMotion && !Theme.performanceMode
                }

                PixelGlyph {
                    id: fpIcon
                    anchors.centerIn: parent
                    glyph: "󰈷"
                    fontFamily: Theme.iconFont
                    pixelSize: 16

                    pixelIconSize: 20

                    pixelArt: !Theme.m3Expressive
                    color: root.messageError
                        ? Theme.red
                        : (root.fpWorking ? Theme.accent : Theme.subtext)

                    SequentialAnimation on opacity {
                        running: root.fpWorking
                        loops: Animation.Infinite
                        alwaysRunToEnd: true
                        NumberAnimation { to: 0.3; duration: 700; easing.type: Easing.InOutSine }
                        NumberAnimation { to: 1.0; duration: 700; easing.type: Easing.InOutSine }
                    }
                }
            }

            Text {
                text: root.message
                font.family: Theme.mono
                font.pixelSize: 12
                color: root.messageError ? Theme.red : Theme.subtext
                anchors.verticalCenter: parent.verticalCenter
            }
        }

        Item { width: 1; height: 14 }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: root.fpAvailable
            text: "Fingerprint or password to unlock"
            font.family: Theme.mono
            font.pixelSize: 10
            color: Theme.dim
        }
    }

    LockMediaControls {
        id: lockMedia
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 56
        width: Math.min(parent.width - 64, 440)
        active: Theme.lockMediaControls && !root.unlocking
        visible: Theme.lockMediaControls
        opacity: root.reveal
        scale: 0.96 + 0.04 * root.reveal

        Behavior on opacity {
            NumberAnimation {
                duration: root.unlocking ? Theme.motionBase : Theme.motionSlow
                easing.type: root.unlocking ? Easing.InCubic : Easing.OutCubic
            }
        }
        Behavior on scale {
            NumberAnimation {
                duration: root.unlocking ? Theme.motionBase : Theme.motionSlow + 120
                easing.type: root.unlocking ? Easing.InCubic : Easing.OutBack
                easing.overshoot: 1.18
            }
        }
    }

    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 26
        text: Quickshell.env("USER") + (root.hostname !== "" ? "@" + root.hostname : "")
        font.family: Theme.mono
        font.pixelSize: 10
        color: Theme.dim
        opacity: 0.75 * root.reveal

        Behavior on opacity {
            NumberAnimation {
                duration: root.unlocking ? Theme.motionBase : Theme.motionSlow
                easing.type: root.unlocking ? Easing.InCubic : Easing.OutCubic
            }
        }
    }

    // Subtle vertical accent at the very top
    Rectangle {
        anchors.top: parent.top
        anchors.horizontalCenter: parent.horizontalCenter
        width: 240
        height: 2
        radius: 1
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: "transparent" }
            GradientStop { position: 0.5; color: Theme.accentAlt }
            GradientStop { position: 1.0; color: "transparent" }
        }
        opacity: 0.55 * root.reveal

        Behavior on opacity {
            NumberAnimation {
                duration: root.unlocking ? Theme.motionBase : Theme.motionSlow
                easing.type: root.unlocking ? Easing.InCubic : Easing.OutCubic
            }
        }
    }
}
