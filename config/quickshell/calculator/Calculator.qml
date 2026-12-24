import QtQuick
import QtQuick.Layouts
import Quickshell
import "calc.js" as Calc
import "shared"

// cyan1de Calculator — a regular desktop calculator with a toggleable
// scientific keypad. Supports both cyan1de Default and M3 Expressive.
Rectangle {
    id: root
    color: Theme.surface
    focus: true

    property var hostWindow: null
    property bool scientific: false
    property string angleMode: "DEG"
    property string expression: ""
    property string resultText: ""
    property string lastExpression: ""
    property string errorText: ""
    property bool evaluated: false

    readonly property bool m3: Theme.m3Expressive
    readonly property string preview: {
        if (evaluated || expression === "")
            return "";
        const r = Calc.evaluate(expression, angleMode);
        return r.ok ? "= " + Calc.format(r.value) : "";
    }
    readonly property string bigText: {
        if (errorText !== "")
            return "Error";
        if (evaluated && resultText !== "")
            return resultText;
        return expression === "" ? "0" : expression;
    }
    readonly property string smallText: evaluated ? lastExpression : preview
    readonly property int bigSize: bigText.length > 26 ? 18
        : (bigText.length > 18 ? 22 : (bigText.length > 12 ? 28 : 38))

    signal closeRequested()

    function clearInternal() {
        expression = "";
        resultText = "";
        lastExpression = "";
        errorText = "";
        evaluated = false;
    }
    function clearAll() {
        clearInternal();
        SoundFX.button();
        root.forceActiveFocus();
    }
    function inputDigit(d) {
        if (evaluated)
            clearInternal();
        expression += String(d);
        SoundFX.key();
    }
    function inputDot() {
        if (evaluated)
            clearInternal();
        const m = expression.match(/([0-9.]*)$/);
        const seg = m ? m[1] : "";
        if (seg.indexOf(".") >= 0)
            return;
        if (expression === "" || /[+−×÷^(]$/.test(expression))
            expression += "0.";
        else
            expression += ".";
        SoundFX.key();
    }
    function inputOp(op) {
        if (evaluated) {
            if (errorText !== "") {
                clearInternal();
            } else {
                expression = resultText;
                evaluated = false;
                lastExpression = "";
                errorText = "";
            }
        }
        if (expression === "") {
            expression = op === "−" ? "−" : "0" + op;
            SoundFX.button();
            return;
        }
        const last = expression.slice(-1);
        if (/[+−×÷^]/.test(last)) {
            const prev = expression.length > 1 ? expression.slice(-2, -1) : "";
            if (last === "^" && op === "−")
                expression += op;
            else if (last === "−" && /[+×÷^(]/.test(prev))
                expression = expression.slice(0, -1) + (op === "−" ? "−" : op);
            else
                expression = expression.slice(0, -1) + op;
        } else if (last === "(") {
            if (op === "−")
                expression += op;
        } else {
            expression += op;
        }
        SoundFX.button();
    }
    function inputToken(t) {
        if (evaluated)
            clearInternal();
        expression += t;
        SoundFX.key();
    }
    function backspace() {
        if (evaluated) {
            clearInternal();
            SoundFX.backspace();
            return;
        }
        if (expression === "")
            return;
        const fns = ["asin(", "acos(", "atan(", "sqrt(", "sin(", "cos(", "tan(", "ln(", "log(", "√(", "abs("];
        let cut = 1;
        for (let i = 0; i < fns.length; i++) {
            const f = fns[i];
            if (expression.length >= f.length && expression.slice(-f.length) === f) {
                cut = f.length;
                break;
            }
        }
        expression = expression.slice(0, expression.length - cut);
        errorText = "";
        SoundFX.backspace();
    }
    function toggleSign() {
        if (evaluated) {
            if (resultText === "Error")
                return;
            resultText = resultText.charAt(0) === "-" ? resultText.slice(1) : "-" + resultText;
            SoundFX.key();
            return;
        }
        if (expression === "")
            return;
        const m = expression.match(/(\d+\.?\d*)$/);
        if (!m)
            return;
        const num = m[0];
        const start = expression.length - num.length;
        if (start === 0) {
            expression = (expression.charAt(0) === "−" || expression.charAt(0) === "-")
                ? num : "−" + expression;
        } else if (expression.charAt(start - 1) === "−"
                && (start === 1 || /[+×÷^(]/.test(expression.charAt(start - 2)))) {
            expression = expression.slice(0, start - 1) + num;
        } else {
            expression = expression.slice(0, start) + "−" + num;
        }
        SoundFX.key();
    }
    function equals() {
        if (expression === "")
            return;
        const r = Calc.evaluate(expression, angleMode);
        lastExpression = expression;
        if (r.ok) {
            resultText = Calc.format(r.value);
            errorText = "";
            evaluated = true;
            SoundFX.enter();
        } else {
            resultText = "Error";
            errorText = r.error || "Error";
            evaluated = true;
            SoundFX.toggle(false);
        }
    }
    function setScientific(v) {
        if (scientific === v)
            return;
        scientific = v;
        SoundFX.toggle(v);
        root.forceActiveFocus();
    }
    function toggleAngle() {
        angleMode = angleMode === "DEG" ? "RAD" : "DEG";
        SoundFX.tab();
        root.forceActiveFocus();
    }

    Keys.onPressed: function(event) {
        const t = event.text || "";
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            equals();
            event.accepted = true;
            return;
        }
        if (event.key === Qt.Key_Backspace) {
            backspace();
            event.accepted = true;
            return;
        }
        if (event.key === Qt.Key_Escape || event.key === Qt.Key_Delete) {
            clearAll();
            event.accepted = true;
            return;
        }
        if (t.length === 1) {
            if (t >= "0" && t <= "9") { inputDigit(t); event.accepted = true; return; }
            if (t === "." || t === ",") { inputDot(); event.accepted = true; return; }
            if (t === "+") { inputOp("+"); event.accepted = true; return; }
            if (t === "-") { inputOp("−"); event.accepted = true; return; }
            if (t === "*" || t === "x" || t === "X") { inputOp("×"); event.accepted = true; return; }
            if (t === "/") { inputOp("÷"); event.accepted = true; return; }
            if (t === "^") { inputOp("^"); event.accepted = true; return; }
            if (t === "(" || t === ")" || t === "%" || t === "!") { inputToken(t); event.accepted = true; return; }
            if (t === "=") { equals(); event.accepted = true; return; }
        }
    }

    Component.onCompleted: root.forceActiveFocus()
    Timer {
        interval: 60
        running: true
        onTriggered: root.forceActiveFocus()
    }

    // ---------------------------------------------------------------- shared button
    component CalcButton: Rectangle {
        id: btn
        property string label: ""
        property string kind: "num"
        property real fontSize: 20
        property bool active: false
        signal tapped()
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.minimumHeight: 40
        implicitHeight: 48
        radius: Theme.sq ? 0 : (root.m3
            ? (kind === "eq" ? 26 : (kind === "op" ? 22 : 16))
            : (kind === "eq" ? 22 : 14))
        color: {
            if (kind === "eq") return Theme.primary;
            if (kind === "clear") return Theme.errorContainer;
            if (kind === "op") return Theme.active;
            if (kind === "fn") return active ? Theme.primaryContainer : Theme.surfaceHigh;
            if (kind === "mode") return active ? Theme.primaryContainer : Theme.surfaceHigh;
            return Theme.m3Expressive ? Theme.surfaceC : Theme.surfaceAlt;
        }
        border.width: (root.m3 && kind === "fn" && !active) ? 1 : 0
        border.color: Theme.outlineVariant
        readonly property color ink: {
            if (kind === "eq") return Theme.accentInk;
            if (kind === "clear") return Theme.inkErrorC;
            if (kind === "op") return root.m3 ? Theme.onSecondaryContainer : Theme.ink;
            if (kind === "fn" || kind === "mode")
                return active ? Theme.inkPrimaryC : (root.m3 ? Theme.inkVar : Theme.ink);
            return Theme.ink;
        }
        scale: ma.pressed ? 0.94 : 1
        Behavior on scale { NumberAnimation { duration: Theme.d(120); easing.type: Easing.OutBack } }
        Behavior on color { ColorAnimation { duration: Theme.d(140) } }
        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            color: Theme.ink
            opacity: ma.pressed ? 0.14 : (ma.containsMouse ? 0.06 : 0)
            Behavior on opacity { NumberAnimation { duration: Theme.d(110) } }
        }
        Text {
            anchors.centerIn: parent
            text: btn.label
            color: btn.ink
            font.family: Theme.mono
            font.pixelSize: btn.fontSize
            font.weight: (btn.kind === "eq" || btn.kind === "op") ? 600 : 500
            renderType: Text.NativeRendering
        }
        MouseArea {
            id: ma
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                btn.tapped();
                root.forceActiveFocus();
            }
        }
    }

    component HeaderPill: Rectangle {
        id: pill
        property string label: ""
        property bool on: false
        property bool danger: false
        signal tapped()
        height: 30
        width: content.implicitWidth + 22
        radius: Theme.sq ? 0 : 15
        color: danger
            ? (ma.containsMouse ? Theme.errorContainer : "transparent")
            : (on ? Theme.primaryContainer : (ma.containsMouse ? Theme.surfaceHigh : Theme.surfaceC))
        border.width: !on && !danger ? 1 : 0
        border.color: Theme.outlineVariant
        Behavior on color { ColorAnimation { duration: Theme.d(140) } }
        Text {
            id: content
            anchors.centerIn: parent
            text: pill.label
            color: pill.danger
                ? (ma.containsMouse ? Theme.inkErrorC : Theme.inkVar)
                : (pill.on ? Theme.inkPrimaryC : Theme.ink)
            font.family: Theme.mono
            font.pixelSize: 11
            font.weight: pill.on ? 650 : 500
        }
        MouseArea {
            id: ma
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                pill.tapped();
                root.forceActiveFocus();
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 14
        spacing: 10

        // -------------------------------------------------------- header
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 38
            MouseArea {
                id: headerDrag
                property real pressX: 0
                property real pressY: 0
                property bool moving: false
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton
                onPressed: function(m) {
                    headerDrag.pressX = m.x;
                    headerDrag.pressY = m.y;
                    headerDrag.moving = false;
                }
                onPositionChanged: function(m) {
                    if (!pressed || headerDrag.moving || !root.hostWindow)
                        return;
                    if (Math.abs(m.x - headerDrag.pressX) + Math.abs(m.y - headerDrag.pressY) > 4) {
                        headerDrag.moving = true;
                        root.hostWindow.startSystemMove();
                    }
                }
                onReleased: headerDrag.moving = false
                onDoubleClicked: if (root.hostWindow) root.hostWindow.maximized = !root.hostWindow.maximized
            }
            RowLayout {
                anchors.fill: parent
                spacing: 8
                Rectangle {
                    width: 30
                    height: 30
                    radius: Theme.sq ? 0 : (root.m3 ? 10 : 15)
                    color: Theme.primaryContainer
                    Text {
                        anchors.centerIn: parent
                        text: "="
                        color: Theme.inkPrimaryC
                        font.family: Theme.mono
                        font.pixelSize: 17
                        font.weight: 650
                    }
                }
                Text {
                    Layout.fillWidth: true
                    text: "cyan1de Calculator"
                    color: Theme.ink
                    font.family: Theme.mono
                    font.pixelSize: 14
                    font.weight: 600
                    elide: Text.ElideRight
                }
                HeaderPill {
                    label: "Basic"
                    on: !root.scientific
                    onTapped: root.setScientific(false)
                }
                HeaderPill {
                    label: "Scientific"
                    on: root.scientific
                    onTapped: root.setScientific(true)
                }
                HeaderPill {
                    label: "✕"
                    danger: true
                    width: 30
                    onTapped: root.closeRequested()
                }
            }
        }

        // -------------------------------------------------------- display
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 108
            radius: Theme.cardRadius
            color: Theme.surfaceLow
            border.width: 1
            border.color: Theme.border
            clip: true
            Behavior on color { ColorAnimation { duration: Theme.d(180) } }

            M3AnimatedShape {
                visible: root.m3
                anchors.left: parent.left
                anchors.bottom: parent.bottom
                anchors.leftMargin: 10
                anchors.bottomMargin: -18
                width: 86
                height: 86
                opacity: 0.22
                kinds: ["cookie", "flower", "clover", "daisy", "scallop", "blob"]
                cycleInterval: 6200
                animate: root.m3 && !Theme.motionOff
                color: Theme.withAlpha(Theme.primary, 0.16)
                line: Theme.withAlpha(Theme.primary, 0.32)
                lineWidth: 1.2
                RotationAnimator on rotation {
                    from: 0
                    to: 360
                    duration: 90000
                    loops: Animation.Infinite
                    running: root.m3 && !Theme.motionOff
                }
            }

            Column {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.leftMargin: 16
                anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4
                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignRight
                    text: root.smallText
                    color: root.errorText !== "" && root.evaluated ? Theme.error : Theme.inkVar
                    font.family: Theme.mono
                    font.pixelSize: 13
                    elide: Text.ElideLeft
                    maximumLineCount: 1
                }
                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignRight
                    text: root.bigText
                    color: root.errorText !== "" ? Theme.error : Theme.ink
                    font.family: Theme.mono
                    font.pixelSize: root.bigSize
                    font.weight: 550
                    elide: Text.ElideLeft
                    maximumLineCount: 1
                    Behavior on font.pixelSize { NumberAnimation { duration: Theme.d(120) } }
                }
            }
        }

        // -------------------------------------------------------- scientific keypad
        GridLayout {
            id: sciGrid
            visible: root.scientific
            Layout.fillWidth: true
            columns: 5
            columnSpacing: 8
            rowSpacing: 8
            Layout.preferredHeight: root.scientific ? 154 : 0

            CalcButton {
                label: root.angleMode
                kind: "mode"
                fontSize: 13
                active: root.angleMode === "RAD"
                onTapped: root.toggleAngle()
            }
            CalcButton { label: "sin"; kind: "fn"; fontSize: 16; onTapped: root.inputToken("sin(") }
            CalcButton { label: "cos"; kind: "fn"; fontSize: 16; onTapped: root.inputToken("cos(") }
            CalcButton { label: "tan"; kind: "fn"; fontSize: 16; onTapped: root.inputToken("tan(") }
            CalcButton { label: "ln"; kind: "fn"; fontSize: 16; onTapped: root.inputToken("ln(") }
            CalcButton { label: "log"; kind: "fn"; fontSize: 15; onTapped: root.inputToken("log(") }
            CalcButton { label: "√"; kind: "fn"; fontSize: 18; onTapped: root.inputToken("√(") }
            CalcButton { label: "x²"; kind: "fn"; fontSize: 16; onTapped: root.inputToken("^2") }
            CalcButton { label: "xʸ"; kind: "fn"; fontSize: 16; onTapped: root.inputOp("^") }
            CalcButton { label: "π"; kind: "fn"; fontSize: 18; onTapped: root.inputToken("π") }
            CalcButton { label: "("; kind: "fn"; fontSize: 18; onTapped: root.inputToken("(") }
            CalcButton { label: ")"; kind: "fn"; fontSize: 18; onTapped: root.inputToken(")") }
            CalcButton { label: "1/x"; kind: "fn"; fontSize: 14; onTapped: root.inputToken("1÷(") }
            CalcButton { label: "n!"; kind: "fn"; fontSize: 15; onTapped: root.inputToken("!") }
            CalcButton { label: "e"; kind: "fn"; fontSize: 17; onTapped: root.inputToken("e") }
        }

        // -------------------------------------------------------- main keypad
        GridLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            columns: 4
            columnSpacing: 8
            rowSpacing: 8

            CalcButton { label: "AC"; kind: "clear"; fontSize: 17; onTapped: root.clearAll() }
            CalcButton { label: "⌫"; kind: "fn"; fontSize: 20; onTapped: root.backspace() }
            CalcButton { label: "%"; kind: "fn"; fontSize: 18; onTapped: root.inputToken("%") }
            CalcButton { label: "÷"; kind: "op"; fontSize: 22; onTapped: root.inputOp("÷") }

            CalcButton { label: "7"; fontSize: 21; onTapped: root.inputDigit("7") }
            CalcButton { label: "8"; fontSize: 21; onTapped: root.inputDigit("8") }
            CalcButton { label: "9"; fontSize: 21; onTapped: root.inputDigit("9") }
            CalcButton { label: "×"; kind: "op"; fontSize: 22; onTapped: root.inputOp("×") }

            CalcButton { label: "4"; fontSize: 21; onTapped: root.inputDigit("4") }
            CalcButton { label: "5"; fontSize: 21; onTapped: root.inputDigit("5") }
            CalcButton { label: "6"; fontSize: 21; onTapped: root.inputDigit("6") }
            CalcButton { label: "−"; kind: "op"; fontSize: 22; onTapped: root.inputOp("−") }

            CalcButton { label: "1"; fontSize: 21; onTapped: root.inputDigit("1") }
            CalcButton { label: "2"; fontSize: 21; onTapped: root.inputDigit("2") }
            CalcButton { label: "3"; fontSize: 21; onTapped: root.inputDigit("3") }
            CalcButton { label: "+"; kind: "op"; fontSize: 22; onTapped: root.inputOp("+") }

            CalcButton { label: "±"; kind: "fn"; fontSize: 19; onTapped: root.toggleSign() }
            CalcButton { label: "0"; fontSize: 21; onTapped: root.inputDigit("0") }
            CalcButton { label: "."; fontSize: 21; onTapped: root.inputDot() }
            CalcButton { label: "="; kind: "eq"; fontSize: 23; onTapped: root.equals() }
        }
    }
}
