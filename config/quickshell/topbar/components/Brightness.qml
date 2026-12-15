pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Shared brightness state for every bar and software dimming overlay.
// Hardware outputs are read/written through brightness.sh; outputs without
// DDC/CI are represented as software displays backed by a persisted value.
QtObject {
    id: root

    readonly property string scriptPath: (Quickshell.env("HOME") || "")
        + "/.config/quickshell/topbar/brightness.sh"
    readonly property string cursorDimScript: (Quickshell.env("HOME") || "")
        + "/.config/quickshell/topbar/cursor-dim.py"

    property ListModel displayModel: ListModel {
        id: displayStore
    }

    readonly property alias displays: displayStore

    property int percent: 0
    property bool available: false
    property int readIndex: -1
    property real readStartedAt: 0

    // DDC/CI writes are slow and contend on the I2C bus. Rapid wheel/popup
    // changes update the model immediately, then collapse into one pending
    // target per display and one in-flight DDC Process at a time.
    readonly property int ddcReadbackCooldownMs: 700
    property var ddcPending: ({})
    property string ddcActiveUid: ""
    property int ddcActiveTarget: -1
    property bool ddcWriting: false
    property real lastDdcAdjustAt: 0
    property real lastDdcWriteEndedAt: 0
    // Software/backlight writes stay immediate and quick, but are also
    // serialized so rapid wheel ticks persist the latest value instead of
    // racing multiple scripts on soft-brightness.json.
    property var fastPending: ({})
    property string fastActiveUid: ""
    property int fastActiveTarget: -1
    property bool fastWriting: false

    Component.onCompleted: root.refresh()

    function clampPercent(value) {
        const n = Number(value);
        if (!isFinite(n))
            return 0;
        return Math.round(Math.max(0, Math.min(100, n)));
    }

    function hasPendingDdc() {
        for (const key in root.ddcPending)
            return true;
        return false;
    }

    // A DDC readback or display re-detection would race the slow I2C write and
    // can return the previous hardware value. Block them while a write is
    // pending/in flight and through the post-change cooldown.
    function ddcReadbackBlocked() {
        const now = Date.now();
        return root.ddcWriting
            || root.writeProcess.running
            || (root.lastDdcAdjustAt > 0
                && now - root.lastDdcAdjustAt < root.ddcReadbackCooldownMs)
            || (root.lastDdcWriteEndedAt > 0
                && now - root.lastDdcWriteEndedAt < 200);
    }

    function refresh() {
        if (listProcess.running || readProcess.running)
            return;
        // Don't probe ddcutil/I2C during a brightness adjustment, and don't
        // replace the display model while fast writes are draining.
        if (root.ddcReadbackBlocked() || root.fastWriting
                || root.fastProcess.running)
            return;
        listProcess.running = true;
    }

    function readAll() {
        if (listProcess.running || readProcess.running)
            return;
        if (root.ddcReadbackBlocked())
            return;
        readIndex = -1;
        readNext();
    }

    function readNext() {
        while (true) {
            readIndex++;
            if (readIndex >= displayModel.count) {
                root.updateSummary();
                return;
            }
            const item = displayModel.get(readIndex);
            // Skip DDC reads entirely while adjusting so ddcutil get never
            // contends with the active setvcp write.
            if (item.mode === "ddc" && root.ddcReadbackBlocked())
                continue;
            root.readStartedAt = Date.now();
            readProcess.command = [scriptPath, "get", item.uid];
            readProcess.running = true;
            return;
        }
    }

    function updateSummary() {
        let total = 0;
        for (let i = 0; i < displayModel.count; i++)
            total += displayModel.get(i).percent;
        root.percent = displayModel.count > 0 ? Math.round(total / displayModel.count) : 0;
        root.available = displayModel.count > 0;
    }

    function findIndex(uid) {
        for (let i = 0; i < displayModel.count; i++) {
            if (displayModel.get(i).uid === uid)
                return i;
        }
        return -1;
    }

    // Live slider movement: update the model so software overlays respond
    // immediately, but only persist/commit when the slider is released.
    function previewPercent(uid, value) {
        const v = root.clampPercent(value);
        const index = root.findIndex(uid);
        if (index >= 0)
            displayModel.setProperty(index, "percent", v);
        root.updateSummary();
    }

    // All brightness writes — popup slider commits, preset buttons and the
    // hover wheel pill — go through this same service path.
    function queueDisplayWrite(uid, value) {
        const index = root.findIndex(uid);
        if (index < 0)
            return;
        const item = displayModel.get(index);
        if (item.mode === "ddc") {
            root.lastDdcAdjustAt = Date.now();
            const next = {};
            for (const key in root.ddcPending)
                next[key] = root.ddcPending[key];
            next[uid] = value;
            root.ddcPending = next;
            if (!root.ddcWriting && !root.writeProcess.running)
                root.flushDdcWrite();
            return;
        }
        // Software and backlight displays stay on the fast path: the first
        // write starts immediately with no debounce/cooldown, while later
        // rapid ticks coalesce into the latest pending target.
        root.queueFastWrite(uid, value);
    }

    function queueFastWrite(uid, value) {
        const next = {};
        for (const key in root.fastPending)
            next[key] = root.fastPending[key];
        next[uid] = value;
        root.fastPending = next;
        if (!root.fastWriting && !root.fastProcess.running)
            root.flushFastWrite();
    }

    function flushFastWrite() {
        if (root.fastWriting || root.fastProcess.running)
            return;
        let uid = "";
        for (const key in root.fastPending) {
            uid = key;
            break;
        }
        if (!uid)
            return;
        const value = root.fastPending[uid];
        const next = {};
        for (const key in root.fastPending) {
            if (key !== uid)
                next[key] = root.fastPending[key];
        }
        root.fastPending = next;
        root.fastActiveUid = uid;
        root.fastActiveTarget = value;
        root.fastWriting = true;
        root.fastProcess.command = [root.scriptPath, "set", uid, String(value)];
        root.fastProcess.running = true;
    }

    function onFastWriteFinished() {
        root.fastWriting = false;
        root.fastActiveUid = "";
        root.fastActiveTarget = -1;
        root.flushFastWrite();
    }

    function flushDdcWrite() {
        if (root.ddcWriting || root.writeProcess.running)
            return;
        let uid = "";
        for (const key in root.ddcPending) {
            uid = key;
            break;
        }
        if (!uid)
            return;
        const value = root.ddcPending[uid];
        const next = {};
        for (const key in root.ddcPending) {
            if (key !== uid)
                next[key] = root.ddcPending[key];
        }
        root.ddcPending = next;
        root.ddcActiveUid = uid;
        root.ddcActiveTarget = value;
        root.ddcWriting = true;
        root.writeProcess.command = [root.scriptPath, "set", uid, String(value)];
        root.writeProcess.running = true;
    }

    function onDdcWriteFinished() {
        root.ddcWriting = false;
        root.ddcActiveUid = "";
        root.ddcActiveTarget = -1;
        root.lastDdcWriteEndedAt = Date.now();
        // If wheel events arrived while this write was in flight, send only
        // the latest queued target next.
        root.flushDdcWrite();
    }

    function applyPercent(uid, value) {
        const v = root.clampPercent(value);
        const index = root.findIndex(uid);
        if (index >= 0)
            displayModel.setProperty(index, "percent", v);
        root.updateSummary();
        root.queueDisplayWrite(uid, v);
        Quickshell.execDetached([root.cursorDimScript]);
    }

    function applyAll(value) {
        const v = root.clampPercent(value);
        for (let i = 0; i < displayModel.count; i++) {
            const item = displayModel.get(i);
            displayModel.setProperty(i, "percent", v);
            root.queueDisplayWrite(item.uid, v);
        }
        Quickshell.execDetached([root.cursorDimScript]);
        root.updateSummary();
    }

    function percentForScreen(name) {
        if (!name)
            return 100;
        const lower = name.toLowerCase();
        for (let i = 0; i < displayModel.count; i++) {
            const item = displayModel.get(i);
            if (item.mode === "software" && item.connector.toLowerCase() === lower)
                return item.percent;
        }
        return 100;
    }

    function hasSoftwareForScreen(name) {
        if (!name)
            return false;
        const lower = name.toLowerCase();
        for (let i = 0; i < displayModel.count; i++) {
            const item = displayModel.get(i);
            if (item.mode === "software" && item.connector.toLowerCase() === lower)
                return true;
        }
        return false;
    }

    property Process listProcess: Process {
        command: [root.scriptPath, "list"]

        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.trim().length > 0 ? text.trim().split("\n") : [];
                displayModel.clear();
                for (let i = 0; i < lines.length; i++) {
                    const parts = lines[i].split("\t");
                    const uid = (parts[0] || "").trim();
                    const label = (parts[1] || "").trim();
                    const connector = (parts[2] || "").trim();
                    const mode = (parts[3] || "").trim();
                    if (!uid || !label)
                        continue;
                    displayModel.append({
                        uid: uid,
                        label: label,
                        connector: connector,
                        mode: mode || uid.split(":")[0],
                        percent: 100
                    });
                }
                root.ddcPending = ({});
                root.fastPending = ({});
                root.updateSummary();
                root.readAll();
            }
        }
    }

    property Process readProcess: Process {
        stdout: StdioCollector {
            onStreamFinished: {
                const value = parseInt(text.trim(), 10);
                const index = root.readIndex;
                const startedAt = root.readStartedAt;
                if (!isNaN(value) && index >= 0 && index < displayModel.count) {
                    const item = displayModel.get(index);
                    const staleDdc = item.mode === "ddc"
                        && (root.ddcReadbackBlocked()
                            || root.lastDdcAdjustAt >= startedAt);
                    if (!staleDdc)
                        displayModel.setProperty(index, "percent",
                            root.clampPercent(value));
                }
                root.updateSummary();
                root.readNext();
            }
        }
    }

    property Process writeProcess: Process {
        command: []
        onExited: function (exitCode, exitStatus) {
            root.onDdcWriteFinished();
        }
    }

    property Process fastProcess: Process {
        command: []
        onExited: function (exitCode, exitStatus) {
            root.onFastWriteFinished();
        }
    }
}
