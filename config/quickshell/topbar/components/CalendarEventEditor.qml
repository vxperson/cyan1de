import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import "shared"

// Event creator/editor shown in the calendar's right-hand slot in place of
// NotificationHistory while adding or editing an event.
Rectangle {
    id: root

    property var store: null
    property string dateKey: ""
    property string editingId: ""
    property string formTitle: ""
    property string formTime: ""
    property bool formAllDay: false
    property string formColor: "accent"
    property bool formNotify: false
    property int formNotifyBefore: 0
    property bool formDeleteOnTrigger: false
    property string formError: ""
    property bool titleFocused: false
    property bool timeFocused: false
    property bool editingSession: false
    property bool loadingForm: false

    readonly property bool textFocused: root.titleFocused || root.timeFocused
    readonly property int storeRevision: root.store ? root.store.revision : 0
    readonly property int themeRevision: (Theme.m3Expressive ? 1 : 0)
        + (Theme.lightMode ? 2 : 0)
    readonly property var parsedDate: {
        const revision = root.storeRevision;
        if (!root.store || !root.dateKey)
            return null;
        return root.store.parseDateKey(root.dateKey);
    }
    readonly property string dateLabel: root.parsedDate
        ? Qt.formatDate(root.parsedDate, "ddd, d MMM yyyy") : "No date selected"
    readonly property bool editing: root.editingId.length > 0

    signal cancelRequested()
    signal saved()

    implicitWidth: 280
    implicitHeight: body.implicitHeight + 24
    radius: Theme.m3Expressive ? Theme.rowRadius : Theme.panelRadius
    color: Theme.m3Expressive ? Theme.surfaceContainerHigh : Theme.surfaceAlt
    border.width: 1
    border.color: Theme.m3Expressive ? Theme.outlineVariant : Theme.border

    function setText(field, value) {
        if (!field)
            return;
        root.loadingForm = true;
        field.text = value;
        root.loadingForm = false;
    }

    function openNew(key) {
        const mark = root.store ? root.store.markForDate(key) : null;
        const reminder = root.store
            ? root.store.reminderEnabledForDate(key) : false;
        root.dateKey = key;
        root.editingId = "";
        root.formTitle = "";
        root.formTime = "";
        root.formAllDay = false;
        root.formColor = mark ? mark.color : "accent";
        root.formNotify = reminder;
        root.formNotifyBefore = 0;
        root.formDeleteOnTrigger = false;
        root.formError = "";
        root.titleFocused = false;
        root.timeFocused = false;
        root.editingSession = true;
        root.setText(titleField, "");
        root.setText(timeField, "");
        Qt.callLater(function () {
            if (root.editingSession)
                titleField.forceActiveFocus();
        });
    }

    function openEdit(eventId) {
        if (!root.store)
            return;
        const event = root.store.eventById(eventId);
        if (!event)
            return;
        root.dateKey = event.date;
        root.editingId = event.id;
        root.formTitle = event.title;
        root.formTime = event.time;
        root.formAllDay = event.allDay;
        root.formColor = event.color;
        root.formNotify = event.notify;
        root.formNotifyBefore = event.notifyBefore;
        root.formDeleteOnTrigger = event.deleteOnTrigger === true;
        root.formError = "";
        root.titleFocused = false;
        root.timeFocused = false;
        root.editingSession = true;
        root.setText(titleField, root.formTitle);
        root.setText(timeField, root.formTime);
        Qt.callLater(function () {
            if (root.editingSession)
                titleField.forceActiveFocus();
        });
    }

    function clearFocus() {
        root.editingSession = false;
        root.titleFocused = false;
        root.timeFocused = false;
        if (titleField)
            titleField.focus = false;
        if (timeField)
            timeField.focus = false;
    }

    function cancelEditor() {
        root.clearFocus();
        root.cancelRequested();
    }

    function submitForm() {
        if (!root.store || !root.dateKey)
            return;
        const title = root.formTitle.trim();
        if (title.length === 0) {
            root.formError = "Add a title";
            return;
        }
        let time = "";
        if (!root.formAllDay) {
            time = root.store.normalizeTime(root.formTime);
            if (time.length === 0) {
                root.formError = "Use HH:MM or choose All day";
                return;
            }
        }
        root.store.saveEvent({
            id: root.editingId || "",
            date: root.dateKey,
            title: title,
            time: time,
            allDay: root.formAllDay,
            color: root.formColor,
            notify: root.formNotify,
            notifyBefore: root.formNotifyBefore,
            deleteOnTrigger: root.formDeleteOnTrigger
        });
        root.clearFocus();
        root.saved();
    }

    ColumnLayout {
        id: body

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 12
        spacing: 7

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: 0

                M3AnimatedText {
                    Layout.fillWidth: true
                    text: root.editing ? "Edit event" : "New event"
                    font.family: Theme.mono
                    font.pixelSize: Theme.menuHeadingSize
                    font.weight: Theme.menuHeadingWeight
                    font.letterSpacing: Theme.menuHeadingSpacing
                    color: Theme.text
                    m3Expressive: Theme.m3Expressive
                    reducedMotion: Theme.reducedMotion
                    performanceMode: Theme.performanceMode
                }

                M3AnimatedText {
                    Layout.fillWidth: true
                    text: root.dateLabel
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
            }

            Item {
                implicitWidth: 24
                implicitHeight: 24

                Rectangle {
                    anchors.fill: parent
                    radius: width / 2
                    color: editorCloseMouse.containsMouse ? Theme.hover : "transparent"
                }

                PixelGlyph {
                    anchors.centerIn: parent
                    glyph: "󰅖"
                    fontFamily: Theme.iconFont
                    pixelSize: 12

                    pixelIconSize: 16

                    pixelArt: !Theme.m3Expressive
                    color: Theme.subtext
                }

                MouseArea {
                    id: editorCloseMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        SoundFX.button();
                        root.cancelEditor();
                    }
                }
            }
        }

        TextField {
            id: titleField

            Layout.fillWidth: true
            Layout.preferredHeight: 34
            text: ""
            placeholderText: "Title"
            color: Theme.text
            placeholderTextColor: Theme.dim
            font.family: Theme.mono
            font.pixelSize: Theme.menuFieldSize
            font.weight: Theme.menuFieldWeight
            font.letterSpacing: Theme.menuFieldSpacing
            selectionColor: Theme.accent
            selectedTextColor: Theme.bg
            leftPadding: 12
            rightPadding: 12
            activeFocusOnTab: true

            background: Rectangle {
                radius: Theme.controlRadius
                color: Theme.surface
                border.width: 1
                border.color: titleField.activeFocus ? Theme.accent : Theme.border
                Behavior on border.color {
                    ColorAnimation {
                        duration: Theme.m3Expressive ? Theme.motionBase : Theme.motionFast
                    }
                }
            }

            onTextChanged: {
                if (!root.loadingForm && root.editingSession
                    && text !== root.formTitle)
                    root.formTitle = text;
            }
            onTextEdited: SoundFX.key()
            onActiveFocusChanged: root.titleFocused = activeFocus
            Keys.onEscapePressed: {
                event.accepted = true;
                SoundFX.button();
                root.cancelEditor();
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
            spacing: 8

            TextField {
                id: timeField

                Layout.preferredWidth: 98
                Layout.preferredHeight: 34
                text: ""
                placeholderText: root.formAllDay ? "All day" : "HH:MM"
                enabled: !root.formAllDay
                opacity: enabled ? 1 : 0.55
                color: Theme.text
                placeholderTextColor: Theme.dim
                font.family: Theme.mono
                font.pixelSize: Theme.menuTimeSize
                font.weight: Theme.menuTimeWeight
                font.letterSpacing: Theme.menuTimeSpacing
                horizontalAlignment: TextInput.AlignHCenter
                selectionColor: Theme.accent
                selectedTextColor: Theme.bg
                leftPadding: 8
                rightPadding: 8
                activeFocusOnTab: true

                background: Rectangle {
                    radius: Theme.controlRadius
                    color: Theme.surface
                    border.width: 1
                    border.color: timeField.activeFocus ? Theme.accent : Theme.border
                    Behavior on border.color {
                        ColorAnimation {
                            duration: Theme.m3Expressive ? Theme.motionBase : Theme.motionFast
                        }
                    }
                }

                onTextChanged: {
                    if (!root.loadingForm && root.editingSession
                        && text !== root.formTime)
                        root.formTime = text;
                }
                onTextEdited: SoundFX.key()
                onActiveFocusChanged: root.timeFocused = activeFocus
                Keys.onEscapePressed: {
                    event.accepted = true;
                    SoundFX.button();
                    root.cancelEditor();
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
                text: "All day"
                font.family: Theme.mono
                font.pixelSize: Theme.menuLabelSize
                font.weight: Theme.menuLabelWeight
                font.letterSpacing: Theme.menuLabelSpacing
                color: Theme.subtext
                m3Expressive: Theme.m3Expressive
                reducedMotion: Theme.reducedMotion
                performanceMode: Theme.performanceMode
            }

            ToggleSwitch {
                autoToggle: false
                checked: root.formAllDay
                onToggled: function (checked) {
                    root.formAllDay = checked;
                    if (checked && timeField.activeFocus)
                        timeField.focus = false;
                }
            }

            Item { Layout.fillWidth: true }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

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

                    activeFocusOnTab: true
                    property bool keyboardFocused: false
                    readonly property color swatch: {
                        const revision = root.storeRevision;
                        const themeTick = root.themeRevision;
                        return root.store
                            ? root.store.resolveColor(modelData) : Theme.accent;
                    }
                    readonly property bool selected: root.formColor === modelData

                    Layout.preferredWidth: 19
                    Layout.preferredHeight: 19
                    radius: Theme.m3Expressive
                        ? (selected ? 6.5 : (formTagMouse.containsPress ? 4 : 9.5))
                        : 9.5
                    color: swatch
                    border.width: selected || formTagMouse.containsMouse
                        || activeFocus || keyboardFocused ? 2 : 1
                    border.color: activeFocus || keyboardFocused
                        ? Theme.accent
                        : (selected ? Theme.text : Theme.withAlpha(Theme.border, 0.8))
                    scale: formTagMouse.containsPress
                        ? Theme.m3ePressScale
                        : (selected
                            ? (Theme.m3Expressive ? 1.18 : 1.08)
                            : (formTagMouse.containsMouse
                                ? (Theme.m3Expressive ? 1.10 : 1.06) : 1))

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
                        id: formTagMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            SoundFX.radio();
                            root.formColor = parent.modelData;
                        }
                    }

                    function keyboardActivate() {
                        SoundFX.radio();
                        root.formColor = modelData;
                    }

                    FocusRing {
                        focused: parent.activeFocus || parent.keyboardFocused
                        baseRadius: parent.radius
                        ringColor: Theme.accent
                        m3Expressive: Theme.m3Expressive
                        ringInset: 0
                        pill: false
                    }
                }
            }

            Item { Layout.fillWidth: true }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            PixelGlyph {
                glyph: "󰂚"
                fontFamily: Theme.iconFont
                pixelSize: 12

                pixelIconSize: 16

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
                onToggled: function (checked) { root.formNotify = checked; }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 5
            visible: root.formNotify

            M3AnimatedText {
                text: "Remind"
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
                        activeFocusOnTab: true
                        property bool keyboardFocused: false
                        readonly property bool selected:
                            root.formNotifyBefore === modelData.value

                        implicitWidth: label.implicitWidth + 12
                        implicitHeight: 22
                        radius: Theme.m3Expressive
                            ? (selected ? height / 2 : 9) : height / 2
                        color: selected
                            ? (Theme.m3Expressive
                                ? Theme.secondaryContainer : Theme.active)
                            : Theme.surface
                        border.width: activeFocus || keyboardFocused ? 2 : 1
                        border.color: activeFocus || keyboardFocused
                            ? Theme.accent
                            : (selected ? Theme.accent : Theme.border)
                        scale: optionMouse.containsPress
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
                            id: label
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
                            id: optionMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                SoundFX.radio();
                                root.formNotifyBefore = parent.modelData.value;
                            }
                        }

                        function keyboardActivate() {
                            SoundFX.radio();
                            root.formNotifyBefore = modelData.value;
                        }

                        FocusRing {
                            focused: parent.activeFocus || parent.keyboardFocused
                            baseRadius: parent.radius
                            ringColor: Theme.accent
                            m3Expressive: Theme.m3Expressive
                            ringInset: 0
                            pill: false
                        }
                    }
                }
            }

            Item { Layout.fillWidth: true }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            PixelGlyph {
                glyph: "󰆴"
                fontFamily: Theme.iconFont
                pixelSize: 12

                pixelIconSize: 16

                pixelArt: !Theme.m3Expressive
                color: root.formDeleteOnTrigger ? Theme.red : Theme.dim

                Behavior on color {
                    ColorAnimation {
                        duration: Theme.m3Expressive
                            ? Theme.motionBase : Theme.motionFast
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: 0

                M3AnimatedText {
                    Layout.fillWidth: true
                    text: root.formDeleteOnTrigger
                        ? "Delete on trigger" : "Delete event upon trigger"
                    font.family: Theme.mono
                    font.pixelSize: Theme.menuLabelSize
                    font.weight: Theme.m3Expressive && root.formDeleteOnTrigger
                        ? Font.DemiBold : Theme.menuLabelWeight
                    font.letterSpacing: Theme.menuLabelSpacing
                    color: root.formDeleteOnTrigger ? Theme.red : Theme.text
                    elide: Text.ElideRight
                    m3Expressive: Theme.m3Expressive
                    reducedMotion: Theme.reducedMotion
                    performanceMode: Theme.performanceMode
                }

                M3AnimatedText {
                    Layout.fillWidth: true
                    text: "Remove automatically after its alert fires"
                    font.family: Theme.mono
                    font.pixelSize: Theme.menuHintSize
                    font.weight: Theme.menuHintWeight
                    font.letterSpacing: Theme.menuHintSpacing
                    color: Theme.subtext
                    elide: Text.ElideRight
                    m3Expressive: Theme.m3Expressive
                    reducedMotion: Theme.reducedMotion
                    performanceMode: Theme.performanceMode
                }
            }

            ToggleSwitch {
                autoToggle: false
                checked: root.formDeleteOnTrigger
                onToggled: function (checked) {
                    root.formDeleteOnTrigger = checked;
                }
            }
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
            spacing: 8

            PillButton {
                Layout.fillWidth: true
                label: "Cancel"
                fontSize: Theme.menuButtonSize
                fontWeight: Theme.menuButtonWeight
                letterSpacing: Theme.menuButtonSpacing
                onClicked: root.cancelEditor()
            }

            PillButton {
                Layout.fillWidth: true
                icon: root.editing ? "󰄬" : "󰐕"
                label: root.editing ? "Save event" : "Create event"
                fontSize: Theme.menuButtonSize
                fontWeight: Theme.menuButtonWeight
                letterSpacing: Theme.menuButtonSpacing
                accent: Theme.accent
                onClicked: root.submitForm()
            }
        }
    }
}
