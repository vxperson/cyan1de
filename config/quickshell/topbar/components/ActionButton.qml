import QtQuick
import "shared"

Rectangle {
    id: root

    property string icon: ""
    property string label: ""
    property color accent: Theme.text
    property bool danger: false
    property real press: 0
    property bool keyboardFocused: false
    property bool entranceEnabled: false
    property int entranceIndex: 0
    property real entrance: 1

    // Optional press-and-hold confirmation. A tinted fill grows across the
    // card from left to right; releasing early retracts it without firing.
    property bool holdToConfirm: false
    property bool holdEnabled: true
    property string holdLabel: "Hold to confirm…"
    property int holdDuration: 900
    property real holdProgress: 0
    property bool holding: false
    property bool holdTriggered: false
    property int retractDuration: 180
    readonly property color holdTint: root.danger ? Theme.red : root.accent
    readonly property color fillColor: Theme.withAlpha(root.holdTint,
        Theme.m3Expressive ? 0.34 : 0.28)
    readonly property string displayLabel: root.holdToConfirm && root.holding
        ? root.holdLabel : root.label
    readonly property real clampedHoldProgress: {
        const value = Number(root.holdProgress);
        if (!isFinite(value))
            return 0;
        return Math.max(0, Math.min(1, value));
    }
    readonly property real fillWidth: Math.max(0,
        Math.min(root.width, root.width * root.clampedHoldProgress))

    activeFocusOnTab: true

    signal clicked()
    signal holdStarted()
    signal holdCompleted()
    signal holdEnded()

    implicitHeight: 64
    radius: Theme.m3Expressive
        ? (root.press > 0.5 ? 26 : (mouse.containsMouse ? 23 : Theme.controlRadius))
        : Theme.controlRadius
    clip: true
    color: mouse.containsMouse
        ? (danger ? "#2a181b" : Theme.hover)
        : (danger ? "#1e1416" : Theme.surfaceAlt)
    // Hover feedback uses colour, radius morph and the state layer instead of
    // scaling up: a hover scale grows past the popup's clipped content area
    // and cuts the button sides off. Press scaling only shrinks inward.
    scale: (root.press > 0.5 ? Theme.m3ePressScale : 1)
        * (0.94 + 0.06 * Math.min(1, root.entrance))
    opacity: root.entrance
    transform: Translate {
        y: (1 - root.entrance) * (Theme.m3Expressive ? 12 : 7)
    }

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

    function beginHold() {
        if (!root.holdToConfirm || !root.holdEnabled || root.holding
            || root.holdTriggered)
            return;
        holdRetract.stop();
        holdFillAnim.stop();
        root.holdProgress = 0;
        root.holding = true;
        root.holdStarted();
        holdFillAnim.restart();
    }

    function endHold() {
        if (!root.holdToConfirm || root.holdTriggered || !root.holding)
            return;
        root.holding = false;
        holdFillAnim.stop();
        root.retractDuration = Math.max(120, Math.round(
            root.holdDuration * Math.max(0.18,
                Math.min(0.65, root.holdProgress))));
        root.holdEnded();
        holdRetract.restart();
    }

    function finishHold() {
        if (!root.holdToConfirm || !root.holding)
            return;
        holdFillAnim.stop();
        root.holding = false;
        root.holdTriggered = true;
        root.holdProgress = 1;
        SoundFX.button();
        root.holdEnded();
        root.holdCompleted();
    }

    function cancelHold() {
        if (typeof holdFillAnim !== "undefined" && holdFillAnim)
            holdFillAnim.stop();
        if (typeof holdRetract !== "undefined" && holdRetract)
            holdRetract.stop();
        if (root.holding) {
            root.holding = false;
            root.holdEnded();
        }
        root.holdTriggered = false;
        root.holdProgress = 0;
    }

    NumberAnimation {
        id: holdFillAnim
        target: root
        property: "holdProgress"
        from: 0
        to: 1
        duration: root.holdDuration
        easing.type: Easing.Linear
        onFinished: {
            if (root.holding && root.holdProgress >= 0.999)
                root.finishHold();
        }
    }

    NumberAnimation {
        id: holdRetract
        target: root
        property: "holdProgress"
        to: 0
        duration: root.retractDuration
        easing.type: Easing.OutCubic
    }

    onHoldEnabledChanged: if (!root.holdEnabled) root.cancelHold()
    onHoldToConfirmChanged: if (!root.holdToConfirm) root.cancelHold()

    SequentialAnimation {
        id: entranceIntro
        PauseAnimation {
            duration: root.entranceEnabled && !Theme.reducedMotion
                ? root.entranceIndex * (Theme.m3Expressive ? 45 : Theme.motionStagger)
                : 0
        }
        NumberAnimation {
            target: root
            property: "entrance"
            from: 0
            to: 1
            duration: Theme.m3Expressive
                ? Theme.m3eSpringBase : Theme.motionBase
            easing.type: Theme.m3Expressive
                ? Theme.springEasing : Easing.OutCubic
            easing.overshoot: Theme.m3Expressive ? 1.3 : 1.0
        }
    }

    function playEntrance() {
        if (!root.entranceEnabled)
            return;
        root.entrance = 0;
        entranceIntro.restart();
    }

    onVisibleChanged: {
        if (visible)
            root.playEntrance();
        else
            root.cancelHold();
    }
    Component.onCompleted: if (visible) root.playEntrance()

    // Hold fill grows behind the icon/label. The outer clip stays anchored to
    // the left edge and is clamped to the button width; the inner fill keeps
    // the full button size so its rounded left corners always match the card
    // outline instead of clamping to a smaller radius at low progress.
    Rectangle {
        id: holdFillClip

        visible: root.holdToConfirm && root.clampedHoldProgress > 0.001
        x: 0
        y: 0
        width: root.fillWidth
        height: root.height
        radius: root.radius
        clip: true
        color: "transparent"

        Rectangle {
            id: holdFill

            x: 0
            y: 0
            width: root.width
            height: root.height
            radius: root.radius
            color: root.fillColor
            antialiasing: true

            Behavior on color { ColorAnimation { duration: Theme.motionFast } }
        }
    }

    M3StateLayer {
        active: Theme.m3Expressive
        area: mouse
        ink: root.danger ? Theme.red : Theme.text
    }

    Column {
        anchors.centerIn: parent
        spacing: 5

        PixelGlyph {
            id: iconText
            anchors.horizontalCenter: parent.horizontalCenter
            glyph: root.icon
            fontFamily: Theme.iconFont
            pixelSize: 19
            pixelIconSize: 22
            pixelArt: Theme.pixelIcons
            color: root.danger ? Theme.red : root.accent

            Behavior on color { ColorAnimation { duration: Theme.motionFast } }
        }

        M3AnimatedText {
            id: labelText
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.displayLabel
            font.family: Theme.mono
            font.pixelSize: 10
            color: root.danger ? Theme.red : Theme.text
            horizontalAlignment: Text.AlignHCenter
            m3Expressive: Theme.m3Expressive
            reducedMotion: Theme.reducedMotion
            performanceMode: Theme.performanceMode
        }
    }

    Rectangle {
        id: borderFrame

        anchors.fill: parent
        z: 2
        radius: root.radius
        antialiasing: true
        color: "transparent"
        border.width: root.activeFocus || root.keyboardFocused ? 2 : 1
        border.color: root.activeFocus || root.keyboardFocused
            ? Theme.accentSoft
            : (root.holding ? root.holdTint
                : (root.danger ? (Theme.m3Expressive ? Theme.border : "#4a2a2e") : Theme.border))

        Behavior on border.color { ColorAnimation { duration: Theme.motionFast } }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onPressedChanged: {
            root.press = mouse.pressed ? 1 : 0;
            if (!root.holdToConfirm)
                return;
            if (mouse.pressed)
                root.beginHold();
            else
                root.endHold();
        }
        onClicked: {
            if (!root.holdToConfirm) {
                SoundFX.button();
                root.clicked();
            }
        }
    }

    function keyboardPress() {
        if (root.holdToConfirm)
            root.beginHold();
        else {
            SoundFX.button();
            root.clicked();
        }
    }

    function keyboardRelease() {
        if (root.holdToConfirm)
            root.endHold();
    }

    function keyboardActivate() {
        root.keyboardPress();
    }

    Keys.onPressed: function (event) {
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter
            || event.key === Qt.Key_Space) {
            event.accepted = true;
            if (!event.isAutoRepeat)
                root.keyboardPress();
        }
    }

    Keys.onReleased: function (event) {
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter
            || event.key === Qt.Key_Space) {
            event.accepted = true;
            if (!event.isAutoRepeat)
                root.keyboardRelease();
        }
    }
}
