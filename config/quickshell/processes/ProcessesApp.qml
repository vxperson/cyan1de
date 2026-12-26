import QtQuick
import Quickshell
import Quickshell.Io
import "shared"

// cyan1de Processes: usage meters, search, a live process table and a details pane. Widgets, menu, dialog and
// snackbar are the ones cyan1de Files uses.
Item {
    id: root

    signal closeRequested()

    focus: true

    readonly property string helperPath: {
        const url = Qt.resolvedUrl("processes_helper.py").toString();
        return url.indexOf("file://") === 0 ? decodeURIComponent(url.substring(7)) : url;
    }

    // ----------------------------------------------------------------- data
    property var snapshot: null
    property string query: ""
    property string sortBy: "cpu"
    property bool sortDesc: true
    property string scope: "all"
    property bool paused: false
    property bool showKernel: false
    property int selectedPid: -1
    property var selected: null

    readonly property bool showUser: width - (selected ? details.width : 0) >= 720
    readonly property real memUsedKb: snapshot ? snapshot.memTotalKb - snapshot.memAvailKb : 0
    readonly property var columns: [
        { key: "name", text: "Name", w: 0 },
        { key: "user", text: "User", w: showUser ? 110 : 0 },
        { key: "pid", text: "PID", w: 72 },
        { key: "cpu", text: "CPU", w: 72 },
        { key: "rss", text: "Memory", w: 96 }
    ]

    onQueryChanged: { rebuild(); list.positionViewAtBeginning() }
    onScopeChanged: rebuild()
    onShowKernelChanged: rebuild()
    onSelectedPidChanged: rebuild()

    ListModel { id: rows }

    // Rows are rewritten in place (never reset), so the scroll position holds still while the numbers move.
    function rebuild() {
        const all = snapshot ? snapshot.procs : [];
        const q = query.trim().toLowerCase();
        const shown = all.filter(function (p) {
            if ((!showKernel && p.kthread) || (scope === "mine" && !p.mine))
                return false;
            return q === "" || (p.name + " " + p.user + " " + p.pid + " " + p.cmd).toLowerCase().indexOf(q) >= 0;
        });
        const key = sortBy, dir = sortDesc ? -1 : 1;
        shown.sort(function (a, b) {
            const d = typeof a[key] === "string" ? a[key].toLowerCase().localeCompare(b[key].toLowerCase()) : a[key] - b[key];
            return d !== 0 ? d * dir : a.pid - b.pid;
        });
        for (let i = 0; i < shown.length; ++i) {
            const p = shown[i];
            const row = { pid: p.pid, name: p.name, user: p.user, cpu: p.cpu, rss: p.rss, stat: p.state };
            if (i < rows.count)
                rows.set(i, row);
            else
                rows.append(row);
        }
        if (rows.count > shown.length)
            rows.remove(shown.length, rows.count - shown.length);
        selected = all.find(function (p) { return p.pid === selectedPid }) || null;
    }

    function sortOn(key) {
        if (sortBy === key)
            sortDesc = !sortDesc;
        else {
            sortBy = key;
            sortDesc = key === "cpu" || key === "rss";
        }
        rebuild();
    }

    function step(delta) {
        if (rows.count === 0)
            return;
        let i = -1;
        for (let n = 0; n < rows.count; ++n)
            if (rows.get(n).pid === selectedPid) { i = n; break; }
        i = i < 0 ? 0 : Math.max(0, Math.min(rows.count - 1, i + delta));
        selectedPid = rows.get(i).pid;
        list.positionViewAtIndex(i, ListView.Contain);
    }

    function memText(kb) {
        if (kb >= 1048576)
            return (kb / 1048576).toFixed(1) + " GiB";
        return kb >= 1024 ? (kb / 1024).toFixed(0) + " MiB" : kb + " KiB";
    }

    function stateName(s) {
        return ({ R: "Running", S: "Sleeping", D: "Waiting on disk", T: "Suspended", Z: "Zombie", I: "Idle",
                  t: "Traced", X: "Dead" })[s] || s;
    }

    function startedText(sec) {
        if (!sec)
            return "—";
        const d = new Date(sec * 1000);
        return Qt.formatDateTime(d, d.toDateString() === new Date().toDateString() ? "hh:mm" : "d MMM hh:mm");
    }

    // --------------------------------------------------------------- actions
    // The target is captured now, so a dialog left open can never hit whatever took over the row or the pid.
    function requestAction(kind, proc) {
        const p = proc || selected;
        if (!p || !p.mine)
            return;
        const args = ["signal", String(p.pid), kind, String(p.start)];
        if (kind === "cont") {
            send(args);
            return;
        }
        const o = ({
            term: { icon: "close", title: "End " + p.name + "?", ok: "End process",
                    text: "Asks PID " + p.pid + " to quit. Unsaved work in it may be lost." },
            kill: { icon: "warning", title: "Force kill " + p.name + "?", ok: "Force kill",
                    text: "PID " + p.pid + " stops immediately with no chance to save." },
            stop: { icon: "pause", title: "Suspend " + p.name + "?", ok: "Suspend",
                    text: "PID " + p.pid + " freezes until you resume it. Suspending part of the desktop freezes it too." }
        })[kind];
        o.danger = kind !== "stop";
        o.onOk = function () { root.send(args) };
        Ui.ask(o);
    }

    function send(args) {
        signalCall.args = args;
        signalCall.start();
    }

    function openRowMenu(pid, src, mx, my) {
        selectedPid = pid;
        const p = selected;
        if (!p)
            return;
        Ui.menu([
            { text: "End process", icon: "close", key: "Del", enabled: p.mine, act: function () { root.requestAction("term", p) } },
            p.state === "T"
                ? { text: "Resume", icon: "play_arrow", enabled: p.mine, act: function () { root.requestAction("cont", p) } }
                : { text: "Suspend", icon: "pause", enabled: p.mine, act: function () { root.requestAction("stop", p) } },
            { sep: true },
            { text: "Force kill", icon: "warning", key: "Shift+Del", danger: true, enabled: p.mine, act: function () { root.requestAction("kill", p) } }
        ], src, mx, my);
    }

    SignalCall {
        id: signalCall
        onFinished: function (ok, message) {
            if (!ok)
                Ui.snack(message);
        }
    }

    Process {
        id: watcher
        command: ["python3", root.helperPath, "watch", "1500"]
        running: true
        stdout: SplitParser {
            onRead: function (line) {
                if (root.paused)
                    return;
                let data = null;
                try { data = JSON.parse(line) } catch (e) { return }
                if (data.type !== "snapshot")
                    return;
                root.snapshot = data;
                root.rebuild();
            }
        }
        stderr: SplitParser { onRead: function (line) { console.warn("processes helper:", line) } }
        onExited: Ui.snack("Process monitoring stopped", "Restart", function () { watcher.running = true })
    }

    Keys.onPressed: function (e) {
        const ctrl = e.modifiers & Qt.ControlModifier;
        e.accepted = true;
        if (ctrl && (e.key === Qt.Key_W || e.key === Qt.Key_Q))
            root.closeRequested();
        else if ((ctrl && e.key === Qt.Key_F) || e.key === Qt.Key_Slash)
            search.input.forceActiveFocus();
        else if (e.key === Qt.Key_Up)
            step(-1);
        else if (e.key === Qt.Key_Down)
            step(1);
        else if (e.key === Qt.Key_PageUp)
            step(-10);
        else if (e.key === Qt.Key_PageDown)
            step(10);
        else if (e.key === Qt.Key_Delete)
            requestAction(e.modifiers & Qt.ShiftModifier ? "kill" : "term");
        else if (e.key === Qt.Key_Space)
            paused = !paused;
        else if (e.key === Qt.Key_Escape) {
            if (search.text !== "")
                search.text = "";
            else
                selectedPid = -1;
        } else
            e.accepted = false;
    }

    // ------------------------------------------------------------------- ui
    component Meter: Rectangle {
        id: meter
        property string label: ""
        property string value: ""
        property real fraction: -1
        height: Theme.m3Expressive ? 76 : 64
        radius: Theme.round(Theme.rL)
        color: Theme.surfaceHigh
        border.width: Theme.m3Expressive ? 0 : 1
        border.color: Theme.border
        Column {
            anchors.verticalCenter: parent.verticalCenter
            x: 16
            width: parent.width - 32
            spacing: 4
            T { text: meter.label; role: "small"; color: Theme.inkVar }
            T { text: meter.value; role: "title"; width: parent.width }
            Rectangle {
                visible: meter.fraction >= 0
                width: parent.width; height: 4
                radius: Theme.round(2)
                color: Theme.alpha(Theme.inkVar, 0.2)
                Rectangle {
                    height: parent.height; radius: parent.radius
                    color: meter.fraction > 0.9 ? Theme.error : Theme.primary
                    width: parent.width * Math.max(0, Math.min(1, meter.fraction))
                    Behavior on width { NumberAnimation { duration: Theme.d(300) } }
                }
            }
        }
    }

    Row {
        id: meters
        x: 16; y: 16
        width: parent.width - 32
        spacing: 12
        readonly property real cell: (width - spacing * 2) / 3
        Meter {
            width: meters.cell
            label: "CPU" + (root.snapshot ? " · " + root.snapshot.cpuCount + " threads" : "")
            value: root.snapshot ? root.snapshot.sysCpu.toFixed(0) + "%" : "—"
            fraction: root.snapshot ? root.snapshot.sysCpu / 100 : 0
        }
        Meter {
            width: meters.cell
            label: "Memory"
            value: root.snapshot ? root.memText(root.memUsedKb) + " of " + root.memText(root.snapshot.memTotalKb) : "—"
            fraction: root.snapshot ? root.memUsedKb / Math.max(1, root.snapshot.memTotalKb) : 0
        }
        Meter {
            width: meters.cell
            label: "Load · 1, 5, 15 min"
            value: root.snapshot ? root.snapshot.loadavg.map(function (v) { return v.toFixed(2) }).join("   ") : "—"
        }
    }

    Item {
        id: bar
        anchors.top: meters.bottom; anchors.topMargin: 12
        x: 16
        width: parent.width - 32
        height: Theme.m3Expressive ? 48 : 34
        Search {
            id: search
            anchors.left: parent.left
            anchors.right: tools.left; anchors.rightMargin: 12
            hint: "Search name, user, PID or command"
            onTextChanged: root.query = text
            onAccepted: { root.forceActiveFocus(); if (rows.count > 0) root.selectedPid = rows.get(0).pid }
            onEscaped: { text = ""; root.forceActiveFocus() }
        }
        Row {
            id: tools
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8
            Seg {
                anchors.verticalCenter: parent.verticalCenter
                options: [{ key: "mine", text: "Mine" }, { key: "all", text: "All" }]
                value: root.scope
                onPicked: function (key) { root.scope = key }
            }
            IconBtn {
                anchors.verticalCenter: parent.verticalCenter
                icon: "terminal"; tip: "Kernel threads"
                toggled: root.showKernel
                onClicked: root.showKernel = !root.showKernel
            }
            IconBtn {
                anchors.verticalCenter: parent.verticalCenter
                icon: root.paused ? "play_arrow" : "pause"
                tip: root.paused ? "Resume updates (Space)" : "Pause updates (Space)"
                toggled: root.paused
                onClicked: root.paused = !root.paused
            }
        }
    }

    Item {
        id: table
        anchors.top: bar.bottom; anchors.topMargin: 8
        anchors.bottom: parent.bottom
        anchors.left: parent.left; anchors.leftMargin: 16
        anchors.right: details.left; anchors.rightMargin: root.selected ? 12 : 16

        readonly property real nameW: {
            let used = 24;
            for (let i = 1; i < root.columns.length; ++i)
                used += root.columns[i].w;
            return Math.max(80, width - used);
        }

        Row {
            id: head
            x: 12
            height: 32
            Repeater {
                model: root.columns
                Item {
                    id: hc
                    required property var modelData
                    required property int index
                    width: index === 0 ? table.nameW : modelData.w
                    height: head.height
                    visible: width > 0
                    Row {
                        anchors.verticalCenter: parent.verticalCenter
                        x: hc.index < 2 ? 0 : hc.width - width
                        spacing: 4
                        T { text: hc.modelData.text; role: "label"; color: root.sortBy === hc.modelData.key ? Theme.primary : Theme.inkVar }
                        Ic { visible: root.sortBy === hc.modelData.key; name: root.sortDesc ? "chevron_down" : "chevron_up"
                            size: 16; color: Theme.primary; anchors.verticalCenter: parent.verticalCenter }
                    }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: { SoundFX.button(); root.sortOn(hc.modelData.key) } }
                }
            }
        }

        Rectangle { visible: !Theme.m3Expressive; anchors.top: head.bottom; width: parent.width; height: 1; color: Theme.border; z: 1 }

        ListView {
            id: list
            anchors.top: head.bottom
            anchors.bottom: parent.bottom
            width: parent.width
            clip: true
            model: rows
            boundsBehavior: Flickable.StopAtBounds
            delegate: Rectangle {
                id: item
                required property int pid
                required property string name
                required property string user
                required property real cpu
                required property int rss
                required property string stat
                readonly property bool on: root.selectedPid === pid
                width: list.width
                height: Theme.m3Expressive ? 34 : 28
                radius: Theme.round(Theme.rS)
                color: on ? Theme.secondaryContainer : (ma.containsMouse ? Theme.surfaceHigh : "transparent")
                border.width: on && !Theme.m3Expressive ? 1 : 0
                border.color: Theme.accent
                readonly property color ink: on ? Theme.inkSecondaryC : Theme.ink
                readonly property color sub: on ? Theme.inkSecondaryC : Theme.inkVar
                Row {
                    x: 12
                    anchors.verticalCenter: parent.verticalCenter
                    T { width: table.nameW; color: item.stat === "Z" ? Theme.error : item.ink
                        text: item.name + (item.stat === "T" ? "  · suspended" : (item.stat === "Z" ? "  · zombie" : "")) }
                    T { visible: root.showUser; width: root.columns[1].w; text: item.user; color: item.sub }
                    T { width: root.columns[2].w; text: item.pid; color: item.sub; horizontalAlignment: Text.AlignRight }
                    T { width: root.columns[3].w; text: item.cpu.toFixed(1) + "%"; color: item.cpu >= 50 ? Theme.error : item.ink
                        horizontalAlignment: Text.AlignRight }
                    T { width: root.columns[4].w; text: root.memText(item.rss); color: item.ink; horizontalAlignment: Text.AlignRight }
                }
                MouseArea {
                    id: ma
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    onClicked: function (m) {
                        root.forceActiveFocus();
                        if (m.button === Qt.RightButton)
                            root.openRowMenu(item.pid, item, m.x, m.y);
                        else
                            root.selectedPid = item.pid;
                    }
                }
            }
        }
        VScroll { flick: list; anchors.right: list.right; anchors.top: list.top; anchors.bottom: list.bottom }

        T {
            anchors.centerIn: list
            visible: rows.count === 0
            text: root.snapshot ? "No matching processes" : "Reading processes…"
            color: Theme.inkVar
        }
    }

    Rectangle {
        id: details
        anchors.top: table.top
        anchors.bottom: parent.bottom; anchors.bottomMargin: 16
        anchors.right: parent.right; anchors.rightMargin: root.selected ? 16 : 0
        width: root.selected ? 300 : 0
        visible: root.selected !== null
        radius: Theme.round(Theme.rL)
        color: Theme.surfaceHigh
        border.width: Theme.m3Expressive ? 0 : 1
        border.color: Theme.border

        readonly property var p: root.selected || ({ name: "", pid: 0, ppid: 0, user: "", state: "", cpu: 0, rss: 0,
            threads: 0, nice: 0, started: 0, cmd: "", exe: "", mine: false })

        Item {
            id: dHead
            x: 16; y: 12
            width: parent.width - 24
            height: 36
            T { text: details.p.name; role: "title"; anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left; anchors.right: dClose.left }
            IconBtn { id: dClose; icon: "close"; tip: "Close (Esc)"; anchors.right: parent.right; onClicked: root.selectedPid = -1 }
        }

        Flickable {
            id: dBody
            anchors.top: dHead.bottom; anchors.topMargin: 8
            anchors.bottom: actions.top; anchors.bottomMargin: 8
            x: 16
            width: parent.width - 32
            clip: true
            contentHeight: fields.implicitHeight
            boundsBehavior: Flickable.StopAtBounds
            Column {
                id: fields
                width: dBody.width
                spacing: 8
                Repeater {
                    model: [
                        ["PID", details.p.pid], ["Parent", details.p.ppid], ["User", details.p.user],
                        ["State", root.stateName(details.p.state)], ["CPU", details.p.cpu.toFixed(1) + "%"],
                        ["Memory", root.memText(details.p.rss) + (root.snapshot
                            ? " · " + (100 * details.p.rss / Math.max(1, root.snapshot.memTotalKb)).toFixed(1) + "%" : "")],
                        ["Threads", details.p.threads], ["Nice", details.p.nice], ["Started", root.startedText(details.p.started)]
                    ]
                    Item {
                        id: field
                        required property var modelData
                        width: fields.width
                        height: 20
                        T { text: field.modelData[0]; role: "small"; color: Theme.inkVar; anchors.verticalCenter: parent.verticalCenter }
                        T { text: field.modelData[1]; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter }
                    }
                }
                T { text: "Command"; role: "small"; color: Theme.inkVar; topPadding: 8 }
                T {
                    width: parent.width
                    text: details.p.cmd || details.p.exe || "—"
                    font.family: Theme.mono
                    font.pixelSize: 12
                    wrapMode: Text.WrapAnywhere
                    elide: Text.ElideNone
                }
            }
        }

        Column {
            id: actions
            anchors.bottom: parent.bottom; anchors.bottomMargin: 16
            x: 16
            width: parent.width - 32
            spacing: 8
            T { visible: !details.p.mine; width: parent.width; wrapMode: Text.Wrap; elide: Text.ElideNone
                role: "small"; color: Theme.inkVar; text: "This process belongs to another user, so it cannot be changed here." }
            Btn { width: parent.width; kind: "tonal"; icon: "close"; text: "End process"; enabledBtn: details.p.mine
                onClicked: root.requestAction("term") }
            Btn { width: parent.width; kind: "outlined"; enabledBtn: details.p.mine
                icon: details.p.state === "T" ? "play_arrow" : "pause"
                text: details.p.state === "T" ? "Resume" : "Suspend"
                onClicked: root.requestAction(details.p.state === "T" ? "cont" : "stop") }
            Btn { width: parent.width; kind: "danger"; icon: "warning"; text: "Force kill"; enabledBtn: details.p.mine
                onClicked: root.requestAction("kill") }
        }
    }
}
