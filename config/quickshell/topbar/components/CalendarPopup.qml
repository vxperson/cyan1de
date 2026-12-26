import QtQuick
import QtQuick.Layouts
import Quickshell
import "shared"

PopupWindow {
    id: popup


    property var bar
    property Item target
    property var store: null
    property date viewMonth: new Date()
    property alias popupSurface: surface

    readonly property int viewYear: viewMonth.getFullYear()
    readonly property int viewMonthIndex: viewMonth.getMonth()
    readonly property int daysInMonth: new Date(viewYear, viewMonthIndex + 1, 0).getDate()
    readonly property int firstDayOffset: (new Date(viewYear, viewMonthIndex, 1).getDay() + 6) % 7
    readonly property int weeksInMonth: Math.max(4,
        Math.ceil((firstDayOffset + daysInMonth) / 7))
    readonly property int dayCellCount: weeksInMonth * 7

    // Month-change reveal is animated around the grid while the layout stays
    // anchored in place.
    property real monthSlide: 0
    property real monthOpacity: 1

    // Right-hand slot swaps between NotificationHistory, the event editor and
    // the recurring timetable setup (mutually exclusive secondary modes).
    property bool eventEditorOpen: false
    property bool timetableOpen: false

    // Unified layouts connect the calendar to the bar. The extra window size
    // on the shared edge holds the concave corners that curve into the bar.
    readonly property bool attached: bar !== null && bar !== undefined
        && Theme.barUnifiedLayout
    readonly property int filletRadius: popup.attached
        ? Math.max(0, Theme.panelRadius) : 0
    readonly property bool horizontalAttach: bar ? !bar.vertical : true

    implicitWidth: Math.max(700, Theme.calendarWidth)
        + (popup.attached && popup.horizontalAttach
            ? popup.filletRadius * 2 : 0)
    // Fixed so the popup height stays stable while its contents load.
    implicitHeight: 520 + (popup.attached && !popup.horizontalAttach
        ? popup.filletRadius * 2 : 0)
    color: "transparent"
    visible: false

    anchor.window: bar
    anchor.rect.x: bar ? bar.popupX(target, width, "center") : 0
    anchor.rect.y: bar ? bar.popupY(target, height, "center") : 0

    function open() {
        // Re-apply the anchor from the current layout. mapToItem() inside
        // popupX() has no change notification, so a popup opened before the bar
        // settles can stay anchored at the minimum (8) for the whole session.
        if (bar) {
            const clock = target || bar.elementButton("clock");
            if (clock && target !== clock)
                target = clock;
            const w = implicitWidth > 0 ? implicitWidth : width;
            const h = implicitHeight > 0 ? implicitHeight : height;
            anchor.rect.x = bar.popupX(clock, w, "center");
            anchor.rect.y = bar.popupY(clock, h, "center");
        }
        surface.open();
    }
    function close() { surface.close(); }

    onVisibleChanged: {
        if (!visible) {
            if (dateMenu && dateMenu.opened)
                dateMenu.closeMenu();
            if (upcomingDropdown && upcomingDropdown.opened)
                upcomingDropdown.closeMenu();
            if (popup.eventEditorOpen)
                popup.closeEventEditor();
            if (popup.timetableOpen)
                popup.closeTimetableSetup();
            if (rightSlotViewport)
                rightSlotViewport.resetImmediately();
            surface.reset();
        }
    }

    function closeDateMenu() {
        if (dateMenu && dateMenu.opened)
            dateMenu.closeMenu();
        if (surface && surface.keyboardScope === dateMenu)
            surface.setKeyboardScope(null);
    }

    function closeUpcomingDropdown() {
        if (upcomingDropdown && upcomingDropdown.opened)
            upcomingDropdown.closeMenu();
        if (surface && surface.keyboardScope === upcomingDropdown)
            surface.setKeyboardScope(null);
    }

    function focusDayIndex(index) {
        if (index < 0 || index >= dayRepeater.count)
            return;
        const cell = dayRepeater.itemAt(index);
        if (cell && cell.hasDay) {
            surface.showFocusOutline = true;
            surface.focusItem(cell);
        }
    }

    function focusDate(date) {
        if (!date || isNaN(date.getTime()))
            return;
        const targetMonth = new Date(date.getFullYear(), date.getMonth(), 1);
        const direction = (targetMonth.getFullYear() * 12 + targetMonth.getMonth())
            - (popup.viewYear * 12 + popup.viewMonthIndex);
        if (direction !== 0) {
            popup.viewMonth = targetMonth;
            popup.animateMonthSwitch(direction > 0 ? 1 : -1);
        }
        const offset = (new Date(date.getFullYear(), date.getMonth(), 1).getDay() + 6) % 7;
        const cellIndex = offset + date.getDate() - 1;
        Qt.callLater(function () { popup.focusDayIndex(cellIndex); });
    }

    function handleEscape() {
        if (dateMenu && dateMenu.opened) {
            SoundFX.button();
            closeDateMenu();
            return true;
        }
        if (upcomingDropdown && upcomingDropdown.opened) {
            SoundFX.button();
            closeUpcomingDropdown();
            return true;
        }
        if (popup.eventEditorOpen) {
            SoundFX.button();
            closeEventEditor();
            return true;
        }
        if (popup.timetableOpen) {
            SoundFX.button();
            closeTimetableSetup();
            return true;
        }
        return false;
    }

    function closeEventEditor() {
        if (eventEditor)
            eventEditor.clearFocus();
        popup.eventEditorOpen = false;
    }

    function closeTimetableSetup() {
        if (timetableSetup)
            timetableSetup.clearFocus();
        popup.timetableOpen = false;
    }

    function toggleTimetableSetup() {
        if (!popup.store)
            return;
        if (popup.timetableOpen) {
            SoundFX.button();
            popup.closeTimetableSetup();
            return;
        }
        if (popup.eventEditorOpen)
            popup.closeEventEditor();
        popup.closeDateMenu();
        popup.closeUpcomingDropdown();
        popup.timetableOpen = true;
        SoundFX.timetable();
        if (timetableSetup)
            timetableSetup.openSetup();
    }

    function openTimetableSetupForDate(dateKey, entryId) {
        if (!popup.store)
            return;
        if (popup.eventEditorOpen)
            popup.closeEventEditor();
        popup.closeDateMenu();
        popup.closeUpcomingDropdown();
        const targetDate = popup.store.parseDateKey(dateKey);
        const entry = entryId
            ? popup.store.timetableEntryById(entryId) : null;
        if (targetDate) {
            const targetMonth = new Date(targetDate.getFullYear(),
                targetDate.getMonth(), 1);
            if (targetMonth.getFullYear() !== popup.viewYear
                || targetMonth.getMonth() !== popup.viewMonthIndex) {
                const direction = (targetMonth.getFullYear() * 12
                    + targetMonth.getMonth())
                    - (popup.viewYear * 12 + popup.viewMonthIndex);
                popup.viewMonth = targetMonth;
                popup.animateMonthSwitch(direction > 0 ? 1 : -1);
            }
        }
        popup.timetableOpen = true;
        SoundFX.timetable();
        if (!timetableSetup)
            return;
        if (entry) {
            timetableSetup.openEditForWeekday(entry.weekday, entry.id);
        } else if (targetDate) {
            timetableSetup.selectWeekday(popup.store.weekdayIndexForDate(
                targetDate));
        } else {
            timetableSetup.openSetup();
        }
    }

    function activateUpcoming(dateKey, eventId) {
        popup.openEventEditorForDate(dateKey, eventId);
    }

    function openEventEditorForDate(dateKey, editId) {
        if (!popup.store)
            return;
        if (!editId && !popup.store.parseDateKey(dateKey))
            return;
        popup.closeDateMenu();
        popup.closeUpcomingDropdown();
        if (popup.timetableOpen) {
            if (timetableSetup)
                timetableSetup.clearFocus();
            popup.timetableOpen = false;
        }
        const event = editId ? popup.store.eventById(editId) : null;
        const targetKey = event ? event.date : dateKey;
        const targetDate = popup.store.parseDateKey(targetKey);
        if (targetDate) {
            const targetMonth = new Date(targetDate.getFullYear(),
                targetDate.getMonth(), 1);
            if (targetMonth.getFullYear() !== popup.viewYear
                || targetMonth.getMonth() !== popup.viewMonthIndex) {
                const direction = (targetMonth.getFullYear() * 12
                    + targetMonth.getMonth())
                    - (popup.viewYear * 12 + popup.viewMonthIndex);
                popup.viewMonth = targetMonth;
                popup.animateMonthSwitch(direction > 0 ? 1 : -1);
            }
        }
        popup.eventEditorOpen = true;
        if (event)
            eventEditor.openEdit(event.id);
        else
            eventEditor.openNew(targetKey);
    }

    function animateMonthSwitch(direction) {
        if (Theme.motionOff) {
            monthSlide = 0;
            monthOpacity = 1;
            return;
        }
        monthSlide = direction * (Theme.m3Expressive ? 12 : 6);
        monthOpacity = Theme.m3Expressive ? 0.25 : 0.55;
        monthSwitchAnim.restart();
    }

    function shiftMonth(delta) {
        popup.closeDateMenu();
        popup.closeUpcomingDropdown();
        viewMonth = new Date(viewYear, viewMonthIndex + delta, 1);
        popup.animateMonthSwitch(delta);
    }

    function resetMonth() {
        popup.closeDateMenu();
        popup.closeUpcomingDropdown();
        const next = new Date(clock.date.getFullYear(), clock.date.getMonth(), 1);
        const changed = next.getFullYear() !== popup.viewYear
            || next.getMonth() !== popup.viewMonthIndex;
        viewMonth = next;
        if (changed && popup.visible)
            popup.animateMonthSwitch(0);
    }

    function toggleUpcomingDropdown() {
        if (!popup.store || !upcomingCard || !upcomingDropdown
            || !upcomingDropdownOverlay)
            return;
        if (upcomingDropdown.opened) {
            upcomingDropdown.closeMenu();
            return;
        }
        if (upcomingCard.upcomingCount === 0)
            return;
        popup.closeDateMenu();
        const p = upcomingCard.mapToItem(upcomingDropdownOverlay, 0, 0);
        upcomingDropdown.openFor(p.x, p.y, upcomingCard.width,
            upcomingCard.height, upcomingDropdownOverlay.width,
            upcomingDropdownOverlay.height);
        surface.setKeyboardScope(upcomingDropdown);
    }

    function formatDateKey(value) {
        const date = value instanceof Date ? value : new Date(value);
        if (isNaN(date.getTime()))
            return "";
        if (popup.store)
            return popup.store.dateKeyFromDate(date);
        const pad = function (n) { return (n < 10 ? "0" : "") + n; };
        return date.getFullYear() + "-" + pad(date.getMonth() + 1)
            + "-" + pad(date.getDate());
    }

    function openDateMenuForDate(dateKey, editId) {
        if (!popup.store || !dateMenuOverlay || !dayGrid)
            return;
        popup.closeUpcomingDropdown();
        SoundFX.button();
        if (editId && String(editId).length > 0) {
            popup.openEventEditorForDate(dateKey, editId);
            return;
        }
        if (popup.eventEditorOpen)
            popup.closeEventEditor();
        if (popup.timetableOpen)
            popup.closeTimetableSetup();
        const targetDate = popup.store.parseDateKey(dateKey);
        if (!targetDate)
            return;
        const targetMonth = new Date(targetDate.getFullYear(),
            targetDate.getMonth(), 1);
        let direction = 0;
        if (targetMonth.getFullYear() !== popup.viewYear
            || targetMonth.getMonth() !== popup.viewMonthIndex) {
            direction = (targetMonth.getFullYear() * 12 + targetMonth.getMonth())
                - (popup.viewYear * 12 + popup.viewMonthIndex);
            popup.viewMonth = targetMonth;
        }

        const offset = (new Date(targetDate.getFullYear(),
            targetDate.getMonth(), 1).getDay() + 6) % 7;
        const cellIndex = offset + targetDate.getDate() - 1;
        const column = cellIndex % 7;
        const row = Math.floor(cellIndex / 7);
        const gridOrigin = dayGrid.mapToItem(dateMenuOverlay, 0, 0);
        const ax = gridOrigin.x + column * 44;
        const ay = gridOrigin.y + row * 36;
        if (direction !== 0)
            popup.animateMonthSwitch(direction > 0 ? 1 : -1);
        dateMenu.openForKey(dateKey, ax, ay, 42, 34,
            dateMenuOverlay.width, dateMenuOverlay.height);
        surface.setKeyboardScope(dateMenu);
    }

    Component.onCompleted: resetMonth()

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    ParallelAnimation {
        id: monthSwitchAnim

        NumberAnimation {
            target: popup
            property: "monthSlide"
            to: 0
            duration: Theme.m3Expressive
                ? Theme.m3eSpringBase : Theme.motionBase
            easing.type: Theme.m3Expressive
                ? Theme.springEasing : Easing.OutCubic
            easing.overshoot: Theme.m3eOvershootSoft
        }
        NumberAnimation {
            target: popup
            property: "monthOpacity"
            to: 1
            duration: Theme.m3Expressive
                ? Theme.motionBase : Theme.motionFast
            easing.type: Easing.OutCubic
        }
    }

    PopupSurface {
        id: surface
        window: popup
        owner: popup
        anchors.fill: parent
        padding: 18
        keyboardPassthrough: eventEditor.textFocused
            || timetableSetup.textFocused

        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            z: 20

            M3IconBadge {
                visible: Theme.m3Expressive
                Layout.preferredWidth: 40
                Layout.preferredHeight: 40
                Layout.alignment: Qt.AlignVCenter
                glyph: "󰃭"
                kinds: ["cookie", "flower", "scallop", "daisy", "blob"]
                cycleInterval: 5200
                animate: Theme.m3Expressive && surface.reveal > 0.01
                    && !Theme.motionOff
                spinDuration: 38000
                color: Theme.primaryContainer
                line: Theme.withAlpha(Theme.primary, 0.35)
                lineWidth: 1.2
                iconColor: Theme.onPrimaryContainer
                iconSize: 19
                fontFamily: Theme.font
                iconFont: Theme.iconFont
                pixelArt: Theme.pixelIcons
            }

            ColumnLayout {
                spacing: 0

                M3RollingClock {
                    visible: Theme.m3Expressive
                    now: clock.date
                    pixelSize: 42
                    fontWeight: Font.Black
                    fontFamily: Theme.font
                    animate: !Theme.motionOff
                    hourColor: Theme.primary
                    minuteColor: Theme.text
                    pairSpacing: 6
                    digitSpacing: -2
                }

                M3AnimatedText {
                    visible: !Theme.m3Expressive
                    text: Qt.formatDateTime(clock.date, "HH:mm")
                    font.family: Theme.mono
                    font.pixelSize: 40
                    font.weight: Font.Light
                    color: Theme.text
                    m3Expressive: Theme.m3Expressive
                    reducedMotion: Theme.reducedMotion
                    performanceMode: Theme.performanceMode
                }

                M3AnimatedText {
                    text: Qt.formatDateTime(clock.date, "dddd, d MMMM yyyy")
                    font.family: Theme.m3Expressive ? Theme.font : Theme.mono
                    font.pixelSize: Theme.m3Expressive ? 12 : 11
                    font.weight: Theme.m3Expressive ? Font.Medium : Font.Normal
                    color: Theme.subtext
                    m3Expressive: Theme.m3Expressive
                    reducedMotion: Theme.reducedMotion
                    performanceMode: Theme.performanceMode
                }
            }

            TimetableHeaderPill {
                id: timetableHeaderPill
                Layout.fillWidth: true
                Layout.minimumWidth: 140
                Layout.alignment: Qt.AlignVCenter
                Layout.leftMargin: 2
                Layout.rightMargin: 2
                store: popup.store
                now: clock.date
                active: popup.visible
                onActivated: function (dateKey, entryId) {
                    if (popup.timetableOpen) {
                        SoundFX.button();
                        popup.closeTimetableSetup();
                        return;
                    }
                    popup.openTimetableSetupForDate(dateKey, entryId);
                }
                onSetupRequested: popup.toggleTimetableSetup()
            }

            UpcomingEventCard {
                id: upcomingCard
                Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                Layout.rightMargin: 5
                store: popup.store
                now: clock.date
                active: popup.visible
                dropdownOpen: upcomingDropdown.opened
                onDropdownToggleRequested: popup.toggleUpcomingDropdown()
                onActivated: function (dateKey, eventId) {
                    popup.activateUpcoming(dateKey, eventId);
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: Theme.border
        }

        // Media can sit above or below the calendar. The header and divider
        // above always stay first.
        Item {
            id: mediaTopSlot
            Layout.fillWidth: true
            implicitHeight: Theme.calendarMedia
                && Theme.calendarMediaPosition === "top"
                ? mediaControls.implicitHeight : 0
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 0
            layoutDirection: Theme.calendarNotificationsSide === "left"
                ? Qt.RightToLeft : Qt.LeftToRight

            ColumnLayout {
                Layout.alignment: Qt.AlignTop
                Layout.preferredWidth: 306
                Layout.maximumWidth: 306
                Layout.rightMargin: Theme.calendarNotifications ? 14 : 0
                spacing: 10

                ColumnLayout {
                    id: calendarBody

                    Layout.fillWidth: true
                    spacing: 10
                    opacity: popup.monthOpacity
                    transform: Translate { x: popup.monthSlide }

                    RowLayout {
                        Layout.fillWidth: true

                        M3AnimatedText {
                            text: Qt.formatDate(popup.viewMonth, "MMMM yyyy")
                            font.family: Theme.mono
                            font.pixelSize: Theme.m3Expressive ? 14 : 13
                            font.weight: Font.DemiBold
                            color: Theme.text
                            m3Expressive: Theme.m3Expressive
                            reducedMotion: Theme.reducedMotion
                            performanceMode: Theme.performanceMode
                        }

                        Item { Layout.fillWidth: true }

                        PillButton {
                            label: "Today"
                            onClicked: popup.resetMonth()
                        }

                        CalendarMonthArrow {
                            direction: -1
                            glyph: "󰅁"
                            onActivated: popup.shiftMonth(-1)
                        }

                        CalendarMonthArrow {
                            direction: 1
                            glyph: "󰅂"
                            onActivated: popup.shiftMonth(1)
                        }
                    }

                Row {
                    spacing: 2

                    Repeater {
                        model: ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"]

                        Text {
                            required property string modelData
                            width: 42
                            horizontalAlignment: Text.AlignHCenter
                            text: modelData
                            font.family: Theme.mono
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                            color: Theme.dim
                        }
                    }
                }

                Grid {
                    id: dayGrid
                    columns: 7
                    spacing: 2

                    Repeater {
                        id: dayRepeater
                        model: popup.dayCellCount

                        Item {
                            id: dayCell
                            required property int index

                            readonly property int day: index - popup.firstDayOffset + 1
                            readonly property bool hasDay: day >= 1
                                && day <= popup.daysInMonth
                            readonly property date cellDate: new Date(popup.viewYear,
                                popup.viewMonthIndex, dayCell.day)
                            readonly property string dateKey: dayCell.hasDay
                                ? popup.formatDateKey(dayCell.cellDate) : ""
                            readonly property bool isToday: dayCell.hasDay
                                && dayCell.day === clock.date.getDate()
                                && popup.viewMonthIndex === clock.date.getMonth()
                                && popup.viewYear === clock.date.getFullYear()
                            readonly property int storeRevision: popup.store
                                ? popup.store.revision : 0
                            readonly property int themeRevision: (Theme.m3Expressive ? 1 : 0)
                                + (Theme.lightMode ? 2 : 0)
                            readonly property var dayEvents: {
                                const revision = dayCell.storeRevision;
                                if (!popup.store || !dayCell.hasDay)
                                    return [];
                                return popup.store.eventsForDate(dayCell.dateKey);
                            }
                            readonly property var dayMark: {
                                const revision = dayCell.storeRevision;
                                if (!popup.store || !dayCell.hasDay)
                                    return null;
                                return popup.store.markForDate(dayCell.dateKey);
                            }
                            readonly property bool hasMark: dayCell.dayMark !== null
                            readonly property bool hasEvents: dayCell.dayEvents.length > 0
                            readonly property color markerColor: {
                                const revision = dayCell.storeRevision;
                                const themeTick = dayCell.themeRevision;
                                if (!popup.store || !dayCell.dayMark)
                                    return Theme.accent;
                                return popup.store.resolveColor(dayCell.dayMark.color);
                            }
                            readonly property var dotColors: {
                                const revision = dayCell.storeRevision;
                                const themeTick = dayCell.themeRevision;
                                if (!popup.store)
                                    return [];
                                const list = dayCell.dayEvents;
                                const out = [];
                                for (let i = 0; i < list.length && i < 3; i++)
                                    out.push(popup.store.resolveColor(list[i].color));
                                return out;
                            }

                            width: 42
                            height: 34
                            activeFocusOnTab: dayCell.hasDay
                            property bool keyboardFocused: false

                            function keyboardActivate() {
                                if (dayCell.hasDay)
                                    popup.openDateMenuForDate(dayCell.dateKey, "");
                            }

                            function keyboardKey(event) {
                                if (!dayCell.hasDay)
                                    return false;
                                const plain = !(event.modifiers & (Qt.ControlModifier
                                    | Qt.AltModifier | Qt.MetaModifier));
                                let key = event.key;
                                if (plain && key === Qt.Key_J) key = Qt.Key_Down;
                                else if (plain && key === Qt.Key_K) key = Qt.Key_Up;
                                else if (plain && key === Qt.Key_H) key = Qt.Key_Left;
                                else if (plain && key === Qt.Key_L) key = Qt.Key_Right;

                                if (key === Qt.Key_Left || key === Qt.Key_Right
                                        || key === Qt.Key_Up || key === Qt.Key_Down) {
                                    const delta = key === Qt.Key_Left ? -1
                                        : (key === Qt.Key_Right ? 1
                                            : (key === Qt.Key_Up ? -7 : 7));
                                    popup.focusDate(new Date(popup.viewYear,
                                        popup.viewMonthIndex, dayCell.day + delta));
                                    return true;
                                }
                                if (event.key === Qt.Key_PageUp
                                        || event.key === Qt.Key_PageDown) {
                                    const monthDelta = event.key === Qt.Key_PageUp ? -1 : 1;
                                    const targetMonth = new Date(popup.viewYear,
                                        popup.viewMonthIndex + monthDelta, 1);
                                    const lastDay = new Date(targetMonth.getFullYear(),
                                        targetMonth.getMonth() + 1, 0).getDate();
                                    popup.focusDate(new Date(targetMonth.getFullYear(),
                                        targetMonth.getMonth(),
                                        Math.min(dayCell.day, lastDay)));
                                    return true;
                                }
                                if (event.key === Qt.Key_Home) {
                                    popup.focusDate(new Date(popup.viewYear,
                                        popup.viewMonthIndex, 1));
                                    return true;
                                }
                                if (event.key === Qt.Key_End) {
                                    popup.focusDate(new Date(popup.viewYear,
                                        popup.viewMonthIndex, popup.daysInMonth));
                                    return true;
                                }
                                if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter
                                        || event.key === Qt.Key_Space) {
                                    dayCell.keyboardActivate();
                                    return true;
                                }
                                return false;
                            }

                            Keys.onPressed: function (event) {
                                if (keyboardKey(event))
                                    event.accepted = true;
                            }

                            FocusRing {
                                focused: dayCell.activeFocus || dayCell.keyboardFocused
                                baseRadius: Theme.m3Expressive ? 10 : 8
                                ringColor: Theme.accent
                                m3Expressive: Theme.m3Expressive
                                ringInset: 0
                                pill: false
                            }

                            Rectangle {
                                visible: dayCell.hasDay
                                anchors.centerIn: parent
                                width: 32
                                height: 28
                                radius: Theme.m3Expressive
                                    ? (dayCell.isToday || dayMouse.containsPress
                                        ? height / 2 : 10)
                                    : Theme.controlRadius
                                color: dayCell.isToday
                                    ? Theme.active
                                    : ((dayMouse.containsMouse || dayCell.activeFocus
                                            || dayCell.keyboardFocused)
                                        ? Theme.hover
                                        : (dayCell.hasMark
                                            ? Theme.withAlpha(dayCell.markerColor, 0.14)
                                            : "transparent"))
                                border.width: dayCell.isToday ? 1.4
                                    : (dayCell.hasMark ? 1.4 : 0)
                                border.color: dayCell.isToday
                                    ? (dayCell.hasMark
                                        ? dayCell.markerColor : Theme.accent)
                                    : (dayCell.hasMark
                                        ? dayCell.markerColor : "transparent")
                                scale: dayMouse.containsPress
                                    ? Theme.m3ePressScale
                                    : (dayCell.isToday
                                        ? (Theme.m3Expressive ? 1.09 : 1.06)
                                        : (dayMouse.containsMouse
                                            ? (Theme.m3Expressive ? 1.05 : 1.03) : 1))

                                Behavior on radius {
                                    enabled: Theme.m3Expressive && !Theme.motionOff
                                    NumberAnimation {
                                        duration: Theme.m3eMorphDuration
                                        easing.type: Theme.springEasing
                                        easing.overshoot: Theme.m3eMorphOvershoot
                                    }
                                }
                                Behavior on color { ColorAnimation { duration: Theme.motionFast } }
                                Behavior on border.width {
                                    NumberAnimation { duration: Theme.motionFast }
                                }
                                Behavior on border.color {
                                    ColorAnimation { duration: Theme.motionFast }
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
                            }

                            Text {
                                visible: dayCell.hasDay
                                anchors.centerIn: parent
                                text: dayCell.day
                                font.family: Theme.mono
                                font.pixelSize: 12
                                color: dayCell.isToday
                                    ? Theme.accent
                                    : (dayMouse.containsMouse ? Theme.accentSoft : Theme.text)

                                Behavior on color { ColorAnimation { duration: Theme.motionFast } }
                            }

                            Row {
                                anchors.horizontalCenter: parent.horizontalCenter
                                anchors.bottom: parent.bottom
                                anchors.bottomMargin: 1
                                spacing: 2
                                visible: dayCell.hasEvents

                                Repeater {
                                    model: dayCell.dotColors

                                    Rectangle {
                                        required property var modelData

                                        width: 4
                                        height: 4
                                        radius: 2
                                        color: modelData
                                    }
                                }
                            }

                            MouseArea {
                                id: dayMouse
                                anchors.fill: parent
                                acceptedButtons: Qt.LeftButton
                                enabled: dayCell.hasDay
                                hoverEnabled: dayCell.hasDay
                                cursorShape: dayCell.hasDay
                                    ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked:
                                    popup.openDateMenuForDate(dayCell.dateKey, "")
                            }
                        }
                    }
                }
            }
            }

            Rectangle {
                Layout.preferredWidth: 1
                Layout.fillHeight: true
                color: Theme.border
                visible: Theme.calendarNotifications || popup.eventEditorOpen
                    || popup.timetableOpen
            }

            // Notifications, the event editor and Timetable Setup share one
            // clipped viewport. Every pane rests at the exact horizontal and
            // vertical center of the right-hand slot; the slide is a transient
            // offset that resets to 0 once the swap finishes. Event editor and
            // timetable are mutually exclusive secondary modes.
            Item {
                id: rightSlotViewport

                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.alignment: Qt.AlignTop
                Layout.preferredHeight: Math.max(history.implicitHeight,
                    Math.max(eventEditor.implicitHeight,
                        timetableSetup.implicitHeight))
                visible: Theme.calendarNotifications || popup.eventEditorOpen
                    || popup.timetableOpen
                clip: true

                property bool showingSecondary: popup.eventEditorOpen
                    || popup.timetableOpen
                property bool notificationVisible: Theme.calendarNotifications
                property bool secondaryVisible: false
                property bool swapping: false
                property bool secondaryUsesTimetable: false
                property real notificationOffset: 0
                property real secondaryOffset: 0
                property real notificationOpacity: 1
                property real secondaryOpacity: 0

                readonly property real paneWidth: Math.min(280, width)
                readonly property real paneX: Math.max(0, (width - paneWidth) / 2)
                readonly property real notificationHeight: history.implicitHeight
                readonly property real secondaryHeight:
                    rightSlotViewport.secondaryUsesTimetable
                        ? Math.max(timetableSetup.implicitHeight, 1)
                        : Math.max(eventEditor.implicitHeight, 1)
                readonly property real notificationY: Math.max(0,
                    (height - notificationHeight) / 2)
                readonly property real secondaryY: Math.max(0,
                    (height - secondaryHeight) / 2)
                readonly property int swapDuration: Theme.motionOff ? 1
                    : (Theme.m3Expressive
                        ? Theme.motionSpringBase : Theme.motionBase)
                readonly property int fadeDuration: Theme.motionOff ? 1
                    : (Theme.m3Expressive
                        ? Theme.motionBase : Theme.motionFast)

                function stopAnimations() {
                    openSwapAnim.stop();
                    closeSwapAnim.stop();
                }

                function resetImmediately() {
                    rightSlotViewport.stopAnimations();
                    rightSlotViewport.swapping = false;
                    rightSlotViewport.secondaryUsesTimetable =
                        popup.timetableOpen;
                    rightSlotViewport.notificationOffset = 0;
                    rightSlotViewport.secondaryOffset = 0;
                    rightSlotViewport.notificationOpacity =
                        rightSlotViewport.showingSecondary ? 0 : 1;
                    rightSlotViewport.secondaryOpacity =
                        rightSlotViewport.showingSecondary ? 1 : 0;
                    rightSlotViewport.notificationVisible =
                        Theme.calendarNotifications
                        && !rightSlotViewport.showingSecondary;
                    rightSlotViewport.secondaryVisible =
                        rightSlotViewport.showingSecondary;
                }

                function runSwap(animate) {
                    rightSlotViewport.stopAnimations();
                    if (rightSlotViewport.showingSecondary)
                        rightSlotViewport.secondaryUsesTimetable =
                            popup.timetableOpen;
                    if (!animate || Theme.motionOff) {
                        rightSlotViewport.resetImmediately();
                        return;
                    }
                    rightSlotViewport.notificationVisible = true;
                    rightSlotViewport.secondaryVisible = true;
                    rightSlotViewport.swapping = true;
                    if (rightSlotViewport.showingSecondary) {
                        rightSlotViewport.notificationOffset = 0;
                        rightSlotViewport.secondaryOffset =
                            rightSlotViewport.paneWidth;
                        rightSlotViewport.notificationOpacity = 1;
                        rightSlotViewport.secondaryOpacity = 0;
                        openSwapAnim.restart();
                    } else {
                        rightSlotViewport.notificationOffset =
                            -rightSlotViewport.paneWidth;
                        rightSlotViewport.secondaryOffset = 0;
                        rightSlotViewport.notificationOpacity = 0;
                        rightSlotViewport.secondaryOpacity = 1;
                        closeSwapAnim.restart();
                    }
                }

                function finishSwap() {
                    rightSlotViewport.swapping = false;
                    if (rightSlotViewport.showingSecondary) {
                        rightSlotViewport.notificationVisible = false;
                        rightSlotViewport.notificationOffset = 0;
                        rightSlotViewport.notificationOpacity = 0;
                        rightSlotViewport.secondaryOffset = 0;
                        rightSlotViewport.secondaryOpacity = 1;
                    } else {
                        rightSlotViewport.secondaryVisible = false;
                        rightSlotViewport.secondaryOffset = 0;
                        rightSlotViewport.secondaryOpacity = 0;
                        rightSlotViewport.notificationVisible =
                            Theme.calendarNotifications;
                        rightSlotViewport.notificationOffset = 0;
                        rightSlotViewport.notificationOpacity =
                            Theme.calendarNotifications ? 1 : 0;
                    }
                }

                onShowingSecondaryChanged: rightSlotViewport.runSwap(true)
                onWidthChanged: if (!rightSlotViewport.swapping)
                    rightSlotViewport.resetImmediately()
                Component.onCompleted: rightSlotViewport.resetImmediately()

                ParallelAnimation {
                    id: openSwapAnim

                    NumberAnimation {
                        target: rightSlotViewport
                        property: "notificationOffset"
                        to: -rightSlotViewport.paneWidth
                        duration: rightSlotViewport.swapDuration
                        easing.type: Theme.m3Expressive
                            ? Theme.springEasing : Easing.OutCubic
                        easing.overshoot: Theme.m3Expressive ? 1.015 : 1.0
                    }
                    NumberAnimation {
                        target: rightSlotViewport
                        property: "secondaryOffset"
                        to: 0
                        duration: rightSlotViewport.swapDuration
                        easing.type: Theme.m3Expressive
                            ? Theme.springEasing : Easing.OutCubic
                        easing.overshoot: Theme.m3Expressive ? 1.015 : 1.0
                    }
                    NumberAnimation {
                        target: rightSlotViewport
                        property: "notificationOpacity"
                        to: 0
                        duration: rightSlotViewport.fadeDuration
                        easing.type: Easing.OutCubic
                    }
                    NumberAnimation {
                        target: rightSlotViewport
                        property: "secondaryOpacity"
                        to: 1
                        duration: rightSlotViewport.fadeDuration
                        easing.type: Easing.OutCubic
                    }
                    onFinished: rightSlotViewport.finishSwap()
                }

                ParallelAnimation {
                    id: closeSwapAnim

                    NumberAnimation {
                        target: rightSlotViewport
                        property: "notificationOffset"
                        to: 0
                        duration: rightSlotViewport.swapDuration
                        easing.type: Theme.m3Expressive
                            ? Theme.springEasing : Easing.OutCubic
                        easing.overshoot: Theme.m3Expressive ? 1.015 : 1.0
                    }
                    NumberAnimation {
                        target: rightSlotViewport
                        property: "secondaryOffset"
                        to: rightSlotViewport.paneWidth
                        duration: rightSlotViewport.swapDuration
                        easing.type: Theme.m3Expressive
                            ? Theme.springEasing : Easing.OutCubic
                        easing.overshoot: Theme.m3Expressive ? 1.015 : 1.0
                    }
                    NumberAnimation {
                        target: rightSlotViewport
                        property: "notificationOpacity"
                        to: Theme.calendarNotifications ? 1 : 0
                        duration: rightSlotViewport.fadeDuration
                        easing.type: Easing.OutCubic
                    }
                    NumberAnimation {
                        target: rightSlotViewport
                        property: "secondaryOpacity"
                        to: 0
                        duration: rightSlotViewport.fadeDuration
                        easing.type: Easing.OutCubic
                    }
                    onFinished: rightSlotViewport.finishSwap()
                }

                Item {
                    id: notificationPane

                    x: rightSlotViewport.paneX + rightSlotViewport.notificationOffset
                    y: rightSlotViewport.notificationY
                    width: rightSlotViewport.paneWidth
                    height: rightSlotViewport.notificationHeight
                    visible: Theme.calendarNotifications
                        && rightSlotViewport.notificationVisible
                    enabled: Theme.calendarNotifications
                        && rightSlotViewport.notificationVisible
                        && !rightSlotViewport.swapping
                        && !rightSlotViewport.showingSecondary
                        && rightSlotViewport.notificationOffset === 0
                    opacity: rightSlotViewport.notificationOpacity

                    NotificationHistory {
                        id: history
                        active: popup.visible
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        height: implicitHeight
                        visible: Theme.calendarNotifications
                    }
                }

                Item {
                    id: secondaryPane

                    x: rightSlotViewport.paneX + rightSlotViewport.secondaryOffset
                    y: rightSlotViewport.secondaryY
                    width: rightSlotViewport.paneWidth
                    height: rightSlotViewport.secondaryHeight
                    visible: rightSlotViewport.secondaryVisible
                    enabled: rightSlotViewport.secondaryVisible
                        && !rightSlotViewport.swapping
                        && rightSlotViewport.showingSecondary
                        && rightSlotViewport.secondaryOffset === 0
                    opacity: rightSlotViewport.secondaryOpacity

                    CalendarEventEditor {
                        id: eventEditor
                        width: parent.width
                        height: implicitHeight
                        visible: popup.eventEditorOpen
                        enabled: popup.eventEditorOpen
                        store: popup.store
                        onCancelRequested: popup.closeEventEditor()
                        onSaved: popup.closeEventEditor()
                    }

                    TimetableSetup {
                        id: timetableSetup
                        width: parent.width
                        height: implicitHeight
                        visible: popup.timetableOpen
                        enabled: popup.timetableOpen
                        store: popup.store
                        onCloseRequested: popup.closeTimetableSetup()
                    }
                }
            }
        }

        Item {
            id: mediaBottomSlot
            Layout.fillWidth: true
            implicitHeight: Theme.calendarMedia
                && Theme.calendarMediaPosition !== "top"
                ? mediaControls.implicitHeight : 0
        }
    }

    Item {
        id: dateMenuOverlay
        parent: surface
        anchors.fill: parent
        z: 60
        visible: dateMenu.opened || dateMenu.opacity > 0.001

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            enabled: dateMenu.opened
            onClicked: {
                SoundFX.button();
                dateMenu.closeMenu();
            }
        }

        CalendarDateMenu {
            id: dateMenu
            store: popup.store
            onOpenedChanged: {
                if (!dateMenu.opened && surface.keyboardScope === dateMenu)
                    surface.setKeyboardScope(null);
            }
            onNewEventRequested: function (dateKey) {
                popup.openEventEditorForDate(dateKey, "");
            }
            onEditEventRequested: function (dateKey, eventId) {
                popup.openEventEditorForDate(dateKey, eventId);
            }
        }
    }

    Item {
        id: upcomingDropdownOverlay
        parent: surface
        anchors.fill: parent
        z: 58
        visible: upcomingDropdown.opened || upcomingDropdown.opacity > 0.001

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            enabled: upcomingDropdown.opened
            onClicked: {
                SoundFX.button();
                upcomingDropdown.closeMenu();
            }
        }

        UpcomingEventDropdown {
            id: upcomingDropdown
            store: popup.store
            now: clock.date
            onOpenedChanged: {
                if (!upcomingDropdown.opened
                        && surface.keyboardScope === upcomingDropdown)
                    surface.setKeyboardScope(null);
            }
            onActivated: function (dateKey, eventId) {
                upcomingDropdown.closeMenu();
                popup.activateUpcoming(dateKey, eventId);
            }
        }
    }

    MediaControls {
        id: mediaControls
        parent: Theme.calendarMediaPosition === "top"
            ? mediaTopSlot : mediaBottomSlot
        anchors.fill: parent
        active: popup.visible
    }
}
