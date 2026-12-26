import QtQuick

// Shared typing feedback for native TextInput/TextField controls.
// Keeps the native input fully responsive (selection, IME, clipboard) while
// drawing an animated caret, expanding focus ring, animated placeholder and
// per-character bottom-up fade/slide enter + exit animations. The input
// container itself never scales or pulses.
Item {
    id: root

    property Item input: null
    property Item container: null
    property color accentColor: "#7cc7f5"
    property color placeholderColor: "#8b96ab"
    property string placeholderText: ""
    property real placeholderPixelSize: -1
    property real placeholderLeftOffset: 0
    property real cornerRadius: 12
    property bool m3Expressive: false
    property bool reducedMotion: false
    property bool performanceMode: false
    // Off for flat fields that show focus through their fill.
    property bool showRing: true
    // Host shells can set this false while their surface is hidden so the
    // caret blink and glyph animations stop completely while unmapped.
    property bool active: true

    readonly property bool motionOff: reducedMotion || performanceMode
    readonly property Item effectiveContainer: container || input
    property bool focused: false
    readonly property int fastDuration: motionOff ? 0 : (m3Expressive ? 130 : 85)
    readonly property int baseDuration: motionOff ? 0 : (m3Expressive ? 190 : 120)
    readonly property int ringDuration: motionOff ? 0 : (m3Expressive ? 230 : 140)
    readonly property int caretDuration: motionOff ? 0 : (m3Expressive ? 145 : 88)
    readonly property int caretEasing: m3Expressive ? Easing.OutBack : Easing.OutCubic
    readonly property real caretOvershoot: m3Expressive ? 1.35 : 1.0

    // Character-level typing animation timings/distances.
    readonly property int insertDuration: motionOff ? 0 : (m3Expressive ? 170 : 140)
    readonly property int deleteDuration: motionOff ? 0 : (m3Expressive ? 160 : 130)
    readonly property int fadeInDuration: motionOff ? 0 : (m3Expressive ? 135 : 105)
    readonly property real slideDistance: 8

    // Custom caret geometry (in root coordinates).
    property real caretX: 0
    property real caretY: 0
    property real caretHeight: 16
    property real caretWidth: m3Expressive ? 2.5 : 2
    property bool caretGlideEnabled: false
    property bool caretReady: false
    property real blinkAlpha: 1

    // Placeholder mapping / animation.
    property real placeholderMappedX: 0
    property real placeholderMappedY: 0
    property real placeholderAlpha: 1
    property real placeholderShift: 0

    property int lastLength: 0
    property real focusProgress: 0

    // Character overlay state. Glyphs are only materialized while the field
    // has focus; this keeps inactive fields cheap in performance mode.
    property var glyphItems: []
    property var ghostItems: []
    property string lastText: ""
    property string soundText: ""
    property int pendingAnimations: 0
    property int nextGlyphId: 0
    property bool overlayActive: false
    property bool glyphsValid: false
    property bool composing: false
    property color nativeColor: "#ffffff"
    property color nativeSelectedColor: "#000000"
    readonly property int maxGlyphs: 220

    // Keep the native caret hidden; the animated overlay below replaces it.
    Binding {
        target: root.input
        property: "cursorVisible"
        value: false
        when: root.input !== null
    }

    // Track the input's real colors while the overlay is idle, then hide the
    // native text with a restorable binding while per-character glyphs draw.
    Binding {
        target: root
        property: "nativeColor"
        value: root.input ? root.input.color : "#ffffff"
        when: !root.overlayActive && root.input !== null
    }
    Binding {
        target: root
        property: "nativeSelectedColor"
        value: root.input ? root.input.selectedTextColor : "#000000"
        when: !root.overlayActive && root.input !== null
    }
    Binding {
        target: root.input
        property: "color"
        value: "transparent"
        when: root.input !== null && root.overlayActive
        restoreMode: Binding.RestoreBindingOrValue
    }
    Binding {
        target: root.input
        property: "selectedTextColor"
        value: "transparent"
        when: root.input !== null && root.overlayActive
        restoreMode: Binding.RestoreBindingOrValue
    }

    function syncCaret(snap) {
        if (!root.input)
            return;
        const rect = root.input.cursorRectangle;
        const p = root.input.mapToItem(root, rect.x, rect.y);
        const h = rect.height > 0 ? rect.height
            : (root.input.font ? root.input.font.pixelSize * 1.35 : 16);
        if (snap === true || !root.caretReady) {
            root.caretX = p.x;
            root.caretY = p.y;
            root.caretHeight = h;
            root.caretReady = true;
            return;
        }
        root.caretX = p.x;
        root.caretY = p.y;
        root.caretHeight = h;
    }

    function syncPlaceholder() {
        if (!root.input)
            return;
        const p = root.input.mapToItem(root, 0, 0);
        root.placeholderMappedX = p.x;
        root.placeholderMappedY = p.y;
    }

    function syncGlyphLayer() {
        if (!glyphLayer || !root.input)
            return;
        const p = root.input.mapToItem(root, 0, 0);
        glyphLayer.x = p.x;
        glyphLayer.y = p.y;
        glyphLayer.width = root.input.width;
        glyphLayer.height = root.input.height;
    }

    function shouldBlink() {
        return root.active === true && root.focused === true
            && root.motionOff !== true && root.visible === true;
    }

    function updateBlink() {
        if (!blinkAnim)
            return;
        if (root.shouldBlink()) {
            if (!blinkAnim.running)
                blinkAnim.restart();
        } else {
            if (blinkAnim.running)
                blinkAnim.stop();
            root.blinkAlpha = 1;
        }
    }

    function resetBlink() {
        root.blinkAlpha = 1;
        root.updateBlink();
    }

    function splitCodePoints(str) {
        const out = [];
        let i = 0;
        while (i < str.length) {
            const cp = str.codePointAt(i);
            const len = cp > 0xFFFF ? 2 : 1;
            out.push({ ch: str.substr(i, len), start: i, end: i + len });
            i += len;
        }
        return out;
    }

    function displayFor(ch) {
        if (!root.input)
            return ch;
        if (root.input.echoMode === TextInput.Password) {
            const mask = root.input.passwordCharacter;
            return mask && mask.length > 0 ? mask : "●";
        }
        if (root.input.echoMode === TextInput.NoEcho)
            return "";
        return ch;
    }

    function isSelected(start, end) {
        if (!root.input)
            return false;
        const a = root.input.selectionStart;
        const b = root.input.selectionEnd;
        if (a === b)
            return false;
        const lo = Math.min(a, b);
        const hi = Math.max(a, b);
        return start >= lo && start < hi;
    }

    function clearGlyphs() {
        if (finishTimer)
            finishTimer.stop();
        root.pendingAnimations = 0;
        if (ghostItems) {
            for (let i = 0; i < ghostItems.length; i++) {
                if (ghostItems[i])
                    ghostItems[i].destroy();
            }
        }
        if (glyphItems) {
            for (let j = 0; j < glyphItems.length; j++) {
                if (glyphItems[j])
                    glyphItems[j].destroy();
            }
        }
        root.ghostItems = [];
        root.glyphItems = [];
        root.glyphsValid = false;
        root.overlayActive = false;
    }

    function ensureGlyphsInstant() {
        root.clearGlyphs();
        if (!root.input)
            return;
        root.lastText = root.input.text || "";
        if (root.motionOff || !glyphLayer)
            return;
        if (root.input.echoMode === TextInput.NoEcho)
            return;
        const cps = root.splitCodePoints(root.lastText);
        if (cps.length > root.maxGlyphs)
            return;
        const items = [];
        for (let i = 0; i < cps.length; i++) {
            const cp = cps[i];
            const item = root.createGlyph(cp, {
                startIndex: cp.start,
                endIndex: cp.end,
                rawChar: cp.ch,
                displayChar: root.displayFor(cp.ch),
                selected: root.isSelected(cp.start, cp.end),
                ghost: false,
                animY: 0,
                animOpacity: 1
            });
            if (item)
                items.push(item);
        }
        root.glyphItems = items;
        root.glyphsValid = true;
        root.updateGlyphLayout();
    }

    function createGlyph(cp, props) {
        if (!glyphComponent || !glyphLayer)
            return null;
        const p = {
            glyphId: "g" + (root.nextGlyphId++),
            startIndex: props.startIndex,
            endIndex: props.endIndex,
            rawChar: props.rawChar,
            displayChar: props.displayChar,
            selected: props.selected,
            ghost: props.ghost,
            baseX: 0,
            baseY: 0,
            animY: props.animY,
            animOpacity: props.animOpacity
        };
        return glyphComponent.createObject(glyphLayer, p);
    }

    function updateGlyphLayout() {
        root.syncGlyphLayer();
        if (!root.input || !root.glyphsValid)
            return;
        const cr = root.input.cursorRectangle;
        const y = cr.y;
        const left = root.input.leftPadding;
        for (let i = 0; i < root.glyphItems.length; i++) {
            const g = root.glyphItems[i];
            if (!g)
                continue;
            const r = root.input.positionToRectangle(g.startIndex);
            g.baseX = left + r.x;
            g.baseY = y;
            g.selected = root.isSelected(g.startIndex, g.endIndex);
            if (g.rawChar !== undefined)
                g.displayChar = root.displayFor(g.rawChar);
        }
    }

    function animateTextChange(oldText, newText) {
        const oldCps = root.splitCodePoints(oldText);
        const newCps = root.splitCodePoints(newText);
        if (root.glyphItems.length !== oldCps.length
                || newCps.length > root.maxGlyphs) {
            root.ensureGlyphsInstant();
            return;
        }

        let prefix = 0;
        while (prefix < oldCps.length && prefix < newCps.length
                && oldCps[prefix].ch === newCps[prefix].ch) {
            prefix++;
        }
        let suffix = 0;
        while (suffix < oldCps.length - prefix
                && suffix < newCps.length - prefix
                && oldCps[oldCps.length - 1 - suffix].ch
                    === newCps[newCps.length - 1 - suffix].ch) {
            suffix++;
        }

        const removedCount = oldCps.length - prefix - suffix;
        const insertedCount = newCps.length - prefix - suffix;
        if (removedCount === 0 && insertedCount === 0) {
            root.lastText = newText;
            root.updateGlyphLayout();
            return;
        }

        const oldItems = root.glyphItems;
        const keptPrefix = oldItems.slice(0, prefix);
        const oldSuffixStart = oldCps.length - suffix;
        const keptSuffix = oldItems.slice(oldSuffixStart);
        const removedItems = oldItems.slice(prefix, oldSuffixStart);

        root.overlayActive = true;

        // Removed characters become ghosts at their old positions, fading and
        // sliding downward before they are destroyed.
        for (let r = 0; r < removedItems.length; r++) {
            const g = removedItems[r];
            if (!g)
                continue;
            g.ghost = true;
            g.selected = false;
            root.ghostItems.push(g);
            g.playExit();
        }

        // Newly inserted characters are created with their entrance offset
        // and slide/fade into the exact baseline after layout is updated.
        const newItems = [];
        for (let n = 0; n < insertedCount; n++) {
            const cp = newCps[prefix + n];
            const item = root.createGlyph(cp, {
                startIndex: cp.start,
                endIndex: cp.end,
                rawChar: cp.ch,
                displayChar: root.displayFor(cp.ch),
                selected: root.isSelected(cp.start, cp.end),
                ghost: false,
                animY: root.slideDistance,
                animOpacity: 0
            });
            if (item)
                newItems.push(item);
        }

        const merged = keptPrefix.concat(newItems, keptSuffix);
        root.glyphItems = merged;
        root.lastText = newText;
        root.glyphsValid = true;

        for (let i = 0; i < root.glyphItems.length; i++) {
            const g = root.glyphItems[i];
            const cp = newCps[i];
            if (!g || !cp)
                continue;
            g.startIndex = cp.start;
            g.endIndex = cp.end;
            g.rawChar = cp.ch;
            g.displayChar = root.displayFor(cp.ch);
        }
        root.updateGlyphLayout();

        for (let j = 0; j < newItems.length; j++)
            newItems[j].playEnter();
    }

    function scheduleFinish() {
        if (!finishTimer)
            return;
        if (root.pendingAnimations > 0 || root.ghostItems.length > 0) {
            finishTimer.restart();
            return;
        }
        finishTimer.restart();
    }

    function ghostFinished(glyph) {
        const idx = root.ghostItems.indexOf(glyph);
        if (idx !== -1)
            root.ghostItems.splice(idx, 1);
        if (glyph)
            glyph.destroy();
        root.scheduleFinish();
    }

    function onTextChanged() {
        if (!root.input)
            return;
        const newText = root.input.text || "";
        // Programmatic text swaps fire textChanged but not textEdited; sync the
        // edit baseline once the current edit event finishes.
        Qt.callLater(function () {
            if (root.input && root.soundText !== (root.input.text || ""))
                root.soundText = root.input.text || "";
        });
        const oldText = root.lastText;
        const len = newText.length;

        root.placeholderAlpha = len === 0 ? 1 : 0;
        root.placeholderShift = len === 0 ? 0 : -6;
        root.syncCaret(false);
        root.syncPlaceholder();

        if (newText === oldText)
            return;

        const canAnimate = root.active && !root.motionOff && root.focused
            && !root.composing && root.input.visible;

        if (root.active && !root.motionOff && root.focused && !root.composing) {
            if (canAnimate && root.glyphsValid)
                root.animateTextChange(oldText, newText);
            else
                root.ensureGlyphsInstant();
        } else {
            root.lastText = newText;
            if (!root.focused || root.motionOff || root.composing)
                root.clearGlyphs();
            root.lastText = newText;
        }
    }

    onActiveChanged: {
        if (!root.active) {
            if (blinkAnim)
                blinkAnim.stop();
            root.blinkAlpha = 1;
            root.clearGlyphs();
        } else {
            root.resetBlink();
        }
    }

    function refreshComposing() {
        if (!root.input)
            return;
        const hasPreedit = !!(root.input.inputMethodComposing
            || (root.input.preeditText && root.input.preeditText.length > 0));
        if (hasPreedit === root.composing)
            return;
        root.composing = hasPreedit;
        if (hasPreedit) {
            // Native input renders IME preedit directly; hide the glyph layer.
            root.clearGlyphs();
            root.lastText = root.input.text || "";
        } else if (root.focused && !root.motionOff) {
            root.lastText = root.input.text || "";
            root.ensureGlyphsInstant();
        }
    }

    function refreshFocus() {
        root.focused = root.input ? root.input.activeFocus === true : false;
        root.focusProgress = root.focused ? 1 : 0;
        if (root.focused) {
            root.resetBlink();
            root.syncCaret(true);
            root.lastText = root.input ? (root.input.text || "") : "";
            if (!root.motionOff && !root.composing)
                root.ensureGlyphsInstant();
            else
                root.clearGlyphs();
        } else {
            if (blinkAnim)
                blinkAnim.stop();
            root.blinkAlpha = 1;
            root.clearGlyphs();
            root.lastText = root.input ? (root.input.text || "") : "";
        }
    }

    Connections {
        target: root.input
        ignoreUnknownSignals: true

        function onTextChanged() { root.onTextChanged() }
        function onTextEdited() {
            const newText = root.input ? (root.input.text || "") : "";
            const oldText = root.soundText;
            root.soundText = newText;
            if (!root.active || !root.focused || root.composing)
                return;
            if (newText.length < oldText.length)
                SoundFX.backspace();
            else
                SoundFX.key();
        }
        function onCursorPositionChanged() {
            root.syncCaret(false);
            root.resetBlink();
            root.updateGlyphLayout();
        }
        function onCursorRectangleChanged() {
            root.syncCaret(false);
            root.updateGlyphLayout();
        }
        function onActiveFocusChanged() { root.refreshFocus() }
        function onEnabledChanged() { root.refreshFocus() }
        function onVisibleChanged() { root.refreshFocus() }
        function onXChanged() {
            root.syncCaret(false);
            root.syncPlaceholder();
            root.syncGlyphLayer();
        }
        function onYChanged() {
            root.syncCaret(false);
            root.syncPlaceholder();
            root.syncGlyphLayer();
        }
        function onWidthChanged() {
            root.syncCaret(false);
            root.syncPlaceholder();
            root.updateGlyphLayout();
        }
        function onHeightChanged() {
            root.syncCaret(false);
            root.syncPlaceholder();
            root.syncGlyphLayer();
            root.updateGlyphLayout();
        }
        function onLeftPaddingChanged() {
            root.syncPlaceholder();
            root.updateGlyphLayout();
        }
        function onRightPaddingChanged() { root.syncPlaceholder() }
        function onFontChanged() {
            root.syncCaret(false);
            root.syncPlaceholder();
            root.updateGlyphLayout();
        }
        function onHorizontalAlignmentChanged() {
            root.syncCaret(false);
            root.updateGlyphLayout();
        }
        function onVerticalAlignmentChanged() {
            root.syncCaret(false);
            root.updateGlyphLayout();
        }
        function onEchoModeChanged() { root.updateGlyphLayout() }
        function onPasswordCharacterChanged() { root.updateGlyphLayout() }
        function onSelectionStartChanged() { root.updateGlyphLayout() }
        function onSelectionEndChanged() { root.updateGlyphLayout() }
        function onPreeditTextChanged() { root.refreshComposing() }
        function onInputMethodComposingChanged() { root.refreshComposing() }
    }

    onInputChanged: {
        root.caretReady = false;
        root.caretGlideEnabled = false;
        root.composing = false;
        root.clearGlyphs();
        root.lastLength = root.input && root.input.text
            ? root.input.text.length : 0;
        root.lastText = root.input && root.input.text ? root.input.text : "";
        root.soundText = root.input && root.input.text ? root.input.text : "";
        root.placeholderAlpha = root.lastLength === 0 ? 1 : 0;
        root.placeholderShift = root.lastLength === 0 ? 0 : -6;
        root.refreshFocus();
        root.syncCaret(true);
        root.syncPlaceholder();
        settleTimer.restart();
    }

    onMotionOffChanged: {
        if (root.motionOff) {
            root.clearGlyphs();
        } else if (root.input) {
            root.lastText = root.input.text || "";
            if (root.focused && !root.composing)
                root.ensureGlyphsInstant();
            root.refreshComposing();
        }
        root.updateBlink();
    }

    onWidthChanged: {
        root.syncCaret(false);
        root.syncPlaceholder();
        root.syncGlyphLayer();
    }
    onHeightChanged: {
        root.syncCaret(false);
        root.syncPlaceholder();
        root.syncGlyphLayer();
    }

    Component.onCompleted: {
        root.lastLength = root.input && root.input.text
            ? root.input.text.length : 0;
        root.lastText = root.input && root.input.text ? root.input.text : "";
        root.soundText = root.input && root.input.text ? root.input.text : "";
        root.placeholderAlpha = root.lastLength === 0 ? 1 : 0;
        root.placeholderShift = root.lastLength === 0 ? 0 : -6;
        root.refreshFocus();
        root.syncCaret(true);
        root.syncPlaceholder();
        settleTimer.restart();
    }

    Behavior on focusProgress {
        enabled: !root.motionOff
        NumberAnimation {
            duration: root.ringDuration
            easing.type: root.m3Expressive ? Easing.OutBack : Easing.OutCubic
            easing.overshoot: root.m3Expressive ? 1.12 : 1.0
        }
    }
    Behavior on placeholderAlpha {
        enabled: !root.motionOff
        NumberAnimation {
            duration: root.fastDuration
            easing.type: Easing.OutCubic
        }
    }
    Behavior on placeholderShift {
        enabled: !root.motionOff
        NumberAnimation {
            duration: root.baseDuration
            easing.type: root.m3Expressive ? Easing.OutBack : Easing.OutCubic
            easing.overshoot: root.m3Expressive ? 1.15 : 1.0
        }
    }
    Behavior on caretX {
        enabled: root.caretGlideEnabled && !root.motionOff
        NumberAnimation {
            duration: root.caretDuration
            easing.type: root.caretEasing
            easing.overshoot: root.caretOvershoot
        }
    }

    SequentialAnimation {
        id: blinkAnim
        loops: Animation.Infinite
        running: false
        onRunningChanged: {
            if (!running)
                root.blinkAlpha = 1;
        }
        NumberAnimation {
            target: root
            property: "blinkAlpha"
            to: 0.35
            duration: 620
            easing.type: Easing.InOutSine
        }
        NumberAnimation {
            target: root
            property: "blinkAlpha"
            to: 1
            duration: 680
            easing.type: Easing.InOutSine
        }
    }

    Timer {
        id: settleTimer
        interval: 0
        repeat: false
        running: false
        onTriggered: {
            if (!root.input)
                return;
            root.syncCaret(true);
            root.syncPlaceholder();
            root.syncGlyphLayer();
            root.updateGlyphLayout();
            root.caretGlideEnabled = true;
        }
    }

    Timer {
        id: finishTimer
        interval: 30
        repeat: false
        running: false
        onTriggered: {
            if (root.pendingAnimations === 0 && root.ghostItems.length === 0)
                root.overlayActive = false;
            else
                restart();
        }
    }

    // Expanding focus halo around the input/container.
    Rectangle {
        id: focusRing

        anchors.centerIn: parent
        width: parent.width + root.focusProgress * (root.m3Expressive ? 7 : 4)
        height: parent.height + root.focusProgress * (root.m3Expressive ? 7 : 4)
        radius: root.cornerRadius + root.focusProgress * (root.m3Expressive ? 4 : 2)
        color: "transparent"
        border.width: 1 + root.focusProgress * (root.m3Expressive ? 0.8 : 0.4)
        border.color: root.accentColor
        opacity: root.focusProgress * (root.m3Expressive ? 0.55 : 0.38)
        visible: root.showRing && opacity > 0.01
        z: 0
    }

    // Clipped layer for per-character glyphs and deletion ghosts. Coordinates
    // are relative to the input item, using leftPadding + positionToRectangle
    // so text and caret share the exact same origin.
    Item {
        id: glyphLayer

        clip: true
        visible: root.overlayActive
        z: 1

        Component {
            id: glyphComponent

            Text {
                id: glyph

                property string glyphId: ""
                property int startIndex: 0
                property int endIndex: 0
                property string rawChar: ""
                property string displayChar: ""
                property bool ghost: false
                property bool selected: false
                property real baseX: 0
                property real baseY: 0
                property real animY: 0
                property real animOpacity: 1
                property bool animCounted: false

                x: glyph.baseX
                y: glyph.baseY + glyph.animY
                opacity: glyph.animOpacity
                visible: root.overlayActive
                text: glyph.displayChar
                color: glyph.selected
                    ? root.nativeSelectedColor : root.nativeColor
                font.family: root.input && root.input.font
                    ? root.input.font.family : ""
                font.pixelSize: root.input && root.input.font
                    ? root.input.font.pixelSize : 12
                font.weight: root.input && root.input.font
                    ? root.input.font.weight : Font.Normal
                font.italic: root.input && root.input.font
                    ? root.input.font.italic : false
                font.letterSpacing: root.input && root.input.font
                    ? root.input.font.letterSpacing : 0

                function beginCount() {
                    if (!animCounted) {
                        animCounted = true;
                        root.pendingAnimations += 1;
                    }
                }

                function endCount() {
                    if (animCounted) {
                        animCounted = false;
                        root.pendingAnimations =
                            Math.max(0, root.pendingAnimations - 1);
                        root.scheduleFinish();
                    }
                }

                function playEnter() {
                    enterAnim.stop();
                    exitAnim.stop();
                    endCount();
                    animY = root.slideDistance;
                    animOpacity = 0;
                    beginCount();
                    if (finishTimer)
                        finishTimer.stop();
                    enterAnim.start();
                }

                function playExit() {
                    enterAnim.stop();
                    exitAnim.stop();
                    endCount();
                    beginCount();
                    if (finishTimer)
                        finishTimer.stop();
                    exitAnim.start();
                }

                ParallelAnimation {
                    id: enterAnim

                    NumberAnimation {
                        target: glyph
                        property: "animY"
                        from: root.slideDistance
                        to: 0
                        duration: root.insertDuration
                        easing.type: root.m3Expressive
                            ? Easing.OutBack : Easing.OutCubic
                        easing.overshoot: root.m3Expressive ? 1.16 : 1.0
                    }
                    NumberAnimation {
                        target: glyph
                        property: "animOpacity"
                        from: 0
                        to: 1
                        duration: root.fadeInDuration
                        easing.type: Easing.OutCubic
                    }
                    onFinished: {
                        glyph.endCount();
                    }
                }

                ParallelAnimation {
                    id: exitAnim

                    NumberAnimation {
                        target: glyph
                        property: "animY"
                        to: root.slideDistance
                        duration: root.deleteDuration
                        easing.type: Easing.OutCubic
                    }
                    NumberAnimation {
                        target: glyph
                        property: "animOpacity"
                        to: 0
                        duration: root.deleteDuration
                        easing.type: Easing.OutCubic
                    }
                    onFinished: {
                        glyph.endCount();
                        root.ghostFinished(glyph);
                    }
                }
            }
        }
    }

    // Custom animated placeholder with slide/fade transitions.
    Text {
        id: placeholder

        x: root.placeholderMappedX
            + (root.input && root.input.leftPadding !== undefined
                ? root.input.leftPadding : 0)
            + root.placeholderLeftOffset
            + root.placeholderShift
        y: root.placeholderMappedY
            + (root.input
                ? (root.input.cursorRectangle.height > 0
                    ? root.input.cursorRectangle.y
                        + (root.input.cursorRectangle.height
                            - implicitHeight) / 2
                    : Math.max(0, (root.input.height
                        - implicitHeight) / 2))
                : 0)
        visible: root.placeholderText.length > 0
            && root.placeholderAlpha > 0.01
        opacity: root.placeholderAlpha
        text: root.placeholderText
        font.family: root.input && root.input.font ? root.input.font.family : ""
        font.pixelSize: root.placeholderPixelSize > 0
            ? root.placeholderPixelSize
            : (root.input && root.input.font ? root.input.font.pixelSize : 11)
        font.weight: root.input && root.input.font ? root.input.font.weight : Font.Normal
        color: root.placeholderColor
        elide: Text.ElideRight
        width: root.input
            ? Math.max(0, root.input.width - x + root.placeholderMappedX
                - (root.input.rightPadding !== undefined
                    ? root.input.rightPadding : 0))
            : implicitWidth
        z: 2
    }

    // Custom springy caret replacing the native blinking cursor.
    Rectangle {
        id: caret

        x: root.caretX
        y: root.caretY
        width: root.caretWidth
        height: root.caretHeight
        radius: width / 2
        color: root.accentColor
        opacity: root.focused
            ? root.blinkAlpha : 0
        visible: opacity > 0.01
        z: 3

        Behavior on opacity {
            enabled: !root.motionOff
            NumberAnimation {
                duration: root.fastDuration
                easing.type: Easing.OutCubic
            }
        }
    }
}
