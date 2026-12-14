import QtQuick
import Quickshell
import Quickshell.Io

// Shared calendar persistence, scheduling and lookup helpers. One instance is
// owned by the topbar shell root so events survive popup closure and reloads.
QtObject {
    id: root

    readonly property string storePath: (Quickshell.env("HOME") || "")
        + "/.config/quickshell/calendar_events.json"
    readonly property var colorKeys: ["accent", "yellow", "green", "red", "mauve"]
    readonly property var notifyBeforeOptions: [0, 5, 10, 15]

    property var events: []
    property var marks: []
    property var reminders: ({})
    property bool ready: false
    property int revision: 0

    property FileView reader: FileView {
        path: root.storePath
        preload: true
        blockLoading: true
        printErrors: false
        onLoadedChanged: if (loaded && !root.ready) root.load()
    }

    property FileView writer: FileView {
        path: root.storePath
        blockWrites: false
        atomicWrites: true
        printErrors: false
    }

    // Plain component timers do tick on Quickshell 0.3.2; the singleton
    // restriction only applies to singleton-owned timers.
    property Timer scheduler: Timer {
        interval: 20000
        repeat: true
        running: true
        triggeredOnStart: true
        onTriggered: root.fireDueEvents()
    }

    Component.onCompleted: {
        if (!root.ready)
            root.load();
        root.fireDueEvents();
    }

    function pad2(value) {
        const n = Math.max(0, Math.floor(Number(value) || 0));
        return (n < 10 ? "0" : "") + n;
    }

    function dateKeyFromDate(date) {
        if (!date || isNaN(date.getTime()))
            return "";
        return date.getFullYear() + "-" + root.pad2(date.getMonth() + 1)
            + "-" + root.pad2(date.getDate());
    }

    function parseDateKey(key) {
        const match = String(key || "").trim().match(/^(\d{4})-(\d{2})-(\d{2})$/);
        if (!match)
            return null;
        const year = Number(match[1]);
        const month = Number(match[2]);
        const day = Number(match[3]);
        const date = new Date(year, month - 1, day);
        if (date.getFullYear() !== year || date.getMonth() !== month - 1
            || date.getDate() !== day)
            return null;
        return date;
    }

    function normalizeDateKey(value) {
        const date = root.parseDateKey(value);
        return date ? root.dateKeyFromDate(date) : "";
    }

    function normalizeTime(value) {
        const match = String(value || "").trim().match(/^(\d{1,2}):(\d{2})$/);
        if (!match)
            return "";
        const hours = Number(match[1]);
        const minutes = Number(match[2]);
        if (hours < 0 || hours > 23 || minutes < 0 || minutes > 59)
            return "";
        return root.pad2(hours) + ":" + root.pad2(minutes);
    }

    function normalizeColor(value) {
        const key = String(value || "");
        return root.colorKeys.indexOf(key) >= 0 ? key : "accent";
    }

    function normalizeBefore(value) {
        const n = Number(value);
        if (!isFinite(n))
            return 0;
        return Math.max(0, Math.min(60, Math.round(n / 5) * 5));
    }

    function makeId() {
        return "evt-" + Date.now().toString(36) + "-"
            + Math.random().toString(36).slice(2, 7);
    }

    function normalizeEvent(raw) {
        if (!raw || typeof raw !== "object")
            return null;
        const date = root.normalizeDateKey(raw.date);
        if (!date)
            return null;
        const allDay = raw.allDay === true;
        let time = root.normalizeTime(raw.time);
        if (!allDay && !time)
            time = "09:00";
        if (allDay)
            time = "";
        const id = typeof raw.id === "string" && raw.id.length > 0
            ? raw.id : root.makeId();
        const title = String(raw.title || "").trim() || "Untitled";
        return {
            id: id,
            date: date,
            title: title,
            time: time,
            allDay: allDay,
            color: root.normalizeColor(raw.color),
            notify: raw.notify === true,
            notifyBefore: root.normalizeBefore(raw.notifyBefore),
            deleteOnTrigger: raw.deleteOnTrigger === true,
            fired: raw.fired === true
        };
    }

    function normalizeMark(raw) {
        if (!raw || typeof raw !== "object")
            return null;
        const date = root.normalizeDateKey(raw.date);
        if (!date)
            return null;
        return { date: date, color: root.normalizeColor(raw.color) };
    }

    function load() {
        if (root.ready)
            return;
        let text = "";
        try {
            root.reader.reload();
            root.reader.waitForJob();
            text = root.reader.text();
        } catch (e) {
            text = "";
        }

        let data = null;
        if (text && text.trim().length > 0) {
            try {
                data = JSON.parse(text);
            } catch (e) {
                data = null;
            }
        }

        const nextEvents = [];
        const rawEvents = Array.isArray(data) ? data
            : (data && Array.isArray(data.events) ? data.events : []);
        for (let i = 0; i < rawEvents.length; i++) {
            const event = root.normalizeEvent(rawEvents[i]);
            if (event)
                nextEvents.push(event);
        }

        const nextMarks = [];
        const seenMarks = {};
        const rawMarks = data && Array.isArray(data.marks) ? data.marks : [];
        for (let i = 0; i < rawMarks.length; i++) {
            const mark = root.normalizeMark(rawMarks[i]);
            if (!mark || seenMarks[mark.date])
                continue;
            seenMarks[mark.date] = true;
            nextMarks.push(mark);
        }

        const nextReminders = {};
        const rawReminders = data && data.reminders
            && typeof data.reminders === "object" ? data.reminders : {};
        for (const key in rawReminders) {
            const dateKey = root.normalizeDateKey(key);
            if (dateKey)
                nextReminders[dateKey] = rawReminders[key] === true;
        }

        root.events = nextEvents;
        root.marks = nextMarks;
        root.reminders = nextReminders;
        root.ready = true;
        root.revision++;
    }

    function save() {
        if (!root.ready)
            return;
        const payload = {
            version: 1,
            events: root.events,
            marks: root.marks,
            reminders: root.reminders
        };
        root.writer.setText(JSON.stringify(payload, null, 2) + "\n");
    }

    function resolveColor(key) {
        switch (root.normalizeColor(key)) {
        case "yellow": return Theme.yellow;
        case "green": return Theme.green;
        case "red": return Theme.red;
        case "mauve": return Theme.mauve;
        default: return Theme.accent;
        }
    }

    function colorLabel(key) {
        switch (root.normalizeColor(key)) {
        case "yellow": return "amber";
        case "green": return "green";
        case "red": return "red";
        case "mauve": return "violet";
        default: return "cyan";
        }
    }

    function eventsForDate(dateKey) {
        const key = root.normalizeDateKey(dateKey);
        if (!key)
            return [];
        const list = [];
        for (let i = 0; i < root.events.length; i++) {
            if (root.events[i].date === key)
                list.push(root.events[i]);
        }
        list.sort(function (a, b) {
            if (a.allDay !== b.allDay)
                return a.allDay ? -1 : 1;
            const byTime = String(a.time).localeCompare(String(b.time));
            return byTime !== 0 ? byTime : String(a.id).localeCompare(String(b.id));
        });
        return list;
    }

    function markForDate(dateKey) {
        const key = root.normalizeDateKey(dateKey);
        if (!key)
            return null;
        for (let i = 0; i < root.marks.length; i++) {
            if (root.marks[i].date === key)
                return root.marks[i];
        }
        return null;
    }

    function eventById(id) {
        const target = String(id || "");
        if (!target)
            return null;
        for (let i = 0; i < root.events.length; i++) {
            if (root.events[i].id === target)
                return root.events[i];
        }
        return null;
    }

    function reminderEnabledForDate(dateKey) {
        const key = root.normalizeDateKey(dateKey);
        if (!key)
            return false;
        if (Object.prototype.hasOwnProperty.call(root.reminders, key))
            return root.reminders[key] === true;
        return root.eventsForDate(key).some(function (event) {
            return event.notify;
        });
    }

    function syncReminderFromEvents(dateKey) {
        const key = root.normalizeDateKey(dateKey);
        if (!key)
            return;
        const list = root.eventsForDate(key);
        if (list.length === 0)
            return;
        const next = Object.assign({}, root.reminders);
        next[key] = list.some(function (event) { return event.notify; });
        root.reminders = next;
    }

    function setDateReminder(dateKey, enabled) {
        const key = root.normalizeDateKey(dateKey);
        if (!key)
            return;
        const value = enabled === true;
        let eventsChanged = false;
        const nextEvents = root.events.map(function (event) {
            if (event.date !== key || event.notify === value)
                return event;
            eventsChanged = true;
            const copy = Object.assign({}, event);
            copy.notify = value;
            return copy;
        });
        if (eventsChanged)
            root.events = nextEvents;
        const nextReminders = Object.assign({}, root.reminders);
        nextReminders[key] = value;
        root.reminders = nextReminders;
        root.revision++;
        root.save();
    }

    function setMark(dateKey, color) {
        const key = root.normalizeDateKey(dateKey);
        if (!key)
            return;
        const next = [];
        for (let i = 0; i < root.marks.length; i++) {
            if (root.marks[i].date !== key)
                next.push(root.marks[i]);
        }
        next.push({ date: key, color: root.normalizeColor(color) });
        root.marks = next;
        root.revision++;
        root.save();
    }

    function removeMark(dateKey) {
        const key = root.normalizeDateKey(dateKey);
        if (!key)
            return;
        const next = [];
        let changed = false;
        for (let i = 0; i < root.marks.length; i++) {
            if (root.marks[i].date === key) {
                changed = true;
                continue;
            }
            next.push(root.marks[i]);
        }
        if (!changed)
            return;
        root.marks = next;
        root.revision++;
        root.save();
    }

    function saveEvent(data) {
        if (!data)
            return null;
        const date = root.normalizeDateKey(data.date);
        if (!date)
            return null;
        const old = data.id ? root.eventById(data.id) : null;
        const allDay = data.allDay === true;
        let time = allDay ? "" : root.normalizeTime(data.time);
        if (!allDay && !time)
            time = "09:00";
        const notify = data.notify === true;
        const notifyBefore = root.normalizeBefore(data.notifyBefore);
        const id = old ? old.id
            : (typeof data.id === "string" && data.id.length > 0
                ? data.id : root.makeId());
        const triggerChanged = !old || old.date !== date || old.time !== time
            || old.allDay !== allDay || old.notifyBefore !== notifyBefore;
        const fired = old
            ? ((triggerChanged || (!old.notify && notify)) ? false : old.fired)
            : false;
        const event = {
            id: id,
            date: date,
            title: String(data.title || "").trim() || "Untitled",
            time: time,
            allDay: allDay,
            color: root.normalizeColor(data.color),
            notify: notify,
            notifyBefore: notifyBefore,
            deleteOnTrigger: data.deleteOnTrigger === true,
            fired: fired
        };
        if (old) {
            root.events = root.events.map(function (item) {
                return item.id === id ? event : item;
            });
            if (old.date !== date)
                root.syncReminderFromEvents(old.date);
        } else {
            root.events = root.events.concat([event]);
        }
        root.syncReminderFromEvents(date);
        root.revision++;
        root.save();
        return event;
    }

    function deleteEvent(id) {
        const target = String(id || "");
        const old = root.eventById(target);
        if (!old)
            return;
        root.events = root.events.filter(function (event) {
            return event.id !== target;
        });
        root.syncReminderFromEvents(old.date);
        root.revision++;
        root.save();
    }

    function eventDisplayStartMs(event) {
        const date = root.parseDateKey(event.date);
        if (!date)
            return NaN;
        if (event.allDay) {
            date.setHours(0, 0, 0, 0);
            return date.getTime();
        }
        const time = root.normalizeTime(event.time) || "09:00";
        const parts = time.split(":");
        date.setHours(Number(parts[0]), Number(parts[1]), 0, 0);
        return date.getTime();
    }

    function eventEndMs(event) {
        const start = root.eventDisplayStartMs(event);
        if (!isFinite(start))
            return NaN;
        if (event.allDay)
            return start + 24 * 60 * 60 * 1000;
        return start + 60 * 60 * 1000;
    }

    function eventTriggerMs(event) {
        const date = root.parseDateKey(event.date);
        if (!date)
            return NaN;
        let hours = 9;
        let minutes = 0;
        if (!event.allDay) {
            const time = root.normalizeTime(event.time) || "09:00";
            const parts = time.split(":");
            hours = Number(parts[0]);
            minutes = Number(parts[1]);
        }
        date.setHours(hours, minutes, 0, 0);
        return date.getTime() - root.normalizeBefore(event.notifyBefore) * 60000;
    }

    function upcomingEvents(nowValue) {
        const nowMs = nowValue instanceof Date
            ? nowValue.getTime()
            : (Number(nowValue) || Date.now());
        const list = [];
        for (let i = 0; i < root.events.length; i++) {
            const event = root.events[i];
            const start = root.eventDisplayStartMs(event);
            const end = root.eventEndMs(event);
            if (!isFinite(start) || !isFinite(end) || end <= nowMs)
                continue;
            list.push({ event: event, start: start, id: String(event.id) });
        }
        list.sort(function (a, b) {
            if (a.start !== b.start)
                return a.start - b.start;
            return a.id.localeCompare(b.id);
        });
        const out = [];
        for (let i = 0; i < list.length; i++)
            out.push(list[i].event);
        return out;
    }

    function nextUpcomingEvent(nowValue) {
        const list = root.upcomingEvents(nowValue);
        return list.length > 0 ? list[0] : null;
    }

    function formatEventWhen(event, nowValue) {
        if (!event)
            return "";
        const date = root.parseDateKey(event.date);
        if (!date)
            return "";
        const nowDate = nowValue instanceof Date
            ? nowValue : new Date(Number(nowValue) || Date.now());
        const todayKey = root.dateKeyFromDate(nowDate);
        const tomorrow = new Date(nowDate.getFullYear(), nowDate.getMonth(),
            nowDate.getDate() + 1);
        const when = event.allDay ? "All day" : (event.time || "09:00");
        let dayLabel = "";
        if (event.date === todayKey)
            dayLabel = "Today";
        else if (event.date === root.dateKeyFromDate(tomorrow))
            dayLabel = "Tomorrow";
        else if (date.getFullYear() === nowDate.getFullYear())
            dayLabel = Qt.formatDate(date, "d MMM");
        else
            dayLabel = Qt.formatDate(date, "d MMM yyyy");
        return dayLabel + " • " + when;
    }

    function formatDateLong(dateKey) {
        const date = root.parseDateKey(dateKey);
        return date ? Qt.formatDate(date, "dddd, d MMMM yyyy") : "";
    }

    function fireDueEvents() {
        if (!root.ready)
            return;
        const now = Date.now();
        let changed = false;
        const next = [];
        const touchedDates = {};

        for (let i = 0; i < root.events.length; i++) {
            const event = root.events[i];
            if (!event.notify || event.fired) {
                next.push(event);
                continue;
            }
            const trigger = root.eventTriggerMs(event);
            if (!isFinite(trigger) || now < trigger) {
                next.push(event);
                continue;
            }

            // Fire the desktop notification first; deleteOnTrigger events are
            // then removed from the persisted store in the same update.
            if (now - trigger <= 12 * 60 * 60 * 1000) {
                const date = root.parseDateKey(event.date);
                const when = event.allDay ? "All day" : (event.time || "09:00");
                let body = date ? Qt.formatDate(date, "ddd, d MMM yyyy") : "";
                body += " • " + when;
                if (event.notifyBefore > 0)
                    body += " • in " + event.notifyBefore + " min";
                Quickshell.execDetached([
                    "notify-send",
                    "-a", "Calendar",
                    "-u", "normal",
                    event.title,
                    body
                ]);
            }
            changed = true;
            if (event.deleteOnTrigger === true) {
                touchedDates[event.date] = true;
                continue;
            }
            const copy = Object.assign({}, event);
            copy.fired = true;
            next.push(copy);
        }

        if (!changed)
            return;
        root.events = next;
        const nextReminders = Object.assign({}, root.reminders);
        let remindersChanged = false;
        for (const dateKey in touchedDates) {
            const remaining = root.eventsForDate(dateKey);
            nextReminders[dateKey] = remaining.some(function (event) {
                return event.notify;
            });
            remindersChanged = true;
        }
        if (remindersChanged)
            root.reminders = nextReminders;
        root.revision++;
        root.save();
    }
}
