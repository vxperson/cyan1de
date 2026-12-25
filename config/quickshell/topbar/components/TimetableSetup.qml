import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import "shared"

// Recurring weekly timetable setup shown in the calendar's right-hand slot in
// place of NotificationHistory (and mutually exclusive with CalendarEventEditor).
Rectangle {
    id: root

    property var store: null
    property int selectedWeekday: 0
    property string editingId: ""
    property string formTitle: ""
    property string formStart: "09:00"
    property string formEnd: "10:00"
    property string formNote1: ""
    property string formNote2: ""
    property string formNote3: ""
    property string formColor: "accent"
    property bool formNotify: false
    property int formNotifyBefore: 0
    property string formError: ""
    property bool titleFocused: false
    property bool startFocused: false
    property bool endFocused: false
    property bool note1Focused: false
    property bool note2Focused: false
    property bool note3Focused: false
    property bool loadingForm: false
    property string duplicatingId: ""
    property string duplicateNotice: ""

    readonly property var dayNames: ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"]
    readonly property var dayLabels: [
        "Monday", "Tuesday", "Wednesday", "Thursday",
        "Friday", "Saturday", "Sunday"
    ]
    readonly property bool textFocused: root.titleFocused || root.startFocused
        || root.endFocused || root.note1Focused
        || root.note2Focused || root.note3Focused
    readonly property bool editing: root.editingId.length > 0
    readonly property int storeRevision: root.store ? root.store.revision : 0
    readonly property int themeRevision: (Theme.m3Expressive ? 1 : 0)
        + (Theme.lightMode ? 2 : 0)
    readonly property var dayEntries: {
        const revision = root.storeRevision;
        if (!root.store)
            return [];
        return root.store.timetableForWeekday(root.selectedWeekday);
    }
    readonly property string selectedLabel: root.selectedWeekday >= 0
        && root.selectedWeekday < root.dayLabels.length
        ? root.dayLabels[root.selectedWeekday] : "Monday"
    readonly property string timeConflictMessage: {
        const revision = root.storeRevision;
        if (!root.store)
            return "";
        const start = root.store.normalizeTime(root.formStart);
        const end = root.store.normalizeTime(root.formEnd);
        if (!start || !end)
            return "";
        if (root.store.timeToMinutes(end) <= root.store.timeToMinutes(start))
            return "End time must be after start time";
        const conflict = root.store.timetableConflict(root.selectedWeekday,
            start, end, root.editingId);
        if (conflict)
            return root.store.timetableConflictMessage(conflict);
        return "";
    }

    signal closeRequested()

    implicitWidth: 280
    implicitHeight: 278
    radius: Theme.m3Expressive ? Theme.rowRadius : Theme.panelRadius
    color: Theme.m3Expressive ? Theme.surfaceContainerHigh : Theme.surfaceAlt
    border.width: 1
    border.color: Theme.m3Expressive ? Theme.outlineVariant : Theme.border

    function setField(field, value) {
        if (!field)
            return;
        root.loadingForm = true;
        field.text = value;
        root.loadingForm = false;
    }

    function clearFocus() {
        root.titleFocused = false;
        root.startFocused = false;
        root.endFocused = false;
        root.note1Focused = false;
        root.note2Focused = false;
        root.note3Focused = false;
        if (titleField)
            titleField.focus = false;
        if (startField)
            startField.focus = false;
        if (endField)
            endField.focus = false;
        if (note1Field)
            note1Field.focus = false;
        if (note2Field)
            note2Field.focus = false;
        if (note3Field)
            note3Field.focus = false;
    }

    function toggleDuplicate(entry) {
        if (!entry)
            return;
        root.duplicateNotice = "";
        root.duplicatingId = root.duplicatingId === entry.id ? "" : entry.id;
        if (root.duplicatingId.length > 0) {
            Qt.callLater(function () {
                if (scroller)
                    scroller.contentY = Math.max(0,
                        scroller.contentHeight - scroller.height);
            });
        }
    }

    function ensureVisible(item) {
        if (!item || !scroller)
            return;
        const p = item.mapToItem(scroller, 0, 0);
        const maxY = Math.max(0, scroller.contentHeight - scroller.height);
        if (p.y < 0)
            scroller.contentY = Math.max(0, scroller.contentY + p.y - 8);
        else if (p.y + item.height > scroller.height)
            scroller.contentY = Math.min(maxY,
                scroller.contentY + p.y + item.height - scroller.height + 8);
    }

    function resetForm() {
        root.editingId = "";
        root.duplicateNotice = "";
        root.formTitle = "";
        root.formStart = "09:00";
        root.formEnd = "10:00";
        root.formNote1 = "";
        root.formNote2 = "";
        root.formNote3 = "";
        root.formColor = "accent";
        root.formNotify = false;
        root.formNotifyBefore = 0;
        root.formError = "";
        root.loadingForm = true;
        titleField.text = "";
        startField.text = "09:00";
        endField.text = "10:00";
        note1Field.text = "";
        note2Field.text = "";
        note3Field.text = "";
        root.loadingForm = false;
    }

    function openSetup() {
        root.duplicatingId = "";
        root.selectedWeekday = root.store
            ? root.store.weekdayIndexForDate(new Date()) : 0;
        root.resetForm();
        root.clearFocus();
        scroller.contentY = 0;
    }

    function selectWeekday(index) {
        const n = Number(index);
        if (!isFinite(n))
            return;
        root.selectedWeekday = ((Math.round(n) % 7) + 7) % 7;
        root.duplicatingId = "";
        root.duplicateNotice = "";
        root.resetForm();
        root.clearFocus();
        scroller.contentY = 0;
    }

    function beginEdit(entry) {
        if (!entry)
            return;
        root.selectedWeekday = entry.weekday;
        root.duplicatingId = "";
        root.duplicateNotice = "";
        root.editingId = entry.id;
        root.formTitle = entry.title;
        root.formStart = entry.start;
        root.formEnd = entry.end;
        root.formNote1 = entry.note1 || "";
        root.formNote2 = entry.note2 || "";
        root.formNote3 = entry.note3 || "";
        root.formColor = entry.color;
        root.formNotify = entry.notify === true;
        root.formNotifyBefore = entry.notifyBefore || 0;
        root.formError = "";
        root.setField(titleField, entry.title);
        root.setField(startField, entry.start);
        root.setField(endField, entry.end);
        root.setField(note1Field, entry.note1 || "");
        root.setField(note2Field, entry.note2 || "");
        root.setField(note3Field, entry.note3 || "");
        Qt.callLater(function () {
            scroller.contentY = 0;
        });
    }

    function openEditForWeekday(weekday, entryId) {
        const entry = root.store ? root.store.timetableEntryById(entryId) : null;
        if (entry) {
            root.beginEdit(entry);
        } else {
            root.selectWeekday(weekday);
        }
        root.clearFocus();
    }

    function cancelEdit() {
        root.resetForm();
        root.clearFocus();
    }

    function submitForm() {
        if (!root.store)
            return;
        const title = root.formTitle.trim();
        if (title.length === 0) {
            root.formError = "Add a title or subject";
            return;
        }
        const start = root.store.normalizeTime(root.formStart);
        if (!start) {
            root.formError = "Start time must be HH:MM";
            return;
        }
        const end = root.store.normalizeTime(root.formEnd);
        if (!end) {
            root.formError = "End time must be HH:MM";
            return;
        }
        if (root.store.timeToMinutes(end) <= root.store.timeToMinutes(start)) {
            root.formError = "End time must be after start time";
            return;
        }
        if (root.timeConflictMessage.length > 0) {
            root.formError = "";
            return;
        }
        const saved = root.store.saveTimetableEntry({
            id: root.editingId,
            weekday: root.selectedWeekday,
            title: title,
            start: start,
            end: end,
            note1: root.store.clampNote(root.formNote1, 8),
            note2: root.store.clampNote(root.formNote2, 4),
            note3: root.store.clampNote(root.formNote3, 4),
            color: root.formColor,
            notify: root.formNotify,
            notifyBefore: root.formNotifyBefore
        });
        if (!saved) {
            root.formError = "Could not save this timetable slot";
            return;
        }
        root.resetForm();
        root.clearFocus();
        Qt.callLater(function () {
            scroller.contentY = Math.max(0,
                scroller.contentHeight - scroller.height);
        });
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 6

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            M3AnimatedText {
                Layout.fillWidth: true
                text: "Timetable setup"
                font.family: Theme.mono
                font.pixelSize: Theme.menuHeadingSize
                font.weight: Theme.menuHeadingWeight
                font.letterSpacing: Theme.menuHeadingSpacing
                color: Theme.text
                elide: Text.ElideRight
                m3Expressive: Theme.m3Expressive
                reducedMotion: Theme.reducedMotion
                performanceMode: Theme.performanceMode
            }

            Rectangle {
                id: doneButton
                implicitWidth: doneText.implicitWidth + 14
                implicitHeight: 22
                radius: Theme.controlRadiusFor(width, height)
                activeFocusOnTab: true
                property bool keyboardFocused: false
                color: doneMouse.containsMouse || doneButton.activeFocus
                    || doneButton.keyboardFocused
                    ? (Theme.m3Expressive ? Theme.primaryContainer : Theme.hover)
                    : Theme.surface
                border.width: doneButton.activeFocus || doneButton.keyboardFocused ? 2 : 1
                border.color: doneButton.activeFocus || doneButton.keyboardFocused
                    ? Theme.accent
                    : (doneMouse.containsMouse ? Theme.accent : Theme.border)

                function keyboardActivate() {
                    SoundFX.enter();
                    root.closeRequested();
                }

                M3AnimatedText {
                    id: doneText
                    anchors.centerIn: parent
                    text: "Done"
                    font.family: Theme.mono
                    font.pixelSize: Theme.menuCompactButtonSize
                    font.weight: Theme.menuCompactButtonWeight
                    font.letterSpacing: Theme.menuCompactButtonSpacing
                    color: Theme.text
                    m3Expressive: Theme.m3Expressive
                    reducedMotion: Theme.reducedMotion
                    performanceMode: Theme.performanceMode
                }

                MouseArea {
                    id: doneMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        SoundFX.button();
                        root.closeRequested();
                    }
                }
            }

            Item {
                id: closeButton
                implicitWidth: 22
                implicitHeight: 22
                activeFocusOnTab: true
                property bool keyboardFocused: false

                Rectangle {
                    anchors.fill: parent
                    radius: width / 2
                    color: closeMouse.containsMouse || closeButton.activeFocus
                        || closeButton.keyboardFocused ? Theme.hover : "transparent"
                }

                PixelGlyph {
                    anchors.centerIn: parent
                    glyph: "󰅖"
                    fontFamily: Theme.iconFont
                    pixelSize: 11

                    pixelIconSize: 15

                    pixelArt: !Theme.m3Expressive
                    color: Theme.subtext
                }

                MouseArea {
                    id: closeMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        SoundFX.button();
                        root.closeRequested();
                    }
                }

                function keyboardActivate() {
                    SoundFX.enter();
                    root.closeRequested();
                }

                FocusRing {
                    focused: closeButton.activeFocus || closeButton.keyboardFocused
                    baseRadius: 8
                    ringColor: Theme.accent
                    m3Expressive: Theme.m3Expressive
                    ringInset: 0
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 3

            Repeater {
                model: root.dayNames

                Rectangle {
                    id: dayTab
                    required property string modelData
                    required property int index
                    readonly property int count: {
                        const revision = root.storeRevision;
                        return root.store
                            ? root.store.timetableForWeekday(index).length : 0;
                    }
                    readonly property bool selected: root.selectedWeekday === index
                    activeFocusOnTab: true
                    property bool keyboardFocused: false

                    function keyboardActivate() {
                        SoundFX.tab();
                        root.selectWeekday(dayTab.index);
                    }

                    Layout.fillWidth: true
                    Layout.preferredHeight: 24
                    radius: Theme.m3Expressive
                        ? (selected ? height / 2 : 9)
                        : Theme.controlRadiusFor(width, height)
                    color: selected
                        ? (Theme.m3Expressive ? Theme.primary : Theme.accent)
                        : (dayMouse.containsMouse
                            ? Theme.hover
                            : (Theme.m3Expressive
                                ? Theme.surfaceContainerHighest : Theme.surface))
                    border.width: dayTab.activeFocus || dayTab.keyboardFocused ? 2 : 1
                    border.color: dayTab.activeFocus || dayTab.keyboardFocused
                        ? Theme.accent
                        : (selected
                            ? (Theme.m3Expressive ? Theme.primary : Theme.accent)
                            : (Theme.m3Expressive ? Theme.outlineVariant : Theme.border))
                    scale: dayMouse.containsPress
                        ? Theme.m3ePressScale
                        : (selected ? (Theme.m3Expressive ? 1.08 : 1.0)
                            : (dayMouse.containsMouse && Theme.m3Expressive
                                ? 1.03 : 1.0))

                    Behavior on radius {
                        enabled: Theme.m3Expressive && !Theme.motionOff
                        NumberAnimation {
                            duration: Theme.m3eMorphDuration
                            easing.type: Theme.springEasing
                            easing.overshoot: Theme.m3eMorphOvershoot
                        }
                    }
                    Behavior on color {
                        ColorAnimation {
                            duration: Theme.m3Expressive
                                ? Theme.motionBase : Theme.motionFast
                        }
                    }
                    Behavior on border.color {
                        ColorAnimation {
                            duration: Theme.m3Expressive
                                ? Theme.motionBase : Theme.motionFast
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

                    M3AnimatedText {
                        anchors.centerIn: parent
                        text: dayTab.modelData
                        font.family: Theme.mono
                        font.pixelSize: Theme.menuTabSize
                        font.weight: dayTab.selected
                            ? (Theme.m3Expressive ? Font.Bold : Font.DemiBold)
                            : (Theme.m3Expressive ? Font.Medium : Font.Normal)
                        font.letterSpacing: Theme.menuTabSpacing
                        color: dayTab.selected
                            ? (Theme.m3Expressive ? Theme.onPrimary : Theme.bg)
                            : Theme.subtext
                        m3Expressive: Theme.m3Expressive
                        reducedMotion: Theme.reducedMotion
                        performanceMode: Theme.performanceMode
                    }

                    Rectangle {
                        visible: dayTab.count > 0
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.rightMargin: 3
                        anchors.topMargin: 3
                        width: 4
                        height: 4
                        radius: 2
                        color: dayTab.selected
                            ? (Theme.m3Expressive ? Theme.onPrimary : Theme.bg)
                            : Theme.accent
                    }

                    MouseArea {
                        id: dayMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            SoundFX.tab();
                            root.selectWeekday(dayTab.index);
                        }
                    }
                }
            }
        }

        Flickable {
            id: scroller

            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: width
            contentHeight: scrollColumn.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            flickableDirection: Flickable.VerticalFlick
            interactive: contentHeight > height
            pressDelay: 0

            ColumnLayout {
                id: scrollColumn

                width: scroller.width
                spacing: 7

                TextField {
                    id: titleField

                    Layout.fillWidth: true
                    Layout.preferredHeight: 28
                    text: ""
                    placeholderText: "Title / subject (class, shift, workout…)"
                    color: Theme.text
                    placeholderTextColor: Theme.dim
                    font.family: Theme.mono
                    font.pixelSize: Theme.menuFieldSize
                    font.weight: Theme.menuFieldWeight
                    font.letterSpacing: Theme.menuFieldSpacing
                    selectionColor: Theme.accent
                    selectedTextColor: Theme.bg
                    leftPadding: 9
                    rightPadding: 9
                    activeFocusOnTab: true

                    background: Rectangle {
                        radius: Theme.controlRadiusFor(width, height)
                        color: Theme.surface
                        border.width: 1
                        border.color: titleField.activeFocus
                            ? Theme.accent : Theme.border
                        Behavior on border.color {
                            ColorAnimation {
                                duration: Theme.m3Expressive
                                    ? Theme.motionBase : Theme.motionFast
                            }
                        }
                    }

                    onTextChanged: {
                        if (!root.loadingForm && text !== root.formTitle)
                            root.formTitle = text;
                    }
                    onTextEdited: SoundFX.key()
                    onActiveFocusChanged: root.titleFocused = activeFocus
                    Keys.onEscapePressed: {
                        event.accepted = true;
                        SoundFX.button();
                        root.clearFocus();
                    }
                    Keys.onReturnPressed: {
                        event.accepted = true;
                        SoundFX.enter();
                        root.submitForm();
                    }
                    Keys.onEnterPressed: {
                        event.accepted = true;
                        SoundFX.enter();
                        root.submitForm();
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 5

                    TextField {
                        id: startField

                        Layout.fillWidth: true
                        Layout.preferredHeight: 28
                        text: "09:00"
                        placeholderText: "HH:MM"
                        color: Theme.text
                        placeholderTextColor: Theme.dim
                        font.family: Theme.mono
                        font.pixelSize: Theme.menuTimeSize
                        font.weight: Theme.menuTimeWeight
                        font.letterSpacing: Theme.menuTimeSpacing
                        horizontalAlignment: TextInput.AlignHCenter
                        selectionColor: Theme.accent
                        selectedTextColor: Theme.bg
                        leftPadding: 5
                        rightPadding: 5
                        activeFocusOnTab: true

                        background: Rectangle {
                            radius: Theme.controlRadiusFor(width, height)
                            color: Theme.surface
                            border.width: 1
                            border.color: startField.activeFocus
                                ? Theme.accent : Theme.border
                            Behavior on border.color {
                                ColorAnimation {
                                    duration: Theme.m3Expressive
                                        ? Theme.motionBase : Theme.motionFast
                                }
                            }
                        }

                        onTextChanged: {
                            if (!root.loadingForm && text !== root.formStart)
                                root.formStart = text;
                        }
                        onTextEdited: SoundFX.key()
                        onActiveFocusChanged: root.startFocused = activeFocus
                        Keys.onEscapePressed: {
                            event.accepted = true;
                            SoundFX.button();
                            root.clearFocus();
                        }
                        Keys.onReturnPressed: {
                            event.accepted = true;
                            SoundFX.enter();
                            root.submitForm();
                        }
                        Keys.onEnterPressed: {
                            event.accepted = true;
                            SoundFX.enter();
                            root.submitForm();
                        }
                    }

                    M3AnimatedText {
                        text: "–"
                        font.family: Theme.mono
                        font.pixelSize: Theme.menuTimeSize
                        font.weight: Theme.menuTimeWeight
                        font.letterSpacing: Theme.menuTimeSpacing
                        color: Theme.dim
                        m3Expressive: Theme.m3Expressive
                        reducedMotion: Theme.reducedMotion
                        performanceMode: Theme.performanceMode
                    }

                    TextField {
                        id: endField

                        Layout.fillWidth: true
                        Layout.preferredHeight: 28
                        text: "10:00"
                        placeholderText: "HH:MM"
                        color: Theme.text
                        placeholderTextColor: Theme.dim
                        font.family: Theme.mono
                        font.pixelSize: Theme.menuTimeSize
                        font.weight: Theme.menuTimeWeight
                        font.letterSpacing: Theme.menuTimeSpacing
                        horizontalAlignment: TextInput.AlignHCenter
                        selectionColor: Theme.accent
                        selectedTextColor: Theme.bg
                        leftPadding: 5
                        rightPadding: 5
                        activeFocusOnTab: true

                        background: Rectangle {
                            radius: Theme.controlRadiusFor(width, height)
                            color: Theme.surface
                            border.width: 1
                            border.color: endField.activeFocus
                                ? Theme.accent : Theme.border
                            Behavior on border.color {
                                ColorAnimation {
                                    duration: Theme.m3Expressive
                                        ? Theme.motionBase : Theme.motionFast
                                }
                            }
                        }

                        onTextChanged: {
                            if (!root.loadingForm && text !== root.formEnd)
                                root.formEnd = text;
                        }
                        onTextEdited: SoundFX.key()
                        onActiveFocusChanged: root.endFocused = activeFocus
                        Keys.onEscapePressed: {
                            event.accepted = true;
                            SoundFX.button();
                            root.clearFocus();
                        }
                        Keys.onReturnPressed: {
                            event.accepted = true;
                            SoundFX.enter();
                            root.submitForm();
                        }
                        Keys.onEnterPressed: {
                            event.accepted = true;
                            SoundFX.enter();
                            root.submitForm();
                        }
                    }
                }

                M3AnimatedText {
                    Layout.fillWidth: true
                    visible: root.timeConflictMessage.length > 0
                    text: root.timeConflictMessage
                    font.family: Theme.mono
                    font.pixelSize: Theme.menuHintSize
                    font.weight: Theme.menuHintWeight
                    font.letterSpacing: Theme.menuHintSpacing
                    color: Theme.red
                    wrapMode: Text.WordWrap
                    m3Expressive: Theme.m3Expressive
                    reducedMotion: Theme.reducedMotion
                    performanceMode: Theme.performanceMode
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.topMargin: 2
                    spacing: 4

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 2

                            M3AnimatedText {
                                text: "Note 1"
                                font.family: Theme.mono
                                font.pixelSize: Theme.menuSectionSize
                                font.weight: Theme.menuSectionWeight
                                font.letterSpacing: Theme.menuSectionSpacing
                                color: Theme.dim
                                m3Expressive: Theme.m3Expressive
                                reducedMotion: Theme.reducedMotion
                                performanceMode: Theme.performanceMode
                            }

                            Item { Layout.fillWidth: true }

                            M3AnimatedText {
                                text: root.formNote1.length + "/8"
                                font.family: Theme.mono
                                font.pixelSize: Theme.menuCounterSize
                                font.weight: Theme.menuCounterWeight
                                font.letterSpacing: Theme.menuCounterSpacing
                                color: root.formNote1.length >= 8
                                    ? Theme.accent : Theme.dim
                                m3Expressive: Theme.m3Expressive
                                reducedMotion: Theme.reducedMotion
                                performanceMode: Theme.performanceMode
                            }
                        }

                        TextField {
                            id: note1Field

                            Layout.fillWidth: true
                            Layout.preferredHeight: 26
                            text: ""
                            maximumLength: 8
                            placeholderText: "8 chars"
                            color: Theme.text
                            placeholderTextColor: Theme.dim
                            font.family: Theme.mono
                            font.pixelSize: Theme.menuFieldSize
                            font.weight: Theme.menuFieldWeight
                            font.letterSpacing: Theme.menuFieldSpacing
                            selectionColor: Theme.accent
                            selectedTextColor: Theme.bg
                            leftPadding: 6
                            rightPadding: 6
                            activeFocusOnTab: true

                            background: Rectangle {
                                radius: Theme.controlRadiusFor(width, height)
                                color: Theme.surface
                                border.width: 1
                                border.color: note1Field.activeFocus
                                    ? Theme.accent : Theme.border
                                Behavior on border.color {
                                    ColorAnimation {
                                        duration: Theme.m3Expressive
                                            ? Theme.motionBase : Theme.motionFast
                                    }
                                }
                            }

                            onTextChanged: {
                                if (!root.loadingForm
                                    && text !== root.formNote1)
                                    root.formNote1 = text;
                            }
                            onTextEdited: SoundFX.key()
                            onActiveFocusChanged:
                                root.note1Focused = activeFocus
                            Keys.onEscapePressed: {
                                event.accepted = true;
                                SoundFX.button();
                                root.clearFocus();
                            }
                            Keys.onReturnPressed: {
                                event.accepted = true;
                                SoundFX.enter();
                                root.submitForm();
                            }
                            Keys.onEnterPressed: {
                                event.accepted = true;
                                SoundFX.enter();
                                root.submitForm();
                            }
                        }
                    }

                    ColumnLayout {
                        Layout.preferredWidth: 68
                        spacing: 1

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 2

                            M3AnimatedText {
                                text: "Note 2"
                                font.family: Theme.mono
                                font.pixelSize: Theme.menuSectionSize
                                font.weight: Theme.menuSectionWeight
                                font.letterSpacing: Theme.menuSectionSpacing
                                color: Theme.dim
                                m3Expressive: Theme.m3Expressive
                                reducedMotion: Theme.reducedMotion
                                performanceMode: Theme.performanceMode
                            }

                            Item { Layout.fillWidth: true }

                            M3AnimatedText {
                                text: root.formNote2.length + "/4"
                                font.family: Theme.mono
                                font.pixelSize: Theme.menuCounterSize
                                font.weight: Theme.menuCounterWeight
                                font.letterSpacing: Theme.menuCounterSpacing
                                color: root.formNote2.length >= 4
                                    ? Theme.accent : Theme.dim
                                m3Expressive: Theme.m3Expressive
                                reducedMotion: Theme.reducedMotion
                                performanceMode: Theme.performanceMode
                            }
                        }

                        TextField {
                            id: note2Field

                            Layout.fillWidth: true
                            Layout.preferredHeight: 26
                            text: ""
                            maximumLength: 4
                            placeholderText: "4"
                            color: Theme.text
                            placeholderTextColor: Theme.dim
                            font.family: Theme.mono
                            font.pixelSize: Theme.menuFieldSize
                            font.weight: Theme.menuFieldWeight
                            font.letterSpacing: Theme.menuFieldSpacing
                            horizontalAlignment: TextInput.AlignHCenter
                            selectionColor: Theme.accent
                            selectedTextColor: Theme.bg
                            leftPadding: 4
                            rightPadding: 4
                            activeFocusOnTab: true

                            background: Rectangle {
                                radius: Theme.controlRadiusFor(width, height)
                                color: Theme.surface
                                border.width: 1
                                border.color: note2Field.activeFocus
                                    ? Theme.accent : Theme.border
                                Behavior on border.color {
                                    ColorAnimation {
                                        duration: Theme.m3Expressive
                                            ? Theme.motionBase : Theme.motionFast
                                    }
                                }
                            }

                            onTextChanged: {
                                if (!root.loadingForm
                                    && text !== root.formNote2)
                                    root.formNote2 = text;
                            }
                            onTextEdited: SoundFX.key()
                            onActiveFocusChanged:
                                root.note2Focused = activeFocus
                            Keys.onEscapePressed: {
                                event.accepted = true;
                                SoundFX.button();
                                root.clearFocus();
                            }
                            Keys.onReturnPressed: {
                                event.accepted = true;
                                SoundFX.enter();
                                root.submitForm();
                            }
                            Keys.onEnterPressed: {
                                event.accepted = true;
                                SoundFX.enter();
                                root.submitForm();
                            }
                        }
                    }

                    ColumnLayout {
                        Layout.preferredWidth: 68
                        spacing: 1

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 2

                            M3AnimatedText {
                                text: "Note 3"
                                font.family: Theme.mono
                                font.pixelSize: Theme.menuSectionSize
                                font.weight: Theme.menuSectionWeight
                                font.letterSpacing: Theme.menuSectionSpacing
                                color: Theme.dim
                                m3Expressive: Theme.m3Expressive
                                reducedMotion: Theme.reducedMotion
                                performanceMode: Theme.performanceMode
                            }

                            Item { Layout.fillWidth: true }

                            M3AnimatedText {
                                text: root.formNote3.length + "/4"
                                font.family: Theme.mono
                                font.pixelSize: Theme.menuCounterSize
                                font.weight: Theme.menuCounterWeight
                                font.letterSpacing: Theme.menuCounterSpacing
                                color: root.formNote3.length >= 4
                                    ? Theme.accent : Theme.dim
                                m3Expressive: Theme.m3Expressive
                                reducedMotion: Theme.reducedMotion
                                performanceMode: Theme.performanceMode
                            }
                        }

                        TextField {
                            id: note3Field

                            Layout.fillWidth: true
                            Layout.preferredHeight: 26
                            text: ""
                            maximumLength: 4
                            placeholderText: "4"
                            color: Theme.text
                            placeholderTextColor: Theme.dim
                            font.family: Theme.mono
                            font.pixelSize: Theme.menuFieldSize
                            font.weight: Theme.menuFieldWeight
                            font.letterSpacing: Theme.menuFieldSpacing
                            horizontalAlignment: TextInput.AlignHCenter
                            selectionColor: Theme.accent
                            selectedTextColor: Theme.bg
                            leftPadding: 4
                            rightPadding: 4
                            activeFocusOnTab: true

                            background: Rectangle {
                                radius: Theme.controlRadiusFor(width, height)
                                color: Theme.surface
                                border.width: 1
                                border.color: note3Field.activeFocus
                                    ? Theme.accent : Theme.border
                                Behavior on border.color {
                                    ColorAnimation {
                                        duration: Theme.m3Expressive
                                            ? Theme.motionBase : Theme.motionFast
                                    }
                                }
                            }

                            onTextChanged: {
                                if (!root.loadingForm
                                    && text !== root.formNote3)
                                    root.formNote3 = text;
                            }
                            onTextEdited: SoundFX.key()
                            onActiveFocusChanged:
                                root.note3Focused = activeFocus
                            Keys.onEscapePressed: {
                                event.accepted = true;
                                SoundFX.button();
                                root.clearFocus();
                            }
                            Keys.onReturnPressed: {
                                event.accepted = true;
                                SoundFX.enter();
                                root.submitForm();
                            }
                            Keys.onEnterPressed: {
                                event.accepted = true;
                                SoundFX.enter();
                                root.submitForm();
                            }
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 5

                    M3AnimatedText {
                        text: "Color"
                        font.family: Theme.mono
                        font.pixelSize: Theme.menuSectionSize
                        font.weight: Theme.menuSectionWeight
                        font.letterSpacing: Theme.menuSectionSpacing
                        color: Theme.dim
                        m3Expressive: Theme.m3Expressive
                        reducedMotion: Theme.reducedMotion
                        performanceMode: Theme.performanceMode
                    }

                    Repeater {
                        model: root.store ? root.store.colorKeys : []

                        Rectangle {
                            required property string modelData
                            readonly property color swatch: {
                                const revision = root.storeRevision;
                                const themeTick = root.themeRevision;
                                return root.store
                                    ? root.store.resolveColor(modelData)
                                    : Theme.accent;
                            }
                            readonly property bool selected:
                                root.formColor === modelData

                            Layout.preferredWidth: 17
                            Layout.preferredHeight: 17
                            radius: Theme.m3Expressive
                                ? (selected ? 5.5 : (swatchMouse.containsPress ? 4 : 8.5))
                                : 8.5
                            color: swatch
                            border.width: selected || swatchMouse.containsMouse
                                ? 2 : 1
                            border.color: selected
                                ? Theme.text : Theme.withAlpha(Theme.border, 0.8)
                            scale: swatchMouse.containsPress
                                ? Theme.m3ePressScale
                                : (selected
                                    ? (Theme.m3Expressive ? 1.20 : 1.08)
                                    : (swatchMouse.containsMouse
                                        ? (Theme.m3Expressive ? 1.11 : 1.06) : 1))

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
                            Behavior on border.color {
                                ColorAnimation {
                                    duration: Theme.m3Expressive
                                        ? Theme.motionBase : Theme.motionFast
                                }
                            }

                            MouseArea {
                                id: swatchMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    SoundFX.radio();
                                    root.formColor = parent.modelData;
                                }
                            }
                        }
                    }

                    M3AnimatedText {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignRight
                        text: root.selectedLabel
                        font.family: Theme.mono
                        font.pixelSize: Theme.menuSubtitleSize
                        font.weight: Theme.menuSubtitleWeight
                        font.letterSpacing: Theme.menuSubtitleSpacing
                        color: Theme.subtext
                        elide: Text.ElideRight
                        m3Expressive: Theme.m3Expressive
                        reducedMotion: Theme.reducedMotion
                        performanceMode: Theme.performanceMode
                    }

                    M3AnimatedText {
                        text: root.editing ? "Edit slot" : "New slot"
                        font.family: Theme.mono
                        font.pixelSize: Theme.menuSubtitleSize
                        font.weight: Theme.menuSubtitleWeight
                        font.letterSpacing: Theme.menuSubtitleSpacing
                        color: Theme.subtext
                        m3Expressive: Theme.m3Expressive
                        reducedMotion: Theme.reducedMotion
                        performanceMode: Theme.performanceMode
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    PixelGlyph {
                        glyph: "󰂚"
                        fontFamily: Theme.iconFont
                        pixelSize: 11

                        pixelIconSize: 15

                        pixelArt: !Theme.m3Expressive
                        color: root.formNotify ? Theme.accent : Theme.dim

                        Behavior on color {
                            ColorAnimation {
                                duration: Theme.m3Expressive
                                    ? Theme.motionBase : Theme.motionFast
                            }
                        }
                    }

                    M3AnimatedText {
                        Layout.fillWidth: true
                        text: "Notify me"
                        font.family: Theme.mono
                        font.pixelSize: Theme.menuLabelSize
                        font.weight: Theme.m3Expressive && root.formNotify
                            ? Font.DemiBold : Theme.menuLabelWeight
                        font.letterSpacing: Theme.menuLabelSpacing
                        color: root.formNotify ? Theme.text : Theme.subtext
                        m3Expressive: Theme.m3Expressive
                        reducedMotion: Theme.reducedMotion
                        performanceMode: Theme.performanceMode
                    }

                    ToggleSwitch {
                        autoToggle: false
                        checked: root.formNotify
                        onToggled: function (checked) {
                            root.formNotify = checked;
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    visible: root.formNotify

                    M3AnimatedText {
                        text: "Alert"
                        font.family: Theme.mono
                        font.pixelSize: Theme.menuSectionSize
                        font.weight: Theme.menuSectionWeight
                        font.letterSpacing: Theme.menuSectionSpacing
                        color: Theme.dim
                        m3Expressive: Theme.m3Expressive
                        reducedMotion: Theme.reducedMotion
                        performanceMode: Theme.performanceMode
                    }

                    Row {
                        spacing: 4

                        Repeater {
                            model: [
                                { label: "At time", value: 0 },
                                { label: "5 min", value: 5 },
                                { label: "10 min", value: 10 },
                                { label: "15 min", value: 15 }
                            ]

                            Rectangle {
                                required property var modelData
                                readonly property bool selected:
                                    root.formNotifyBefore === modelData.value

                                implicitWidth: leadLabel.implicitWidth + 10
                                implicitHeight: 20
                                radius: Theme.m3Expressive
                                    ? (selected ? height / 2 : 8) : height / 2
                                color: selected
                                    ? (Theme.m3Expressive
                                        ? Theme.secondaryContainer : Theme.active)
                                    : Theme.surface
                                border.width: 1
                                border.color: selected ? Theme.accent : Theme.border
                                scale: leadMouse.containsPress
                                    ? Theme.m3ePressScale
                                    : (selected ? (Theme.m3Expressive ? 1.08 : 1.0) : 1.0)

                                Behavior on radius {
                                    enabled: Theme.m3Expressive && !Theme.motionOff
                                    NumberAnimation {
                                        duration: Theme.m3eMorphDuration
                                        easing.type: Theme.springEasing
                                        easing.overshoot: Theme.m3eMorphOvershoot
                                    }
                                }
                                Behavior on color {
                                    ColorAnimation {
                                        duration: Theme.m3Expressive
                                            ? Theme.motionBase : Theme.motionFast
                                    }
                                }
                                Behavior on border.color {
                                    ColorAnimation {
                                        duration: Theme.m3Expressive
                                            ? Theme.motionBase : Theme.motionFast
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

                                M3AnimatedText {
                                    id: leadLabel
                                    anchors.centerIn: parent
                                    text: parent.modelData.label
                                    font.family: Theme.mono
                                    font.pixelSize: Theme.menuOptionSize
                                    font.weight: selected
                                        ? (Theme.m3Expressive ? Font.Bold : Font.DemiBold)
                                        : Theme.menuOptionWeight
                                    font.letterSpacing: Theme.menuOptionSpacing
                                    color: selected ? Theme.text : Theme.subtext
                                    m3Expressive: Theme.m3Expressive
                                    reducedMotion: Theme.reducedMotion
                                    performanceMode: Theme.performanceMode
                                }

                                MouseArea {
                                    id: leadMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        SoundFX.radio();
                                        root.formNotifyBefore =
                                            parent.modelData.value;
                                    }
                                }
                            }
                        }
                    }

                    Item { Layout.fillWidth: true }
                }

                M3AnimatedText {
                    Layout.fillWidth: true
                    visible: root.formError.length > 0
                    text: root.formError
                    font.family: Theme.mono
                    font.pixelSize: Theme.menuHintSize
                    font.weight: Theme.menuHintWeight
                    font.letterSpacing: Theme.menuHintSpacing
                    color: Theme.red
                    wrapMode: Text.WordWrap
                    m3Expressive: Theme.m3Expressive
                    reducedMotion: Theme.reducedMotion
                    performanceMode: Theme.performanceMode
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    PillButton {
                        visible: root.editing
                        Layout.fillWidth: root.editing
                        label: "Cancel"
                        fontSize: Theme.menuButtonSize
                        fontWeight: Theme.menuButtonWeight
                        letterSpacing: Theme.menuButtonSpacing
                        onClicked: root.cancelEdit()
                    }

                    PillButton {
                        Layout.fillWidth: true
                        enabled: root.timeConflictMessage.length === 0
                        icon: root.editing ? "󰄬" : "󰐕"
                        label: root.editing ? "Save slot" : "Add slot"
                        fontSize: Theme.menuButtonSize
                        fontWeight: Theme.menuButtonWeight
                        letterSpacing: Theme.menuButtonSpacing
                        accent: Theme.accent
                        onClicked: root.submitForm()
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 1
                    color: Theme.border
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 5

                    M3AnimatedText {
                        Layout.fillWidth: true
                        text: root.selectedLabel + " schedule"
                        font.family: Theme.mono
                        font.pixelSize: Theme.menuListTitleSize
                        font.weight: Theme.m3Expressive
                            ? Font.Bold : Font.DemiBold
                        font.letterSpacing: Theme.menuHeadingSpacing
                        color: Theme.text
                        m3Expressive: Theme.m3Expressive
                        reducedMotion: Theme.reducedMotion
                        performanceMode: Theme.performanceMode
                    }

                    M3AnimatedText {
                        text: root.dayEntries.length
                            + (root.dayEntries.length === 1 ? " slot" : " slots")
                        font.family: Theme.mono
                        font.pixelSize: Theme.menuHintSize
                        font.weight: Theme.menuHintWeight
                        font.letterSpacing: Theme.menuHintSpacing
                        color: Theme.dim
                        m3Expressive: Theme.m3Expressive
                        reducedMotion: Theme.reducedMotion
                        performanceMode: Theme.performanceMode
                    }
                }

                Repeater {
                    model: root.dayEntries

                    ColumnLayout {
                        id: entryDelegate
                        required property var modelData
                        readonly property var entry: modelData
                        readonly property color entryColor: {
                            const revision = root.storeRevision;
                            const themeTick = root.themeRevision;
                            return root.store
                                ? root.store.resolveColor(entryDelegate.entry.color)
                                : Theme.accent;
                        }

                        Layout.fillWidth: true
                        spacing: 3

                        Rectangle {
                            id: slotCard
                            Layout.fillWidth: true
                            Layout.preferredHeight: 41
                            radius: Theme.controlRadiusFor(width, height)
                            activeFocusOnTab: true
                            property bool keyboardFocused: false
                            color: Theme.m3Expressive
                                ? Theme.surfaceContainerHighest : Theme.surface
                            border.width: slotCard.activeFocus
                                || slotCard.keyboardFocused ? 2 : 1
                            border.color: slotCard.activeFocus || slotCard.keyboardFocused
                                ? Theme.accent
                                : (Theme.m3Expressive ? Theme.outlineVariant : Theme.border)
                            clip: true

                            function keyboardActivate() {
                                SoundFX.enter();
                                root.beginEdit(entryDelegate.entry);
                            }
                            function keyboardKey(event) {
                                if (event.key === Qt.Key_Delete
                                        || event.key === Qt.Key_Backspace) {
                                    if (root.editingId === entryDelegate.entry.id)
                                        root.resetForm();
                                    root.store.deleteTimetableEntry(
                                        entryDelegate.entry.id);
                                    return true;
                                }
                                return false;
                            }
                            function keyboardEnsureVisible() { root.ensureVisible(slotCard); }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 4
                                spacing: 5

                                Rectangle {
                                    Layout.preferredWidth: 8
                                    Layout.preferredHeight: 8
                                    radius: 4
                                    color: entryDelegate.entryColor
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    Layout.minimumWidth: 0
                                    spacing: 0

                                    M3AnimatedText {
                                        Layout.fillWidth: true
                                        text: entryDelegate.entry.title
                                        font.family: Theme.mono
                                        font.pixelSize: Theme.menuLabelSize
                                        font.weight: Theme.m3Expressive
                                            ? Font.Bold : Font.DemiBold
                                        font.letterSpacing: Theme.menuLabelSpacing
                                        color: Theme.text
                                        elide: Text.ElideRight
                                        maximumLineCount: 1
                                        m3Expressive: Theme.m3Expressive
                                        reducedMotion: Theme.reducedMotion
                                        performanceMode: Theme.performanceMode
                                    }

                                    M3AnimatedText {
                                        Layout.fillWidth: true
                                        text: root.store.formatTimetableRange(
                                                entryDelegate.entry)
                                            + (entryDelegate.entry.note1
                                                ? " · " + entryDelegate.entry.note1
                                                : "")
                                            + (entryDelegate.entry.notify
                                                ? " · 󰂚" : "")
                                        font.family: Theme.mono
                                        font.pixelSize: Theme.menuListSubtitleSize
                                        font.weight: Theme.menuHintWeight
                                        font.letterSpacing: Theme.menuHintSpacing
                                        color: Theme.subtext
                                        elide: Text.ElideRight
                                        maximumLineCount: 1
                                        m3Expressive: Theme.m3Expressive
                                        reducedMotion: Theme.reducedMotion
                                        performanceMode: Theme.performanceMode
                                    }
                                }

                                // Edit
                                Item {
                                    id: editSlotButton
                                    Layout.preferredWidth: 20
                                    Layout.preferredHeight: 20
                                    activeFocusOnTab: true
                                    property bool keyboardFocused: false

                                    Rectangle {
                                        anchors.fill: parent
                                        radius: width / 2
                                        color: editSlotMouse.containsMouse
                                            || editSlotButton.activeFocus
                                            || editSlotButton.keyboardFocused
                                            ? Theme.hover : "transparent"
                                    }

                                    PixelGlyph {
                                        anchors.centerIn: parent
                                        glyph: "󰏫"
                                        fontFamily: Theme.iconFont
                                        pixelSize: 10

                                        pixelIconSize: 14

                                        pixelArt: !Theme.m3Expressive
                                        color: Theme.subtext
                                    }

                                    MouseArea {
                                        id: editSlotMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            SoundFX.button();
                                            root.beginEdit(
                                                entryDelegate.entry);
                                        }
                                    }

                                    function keyboardActivate() {
                                        SoundFX.enter();
                                        root.beginEdit(entryDelegate.entry);
                                    }
                                    function keyboardEnsureVisible() { root.ensureVisible(editSlotButton); }

                                    FocusRing {
                                        focused: editSlotButton.activeFocus
                                            || editSlotButton.keyboardFocused
                                        baseRadius: width / 2
                                        ringColor: Theme.accent
                                        m3Expressive: Theme.m3Expressive
                                        ringInset: 0
                                    }
                                }

                                // Duplicate to another weekday
                                Item {
                                    id: dupSlotButton
                                    Layout.preferredWidth: 20
                                    Layout.preferredHeight: 20
                                    activeFocusOnTab: true
                                    property bool keyboardFocused: false

                                    Rectangle {
                                        anchors.fill: parent
                                        radius: width / 2
                                        color: root.duplicatingId
                                            === entryDelegate.entry.id
                                            ? Theme.active
                                            : ((dupSlotMouse.containsMouse
                                                || dupSlotButton.activeFocus
                                                || dupSlotButton.keyboardFocused)
                                                ? Theme.hover : "transparent")
                                    }

                                    PixelGlyph {
                                        anchors.centerIn: parent
                                        glyph: "󰅍"
                                        fontFamily: Theme.iconFont
                                        pixelSize: 10

                                        pixelIconSize: 14

                                        pixelArt: !Theme.m3Expressive
                                        color: root.duplicatingId
                                            === entryDelegate.entry.id
                                            ? Theme.accent : Theme.subtext
                                    }

                                    MouseArea {
                                        id: dupSlotMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            SoundFX.button();
                                            root.toggleDuplicate(entryDelegate.entry);
                                        }
                                    }

                                    function keyboardActivate() {
                                        SoundFX.enter();
                                        root.toggleDuplicate(entryDelegate.entry);
                                    }
                                    function keyboardEnsureVisible() { root.ensureVisible(dupSlotButton); }

                                    FocusRing {
                                        focused: dupSlotButton.activeFocus
                                            || dupSlotButton.keyboardFocused
                                        baseRadius: width / 2
                                        ringColor: Theme.accent
                                        m3Expressive: Theme.m3Expressive
                                        ringInset: 0
                                    }
                                }

                                // Delete
                                Item {
                                    id: delSlotButton
                                    Layout.preferredWidth: 20
                                    Layout.preferredHeight: 20
                                    activeFocusOnTab: true
                                    property bool keyboardFocused: false

                                    Rectangle {
                                        anchors.fill: parent
                                        radius: width / 2
                                        color: delSlotMouse.containsMouse
                                            || delSlotButton.activeFocus
                                            || delSlotButton.keyboardFocused
                                            ? Theme.withAlpha(Theme.red, 0.16)
                                            : "transparent"
                                    }

                                    PixelGlyph {
                                        anchors.centerIn: parent
                                        glyph: "󰆴"
                                        fontFamily: Theme.iconFont
                                        pixelSize: 10

                                        pixelIconSize: 14

                                        pixelArt: !Theme.m3Expressive
                                        color: delSlotMouse.containsMouse
                                            ? Theme.red : Theme.subtext
                                    }

                                    MouseArea {
                                        id: delSlotMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            SoundFX.button();
                                            if (root.editingId
                                                === entryDelegate.entry.id)
                                                root.resetForm();
                                            root.store.deleteTimetableEntry(
                                                entryDelegate.entry.id);
                                        }
                                    }

                                    function keyboardActivate() {
                                        SoundFX.enter();
                                        if (root.editingId === entryDelegate.entry.id)
                                            root.resetForm();
                                        root.store.deleteTimetableEntry(
                                            entryDelegate.entry.id);
                                    }
                                    function keyboardEnsureVisible() { root.ensureVisible(delSlotButton); }

                                    FocusRing {
                                        focused: delSlotButton.activeFocus
                                            || delSlotButton.keyboardFocused
                                        baseRadius: width / 2
                                        ringColor: Theme.red
                                        m3Expressive: Theme.m3Expressive
                                        ringInset: 0
                                    }
                                }
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            visible: root.duplicatingId === entryDelegate.entry.id
                            implicitHeight: visible ? 26 : 0
                            radius: Theme.controlRadiusFor(width, height)
                            color: Theme.m3Expressive
                                ? Theme.surfaceContainer : Theme.surface
                            border.width: 1
                            border.color: Theme.outlineVariant

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 6
                                spacing: 3

                                M3AnimatedText {
                                    text: "Copy to"
                                    font.family: Theme.mono
                                    font.pixelSize: Theme.menuHintSize
                                    font.weight: Theme.menuHintWeight
                                    font.letterSpacing: Theme.menuHintSpacing
                                    color: Theme.dim
                                    m3Expressive: Theme.m3Expressive
                                    reducedMotion: Theme.reducedMotion
                                    performanceMode: Theme.performanceMode
                                }

                                Item { Layout.fillWidth: true }

                                Repeater {
                                    model: root.dayNames

                                    Rectangle {
                                        id: dupDay
                                        required property string modelData
                                        required property int index
                                        readonly property var dayConflict: {
                                            const revision = root.storeRevision;
                                            if (!root.store)
                                                return null;
                                            return root.store.timetableConflict(
                                                index,
                                                entryDelegate.entry.start,
                                                entryDelegate.entry.end, "");
                                        }

                                        implicitWidth: 23
                                        implicitHeight: 20
                                        radius: height / 2
                                        opacity: dupDay.dayConflict !== null
                                            ? 0.45 : 1
                                        color: dupDayMouse.containsMouse
                                            || index === root.selectedWeekday
                                            ? (Theme.m3Expressive
                                                ? Theme.primaryContainer
                                                : Theme.active)
                                            : Theme.surfaceAlt
                                        border.width: 1
                                        border.color: dupDayMouse.containsMouse
                                            ? Theme.accent : Theme.border
                                        scale: dupDayMouse.containsMouse
                                            && dupDay.dayConflict === null
                                            ? (Theme.m3Expressive ? 1.08 : 1.04) : 1

                                        Behavior on color {
                                            ColorAnimation {
                                                duration: Theme.m3Expressive
                                                    ? Theme.motionBase : Theme.motionFast
                                            }
                                        }
                                        Behavior on border.color {
                                            ColorAnimation {
                                                duration: Theme.m3Expressive
                                                    ? Theme.motionBase : Theme.motionFast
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

                                        M3AnimatedText {
                                            anchors.centerIn: parent
                                            text: dupDay.modelData
                                            font.family: Theme.mono
                                            font.pixelSize: Theme.menuOptionSize
                                            font.weight: Theme.menuOptionWeight
                                            font.letterSpacing: Theme.menuOptionSpacing
                                            color: Theme.text
                                            m3Expressive: Theme.m3Expressive
                                            reducedMotion: Theme.reducedMotion
                                            performanceMode: Theme.performanceMode
                                        }

                                        MouseArea {
                                            id: dupDayMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                SoundFX.button();
                                                const conflict = root.store
                                                    ? root.store.timetableConflict(
                                                        dupDay.index,
                                                        entryDelegate.entry.start,
                                                        entryDelegate.entry.end,
                                                        "")
                                                    : null;
                                                if (conflict) {
                                                    root.duplicateNotice =
                                                        root.store.timetableConflictMessage(
                                                            conflict)
                                                        + " on "
                                                        + root.dayLabels[
                                                            dupDay.index];
                                                    return;
                                                }
                                                const copy = root.store
                                                    .duplicateTimetableEntry(
                                                        entryDelegate.entry.id,
                                                        dupDay.index);
                                                if (!copy) {
                                                    root.duplicateNotice =
                                                        "Could not duplicate slot";
                                                    return;
                                                }
                                                root.duplicateNotice = "";
                                                root.duplicatingId = "";
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        M3AnimatedText {
                            Layout.fillWidth: true
                            visible: root.duplicatingId
                                    === entryDelegate.entry.id
                                && root.duplicateNotice.length > 0
                            text: root.duplicateNotice
                            font.family: Theme.mono
                            font.pixelSize: Theme.menuHintSize
                            font.weight: Theme.menuHintWeight
                            font.letterSpacing: Theme.menuHintSpacing
                            color: Theme.red
                            wrapMode: Text.WordWrap
                            m3Expressive: Theme.m3Expressive
                            reducedMotion: Theme.reducedMotion
                            performanceMode: Theme.performanceMode
                        }
                    }
                }

                M3AnimatedText {
                    Layout.fillWidth: true
                    visible: root.dayEntries.length === 0
                    text: "No slots for " + root.selectedLabel
                        + ". Add a class, lecture, shift or reminder above."
                    font.family: Theme.mono
                    font.pixelSize: Theme.menuHintSize
                    font.weight: Theme.menuHintWeight
                    font.letterSpacing: Theme.menuHintSpacing
                    color: Theme.dim
                    wrapMode: Text.WordWrap
                    m3Expressive: Theme.m3Expressive
                    reducedMotion: Theme.reducedMotion
                    performanceMode: Theme.performanceMode
                }

                Item { Layout.preferredHeight: 4 }
            }
        }
    }
}
