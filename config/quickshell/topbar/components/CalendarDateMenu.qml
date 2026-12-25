import QtQuick
import QtQuick.Layouts
import "shared"

// Anchored date popover for the calendar grid. Shows the date's marks and
// events and opens the shared right-hand event editor for add/edit actions.
Rectangle {
    id: root

    property var store: null
    property string dateKey: ""
    property real anchorX: 0
    property real anchorY: 0
    property real anchorWidth: 42
    property real anchorHeight: 34
    property real boundsWidth: 0
    property real boundsHeight: 0
    property bool opened: false

    readonly property int menuWidth: 336
    readonly property int margin: 12
    readonly property int storeRevision: root.store ? root.store.revision : 0
    readonly property int themeRevision: (Theme.m3Expressive ? 1 : 0)
        + (Theme.lightMode ? 2 : 0)
    readonly property var selectedDate: {
        const revision = root.storeRevision;
        if (!root.store || !root.dateKey)
            return null;
        return root.store.parseDateKey(root.dateKey);
    }
    readonly property string dateTitle: root.selectedDate
        ? Qt.formatDate(root.selectedDate, "ddd, d MMM yyyy") : "Select a date"
    readonly property var dayEvents: {
        const revision = root.storeRevision;
        if (!root.store || !root.dateKey)
            return [];
        return root.store.eventsForDate(root.dateKey);
    }
    readonly property var dayMark: {
        const revision = root.storeRevision;
        if (!root.store || !root.dateKey)
            return null;
        return root.store.markForDate(root.dateKey);
    }
    readonly property bool reminderOn: {
        const revision = root.storeRevision;
        if (!root.store || !root.dateKey)
            return false;
        return root.store.reminderEnabledForDate(root.dateKey);
    }
    readonly property color markColorValue: {
        const revision = root.storeRevision;
        const themeTick = root.themeRevision;
        if (!root.store || !root.dayMark)
            return Theme.accent;
        return root.store.resolveColor(root.dayMark.color);
    }
    property string markColor: "accent"

    readonly property real menuHeight: {
        const wanted = content.implicitHeight + 24;
        const maxHeight = Math.max(180, root.boundsHeight - root.margin * 2);
        return Math.max(110, Math.min(wanted, maxHeight));
    }
    readonly property real minMenuX: root.margin
    readonly property real maxMenuX: Math.max(root.minMenuX,
        root.boundsWidth - root.menuWidth - root.margin)
    readonly property real minMenuY: root.margin
    readonly property real maxMenuY: Math.max(root.minMenuY,
        root.boundsHeight - root.menuHeight - root.margin)
    readonly property bool sidePlacement:
        root.anchorX + root.anchorWidth + 8 + root.menuWidth
            <= root.boundsWidth - root.margin
        || root.anchorX - root.menuWidth - 8 >= root.margin
    readonly property real menuX: {
        if (root.sidePlacement) {
            const rightX = root.anchorX + root.anchorWidth + 8;
            if (rightX + root.menuWidth <= root.boundsWidth - root.margin)
                return Math.max(root.minMenuX, rightX);
            return Math.max(root.minMenuX,
                root.anchorX - root.menuWidth - 8);
        }
        const centered = root.anchorX + root.anchorWidth / 2 - root.menuWidth / 2;
        return Math.max(root.minMenuX, Math.min(root.maxMenuX, centered));
    }
    readonly property real menuY: {
        if (root.sidePlacement) {
            const centered = root.anchorY + root.anchorHeight / 2
                - root.menuHeight / 2;
            return Math.max(root.minMenuY, Math.min(root.maxMenuY, centered));
        }
        const below = root.anchorY + root.anchorHeight + 6;
        const above = root.anchorY - root.menuHeight - 6;
        let y = below;
        if (y + root.menuHeight > root.boundsHeight - root.margin)
            y = above;
        return Math.max(root.minMenuY, Math.min(root.maxMenuY, y));
    }

    signal newEventRequested(string dateKey)
    signal editEventRequested(string dateKey, string eventId)

    x: root.menuX
    y: root.menuY
    width: root.menuWidth
    height: root.menuHeight
    visible: root.opened || root.opacity > 0.001
    enabled: root.opened
    z: 2
    radius: Theme.m3Expressive ? Theme.rowRadius : Theme.controlRadius
    color: Theme.m3Expressive ? Theme.surfaceContainerHigh : Theme.surfaceAlt
    border.width: 1
    border.color: Theme.m3Expressive ? Theme.outlineVariant : Theme.border
    clip: true
    opacity: root.opened ? 1 : 0
    scale: Theme.motionOff ? 1
        : (Theme.m3Expressive ? 0.92 : 0.96)
            + (1 - (Theme.m3Expressive ? 0.92 : 0.96)) * root.opacity
    transformOrigin: Item.Top
    transform: Translate {
        y: (1 - root.opacity) * (Theme.m3Expressive ? 10 : 6)
    }

    Behavior on opacity {
        enabled: !Theme.motionOff
        NumberAnimation {
            duration: Theme.m3Expressive ? Theme.m3eSpringBase : Theme.motionBase
            easing.type: Theme.m3Expressive ? Theme.springEasing : Easing.OutCubic
            easing.overshoot: Theme.m3eOvershootFast
        }
    }

    function openForKey(key, ax, ay, aw, ah, bw, bh) {
        root.dateKey = key;
        root.anchorX = ax;
        root.anchorY = ay;
        root.anchorWidth = aw;
        root.anchorHeight = ah;
        root.boundsWidth = bw;
        root.boundsHeight = bh;
        const mark = root.store ? root.store.markForDate(key) : null;
        root.markColor = mark ? mark.color : "accent";
        root.opened = true;
    }

    function closeMenu() {
        root.opened = false;
    }

    function setMarkEnabled(checked) {
        if (!root.store)
            return;
        if (checked)
            root.store.setMark(root.dateKey, root.markColor);
        else
            root.store.removeMark(root.dateKey);
    }

    function chooseMarkColor(color) {
        root.markColor = color;
        if (root.store)
            root.store.setMark(root.dateKey, color);
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
    }

    Flickable {
        id: scroller

        anchors.fill: parent
        anchors.margins: 12
        contentWidth: width
        contentHeight: content.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height
        flickableDirection: Flickable.VerticalFlick

        ColumnLayout {
            id: content

            width: scroller.width
            spacing: 8

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                M3AnimatedText {
                    Layout.fillWidth: true
                    text: root.dateTitle
                    font.family: Theme.mono
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    color: Theme.text
                    elide: Text.ElideRight
                    m3Expressive: Theme.m3Expressive
                    reducedMotion: Theme.reducedMotion
                    performanceMode: Theme.performanceMode
                }

                Item {
                    id: dateCloseButton
                    implicitWidth: 24
                    implicitHeight: 24
                    activeFocusOnTab: true
                    property bool keyboardFocused: false

                    Rectangle {
                        anchors.fill: parent
                        radius: Theme.controlRadiusFor(width, height)
                        color: closeMouse.containsMouse || dateCloseButton.activeFocus
                            || dateCloseButton.keyboardFocused ? Theme.hover : "transparent"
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
                        id: closeMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            SoundFX.button();
                            root.closeMenu();
                        }
                    }

                    function keyboardActivate() {
                        SoundFX.enter();
                        root.closeMenu();
                    }

                    FocusRing {
                        focused: dateCloseButton.activeFocus
                            || dateCloseButton.keyboardFocused
                        baseRadius: 6
                        ringColor: Theme.accent
                        m3Expressive: Theme.m3Expressive
                        ringInset: 0
                        pill: false
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: root.dayMark !== null ? 30 : 0
                visible: root.dayMark !== null
                radius: Theme.controlRadiusFor(width, height)
                color: Theme.withAlpha(root.markColorValue, 0.15)
                border.width: 1
                border.color: Theme.withAlpha(root.markColorValue, 0.55)

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 9
                    anchors.rightMargin: 5
                    spacing: 7

                    Rectangle {
                        Layout.preferredWidth: 9
                        Layout.preferredHeight: 9
                        radius: 4.5
                        color: root.markColorValue

                        Behavior on color { ColorAnimation { duration: Theme.motionFast } }
                    }

                    Text {
                        Layout.fillWidth: true
                        text: "Marked date"
                            + (root.store && root.dayMark ? " · "
                                + root.store.colorLabel(root.dayMark.color) : "")
                        font.family: Theme.mono
                        font.pixelSize: 10
                        color: Theme.text
                        elide: Text.ElideRight
                    }

                    Item {
                        id: markDeleteButton
                        implicitWidth: 22
                        implicitHeight: 22
                        activeFocusOnTab: true
                        property bool keyboardFocused: false

                        Rectangle {
                            anchors.fill: parent
                            radius: width / 2
                            color: markDeleteMouse.containsMouse
                                || markDeleteButton.activeFocus
                                || markDeleteButton.keyboardFocused
                                ? Theme.withAlpha(Theme.red, 0.16) : "transparent"
                        }

                        PixelGlyph {
                            anchors.centerIn: parent
                            glyph: "󰆴"
                            fontFamily: Theme.iconFont
                            pixelSize: 11

                            pixelIconSize: 15

                            pixelArt: !Theme.m3Expressive
                            color: markDeleteMouse.containsMouse
                                || markDeleteButton.activeFocus
                                || markDeleteButton.keyboardFocused
                                ? Theme.red : Theme.subtext
                        }

                        MouseArea {
                            id: markDeleteMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: if (root.store) {
                                SoundFX.button();
                                root.store.removeMark(root.dateKey);
                            }
                        }

                        function keyboardActivate() {
                            if (root.store) {
                                SoundFX.enter();
                                root.store.removeMark(root.dateKey);
                            }
                        }

                        FocusRing {
                            focused: markDeleteButton.activeFocus
                                || markDeleteButton.keyboardFocused
                            baseRadius: width / 2
                            ringColor: Theme.red
                            m3Expressive: Theme.m3Expressive
                            ringInset: 0
                        }
                    }
                }
            }

            Repeater {
                model: root.dayEvents

                Rectangle {
                    id: eventRow

                    required property var modelData
                    readonly property var ev: modelData
                    readonly property color eventColor: {
                        const revision = root.storeRevision;
                        const themeTick = root.themeRevision;
                        return root.store
                            ? root.store.resolveColor(eventRow.ev.color) : Theme.accent;
                    }

                    Layout.fillWidth: true
                    Layout.preferredHeight: 42
                    radius: Theme.controlRadiusFor(width, height)
                    activeFocusOnTab: true
                    property bool keyboardFocused: false
                    color: eventMouse.containsMouse || eventRow.activeFocus
                        || eventRow.keyboardFocused
                        ? Theme.hover
                        : (Theme.m3Expressive
                            ? Theme.surfaceContainerHighest : Theme.surface)
                    border.width: eventRow.activeFocus || eventRow.keyboardFocused ? 2 : 1
                    border.color: eventRow.activeFocus || eventRow.keyboardFocused
                        ? Theme.accent
                        : (Theme.m3Expressive ? Theme.outlineVariant : Theme.border)
                    clip: true

                    function keyboardActivate() {
                        SoundFX.enter();
                        root.editEventRequested(root.dateKey, eventRow.ev.id);
                    }
                    function keyboardEnsureVisible() {
                        if (!scroller)
                            return;
                        const p = eventRow.mapToItem(scroller, 0, 0);
                        const maxY = Math.max(0, scroller.contentHeight - scroller.height);
                        if (p.y < 0)
                            scroller.contentY = Math.max(0, scroller.contentY + p.y - 4);
                        else if (p.y + eventRow.height > scroller.height)
                            scroller.contentY = Math.min(maxY,
                                scroller.contentY + p.y + eventRow.height
                                    - scroller.height + 4);
                    }

                    Behavior on color { ColorAnimation { duration: Theme.motionFast } }

                    MouseArea {
                        id: eventMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            SoundFX.button();
                            root.editEventRequested(root.dateKey, eventRow.ev.id);
                        }
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 9
                        anchors.rightMargin: 4
                        spacing: 7

                        Rectangle {
                            Layout.preferredWidth: 8
                            Layout.preferredHeight: 8
                            radius: 4
                            color: eventRow.eventColor
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            spacing: 0

                            Text {
                                Layout.fillWidth: true
                                text: eventRow.ev.title
                                font.family: Theme.mono
                                font.pixelSize: 10
                                font.weight: Font.DemiBold
                                color: Theme.text
                                elide: Text.ElideRight
                                maximumLineCount: 1
                            }

                            Text {
                                Layout.fillWidth: true
                                text: (eventRow.ev.allDay
                                        ? "All day" : eventRow.ev.time)
                                    + (eventRow.ev.notify
                                        ? " · " + (eventRow.ev.notifyBefore > 0
                                            ? eventRow.ev.notifyBefore + "m before"
                                            : "at time")
                                        : " · no alert")
                                    + (eventRow.ev.deleteOnTrigger
                                        ? " · deletes" : "")
                                font.family: Theme.mono
                                font.pixelSize: 8
                                color: Theme.subtext
                                elide: Text.ElideRight
                                maximumLineCount: 1
                            }
                        }

                        PixelGlyph {
                            visible: eventRow.ev.notify
                            glyph: "󰂚"
                            fontFamily: Theme.iconFont
                            pixelSize: 10

                            pixelIconSize: 14

                            pixelArt: !Theme.m3Expressive
                            color: Theme.accent
                        }

                        Item {
                            id: eventEditButton
                            implicitWidth: 24
                            implicitHeight: 24
                            activeFocusOnTab: true
                            property bool keyboardFocused: false

                            Rectangle {
                                anchors.fill: parent
                                radius: width / 2
                                color: editMouse.containsMouse || eventEditButton.activeFocus
                                    || eventEditButton.keyboardFocused
                                    ? Theme.hover : "transparent"
                            }

                            PixelGlyph {
                                anchors.centerIn: parent
                                glyph: "󰏫"
                                fontFamily: Theme.iconFont
                                pixelSize: 11

                                pixelIconSize: 15

                                pixelArt: !Theme.m3Expressive
                                color: Theme.subtext
                            }

                            MouseArea {
                                id: editMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    SoundFX.button();
                                    root.editEventRequested(root.dateKey, eventRow.ev.id);
                                }
                            }

                            function keyboardActivate() {
                                SoundFX.enter();
                                root.editEventRequested(root.dateKey, eventRow.ev.id);
                            }

                            FocusRing {
                                focused: eventEditButton.activeFocus
                                    || eventEditButton.keyboardFocused
                                baseRadius: width / 2
                                ringColor: Theme.accent
                                m3Expressive: Theme.m3Expressive
                                ringInset: 0
                            }
                        }

                        Item {
                            id: eventDeleteButton
                            implicitWidth: 24
                            implicitHeight: 24
                            activeFocusOnTab: true
                            property bool keyboardFocused: false

                            Rectangle {
                                anchors.fill: parent
                                radius: width / 2
                                color: deleteMouse.containsMouse
                                    || eventDeleteButton.activeFocus
                                    || eventDeleteButton.keyboardFocused
                                    ? Theme.withAlpha(Theme.red, 0.16) : "transparent"
                            }

                            PixelGlyph {
                                anchors.centerIn: parent
                                glyph: "󰆴"
                                fontFamily: Theme.iconFont
                                pixelSize: 11

                                pixelIconSize: 15

                                pixelArt: !Theme.m3Expressive
                                color: deleteMouse.containsMouse
                                    || eventDeleteButton.activeFocus
                                    || eventDeleteButton.keyboardFocused
                                    ? Theme.red : Theme.subtext
                            }

                            MouseArea {
                                id: deleteMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    SoundFX.button();
                                    root.store.deleteEvent(eventRow.ev.id);
                                }
                            }

                            function keyboardActivate() {
                                if (root.store) {
                                    SoundFX.enter();
                                    root.store.deleteEvent(eventRow.ev.id);
                                }
                            }

                            FocusRing {
                                focused: eventDeleteButton.activeFocus
                                    || eventDeleteButton.keyboardFocused
                                baseRadius: width / 2
                                ringColor: Theme.red
                                m3Expressive: Theme.m3Expressive
                                ringInset: 0
                            }
                        }
                    }
                }
            }

            PillButton {
                Layout.fillWidth: true
                icon: "󰐕"
                label: "Add event"
                onClicked: root.newEventRequested(root.dateKey)
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Text {
                    Layout.fillWidth: true
                    text: "Mark date"
                    font.family: Theme.mono
                    font.pixelSize: 10
                    color: Theme.subtext
                }

                ToggleSwitch {
                    autoToggle: false
                    checked: root.dayMark !== null
                    onToggled: function (checked) { root.setMarkEnabled(checked); }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Text {
                    text: "Tag"
                    font.family: Theme.mono
                    font.pixelSize: 9
                    color: Theme.dim
                }

                Repeater {
                    model: root.store ? root.store.colorKeys : []

                    Rectangle {
                        required property string modelData

                        activeFocusOnTab: true
                        property bool keyboardFocused: false
                        readonly property bool selected: {
                            const revision = root.storeRevision;
                            return root.dayMark !== null
                                ? root.dayMark.color === modelData
                                : root.markColor === modelData;
                        }
                        readonly property color swatch: {
                            const revision = root.storeRevision;
                            const themeTick = root.themeRevision;
                            return root.store
                                ? root.store.resolveColor(modelData) : Theme.accent;
                        }

                        Layout.preferredWidth: 19
                        Layout.preferredHeight: 19
                        radius: Theme.m3Expressive
                            ? (selected ? 5.5 : (tagMouse.containsPress ? 4 : 9.5))
                            : 9.5
                        color: swatch
                        border.width: selected || tagMouse.containsMouse
                            || activeFocus || keyboardFocused ? 2 : 1
                        border.color: activeFocus || keyboardFocused
                            ? Theme.accent
                            : (selected ? Theme.text : Theme.withAlpha(Theme.border, 0.8))
                        scale: tagMouse.containsPress
                            ? Theme.m3ePressScale
                            : (tagMouse.containsMouse
                                ? (Theme.m3Expressive ? 1.12 : 1.08) : 1)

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
                            NumberAnimation {
                                duration: Theme.m3Expressive ? Theme.m3eSpringFast : Theme.motionFast
                                easing.type: Theme.m3Expressive ? Theme.springEasing : Easing.OutCubic
                                easing.overshoot: Theme.m3eOvershootBounce
                            }
                        }

                        MouseArea {
                            id: tagMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                SoundFX.radio();
                                root.chooseMarkColor(parent.modelData);
                            }
                        }

                        function keyboardActivate() {
                            SoundFX.radio();
                            root.chooseMarkColor(modelData);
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
                    color: root.reminderOn ? Theme.accent : Theme.dim
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    spacing: 0

                    Text {
                        Layout.fillWidth: true
                        text: "Date reminders"
                        font.family: Theme.mono
                        font.pixelSize: 10
                        color: Theme.text
                    }

                    Text {
                        Layout.fillWidth: true
                        text: "Notify for events on this date"
                        font.family: Theme.mono
                        font.pixelSize: 8
                        color: Theme.subtext
                        elide: Text.ElideRight
                    }
                }

                ToggleSwitch {
                    autoToggle: false
                    checked: root.reminderOn
                    onToggled: function (checked) {
                        if (root.store)
                            root.store.setDateReminder(root.dateKey, checked);
                    }
                }
            }
        }
    }
}
