import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import "shared"

// Colour setting: label + button that opens an HSV colour picker popup.
// The picker edits saturation/value on a square, hue on a slider, and also
// accepts a typed hex value. Changes are emitted live as `edited(value)`.
RowLayout {
    id: root

    property string label: ""
    property string value: "#ffffff"
    property var app: null
    property string tooltip: ""

    signal edited(string value)

    // Internal HSV state while the picker is open. Kept separate from `value`
    // so dragging hue at zero saturation doesn't reset the hue.
    property real hsvHue: 0
    property real hsvSat: 1
    property real hsvVal: 1

    spacing: 10

    function clamp01(v) {
        return Math.max(0, Math.min(1, v));
    }

    function hexToHsv(hex) {
        const m = /^#([0-9a-fA-F]{6})$/.exec(String(hex || "").trim());
        if (!m)
            return null;
        const n = parseInt(m[1], 16);
        const c = Qt.rgba(((n >> 16) & 255) / 255,
                          ((n >> 8) & 255) / 255,
                          (n & 255) / 255, 1);
        return { h: c.hsvHue * 360, s: c.hsvSaturation, v: c.hsvValue };
    }

    function hsvToHex(h, s, v) {
        const c = Qt.hsva(clamp01(h / 360), clamp01(s), clamp01(v), 1);
        const to = x => ("0" + Math.round(x * 255).toString(16)).slice(-2);
        return "#" + to(c.r) + to(c.g) + to(c.b);
    }

    function syncFromValue() {
        const hsv = hexToHsv(root.value);
        if (!hsv)
            return;
        root.hsvHue = hsv.h;
        root.hsvSat = hsv.s;
        root.hsvVal = hsv.v;
    }

    function emitCurrent() {
        if (!root.enabled)
            return;
        const hex = hsvToHex(root.hsvHue, root.hsvSat, root.hsvVal);
        if (hexField && !hexField.activeFocus)
            hexField.text = hex;
        if (hex !== root.value)
            root.edited(hex);
    }

    function openPicker() {
        if (!root.enabled)
            return;
        root.syncFromValue();
        if (hexField)
            hexField.text = root.value;
        if (root.app)
            root.app.captureOwner = picker;
        picker.open();
        Qt.callLater(function () {
            if (picker.visible && hexField)
                hexField.forceActiveFocus(Qt.PopupFocusReason);
        });
    }

    onEnabledChanged: {
        if (!root.enabled && picker.visible) {
            picker.close();
            if (root.app && root.app.captureOwner === picker)
                root.app.captureOwner = null;
        }
    }

    Component.onCompleted: {
        root.syncFromValue();
        root.enclosingFlickable = root.findEnclosingFlickable();
    }

    SettingLabel {
        Layout.preferredWidth: 132
        text: root.label
        tooltipText: root.tooltip
        elide: Text.ElideRight
        color: root.enabled ? Theme.subtext : Theme.withAlpha(Theme.dim, 0.45)
        opacity: root.enabled ? 1 : 0.55
    }

    SettingsButton {
        id: openButton
        text: "Pick…"
        enabled: root.enabled
        opacity: root.enabled ? 1 : 0.55
        onClicked: root.openPicker()
    }

    Item { Layout.fillWidth: true }

    Rectangle {
        Layout.preferredWidth: 24
        Layout.preferredHeight: 24
        radius: Theme.controlRadius
        color: root.enabled
            ? root.value : Theme.withAlpha(Theme.outline, 0.45)
        border.width: 1
        border.color: root.enabled
            ? "#40ffffff" : Theme.withAlpha(Theme.outlineVariant, 0.45)
        opacity: root.enabled ? 1 : 0.65

        Behavior on color { ColorAnimation { duration: Theme.motionFast } }
        Behavior on opacity { NumberAnimation { duration: Theme.motionFast } }
    }

    Text {
        Layout.preferredWidth: 66
        text: root.value.toUpperCase()
        font.family: Theme.mono
        font.pixelSize: 10
        color: root.enabled ? Theme.dim : Theme.withAlpha(Theme.dim, 0.45)
        opacity: root.enabled ? 1 : 0.55
        horizontalAlignment: Text.AlignRight
        elide: Text.ElideRight
    }

    property var enclosingFlickable: null

    function findEnclosingFlickable() {
        let p = root.parent;
        while (p) {
            if (typeof p.contentY === "number"
                    && typeof p.moving === "boolean")
                return p;
            p = p.parent;
        }
        return null;
    }

    Connections {
        target: root.enclosingFlickable
        ignoreUnknownSignals: true
        function onContentYChanged() {
            if (picker.visible)
                picker.close();
        }
        function onFlickStarted() {
            if (picker.visible)
                picker.close();
        }
        function onMovementStarted() {
            if (picker.visible)
                picker.close();
        }
    }

    Popup {
        id: picker
        enabled: root.enabled
        parent: root
        x: Math.max(0, Math.min(root.width - width, openButton.x))
        y: root.height + 6
        width: 268
        padding: 12
        modal: false
        focus: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

        onClosed: {
            if (root.app && root.app.captureOwner === picker)
                root.app.captureOwner = null;
        }

        background: Rectangle {
            color: Theme.surface
            radius: Theme.panelRadius
            border.width: 1
            border.color: Theme.border
        }

        contentItem: ColumnLayout {
            spacing: 10

            // Saturation / value square
            Item {
                id: svArea
                Layout.preferredWidth: 244
                Layout.preferredHeight: 150
                activeFocusOnTab: root.enabled
                property bool keyboardFocused: false

                Keys.onPressed: function (event) {
                    const fine = event.modifiers & Qt.ShiftModifier ? 0.01 : 0.05;
                    if (event.key === Qt.Key_Left) {
                        root.hsvSat = root.clamp01(root.hsvSat - fine);
                        root.emitCurrent();
                        SoundFX.key();
                        event.accepted = true;
                    } else if (event.key === Qt.Key_Right) {
                        root.hsvSat = root.clamp01(root.hsvSat + fine);
                        root.emitCurrent();
                        SoundFX.key();
                        event.accepted = true;
                    } else if (event.key === Qt.Key_Up) {
                        root.hsvVal = root.clamp01(root.hsvVal + fine);
                        root.emitCurrent();
                        SoundFX.key();
                        event.accepted = true;
                    } else if (event.key === Qt.Key_Down) {
                        root.hsvVal = root.clamp01(root.hsvVal - fine);
                        root.emitCurrent();
                        SoundFX.key();
                        event.accepted = true;
                    }
                }

                FocusRing {
                    focused: svArea.activeFocus || svArea.keyboardFocused
                    baseRadius: Theme.controlRadius
                    ringColor: Theme.accent
                    m3Expressive: Theme.m3Expressive
                    ringInset: 0
                    pill: false
                }

                Rectangle {
                    anchors.fill: parent
                    radius: Theme.controlRadius
                    color: Qt.hsva(root.hsvHue / 360, 1, 1, 1)
                }

                Rectangle {
                    anchors.fill: parent
                    radius: Theme.controlRadius
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: "#ffffff" }
                        GradientStop { position: 1.0; color: "#00ffffff" }
                    }
                }

                Rectangle {
                    anchors.fill: parent
                    radius: Theme.controlRadius
                    gradient: Gradient {
                        orientation: Gradient.Vertical
                        GradientStop { position: 0.0; color: "#00000000" }
                        GradientStop { position: 1.0; color: "#ff000000" }
                    }
                }

                Rectangle {
                    x: root.hsvSat * svArea.width - 7
                    y: (1 - root.hsvVal) * svArea.height - 7
                    width: 14
                    height: 14
                    radius: 7
                    color: "transparent"
                    border.width: 2
                    border.color: "#ffffff"
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.CrossCursor
                    onPressed: pick(mouseX, mouseY)
                    onPositionChanged: if (pressed) pick(mouseX, mouseY)

                    function pick(px, py) {
                        root.hsvSat = root.clamp01(px / width);
                        root.hsvVal = root.clamp01(1 - py / height);
                        root.emitCurrent();
                    }
                }
            }

            // Hue slider
            Item {
                id: hueArea
                Layout.preferredWidth: 244
                Layout.preferredHeight: 14
                activeFocusOnTab: root.enabled
                property bool keyboardFocused: false

                Keys.onPressed: function (event) {
                    const fine = event.modifiers & Qt.ShiftModifier ? 1 : 5;
                    if (event.key === Qt.Key_Left) {
                        root.hsvHue = (root.hsvHue - fine + 360) % 360;
                        root.emitCurrent();
                        SoundFX.key();
                        event.accepted = true;
                    } else if (event.key === Qt.Key_Right) {
                        root.hsvHue = (root.hsvHue + fine) % 360;
                        root.emitCurrent();
                        SoundFX.key();
                        event.accepted = true;
                    } else if (event.key === Qt.Key_Home) {
                        root.hsvHue = 0;
                        root.emitCurrent();
                        SoundFX.key();
                        event.accepted = true;
                    } else if (event.key === Qt.Key_End) {
                        root.hsvHue = 359;
                        root.emitCurrent();
                        SoundFX.key();
                        event.accepted = true;
                    }
                }

                FocusRing {
                    focused: hueArea.activeFocus || hueArea.keyboardFocused
                    baseRadius: 7
                    ringColor: Theme.accent
                    m3Expressive: Theme.m3Expressive
                    ringInset: 0
                    pill: false
                }

                Rectangle {
                    anchors.fill: parent
                    radius: 7
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: "#ff0000" }
                        GradientStop { position: 0.1667; color: "#ffff00" }
                        GradientStop { position: 0.3333; color: "#00ff00" }
                        GradientStop { position: 0.5; color: "#00ffff" }
                        GradientStop { position: 0.6667; color: "#0000ff" }
                        GradientStop { position: 0.8333; color: "#ff00ff" }
                        GradientStop { position: 1.0; color: "#ff0000" }
                    }
                }

                Rectangle {
                    x: root.hsvHue / 360 * hueArea.width - 3
                    width: 6
                    height: hueArea.height
                    radius: 3
                    color: "transparent"
                    border.width: 2
                    border.color: "#ffffff"
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.CrossCursor
                    onPressed: pick(mouseX)
                    onPositionChanged: if (pressed) pick(mouseX)

                    function pick(px) {
                        root.hsvHue = root.clamp01(px / width) * 360;
                        root.emitCurrent();
                    }
                }
            }

            // Hex entry + close
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                SettingLabel {
                    text: "Hex"
                }

                TextField {
                    id: hexField
                    Layout.fillWidth: true
                    Layout.preferredHeight: 28
                    text: root.value
                    color: Theme.text
                    font.family: Theme.mono
                    font.pixelSize: 11
                    horizontalAlignment: TextInput.AlignHCenter
                    selectByMouse: true
                    activeFocusOnTab: true
                    leftPadding: 14
                    rightPadding: 14

                    TypingFeedback {
                        anchors.fill: parent
                        z: 20
                        input: hexField
                        container: hexField
                        accentColor: Theme.accent
                        placeholderColor: Theme.dim
                        cornerRadius: Theme.controlRadius
                        m3Expressive: Theme.m3Expressive
                        reducedMotion: Theme.reducedMotion
                        performanceMode: Theme.performanceMode
                    }

                    background: Rectangle {
                        color: Theme.surfaceAlt
                        radius: Theme.controlRadius
                        border.width: 1
                        border.color: hexField.activeFocus ? Theme.accent : Theme.border
                    }

                    onTextEdited: {
                        let v = text.trim().toLowerCase();
                        if (!v.startsWith("#"))
                            v = "#" + v;
                        if (/^#[0-9a-f]{6}$/.test(v)) {
                            const hsv = root.hexToHsv(v);
                            if (hsv) {
                                root.hsvHue = hsv.h;
                                root.hsvSat = hsv.s;
                                root.hsvVal = hsv.v;
                            }
                            root.edited(v);
                        }
                    }

                    onEditingFinished: text = root.value
                }

                SettingsButton {
                    text: "Done"
                    onClicked: picker.close()
                }
            }
        }
    }
}
