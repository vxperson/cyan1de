import QtQuick
import QtQuick.Layouts
import Quickshell
import "calc.js" as Calc
import "shared"

// cyan1de Calculator — a regular desktop calculator with a toggleable
// scientific keypad. Supports both cyan1de Default and M3 Expressive.
Rectangle {
    id: root
    color: Theme.bg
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
        : (bigText.length > 18 ? 22 : (bigText.length > 12 ? 28 : 40))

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

    // ---------------------------------------------------------------- key button
    component CalcButton: Rectangle {
        id: btn
        property string label: ""
        property string kind: "num"
        property real fontSize: 20
        property bool active: false
        signal tapped()
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.minimumHeight: 38
        implicitHeight: 48

        readonly property bool isEq: kind === "eq"
        readonly property bool isOp: kind === "op"
        readonly property bool isFn: kind === "fn" || kind === "mode"
        readonly property bool isClear: kind === "clear"

        radius: Theme.sq ? 0 : (root.m3
            ? (isEq ? Theme.rL : Theme.rM)
            : (isEq ? 18 : 12))
        color: {
            if (isEq) return Theme.primary;
            if (isClear) return root.m3 ? Theme.surfaceC : Theme.surfaceAlt;
            if (isOp) return Theme.active;
            if (isFn) return active ? Theme.primaryContainer : Theme.surfaceC;
            return Theme.m3Expressive ? Theme.surfaceHigh : Theme.surfaceAlt;
        }
        border.width: isFn || isClear || (!root.m3 && !isEq && !isOp) ? 1 : 0
        border.color: isFn && active ? Theme.primary : Theme.outlineVariant
        readonly property color ink: {
            if (isEq) return Theme.accentInk;
            if (isClear) return Theme.error;
            if (isOp) return Theme.ink;
            if (isFn) return active ? Theme.inkPrimaryC : Theme.inkVar;
            return Theme.ink;
        }
        scale: ma.pressed ? 0.95 : (ma.containsMouse ? (isOp || isEq ? 1.02 : 1.01) : 1)
        Behavior on scale { NumberAnimation { duration: Theme.d(130); easing.type: Easing.OutBack; easing.overshoot: 1.5 } }
        Behavior on color { ColorAnimation { duration: Theme.d(150) } }
        Behavior on border.color { ColorAnimation { duration: Theme.d(150) } }

        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            color: btn.isEq ? Theme.white : Theme.ink
            opacity: ma.pressed ? 0.16 : (ma.containsMouse ? 0.07 : 0)
            Behavior on opacity { NumberAnimation { duration: Theme.d(110) } }
        }
        Text {
            anchors.centerIn: parent
            text: btn.label
            color: btn.ink
            font.family: Theme.mono
            font.pixelSize: btn.fontSize
            font.weight: (btn.isEq || btn.isOp) ? 650 : 500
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

    // ---------------------------------------------------------------- content
    ColumnLayout {
        id: content
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        width: Math.min(parent.width - 28, 480)
        height: Math.min(parent.height - 28, 740)
        spacing: 10

        // -------------------------------------------------------- header
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 34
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
                    border.width: root.m3 ? 0 : 1
                    border.color: Theme.primary
                    Text {
                        anchors.centerIn: parent
                        text: "="
                        color: Theme.inkPrimaryC
                        font.family: Theme.mono
                        font.pixelSize: 17
                        font.weight: 700
                    }
                }
                Text {
                    Layout.fillWidth: true
                    visible: content.width >= 360
                    text: "Calculator"
                    color: Theme.ink
                    font.family: Theme.mono
                    font.pixelSize: 14
                    font.weight: 600
                    elide: Text.ElideRight
                }
                Item { visible: content.width < 360; Layout.fillWidth: true; height: 1 }

                // Basic / Scientific sliding switch
                Rectangle {
                    id: modeSwitch
                    width: 152
                    height: 30
                    radius: Theme.sq ? 0 : 15
                    color: Theme.surfaceC
                    border.width: 1
                    border.color: Theme.outlineVariant
                    Rectangle {
                        x: root.scientific ? modeSwitch.width / 2 + 1 : 2
                        y: 2
                        width: modeSwitch.width / 2 - 3
                        height: modeSwitch.height - 4
                        radius: Theme.sq ? 0 : (height / 2)
                        color: Theme.primaryContainer
                        Behavior on x {
                            NumberAnimation {
                                duration: Theme.d(220)
                                easing.type: Easing.BezierSpline
                                easing.bezierCurve: Theme.emph
                            }
                        }
                    }
                    Row {
                        anchors.fill: parent
                        Item {
                            width: modeSwitch.width / 2
                            height: parent.height
                            Text {
                                anchors.centerIn: parent
                                text: "Basic"
                                color: !root.scientific ? Theme.inkPrimaryC : Theme.inkVar
                                font.family: Theme.mono
                                font.pixelSize: 11
                                font.weight: !root.scientific ? 650 : 500
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: { root.setScientific(false); root.forceActiveFocus(); }
                            }
                        }
                        Item {
                            width: modeSwitch.width / 2
                            height: parent.height
                            Text {
                                anchors.centerIn: parent
                                text: "Scientific"
                                color: root.scientific ? Theme.inkPrimaryC : Theme.inkVar
                                font.family: Theme.mono
                                font.pixelSize: 11
                                font.weight: root.scientific ? 650 : 500
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: { root.setScientific(true); root.forceActiveFocus(); }
                            }
                        }
                    }
                }

                // Close
                Rectangle {
                    width: 30
                    height: 30
                    radius: Theme.sq ? 0 : (root.m3 ? 10 : 15)
                    color: closeMa.containsMouse ? Theme.errorContainer : "transparent"
                    border.width: 1
                    border.color: closeMa.containsMouse ? "transparent" : Theme.outlineVariant
                    Behavior on color { ColorAnimation { duration: Theme.d(130) } }
                    Text {
                        anchors.centerIn: parent
                        text: "✕"
                        color: closeMa.containsMouse ? Theme.inkErrorC : Theme.inkVar
                        font.family: Theme.mono
                        font.pixelSize: 12
                        font.weight: 600
                    }
                    MouseArea {
                        id: closeMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.closeRequested()
                    }
                }
            }
        }

        // -------------------------------------------------------- display
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 118
            radius: Theme.cardRadius
            border.width: 1
            border.color: Theme.border
            clip: true
            gradient: Gradient {
                GradientStop {
                    position: 0.0
                    color: root.m3 ? Theme.surfaceHigh : Qt.lighter(Theme.surface, 1.05)
                }
                GradientStop {
                    position: 1.0
                    color: Theme.surfaceLow
                }
            }
            M3AnimatedShape {
                visible: root.m3
                anchors.left: parent.left
                anchors.bottom: parent.bottom
                anchors.leftMargin: 8
                anchors.bottomMargin: -26
                width: 92
                height: 92
                opacity: 0.16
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

            Rectangle {
                visible: root.scientific
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.rightMargin: 14
                anchors.topMargin: 12
                width: angleLabel.implicitWidth + 16
                height: 20
                radius: Theme.sq ? 0 : 10
                color: Theme.alpha(Theme.primary, root.m3 ? 0.18 : 0.22)
                Text {
                    id: angleLabel
                    anchors.centerIn: parent
                    text: root.angleMode
                    color: Theme.primary
                    font.family: Theme.mono
                    font.pixelSize: 10
                    font.weight: 650
                    font.letterSpacing: 0.6
                }
            }

            Column {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.leftMargin: 18
                anchors.rightMargin: 18
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4
                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignRight
                    text: root.smallText
                    color: root.errorText !== "" && root.evaluated ? Theme.error
                        : (!root.evaluated && root.smallText !== "" ? Theme.primary : Theme.inkVar)
                    font.family: Theme.mono
                    font.pixelSize: 13
                    font.weight: 500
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
        Rectangle {
            visible: root.scientific
            Layout.fillWidth: true
            Layout.preferredHeight: root.scientific ? 166 : 0
            radius: Theme.rL
            color: Theme.surfaceLow
            border.width: 1
            border.color: Theme.border

            GridLayout {
                anchors.fill: parent
                anchors.margins: 8
                columns: 5
                columnSpacing: 6
                rowSpacing: 6

                CalcButton { label: root.angleMode; kind: "mode"; fontSize: 12; active: root.angleMode === "RAD"; onTapped: root.toggleAngle() }
                CalcButton { label: "sin"; kind: "fn"; fontSize: 15; onTapped: root.inputToken("sin(") }
                CalcButton { label: "cos"; kind: "fn"; fontSize: 15; onTapped: root.inputToken("cos(") }
                CalcButton { label: "tan"; kind: "fn"; fontSize: 15; onTapped: root.inputToken("tan(") }
                CalcButton { label: "ln"; kind: "fn"; fontSize: 15; onTapped: root.inputToken("ln(") }
                CalcButton { label: "log"; kind: "fn"; fontSize: 14; onTapped: root.inputToken("log(") }
                CalcButton { label: "√"; kind: "fn"; fontSize: 17; onTapped: root.inputToken("√(") }
                CalcButton { label: "x²"; kind: "fn"; fontSize: 15; onTapped: root.inputToken("^2") }
                CalcButton { label: "xʸ"; kind: "fn"; fontSize: 15; onTapped: root.inputOp("^") }
                CalcButton { label: "π"; kind: "fn"; fontSize: 17; onTapped: root.inputToken("π") }
                CalcButton { label: "("; kind: "fn"; fontSize: 17; onTapped: root.inputToken("(") }
                CalcButton { label: ")"; kind: "fn"; fontSize: 17; onTapped: root.inputToken(")") }
                CalcButton { label: "1/x"; kind: "fn"; fontSize: 13; onTapped: root.inputToken("1÷(") }
                CalcButton { label: "n!"; kind: "fn"; fontSize: 14; onTapped: root.inputToken("!") }
                CalcButton { label: "e"; kind: "fn"; fontSize: 16; onTapped: root.inputToken("e") }
            }
        }

        // -------------------------------------------------------- main keypad
        GridLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            columns: 4
            columnSpacing: 8
            rowSpacing: 8

            CalcButton { label: "AC"; kind: "clear"; fontSize: 16; onTapped: root.clearAll() }
            CalcButton { label: "⌫"; kind: "fn"; fontSize: 19; onTapped: root.backspace() }
            CalcButton { label: "%"; kind: "fn"; fontSize: 17; onTapped: root.inputToken("%") }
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

            CalcButton { label: "±"; kind: "fn"; fontSize: 18; onTapped: root.toggleSign() }
            CalcButton { label: "0"; fontSize: 21; onTapped: root.inputDigit("0") }
            CalcButton { label: "."; fontSize: 21; onTapped: root.inputDot() }
            CalcButton { label: "="; kind: "eq"; fontSize: 23; onTapped: root.equals() }
        }
    }
}
