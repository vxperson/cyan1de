import QtQuick

// Shared M3 Expressive animated typography label.
//
// Mirrors the text-change motion used by TypingFeedback.qml: outgoing text
// slides down (+8px) while fading out (160ms, OutCubic), and incoming text
// slides up from +8px while fading in (170ms/135ms, M3E OutBack). M3E also
// animates font weight/letter-spacing, variable-axis weight and entry scale.
// In Default mode (m3Expressive: false) text updates snap with no animation.
Item {
    id: root

    property bool m3Expressive: false
    property bool reducedMotion: false
    property bool performanceMode: false
    // Optional lightweight mode keeps the slide/fade swap for dense surfaces
    // but skips variable-font weight/axis, color/weight behaviors and scale
    // chains. Off by default so M3 Expressive uses the full bouncy transition.
    property bool lightweight: false

    readonly property bool motionOff: reducedMotion || performanceMode
    readonly property bool motionOn: m3Expressive && !motionOff

    // Match shared/TypingFeedback.qml character transition timings/distances.
    readonly property int insertDuration: 170
    readonly property int deleteDuration: 160
    readonly property int fadeInDuration: 135
    readonly property int weightDuration: 220
    readonly property real slideDistance: 8

    property string previousText: ""
    property bool ready: false
    property string ghostText: ""
    property real entryOffset: 0
    property real entryOpacity: 1
    property real entryScale: 1
    property real exitOffset: 0
    property real exitOpacity: 0
    property real exitScale: 1
    property real axisWeight: 400

    // Text-compatible API so plain Text instances can be swapped directly.
    property alias text: primary.text
    property alias font: primary.font
    property alias color: primary.color
    property alias horizontalAlignment: primary.horizontalAlignment
    property alias verticalAlignment: primary.verticalAlignment
    property alias elide: primary.elide
    property alias wrapMode: primary.wrapMode
    property alias maximumLineCount: primary.maximumLineCount
    property alias textFormat: primary.textFormat

    implicitWidth: primary.implicitWidth
    implicitHeight: primary.implicitHeight

    function stopMotion() {
        enterAnim.stop();
        exitAnim.stop();
        entryOffset = 0;
        entryOpacity = 1;
        entryScale = 1;
        exitOffset = 0;
        exitOpacity = 0;
        exitScale = 1;
        ghostText = "";
    }

    function handleTextChange(newText) {
        if (!root.ready) {
            root.previousText = newText;
            return;
        }
        if (!root.motionOn) {
            root.stopMotion();
            root.previousText = newText;
            return;
        }
        if (newText === root.previousText)
            return;
        const oldText = root.previousText;
        root.previousText = newText;

        if (oldText.length > 0) {
            root.ghostText = oldText;
            root.exitOffset = 0;
            root.exitOpacity = 1;
            root.exitScale = 1;
            exitAnim.restart();
        } else {
            root.ghostText = "";
            root.exitOpacity = 0;
        }

        root.entryOffset = root.slideDistance;
        root.entryOpacity = 0;
        root.entryScale = root.lightweight ? 1 : 0.94;
        enterAnim.restart();
    }

    onMotionOnChanged: {
        if (!root.motionOn)
            root.stopMotion();
    }

    onM3ExpressiveChanged: {
        if (!root.m3Expressive)
            root.stopMotion();
        else if (!root.lightweight)
            root.axisWeight = primary.font.weight;
    }

    Component.onCompleted: {
        root.axisWeight = primary.font.weight;
        root.previousText = root.text;
        root.ready = true;
    }

    ParallelAnimation {
        id: enterAnim

        NumberAnimation {
            target: root
            property: "entryOffset"
            from: root.slideDistance
            to: 0
            duration: root.motionOff ? 0 : root.insertDuration
            easing.type: root.m3Expressive ? Easing.OutBack : Easing.OutCubic
            easing.overshoot: root.m3Expressive ? 1.42 : 1.0
        }
        NumberAnimation {
            target: root
            property: "entryOpacity"
            from: 0
            to: 1
            duration: root.motionOff ? 0 : root.fadeInDuration
            easing.type: Easing.OutCubic
        }
        SequentialAnimation {
            NumberAnimation {
                target: root
                property: "entryScale"
                from: 0.94
                to: 1.02
                duration: root.motionOff || root.lightweight ? 0 : 105
                easing.type: Easing.OutCubic
            }
            NumberAnimation {
                target: root
                property: "entryScale"
                from: 1.02
                to: 1
                duration: root.motionOff || root.lightweight ? 0 : 210
                easing.type: root.m3Expressive ? Easing.OutBack : Easing.OutCubic
                easing.overshoot: root.m3Expressive ? 1.28 : 1.0
            }
        }
    }

    ParallelAnimation {
        id: exitAnim

        NumberAnimation {
            target: root
            property: "exitOffset"
            from: 0
            to: root.slideDistance
            duration: root.motionOff ? 0 : root.deleteDuration
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            target: root
            property: "exitOpacity"
            from: 1
            to: 0
            duration: root.motionOff ? 0 : root.deleteDuration
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            target: root
            property: "exitScale"
            from: 1
            to: root.lightweight ? 1 : 0.985
            duration: root.motionOff || root.lightweight ? 0 : root.deleteDuration
            easing.type: Easing.OutCubic
        }
    }

    Text {
        id: ghost

        x: 0
        y: 0
        width: root.width
        height: root.height
        text: root.ghostText
        color: primary.color
        opacity: root.exitOpacity
        visible: root.exitOpacity > 0.001 && text.length > 0
        scale: root.exitScale
        transformOrigin: Item.Center
        horizontalAlignment: primary.horizontalAlignment
        verticalAlignment: primary.verticalAlignment
        elide: primary.elide
        wrapMode: primary.wrapMode
        maximumLineCount: primary.maximumLineCount
        textFormat: primary.textFormat
        font.family: primary.font.family
        font.pixelSize: primary.font.pixelSize
        font.weight: primary.font.weight
        font.letterSpacing: primary.font.letterSpacing
        font.variableAxes: root.m3Expressive && !root.lightweight
            ? primary.font.variableAxes : ({})

        transform: Translate { y: root.exitOffset }
    }

    Text {
        id: primary

        x: 0
        y: 0
        width: root.width
        height: root.height
        opacity: root.entryOpacity
        scale: root.entryScale
        transformOrigin: Item.Center

        font.variableAxes: root.m3Expressive && !root.lightweight
            ? ({ "wght": root.axisWeight }) : ({})

        onFontChanged: {
            if (!root.lightweight && root.m3Expressive
                    && root.axisWeight !== primary.font.weight)
                root.axisWeight = primary.font.weight;
        }

        Behavior on color {
            enabled: root.motionOn && !root.lightweight
            ColorAnimation { duration: 150 }
        }
        Behavior on font.weight {
            enabled: root.motionOn && !root.lightweight
            NumberAnimation {
                duration: root.motionOff ? 0 : root.weightDuration
                easing.type: Easing.OutBack
                easing.overshoot: root.m3Expressive ? 1.24 : 1.0
            }
        }
        Behavior on font.letterSpacing {
            enabled: root.motionOn && !root.lightweight
            NumberAnimation {
                duration: root.motionOff ? 0 : root.weightDuration
                easing.type: Easing.OutBack
                easing.overshoot: root.m3Expressive ? 1.18 : 1.0
            }
        }

        onTextChanged: root.handleTextChange(primary.text)

        transform: Translate { y: root.entryOffset }
    }
}
