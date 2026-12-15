import QtQuick
import Quickshell
import Quickshell.Io

// Shared calendar persistence, scheduling and lookup helpers. One instance is
// owned by the topbar shell root so events survive popup closure and reloads.
QtObject {
    id: root

    readonly property string storePath: (Quickshell.env("HOME") || "")
        + "/.config/quickshell/calendar_events.json"
    readonly property string timetablePath: (Quickshell.env("HOME") || "")
        + "/.config/quickshell/timetable.json"
    readonly property var colorKeys: ["accent", "yellow", "green", "red", "mauve"]
    readonly property var notifyBeforeOptions: [0, 5, 10, 15]
    readonly property var weekdayNames: ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"]
    readonly property var weekdayLabels: [
        "Monday", "Tuesday", "Wednesday", "Thursday",
        "Friday", "Saturday", "Sunday"
    ]

    property var events: []
    property var marks: []
    property var reminders: ({})
    property var timetable: []
    property bool ready: false
    property bool timetableReady: false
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

    property FileView timetableReader: FileView {
        path: root.timetablePath
        preload: true
        blockLoading: true
        printErrors: false
        onLoadedChanged: if (loaded && !root.timetableReady)
            root.loadTimetable()
    }

    property FileView timetableWriter: FileView {
        path: root.timetablePath
        blockWrites: false
        atomicWrites: true
        printErrors: false
    }

    readonly property bool schedulerNeeded: {
        const events = root.events || [];
        for (let i = 0; i < events.length; i++) {
            if (events[i] && events[i].notify === true
                    && events[i].fired !== true)
                return true;
        }
        const timetable = root.timetable || [];
        for (let j = 0; j < timetable.length; j++) {
            if (timetable[j] && timetable[j].notify === true)
                return true;
        }
        return false;
    }

    // Plain component timers do tick on Quickshell 0.3.2; the singleton
    // restriction only applies to singleton-owned timers. Stay dormant when
    // there are no notification-capable events or timetable slots.
    property Timer scheduler: Timer {
        interval: 20000
        repeat: true
        running: root.ready && root.schedulerNeeded
        triggeredOnStart: true
        onTriggered: root.fireDueEvents()
    }

    Component.onCompleted: {
        if (!root.ready)
            root.load();
        if (!root.timetableReady)
            root.loadTimetable();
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

    function makeTimetableId() {
        return "tt-" + Date.now().toString(36) + "-"
            + Math.random().toString(36).slice(2, 7);
    }

    function timeToMinutes(value) {
        const time = root.normalizeTime(value);
        if (!time)
            return -1;
        const parts = time.split(":");
        return Number(parts[0]) * 60 + Number(parts[1]);
    }

    function minutesToTime(minutes) {
        const total = Math.max(0, Math.min(23 * 60 + 59,
            Math.round(Number(minutes) || 0)));
        return root.pad2(Math.floor(total / 60)) + ":"
            + root.pad2(total % 60);
    }

    function weekdayIndexForDate(date) {
        if (!date || isNaN(date.getTime()))
            return 0;
        return (date.getDay() + 6) % 7;
    }

    function weekdayName(weekday) {
        const index = ((Math.round(Number(weekday) || 0) % 7) + 7) % 7;
        return root.weekdayNames[index];
    }

    function weekdayLabel(weekday) {
        const index = ((Math.round(Number(weekday) || 0) % 7) + 7) % 7;
        return root.weekdayLabels[index];
    }

    function clampNote(value, maxChars) {
        const limit = Math.max(0, Math.round(Number(maxChars) || 0));
        const text = String(value || "").trim();
        return limit > 0 ? text.slice(0, limit) : "";
    }

    function pruneFiredDates(dates) {
        const out = [];
        const seen = {};
        const cutoff = Date.now() - 14 * 24 * 60 * 60 * 1000;
        const raw = Array.isArray(dates) ? dates : [];
        for (let i = 0; i < raw.length; i++) {
            const key = root.normalizeDateKey(raw[i]);
            if (!key || seen[key])
                continue;
            const parsed = root.parseDateKey(key);
            if (!parsed || parsed.getTime() < cutoff)
                continue;
            seen[key] = true;
            out.push(key);
        }
        return out;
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

    function normalizeTimetableEntry(raw) {
        if (!raw || typeof raw !== "object")
            return null;
        let weekday = Number(raw.weekday);
        if (!isFinite(weekday))
            weekday = 0;
        weekday = ((Math.round(weekday) % 7) + 7) % 7;
        const id = typeof raw.id === "string" && raw.id.length > 0
            ? raw.id : root.makeTimetableId();
        const title = String(raw.title || "").trim() || "Untitled";
        const start = root.normalizeTime(raw.start) || "09:00";
        let end = root.normalizeTime(raw.end);
        if (!end || root.timeToMinutes(end) <= root.timeToMinutes(start)) {
            end = root.minutesToTime(Math.min(23 * 60 + 59,
                root.timeToMinutes(start) + 60));
        }
        // Legacy room/location/locationNote fields are intentionally ignored;
        // timetable slots now use the three dedicated short note fields.
        return {
            id: id,
            weekday: weekday,
            title: title,
            start: start,
            end: end,
            note1: root.clampNote(raw.note1, 8),
            note2: root.clampNote(raw.note2, 4),
            note3: root.clampNote(raw.note3, 4),
            color: root.normalizeColor(raw.color),
            notify: raw.notify === true,
            notifyBefore: root.normalizeBefore(raw.notifyBefore),
            firedDates: root.pruneFiredDates(raw.firedDates)
        };
    }

    function loadTimetable() {
        if (root.timetableReady)
            return;
        let text = "";
        try {
            root.timetableReader.reload();
            root.timetableReader.waitForJob();
            text = root.timetableReader.text();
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
        const rawEntries = Array.isArray(data) ? data
            : (data && Array.isArray(data.entries) ? data.entries : []);
        const parsed = [];
        const seen = {};
        for (let i = 0; i < rawEntries.length; i++) {
            const entry = root.normalizeTimetableEntry(rawEntries[i]);
            if (!entry || seen[entry.id])
                continue;
            seen[entry.id] = true;
            parsed.push(entry);
        }
        // Deterministically keep only one entry per overlapping time window
        // within each weekday. Back-to-back touching ranges remain valid.
        parsed.sort(function (a, b) {
            if (a.weekday !== b.weekday)
                return a.weekday - b.weekday;
            const byStart = root.timeToMinutes(a.start)
                - root.timeToMinutes(b.start);
            if (byStart !== 0)
                return byStart;
            const byEnd = root.timeToMinutes(a.end)
                - root.timeToMinutes(b.end);
            if (byEnd !== 0)
                return byEnd;
            return String(a.id).localeCompare(String(b.id));
        });
        const next = [];
        const lastEndByDay = [0, 0, 0, 0, 0, 0, 0];
        let dropped = false;
        for (let j = 0; j < parsed.length; j++) {
            const entry = parsed[j];
            const startMin = root.timeToMinutes(entry.start);
            const endMin = root.timeToMinutes(entry.end);
            if (endMin <= startMin || startMin < lastEndByDay[entry.weekday]) {
                dropped = true;
                continue;
            }
            lastEndByDay[entry.weekday] = endMin;
            next.push(entry);
        }
        root.timetable = next;
        root.timetableReady = true;
        root.revision++;
        if (dropped)
            root.saveTimetable();
    }

    function saveTimetable() {
        if (!root.timetableReady)
            return;
        const payload = {
            version: 1,
            entries: root.timetable
        };
        root.timetableWriter.setText(JSON.stringify(payload, null, 2) + "\n");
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

    // --- Recurring weekly timetable -------------------------------------
    function timetableEntryById(id) {
        const target = String(id || "");
        if (!target)
            return null;
        for (let i = 0; i < root.timetable.length; i++) {
            if (root.timetable[i].id === target)
                return root.timetable[i];
        }
        return null;
    }

    function timetableForWeekday(weekday) {
        const index = ((Math.round(Number(weekday) || 0) % 7) + 7) % 7;
        const list = [];
        for (let i = 0; i < root.timetable.length; i++) {
            if (root.timetable[i].weekday === index)
                list.push(root.timetable[i]);
        }
        list.sort(function (a, b) {
            const byStart = String(a.start).localeCompare(String(b.start));
            if (byStart !== 0)
                return byStart;
            const byEnd = String(a.end).localeCompare(String(b.end));
            if (byEnd !== 0)
                return byEnd;
            const byTitle = String(a.title).localeCompare(String(b.title));
            return byTitle !== 0 ? byTitle : String(a.id).localeCompare(String(b.id));
        });
        return list;
    }

    function timetableForDate(dateKey) {
        const date = root.parseDateKey(dateKey);
        if (!date)
            return [];
        return root.timetableForWeekday(root.weekdayIndexForDate(date));
    }

    function timetableWeekdayHasEntries(weekday) {
        const index = ((Math.round(Number(weekday) || 0) % 7) + 7) % 7;
        for (let i = 0; i < root.timetable.length; i++) {
            if (root.timetable[i].weekday === index)
                return true;
        }
        return false;
    }

    function timetableCountForWeekday(weekday) {
        return root.timetableForWeekday(weekday).length;
    }

    function formatTimetableRange(entry) {
        if (!entry)
            return "";
        return (entry.start || "09:00") + "–" + (entry.end || "10:00");
    }

    function timetableConflict(weekday, start, end, excludeId) {
        const day = ((Math.round(Number(weekday) || 0) % 7) + 7) % 7;
        const startTime = root.normalizeTime(start);
        const endTime = root.normalizeTime(end);
        if (!startTime || !endTime)
            return null;
        const startMin = root.timeToMinutes(startTime);
        const endMin = root.timeToMinutes(endTime);
        if (endMin <= startMin)
            return null;
        const excluded = String(excludeId || "");
        for (let i = 0; i < root.timetable.length; i++) {
            const entry = root.timetable[i];
            if (entry.weekday !== day || (excluded && entry.id === excluded))
                continue;
            const existingStart = root.timeToMinutes(entry.start);
            const existingEnd = root.timeToMinutes(entry.end);
            if (startMin < existingEnd && endMin > existingStart)
                return entry;
        }
        return null;
    }

    function timetableConflictMessage(conflict) {
        if (!conflict)
            return "";
        return "Overlaps with " + conflict.title + " ("
            + conflict.start + " – " + conflict.end + ")";
    }

    function saveTimetableEntry(data) {
        if (!data)
            return null;
        const old = data.id ? root.timetableEntryById(data.id) : null;
        let weekday = data.weekday !== undefined
            ? Number(data.weekday) : (old ? old.weekday : 0);
        if (!isFinite(weekday))
            weekday = 0;
        weekday = ((Math.round(weekday) % 7) + 7) % 7;
        const start = root.normalizeTime(data.start);
        const end = root.normalizeTime(data.end);
        if (!start || !end
            || root.timeToMinutes(end) <= root.timeToMinutes(start))
            return null;
        const excludeId = old ? old.id
            : (typeof data.id === "string" ? data.id : "");
        if (root.timetableConflict(weekday, start, end, excludeId))
            return null;
        const notify = data.notify === true;
        const notifyBefore = root.normalizeBefore(data.notifyBefore);
        const id = old ? old.id
            : (typeof data.id === "string" && data.id.length > 0
                ? data.id : root.makeTimetableId());
        const triggerChanged = !old || old.weekday !== weekday
            || old.start !== start || old.notify !== notify
            || old.notifyBefore !== notifyBefore;
        let firedDates = old && Array.isArray(old.firedDates)
            ? old.firedDates.slice() : [];
        if (triggerChanged) {
            const today = root.parseDateKey(root.dateKeyFromDate(new Date()));
            const todayMs = today ? today.getTime() : 0;
            firedDates = firedDates.filter(function (key) {
                const parsed = root.parseDateKey(key);
                return parsed && parsed.getTime() < todayMs;
            });
        }
        const entry = {
            id: id,
            weekday: weekday,
            title: String(data.title || "").trim() || "Untitled",
            start: start,
            end: end,
            note1: root.clampNote(data.note1, 8),
            note2: root.clampNote(data.note2, 4),
            note3: root.clampNote(data.note3, 4),
            color: root.normalizeColor(data.color),
            notify: notify,
            notifyBefore: notifyBefore,
            firedDates: root.pruneFiredDates(firedDates)
        };
        if (old) {
            root.timetable = root.timetable.map(function (item) {
                return item.id === id ? entry : item;
            });
        } else {
            root.timetable = root.timetable.concat([entry]);
        }
        root.revision++;
        root.saveTimetable();
        return entry;
    }

    function deleteTimetableEntry(id) {
        const target = String(id || "");
        if (!root.timetableEntryById(target))
            return;
        root.timetable = root.timetable.filter(function (entry) {
            return entry.id !== target;
        });
        root.revision++;
        root.saveTimetable();
    }

    function duplicateTimetableEntry(id, targetWeekday) {
        const old = root.timetableEntryById(id);
        if (!old)
            return null;
        let weekday = Number(targetWeekday);
        if (!isFinite(weekday))
            weekday = (old.weekday + 1) % 7;
        weekday = ((Math.round(weekday) % 7) + 7) % 7;
        if (root.timetableConflict(weekday, old.start, old.end, ""))
            return null;
        const copy = {
            id: root.makeTimetableId(),
            weekday: weekday,
            title: old.title,
            start: old.start,
            end: old.end,
            note1: root.clampNote(old.note1, 8),
            note2: root.clampNote(old.note2, 4),
            note3: root.clampNote(old.note3, 4),
            color: old.color,
            notify: old.notify,
            notifyBefore: old.notifyBefore,
            firedDates: []
        };
        root.timetable = root.timetable.concat([copy]);
        root.revision++;
        root.saveTimetable();
        return copy;
    }

    function timetableOccurrenceStartMs(entry, dateKey) {
        const date = root.parseDateKey(dateKey);
        if (!date || !entry)
            return NaN;
        const time = root.normalizeTime(entry.start) || "09:00";
        const parts = time.split(":");
        date.setHours(Number(parts[0]), Number(parts[1]), 0, 0);
        return date.getTime();
    }

    function timetableOccurrenceEndMs(entry, dateKey) {
        const date = root.parseDateKey(dateKey);
        if (!date || !entry)
            return NaN;
        const started = root.timetableOccurrenceStartMs(entry, dateKey);
        const time = root.normalizeTime(entry.end) || "10:00";
        const parts = time.split(":");
        date.setHours(Number(parts[0]), Number(parts[1]), 0, 0);
        let end = date.getTime();
        if (!isFinite(started) || end <= started)
            end = started + 60 * 60 * 1000;
        return end;
    }

    function timetableOccurrenceFor(entry, dateKey) {
        if (!entry)
            return null;
        return {
            id: entry.id,
            entryId: entry.id,
            kind: "timetable",
            date: dateKey,
            title: entry.title,
            time: entry.start,
            endTime: entry.end,
            allDay: false,
            color: entry.color,
            notify: entry.notify,
            notifyBefore: entry.notifyBefore,
            note1: root.clampNote(entry.note1, 8),
            note2: root.clampNote(entry.note2, 4),
            note3: root.clampNote(entry.note3, 4),
            weekday: entry.weekday
        };
    }

    function timetableContext(nowValue) {
        const nowMs = nowValue instanceof Date
            ? nowValue.getTime() : (Number(nowValue) || Date.now());
        if (root.timetable.length === 0) {
            return { previous: null, current: null, next: null,
                active: false, finished: false, todayCount: 0, count: 0 };
        }
        const nowDate = new Date(nowMs);
        const todayKey = root.dateKeyFromDate(nowDate);
        const todayWeekday = root.weekdayIndexForDate(nowDate);
        const todayEntries = root.timetableForWeekday(todayWeekday);
        const items = [];
        for (let i = 0; i < todayEntries.length; i++) {
            const entry = todayEntries[i];
            const startMs = root.timetableOccurrenceStartMs(entry, todayKey);
            const endMs = root.timetableOccurrenceEndMs(entry, todayKey);
            if (!isFinite(startMs) || !isFinite(endMs))
                continue;
            items.push({
                entry: entry,
                occurrence: root.timetableOccurrenceFor(entry, todayKey),
                dateKey: todayKey,
                startMs: startMs,
                endMs: endMs
            });
        }
        items.sort(function (a, b) {
            if (a.startMs !== b.startMs)
                return a.startMs - b.startMs;
            if (a.endMs !== b.endMs)
                return a.endMs - b.endMs;
            return String(a.entry.id).localeCompare(String(b.entry.id));
        });
        if (items.length === 0) {
            return { previous: null, current: null, next: null,
                active: false, finished: false, todayCount: 0,
                count: root.timetable.length };
        }

        // Strictly same-day selection from today's weekday only. There is no
        // cross-day wrap: once today's last slot ends, next stays null.
        let previousItem = null;
        let currentItem = null;
        let nextItem = null;
        for (let j = 0; j < items.length; j++) {
            const item = items[j];
            if (item.startMs <= nowMs && nowMs < item.endMs) {
                if (!currentItem || item.startMs >= currentItem.startMs)
                    currentItem = item;
            }
            if (item.endMs <= nowMs) {
                if (!previousItem || item.endMs > previousItem.endMs
                    || (item.endMs === previousItem.endMs
                        && item.startMs >= previousItem.startMs))
                    previousItem = item;
            }
            if (item.startMs > nowMs) {
                if (!nextItem || item.startMs < nextItem.startMs
                    || (item.startMs === nextItem.startMs
                        && item.endMs < nextItem.endMs))
                    nextItem = item;
            }
        }
        const active = currentItem !== null;
        return {
            previous: previousItem ? previousItem.occurrence : null,
            current: currentItem ? currentItem.occurrence : null,
            next: nextItem ? nextItem.occurrence : null,
            active: active,
            finished: !active && nextItem === null && previousItem !== null,
            todayCount: items.length,
            count: root.timetable.length
        };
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
        let eventsChanged = false;
        const nextEvents = [];
        const touchedDates = {};

        for (let i = 0; i < root.events.length; i++) {
            const event = root.events[i];
            if (!event.notify || event.fired) {
                nextEvents.push(event);
                continue;
            }
            const trigger = root.eventTriggerMs(event);
            if (!isFinite(trigger) || now < trigger) {
                nextEvents.push(event);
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
            eventsChanged = true;
            if (event.deleteOnTrigger === true) {
                touchedDates[event.date] = true;
                continue;
            }
            const copy = Object.assign({}, event);
            copy.fired = true;
            nextEvents.push(copy);
        }

        // Recurring timetable notifications are deduplicated per occurrence
        // date via each entry's persisted firedDates list.
        let timetableChanged = false;
        const nextTimetable = [];
        const nowDate = new Date(now);
        const todayKey = root.dateKeyFromDate(nowDate);
        const todayWeekday = root.weekdayIndexForDate(nowDate);
        for (let t = 0; t < root.timetable.length; t++) {
            const entry = root.timetable[t];
            if (!entry.notify || entry.weekday !== todayWeekday) {
                nextTimetable.push(entry);
                continue;
            }
            const fired = Array.isArray(entry.firedDates)
                ? entry.firedDates : [];
            if (fired.indexOf(todayKey) >= 0) {
                nextTimetable.push(entry);
                continue;
            }
            const startMs = root.timetableOccurrenceStartMs(entry, todayKey);
            const trigger = startMs
                - root.normalizeBefore(entry.notifyBefore) * 60000;
            if (!isFinite(trigger) || now < trigger) {
                nextTimetable.push(entry);
                continue;
            }
            if (now - trigger <= 12 * 60 * 60 * 1000) {
                const date = root.parseDateKey(todayKey);
                let body = date ? Qt.formatDate(date, "ddd, d MMM yyyy") : "";
                body += " • " + (entry.start || "09:00") + "–"
                    + (entry.end || "10:00");
                if (entry.notifyBefore > 0)
                    body += " • in " + entry.notifyBefore + " min";
                Quickshell.execDetached([
                    "notify-send",
                    "-a", "Calendar",
                    "-u", "normal",
                    entry.title,
                    body
                ]);
            }
            const copy = Object.assign({}, entry);
            copy.firedDates = root.pruneFiredDates(fired.concat([todayKey]));
            nextTimetable.push(copy);
            timetableChanged = true;
        }

        if (eventsChanged) {
            root.events = nextEvents;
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
            root.save();
        }
        if (timetableChanged) {
            root.timetable = nextTimetable;
            root.saveTimetable();
        }
        if (eventsChanged || timetableChanged)
            root.revision++;
    }
}
