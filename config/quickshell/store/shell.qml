import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "shared"

// cyan1de package store.
//
// One surface over pacman's core/extra/multilib repositories, the AUR and
// Flathub. The Python backend returns JSON for lists and details and streams
// JSON lines for package actions, so the UI never blocks on a subprocess.
ShellRoot {
    id: root

    readonly property string home: Quickshell.env("HOME") || ""
    readonly property string backendPath: {
        let url = Qt.resolvedUrl("backend/store.py").toString();
        if (url.indexOf("file://") === 0)
            url = decodeURIComponent(url.substring(7));
        return url;
    }
    readonly property string cacheRoot:
        (Quickshell.env("XDG_CACHE_HOME") || (root.home + "/.cache"))
        + "/cyan1de/store"

    // -----------------------------------------------------------------------
    // Surface state
    // -----------------------------------------------------------------------
    property bool shown: false
    property bool closing: false
    property bool sidebarOpen: false
    readonly property bool compactSidebar: window.width <= 980
    onCompactSidebarChanged: if (!root.compactSidebar) root.sidebarOpen = false
    property string view: "browse"
    property string query: ""
    property string filter: "all"
    property string sortMode: "relevance"
    property int selected: 0

    // -----------------------------------------------------------------------
    // Data state
    // -----------------------------------------------------------------------
    property var apps: []
    property var featured: []
    property var installedApps: []
    property var updates: []
    property int updateCount: 0
    property var settings: ({ "sources": {} })
    property var repos: []
    property var tools: ({})
    property bool detected: false
    property bool detecting: false
    property bool loading: false
    property bool installedLoading: false
    property string errorText: ""
    // `loading` belongs to Browse; the installed list has its own flag.
    readonly property bool viewLoading: root.view === "browse" ? root.loading
        : (root.installedLoading && root.installedApps.length === 0)
    property real lastPopularAt: 0
    property real lastInstalledAt: 0
    property int searchToken: 0

    // -----------------------------------------------------------------------
    // Detail drawer
    // -----------------------------------------------------------------------
    property var detail: null
    property bool detailLoading: false
    property bool detailOpen: false
    property bool detailLoaded: false
    property int detailToken: 0

    // -----------------------------------------------------------------------
    // Operations
    // -----------------------------------------------------------------------
    property bool consoleOpen: false
    property bool consoleLoaded: false
    property bool consoleMinimized: false
    property string consoleTitle: ""
    property string actionStatus: ""
    property string actionKind: ""
    property var actionApp: null
    property bool actionRunning: false
    property bool actionDone: false
    property bool actionOk: false
    property bool actionFinalized: false
    property int actionProgress: -1
    property int actionExitCode: 0
    property var logs: []

    // -----------------------------------------------------------------------
    // Dialogs
    // -----------------------------------------------------------------------
    property bool confirmOpen: false
    property string confirmKind: ""
    property var confirmApp: null
    property bool passwordOpen: false
    property string passwordText: ""
    property var pendingAction: null
    property string passwordError: ""

    // -----------------------------------------------------------------------
    // Toast
    // -----------------------------------------------------------------------
    property string toastText: ""
    property string toastKind: "info"
    property bool toastShown: false

    // -----------------------------------------------------------------------
    // Helpers
    // -----------------------------------------------------------------------
    readonly property var filterOptions: [
        { "value": "all", "label": "All" },
        { "value": "core", "label": "core" },
        { "value": "extra", "label": "extra" },
        { "value": "multilib", "label": "multilib" },
        { "value": "aur", "label": "AUR" },
        { "value": "flathub", "label": "Flathub" }
    ]
    readonly property var sortOptions: [
        { "value": "relevance", "label": "Relevance" },
        { "value": "popularity", "label": "Popularity" },
        { "value": "name", "label": "Name" }
    ]
    readonly property var defaultSourcePriority: ["official", "aur", "flathub"]
    readonly property var sourcePriorityMeta: ({
        "official": {
            "label": "Arch Repositories",
            "description": "Official pacman repositories: core, extra and multilib."
        },
        "aur": {
            "label": "AUR",
            "description": "Arch User Repository community packages."
        },
        "flathub": {
            "label": "Flathub",
            "description": "Flatpak applications from the Flathub remote."
        }
    })

    function normalizePriorityKey(value) {
        const v = String(value || "").trim().toLowerCase();
        if (v === "official" || v === "arch" || v === "arch_repos"
                || v === "arch-repos" || v === "repos"
                || v === "repositories" || v === "pacman"
                || v === "core" || v === "extra" || v === "multilib")
            return "official";
        if (v === "aur")
            return "aur";
        if (v === "flathub" || v === "flatpak")
            return "flathub";
        return "";
    }

    readonly property var sourcePriority: {
        const raw = root.settings && Array.isArray(root.settings.sourcePriority)
            ? root.settings.sourcePriority : [];
        const out = [];
        for (let i = 0; i < raw.length; i++) {
            const key = root.normalizePriorityKey(raw[i]);
            if (key.length > 0 && out.indexOf(key) < 0)
                out.push(key);
        }
        for (let j = 0; j < root.defaultSourcePriority.length; j++) {
            const def = root.defaultSourcePriority[j];
            if (out.indexOf(def) < 0)
                out.push(def);
        }
        return out;
    }

    readonly property string sourcePrioritySummary: {
        const parts = [];
        for (let i = 0; i < root.sourcePriority.length; i++) {
            const key = root.sourcePriority[i];
            const meta = root.sourcePriorityMeta[key];
            parts.push(meta ? meta.label : key);
        }
        return parts.join("  →  ");
    }

    function sourceGroup(source) {
        const value = String(source || "").trim().toLowerCase();
        if (value === "core" || value === "extra" || value === "multilib"
                || value === "official" || value === "pacman")
            return "official";
        if (value === "aur")
            return "aur";
        if (value === "flathub" || value === "flatpak")
            return "flathub";
        return "";
    }

    function sourceRank(source) {
        const group = root.sourceGroup(source);
        const index = root.sourcePriority.indexOf(group);
        return index >= 0 ? index : 99;
    }

    readonly property var orderedFilterOptions: {
        const out = [];
        if (root.filterOptions.length > 0)
            out.push(root.filterOptions[0]);
        const groups = ({ "official": [], "aur": [], "flathub": [] });
        for (let i = 1; i < root.filterOptions.length; i++) {
            const option = root.filterOptions[i];
            const group = root.sourceGroup(option.value);
            if (groups[group])
                groups[group].push(option);
            else
                out.push(option);
        }
        for (let j = 0; j < root.sourcePriority.length; j++) {
            const list = groups[root.sourcePriority[j]] || [];
            for (let k = 0; k < list.length; k++)
                out.push(list[k]);
        }
        return out;
    }

    function sourceEnabled(key) {
        if (!root.settings || !root.settings.sources)
            return true;
        return root.settings.sources[key] !== false;
    }

    function sourceGroupEnabled(group) {
        if (group === "official")
            return root.sourceEnabled("core") || root.sourceEnabled("extra")
                || root.sourceEnabled("multilib");
        return root.sourceEnabled(group);
    }

    function toolLabel() {
        if (!root.tools)
            return "";
        if (root.tools.aurMode === "makepkg")
            return "makepkg";
        return root.tools.aurMode || "";
    }

    function countSource(value) {
        const list = root.baseApps;
        if (!list)
            return 0;
        if (value === "all") {
            let visible = 0;
            for (let i = 0; i < list.length; i++) {
                if (root.sourceEnabled(String(list[i].source))
                        || list[i].source === "local")
                    visible += 1;
            }
            return visible;
        }
        let total = 0;
        for (let i = 0; i < list.length; i++) {
            if (String(list[i].source) === value)
                total += 1;
        }
        return total;
    }

    readonly property var baseApps: {
        if (root.view === "installed")
            return root.installedApps;
        if (root.view === "updates") {
            const result = [];
            for (let i = 0; i < root.installedApps.length; i++) {
                if (root.installedApps[i].updateAvailable === true)
                    result.push(root.installedApps[i]);
            }
            return result;
        }
        return root.apps;
    }

    function localScore(app, q) {
        const name = String(app.id || "").toLowerCase();
        const display = String(app.name || "").toLowerCase();
        const summary = String(app.summary || "").toLowerCase();
        if (name === q || display === q) return 0;
        if (name.indexOf(q) === 0) return 1;
        if (display.indexOf(q) === 0) return 2;
        if (name.indexOf(q) >= 0) return 3;
        if (display.indexOf(q) >= 0) return 4;
        if (summary.indexOf(q) >= 0) return 5;
        return 6;
    }

    function popularityScore(app) {
        const installs = Number(app.installs) || 0;
        const votes = Number(app.votes) || 0;
        const pop = Number(app.popularity) || 0;
        return installs + votes * 12 + pop * 120;
    }

    readonly property var visibleApps: {
        const q = root.query.trim().toLowerCase();
        const installedView = root.view === "installed" || root.view === "updates";
        let list = [];

        for (let i = 0; i < root.baseApps.length; i++) {
            const app = root.baseApps[i];
            if (root.filter !== "all" && String(app.source) !== root.filter)
                continue;
            if (String(app.source) !== "local"
                    && !root.sourceEnabled(String(app.source)))
                continue;
            if (installedView && q.length > 0 && root.localScore(app, q) > 5)
                continue;
            list.push(app);
        }

        const mode = root.sortMode;
        const compareName = function (a, b) {
            return String(a.name || a.id).localeCompare(String(b.name || b.id));
        };
        if (mode === "name") {
            list.sort(compareName);
        } else if (mode === "popularity") {
            list.sort(function (a, b) {
                return root.popularityScore(b) - root.popularityScore(a)
                    || root.sourceRank(a.source) - root.sourceRank(b.source)
                    || compareName(a, b);
            });
        } else {
            // Relevance/default: source priority groups first, then query
            // relevance, then popularity within the same source group.
            list.sort(function (a, b) {
                const rankDiff = root.sourceRank(a.source)
                    - root.sourceRank(b.source);
                if (rankDiff !== 0)
                    return rankDiff;
                if (q.length > 0) {
                    const scoreDiff = root.localScore(a, q)
                        - root.localScore(b, q);
                    if (scoreDiff !== 0)
                        return scoreDiff;
                }
                const popDiff = root.popularityScore(b)
                    - root.popularityScore(a);
                return popDiff !== 0 ? popDiff : compareName(a, b);
            });
        }
        return list;
    }

    onVisibleAppsChanged: if (root.selected >= root.visibleApps.length)
        root.selected = 0

    readonly property int gridColumns: Math.max(1, Math.floor(contentArea.width / 266))

    readonly property string subtitle: {
        if (root.view === "settings")
            return "Sources, repositories and execution preferences";
        if (root.view === "installed")
            return root.installedApps.length + " packages · "
                + root.updateCount + " updates available";
        if (root.view === "updates")
            return root.updateCount > 0
                ? root.updateCount + " update" + (root.updateCount === 1 ? "" : "s") + " ready"
                : "Everything is up to date";
        if (root.query.trim().length > 0)
            return root.visibleApps.length + " results for “" + root.query.trim() + "”";
        return "Featured picks from core, extra, multilib, AUR and Flathub";
    }

    function showToast(text, kind) {
        root.toastText = String(text || "");
        root.toastKind = kind || "info";
        root.toastShown = false;
        toastTimer.restart();
    }

    // -----------------------------------------------------------------------
    // Backend calls
    // -----------------------------------------------------------------------
    Component { id: jsonCallComponent; JsonCall {} }

    property var activeCalls: ({})

    function callJson(key, args, callback, stdinText, sendStdin) {
        const previous = root.activeCalls[key];
        if (previous) {
            root.activeCalls[key] = null;
            previous.destroy();
        }
        const call = jsonCallComponent.createObject(root, {
            "args": args,
            "stdinPayload": stdinText || "",
            "sendStdin": sendStdin === true
        });
        if (!call) {
            if (callback) callback(null, "Could not start the backend");
            return;
        }
        root.activeCalls[key] = call;
        call.finished.connect(function (data) {
            root.activeCalls[key] = null;
            if (callback) callback(data, "");
        });
        call.failed.connect(function (message) {
            root.activeCalls[key] = null;
            if (callback) callback(null, String(message || "Backend error"));
        });
        call.start();
    }

    function loadDetect() {
        if (root.detecting)
            return;
        root.detecting = true;
        root.callJson("detect", ["detect"], function (data, err) {
            root.detecting = false;
            if (!data) {
                if (err)
                    console.warn("store detect:", err);
                return;
            }
            root.detected = true;
            root.repos = data.repos || [];
            root.tools = data.tools || ({});
            if (data.settings) {
                root.settings = data.settings;
                if (data.settings.sort)
                    root.sortMode = data.settings.sort;
            }
            if (root.filter !== "all" && !root.sourceEnabled(root.filter))
                root.filter = "all";
        });
    }

    function loadPopular(force) {
        if (!force && root.featured.length > 0
                && Date.now() - root.lastPopularAt < 120000) {
            root.searchToken++;
            root.loading = false;
            root.errorText = "";
            root.apps = root.featured;
            return;
        }
        root.loading = true;
        root.errorText = "";
        const token = ++root.searchToken;
        root.callJson("popular", ["popular"], function (data, err) {
            if (token !== root.searchToken)
                return;
            root.loading = false;
            if (!data) {
                root.errorText = err || "Could not load featured packages.";
                return;
            }
            root.featured = data.apps || [];
            root.apps = root.featured;
            root.lastPopularAt = Date.now();
            root.errorText = (data.errors && data.errors.length > 0)
                ? data.errors.join(" · ") : "";
            root.cacheRemoteIcons(root.apps);
        });
    }

    function runSearch(text) {
        const value = String(text || "").trim();
        if (value.length === 0) {
            root.loadPopular(false);
            return;
        }
        root.loading = true;
        root.errorText = "";
        const token = ++root.searchToken;
        root.callJson("search", ["search", value], function (data, err) {
            if (token !== root.searchToken)
                return;
            root.loading = false;
            if (!data) {
                root.apps = [];
                root.errorText = err || "Search failed.";
                return;
            }
            root.apps = data.apps || [];
            root.selected = 0;
            root.errorText = (data.errors && data.errors.length > 0)
                ? data.errors.join(" · ") : "";
            root.cacheRemoteIcons(root.apps);
        });
    }

    function cacheRemoteIcons(list) {
        const items = [];
        for (let i = 0; i < list.length && items.length < 48; i++) {
            const app = list[i];
            if (app.source !== "flathub" || !app.iconUrl)
                continue;
            if (String(app.icon || "").indexOf("http") !== 0)
                continue;
            items.push({
                "source": app.source,
                "id": app.id,
                "url": app.iconUrl
            });
        }
        if (items.length === 0)
            return;
        root.callJson("icons", ["cache-icons"], null,
            JSON.stringify({ "items": items }), true);
    }

    function loadInstalled(force) {
        if (root.installedLoading)
            return;
        if (!force && root.installedApps.length > 0
                && Date.now() - root.lastInstalledAt < 45000) {
            if (root.view === "installed" || root.view === "updates")
                root.apps = root.installedApps;
            return;
        }
        root.installedLoading = true;
        root.callJson("installed", ["installed"], function (data, err) {
            root.installedLoading = false;
            if (!data) {
                if (err)
                    root.showToast(err, "error");
                return;
            }
            root.installedApps = data.apps || [];
            root.updates = data.updates || [];
            root.updateCount = root.updates.length;
            root.lastInstalledAt = Date.now();
            if (root.view === "installed" || root.view === "updates")
                root.apps = root.installedApps;
        });
    }

    // -----------------------------------------------------------------------
    // Detail
    // -----------------------------------------------------------------------
    function openDetail(app) {
        if (!app)
            return;
        root.detail = app;
        root.detailOpen = true;
        root.detailLoading = true;
        const source = String(app.source || "");
        if (source === "local" || source.length === 0) {
            root.detailLoading = false;
            return;
        }
        const token = ++root.detailToken;
        root.callJson("info", ["info", source, String(app.id || "")],
            function (data, err) {
                if (token !== root.detailToken)
                    return;
                root.detailLoading = false;
                if (data) {
                    if (source === "flathub" && app.updateAvailable === true)
                        data.updateAvailable = true;
                    root.detail = data;
                } else if (err) {
                    root.showToast(err, "error");
                }
            });
    }

    function closeDetail() {
        root.detailOpen = false;
        root.detailToken += 1;
    }

    function reloadDetailIfOpen(app) {
        if (!root.detailOpen || !root.detail)
            return;
        if (String(root.detail.id) === String(app.id)
                && String(root.detail.source) === String(app.source))
            root.openDetail(Object.assign({}, root.detail,
                { "updateAvailable": false }));
    }

    // -----------------------------------------------------------------------
    // Actions
    // -----------------------------------------------------------------------
    function needsPassword(kind, app) {
        if (!root.tools || root.tools.sudoPasswordless === true)
            return false;
        if (root.settings.privilege !== "password")
            return false;
        if (kind === "refresh") {
            return app && (app.source === "pacman" || app.source === "flathub");
        }
        if (!app)
            return false;
        if (app.source === "aur")
            return true;
        if (app.source === "flathub")
            return (app.scope || root.settings.flatpakScope || "user") === "system";
        return app.source === "core" || app.source === "extra"
            || app.source === "multilib";
    }

    function requestAction(kind, app) {
        if (root.actionRunning) {
            root.showToast("Another operation is still running", "warning");
            return;
        }
        if (kind === "remove") {
            if (!app)
                return;
            if (app.protected === true) {
                root.showToast("This package is protected by cyan1de", "warning");
                return;
            }
            root.confirmKind = kind;
            root.confirmApp = app;
            root.confirmOpen = true;
            return;
        }
        beginAction(kind, app);
    }

    function beginAction(kind, app) {
        if (root.needsPassword(kind, app) && root.passwordText.length === 0) {
            root.pendingAction = { "kind": kind, "app": app };
            root.passwordOpen = true;
            root.passwordError = "";
            passwordField.text = "";
            passwordFocus.restart();
            return;
        }
        runAction(kind, app);
    }

    function runAction(kind, app) {
        const source = app && app.source ? String(app.source) : "pacman";
        const name = app && app.id ? String(app.id) : "repositories";
        const args = [kind];

        root.actionKind = kind;
        root.actionApp = app;
        root.actionRunning = true;
        root.actionDone = false;
        root.actionOk = false;
        root.actionFinalized = false;
        root.actionProgress = -1;
        root.actionExitCode = 0;
        root.logs = [];
        root.consoleMinimized = false;
        root.consoleOpen = true;

        if (kind === "refresh") {
            args.push(source === "pacman" ? "pacman" : source);
            root.consoleTitle = source === "flathub"
                ? "Refreshing Flatpak appstream" : "Refreshing pacman databases";
        } else if (kind === "add-flathub") {
            root.consoleTitle = "Adding the Flathub remote";
        } else {
            args.push(source);
            args.push(name);
            root.consoleTitle = (kind === "install" ? "Installing "
                : kind === "remove" ? "Removing " : "Updating ")
                + (app && app.name ? app.name : name);
        }
        root.actionStatus = "Starting…";

        const environment = {};
        if (root.settings.privilege === "password" && root.passwordText.length > 0)
            environment["CYAN1DE_STORE_AUTH"] = "password";
        actionProc.environment = environment;
        actionProc.stdinEnabled = root.settings.privilege === "password";

        const command = ["python3", root.backendPath].concat(args);
        actionProc.command = command;
        actionProc.running = true;
    }

    function handleActionLine(line) {
        let event = null;
        try {
            event = JSON.parse(line);
        } catch (e) {
            event = { "type": "log", "text": String(line || "") };
        }
        if (!event)
            return;
        if (event.type === "log") {
            const text = String(event.text || "");
            if (text.length === 0)
                return;
            const next = root.logs.slice();
            next.push(text);
            if (next.length > 500)
                next.splice(0, next.length - 500);
            root.logs = next;
            if (root.actionStatus === "Starting…")
                root.actionStatus = "Running…";
        } else if (event.type === "progress") {
            root.actionProgress = Math.max(0, Math.min(100, Number(event.value) || 0));
        } else if (event.type === "done") {
            root.actionDone = true;
            root.actionOk = event.ok === true;
        } else if (event.type === "error") {
            root.actionDone = true;
            root.actionOk = false;
            const next = root.logs.slice();
            next.push("error: " + String(event.error || ""));
            if (next.length > 500)
                next.splice(0, next.length - 500);
            root.logs = next;
        }
    }

    function finalizeAction(code) {
        if (root.actionFinalized)
            return;
        root.actionFinalized = true;
        root.actionRunning = false;
        root.actionStatus = root.actionOk ? "Completed" : "Failed"
            + (code !== 0 ? " (exit " + code + ")" : "");
        if (root.actionOk)
            root.actionProgress = 100;
        else
            root.passwordText = ""; // may have been mistyped: ask again

        const name = root.actionApp && root.actionApp.name
            ? root.actionApp.name : "packages";
        if (!root.shown) {
            // The window was closed mid-operation; report, then quit.
            Quickshell.execDetached(["notify-send", "cyan1de Store",
                root.consoleTitle + ": " + root.actionStatus]);
            exitTimer.restart();
            return;
        }
        if (root.actionOk) {
            root.showToast(root.actionKind === "remove"
                ? name + " removed"
                : root.actionKind === "update" ? name + " updated"
                : root.actionKind === "refresh" ? "Repositories refreshed"
                : root.actionKind === "add-flathub" ? "Flathub is ready"
                : name + " installed", "success");
            if (root.detailOpen && root.actionApp)
                root.reloadDetailIfOpen(root.actionApp);
            if (root.query.trim().length > 0 && root.view === "browse")
                root.runSearch(root.query);
            else if (root.view === "browse")
                root.loadPopular(true);
            root.loadInstalled(true);
            root.loadDetect();
        } else {
            root.showToast(root.actionKind === "remove" ? "Remove failed"
                : root.actionKind === "update" ? "Update failed"
                : root.actionKind === "refresh" ? "Refresh failed"
                : "Operation failed", "error");
        }
    }

    function launchApp(app) {
        if (!app)
            return;
        if (app.source === "flathub") {
            Quickshell.execDetached(["flatpak", "run", String(app.id)]);
        } else {
            let id = String(app.desktopId || "");
            if (id.length === 0) {
                root.showToast("No desktop launcher for this package", "warning");
                return;
            }
            id = id.replace(/\.desktop$/, "");
            Quickshell.execDetached(["gtk-launch", id]);
        }
        root.close();
    }

    // -----------------------------------------------------------------------
    // Settings
    // -----------------------------------------------------------------------
    function persistSettings() {
        if (!root.detected)
            return;
        root.callJson("save", ["save-settings", JSON.stringify(root.settings)],
            function (data, err) {
                if (err)
                    root.showToast("Could not save settings: " + err, "error");
            });
    }

    function patchSettings(mutator) {
        const next = JSON.parse(JSON.stringify(root.settings || {}));
        if (!next.sources)
            next.sources = {};
        if (!Array.isArray(next.sourcePriority))
            next.sourcePriority = root.sourcePriority.slice();
        mutator(next);
        root.settings = next;
        root.persistSettings();
    }

    function setSource(key, value) {
        root.patchSettings(function (next) {
            next.sources[key] = value;
        });
        if (!value && root.filter === key)
            root.filter = "all";
        if (value && root.view === "browse")
            root.loadPopular(false);
    }

    function moveSourcePriority(index, delta) {
        const list = root.sourcePriority.slice();
        const target = index + delta;
        if (index < 0 || index >= list.length
                || target < 0 || target >= list.length
                || index === target)
            return;
        const item = list.splice(index, 1)[0];
        list.splice(target, 0, item);
        root.patchSettings(function (next) {
            next.sourcePriority = list;
        });
    }

    function resetSourcePriority() {
        root.patchSettings(function (next) {
            next.sourcePriority = root.defaultSourcePriority.slice();
        });
    }

    function setSort(value) {
        root.sortMode = value;
        root.patchSettings(function (next) {
            next.sort = value;
        });
    }

    function setHelper(value) {
        root.patchSettings(function (next) {
            next.aurHelper = value;
        });
        root.loadDetect();
    }

    function setScope(value) {
        root.patchSettings(function (next) {
            next.flatpakScope = value;
        });
        root.loadDetect();
    }

    function setPrivilege(value) {
        root.patchSettings(function (next) {
            next.privilege = value;
        });
        root.passwordText = "";
        root.loadDetect();
    }

    onConfirmOpenChanged: {
        if (root.confirmOpen)
            Qt.callLater(function () {
                if (confirmCancelButton)
                    confirmCancelButton.forceActiveFocus(Qt.PopupFocusReason);
            });
    }

    onPasswordOpenChanged: {
        if (root.passwordOpen)
            Qt.callLater(function () {
                if (passwordField)
                    passwordField.forceActiveFocus(Qt.PopupFocusReason);
            });
    }

    onDetailOpenChanged: {
        if (root.detailOpen) {
            root.detailLoaded = true;
            Qt.callLater(function () {
                if (detailLoader.item)
                    detailLoader.item.focusInitial();
            });
        }
    }

    onConsoleOpenChanged: {
        if (root.consoleOpen) {
            root.consoleLoaded = true;
            Qt.callLater(function () {
                if (consoleLoader.item)
                    consoleLoader.item.focusInitial();
            });
        }
    }

    Component.onCompleted: Qt.callLater(function () {
        if (!root.shown)
            root.open();
    })

    // -----------------------------------------------------------------------
    // Navigation and window
    // -----------------------------------------------------------------------
    function open() {
        if (root.shown && !root.closing) {
            focusTimer.restart();
            return;
        }
        exitTimer.stop();
        root.closing = false;
        root.shown = true;
        root.sidebarOpen = false;
        root.selected = 0;
        root.loadDetect();
        if (root.apps.length === 0)
            root.loadPopular(false);
        root.loadInstalled(false);
        SoundFX.openCloseApplet();
        focusTimer.restart();
    }

    function close() {
        if (!root.shown || root.closing)
            return;
        root.closing = true;
        root.shown = false;
        root.sidebarOpen = false;
        root.passwordOpen = false;
        root.confirmOpen = false;
        root.passwordText = "";
        SoundFX.openCloseApplet();
        exitTimer.restart();
    }

    function toggle() {
        if (root.shown && !root.closing)
            root.close();
        else
            root.open();
    }

    function focusSearch() {
        field.forceActiveFocus();
        field.cursorPosition = field.text.length;
    }

    function moveSelection(delta) {
        if (root.visibleApps.length === 0)
            return;
        root.selected = Math.max(0, Math.min(root.visibleApps.length - 1,
            root.selected + delta));
        grid.positionViewAtIndex(root.selected, GridView.Contain);
    }

    function handleEscape() {
        if (root.passwordOpen) {
            SoundFX.button();
            root.passwordOpen = false;
            root.pendingAction = null;
            return;
        }
        if (root.confirmOpen) {
            SoundFX.button();
            root.confirmOpen = false;
            return;
        }
        if (root.detailOpen) {
            SoundFX.button();
            root.closeDetail();
            return;
        }
        if (root.consoleOpen && !root.consoleMinimized) {
            SoundFX.button();
            root.consoleMinimized = true;
            return;
        }
        if (root.query.length > 0) {
            SoundFX.button();
            field.text = "";
            root.query = "";
            root.focusSearch();
            return;
        }
        root.close();
    }

    function selectView(name) {
        if (root.detailOpen)
            root.closeDetail();
        root.sidebarOpen = false;
        root.view = name;
        root.selected = 0;
        root.query = "";
        field.text = "";
        if (name === "installed" || name === "updates") {
            root.loadInstalled(false);
            root.apps = root.installedApps;
        } else if (name === "browse") {
            root.apps = root.featured;
            if (root.apps.length === 0)
                root.loadPopular(false);
        }
        if (name === "installed" && root.updateCount === 0)
            root.loadInstalled(true);
        root.focusSearch();
    }

    function openFilter(value) {
        root.sidebarOpen = false;
        root.filter = value;
        root.selected = 0;
        if (root.view === "settings")
            root.view = "browse";
        if (root.view === "browse" && root.apps.length === 0)
            root.loadPopular(false);
    }

    // -----------------------------------------------------------------------
    // Timers and dynamic calls
    // -----------------------------------------------------------------------
    Timer {
        id: exitTimer
        interval: 30
        onTriggered: {
            root.closing = false;
            // Killing pacman mid-transaction can break the system, so stay
            // alive hidden; finalizeAction() quits when it is done.
            if (root.actionRunning)
                return;
            root.shown = false;
            root.detailOpen = false;
            root.consoleOpen = false;
            root.featured = [];
            root.apps = [];
            root.installedApps = [];
            root.updates = [];
            root.detail = null;
            root.logs = [];
            Qt.quit();
        }
    }

    Timer {
        id: focusTimer
        interval: 50
        onTriggered: root.focusSearch()
    }

    Timer {
        id: searchDebounce
        interval: 155
        onTriggered: {
            if (root.view !== "browse")
                return;
            if (root.query.trim().length === 0)
                root.loadPopular(false);
            else
                root.runSearch(root.query);
        }
    }

    Timer {
        id: toastTimer
        interval: 30
        onTriggered: root.toastShown = true
    }

    Timer {
        id: passwordFocus
        interval: 60
        onTriggered: passwordField.forceActiveFocus()
    }

    Timer {
        id: actionExitTimer
        interval: 160
        onTriggered: root.finalizeAction(root.actionExitCode)
    }

    Timer {
        id: installedPoll
        interval: 240000
        repeat: true
        running: root.shown
        onTriggered: if (root.shown) root.loadInstalled(true)
    }

    // -----------------------------------------------------------------------
    // The action process streams JSON lines.
    // -----------------------------------------------------------------------
    Process {
        id: actionProc

        stdinEnabled: false
        command: []

        onStarted: {
            if (root.settings.privilege === "password" && stdinEnabled)
                write(root.passwordText + "\n");
        }

        onExited: function (code, status) {
            root.actionExitCode = code;
            actionExitTimer.restart();
        }

        stdout: SplitParser {
            onRead: function (line) {
                root.handleActionLine(line);
            }
        }

        stderr: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                const raw = text.trim();
                if (raw.length > 0) {
                    root.handleActionLine(JSON.stringify({
                        "type": "log",
                        "text": raw
                    }));
                }
            }
        }
    }

    IpcHandler {
        target: "store"

        function open(): void { root.open() }
        function close(): void { root.close() }
        function toggle(): void { root.toggle() }
        function search(term: string): void {
            if (!root.shown)
                root.open();
            field.text = term;
            root.query = term;
        }
        function inspect(source: string, id: string): void {
            if (!root.shown)
                root.open();
            root.openDetail({
                "source": source,
                "repo": source,
                "id": id,
                "name": id,
                "installed": false
            });
        }
        function view(name: string): void {
            if (!root.shown)
                root.open();
            root.selectView(name);
        }
    }

    // -----------------------------------------------------------------------
    // Window
    // -----------------------------------------------------------------------
    FloatingWindow {
        id: window

        visible: root.shown
        title: "cyan1de Store"
        color: Theme.surface
        implicitWidth: 1180
        implicitHeight: 760
        minimumSize: Qt.size(820, 560)
        onClosed: root.close()

        Rectangle {
            id: card
            anchors.fill: parent
            color: Theme.surface
            clip: true

            MouseArea {
                anchors.fill: parent
                onClicked: {
                    SoundFX.button();
                    root.focusSearch();
                }
            }

            Keys.onPressed: function (event) {
                const fi = Window.activeFocusItem;
                const typing = fi && typeof fi.cursorPosition === "number";
                if (event.key === Qt.Key_F
                        && (event.modifiers & Qt.ControlModifier)) {
                    root.focusSearch();
                    event.accepted = true;
                    return;
                }
                if (event.key === Qt.Key_Tab
                        && (event.modifiers & Qt.ControlModifier)) {
                    const views = ["browse", "installed", "updates", "settings"];
                    let idx = views.indexOf(root.view);
                    if (idx < 0) idx = 0;
                    const dir = (event.modifiers & Qt.ShiftModifier) ? -1 : 1;
                    root.selectView(views[(idx + dir + views.length) % views.length]);
                    event.accepted = true;
                    return;
                }
                if (typing)
                    return;
                if ((event.key === Qt.Key_Slash || event.text === "/")
                        && !(event.modifiers & (Qt.ControlModifier
                            | Qt.AltModifier | Qt.MetaModifier))) {
                    root.focusSearch();
                    event.accepted = true;
                    return;
                }
                if ((event.modifiers & Qt.AltModifier)
                        && event.key >= Qt.Key_1 && event.key <= Qt.Key_4) {
                    const views = ["browse", "installed", "updates", "settings"];
                    SoundFX.tab();
                    root.selectView(views[event.key - Qt.Key_1]);
                    event.accepted = true;
                    return;
                }
                if (event.key === Qt.Key_Escape) {
                    root.handleEscape();
                    event.accepted = true;
                }
            }

            // -----------------------------------------------------------------
            // Header
            // -----------------------------------------------------------------
            Rectangle {
                id: header

                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                height: 68
                color: Theme.withAlpha(Theme.surfaceAlt, 0.28)

                MouseArea {
                    id: headerDrag
                    property real pressX: 0
                    property real pressY: 0
                    property bool moving: false
                    anchors.fill: parent
                    acceptedButtons: Qt.LeftButton
                    onPressed: function(m) {
                        headerDrag.pressX = m.x;
                        headerDrag.pressY = m.y;
                        headerDrag.moving = false;
                    }
                    onPositionChanged: function(m) {
                        if (!pressed || headerDrag.moving)
                            return;
                        if (Math.abs(m.x - headerDrag.pressX) + Math.abs(m.y - headerDrag.pressY) > 4) {
                            headerDrag.moving = true;
                            window.startSystemMove();
                        }
                    }
                    onReleased: headerDrag.moving = false
                    onDoubleClicked: window.maximized = !window.maximized
                }

                Row {
                    anchors.fill: parent
                    anchors.leftMargin: 18
                    anchors.rightMargin: 14
                    spacing: 14

                    // Brand
                    Row {
                        width: 186
                        height: parent.height
                        spacing: root.compactSidebar ? 7 : 11

                        // Hamburger toggles the sidebar when the window is narrow
                        Rectangle {
                            id: sidebarButton
                            visible: root.compactSidebar
                            width: 34
                            height: 34
                            radius: root.m3 ? 10 : 9
                            anchors.verticalCenter: parent.verticalCenter
                            activeFocusOnTab: visible
                            color: root.sidebarOpen
                                ? Theme.primaryContainer
                                : (sidebarArea.containsMouse || activeFocus
                                    ? Theme.hover : "transparent")
                            Behavior on color { ColorAnimation { duration: Theme.motionFast } }

                            Text {
                                anchors.centerIn: parent
                                text: "☰"
                                font.family: Theme.font
                                font.pixelSize: 16
                                color: root.sidebarOpen
                                    ? Theme.inkPrimaryC
                                    : (sidebarArea.containsMouse || sidebarButton.activeFocus
                                        ? Theme.text : Theme.subtext)
                            }

                            MouseArea {
                                id: sidebarArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    SoundFX.button();
                                    root.sidebarOpen = !root.sidebarOpen;
                                }
                            }

                            Keys.onReturnPressed: {
                                event.accepted = true;
                                SoundFX.button();
                                root.sidebarOpen = !root.sidebarOpen;
                            }
                            Keys.onSpacePressed: {
                                event.accepted = true;
                                SoundFX.button();
                                root.sidebarOpen = !root.sidebarOpen;
                            }

                            FocusRing {
                                focused: sidebarButton.activeFocus
                                baseRadius: sidebarButton.radius
                                ringColor: Theme.accent
                                m3Expressive: Theme.m3Expressive
                                ringInset: 0
                                pill: false
                            }
                        }

                        CyanIcon {
                            icon: "cyan1de-store"
                            size: 40
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 1

                            Text {
                                text: "cyan1de"
                                font.family: Theme.font
                                font.pixelSize: 14
                                font.weight: Font.Bold
                                color: Theme.text
                            }

                            Text {
                                text: "PACKAGE STORE"
                                font.family: Theme.mono
                                font.pixelSize: 7
                                font.letterSpacing: 1.5
                                color: Theme.dim
                            }
                        }
                    }

                    // Search
                    Rectangle {
                        id: searchBox

                        width: Math.min(560, Math.max(220,
                            header.width - 186 - 14 * 4 - 250))
                        height: Theme.m3Expressive ? 40 : 38
                        radius: Theme.m3Expressive ? height / 2 : 11
                        anchors.verticalCenter: parent.verticalCenter
                        color: Theme.m3Expressive
                            ? (field.activeFocus
                                ? Theme.surfaceContainerHighest
                                : Theme.surfaceContainerHigh)
                            : (root.query.length > 0 || field.activeFocus
                                ? Theme.withAlpha(Theme.surfaceAlt, 0.9)
                                : Theme.withAlpha(Theme.bg, 0.4))
                        border.width: 1
                        border.color: Theme.m3Expressive
                            ? (field.activeFocus
                                ? Theme.primary : Theme.outlineVariant)
                            : (field.activeFocus
                                ? Theme.withAlpha(Theme.accent, 0.62)
                                : Theme.border)

                        Behavior on border.color { ColorAnimation { duration: Theme.motionFast } }
                        Behavior on color { ColorAnimation { duration: Theme.motionFast } }

                        M3IconBadge {
                            visible: Theme.m3Expressive
                            width: 28
                            height: 28
                            anchors.left: parent.left
                            anchors.leftMargin: 7
                            anchors.verticalCenter: parent.verticalCenter
                            glyph: "󰍉"
                            kinds: ["cookie", "scallop", "clover", "blob"]
                            cycleInterval: 4400
                            animate: Theme.m3Expressive && root.shown
                                && !Theme.motionOff
                            spinDuration: 36000
                            color: Theme.withAlpha(Theme.primary, 0.20)
                            line: Theme.withAlpha(Theme.primary, 0.42)
                            lineWidth: 1
                            iconColor: Theme.primary
                            iconSize: 13
                            fontFamily: Theme.font
                            iconFont: Theme.iconFont
                            pixelArt: Theme.pixelIcons
                        }

                        PixelGlyph {
                            visible: !Theme.m3Expressive
                            x: 14
                            anchors.verticalCenter: parent.verticalCenter
                            glyph: "󰍉"
                            fontFamily: Theme.iconFont
                            pixelSize: 14

                            pixelIconSize: 22

                            pixelArt: Theme.pixelIcons
                            color: field.activeFocus ? Theme.accent : Theme.dim
                        }

                        TextInput {
                            id: field

                            anchors.left: parent.left
                            anchors.leftMargin: Theme.m3Expressive ? 4 : 14
                            anchors.right: clearButton.left
                            anchors.rightMargin: 4
                            anchors.verticalCenter: parent.verticalCenter
                            height: parent.height
                            verticalAlignment: TextInput.AlignVCenter
                            clip: true
                            selectByMouse: true
                            activeFocusOnTab: true
                            leftPadding: Theme.m3Expressive ? 38 : 24
                            rightPadding: 14
                            font.family: Theme.font
                            font.pixelSize: 12
                            color: Theme.text
                            selectionColor: Theme.withAlpha(Theme.accent, 0.4)
                            selectedTextColor: Theme.text

                            onTextChanged: {
                                if (root.query !== text)
                                    root.query = text;
                                if (root.view === "browse")
                                    searchDebounce.restart();
                                else
                                    searchDebounce.stop();
                            }

                            onAccepted: {
                                SoundFX.enter();
                                if (root.view === "settings") {
                                    root.view = "browse";
                                    searchDebounce.stop();
                                    if (root.query.trim().length === 0)
                                        root.loadPopular(false);
                                    else
                                        root.runSearch(root.query);
                                } else if (root.view === "browse"
                                        && (searchDebounce.running || root.loading)) {
                                    searchDebounce.stop();
                                    if (root.query.trim().length === 0)
                                        root.loadPopular(false);
                                    else
                                        root.runSearch(root.query);
                                } else if (root.visibleApps.length > 0) {
                                    root.openDetail(root.visibleApps[root.selected]);
                                }
                            }

                            Keys.onEscapePressed: function (event) {
                                root.handleEscape();
                                event.accepted = true;
                            }
                            Keys.onDownPressed: function (event) {
                                root.moveSelection(root.gridColumns);
                                event.accepted = true;
                            }
                            Keys.onUpPressed: function (event) {
                                root.moveSelection(-root.gridColumns);
                                event.accepted = true;
                            }
                            Keys.onLeftPressed: function (event) {
                                if (cursorPosition === 0) {
                                    root.moveSelection(-1);
                                    event.accepted = true;
                                } else {
                                    event.accepted = false;
                                }
                            }
                            Keys.onRightPressed: function (event) {
                                if (cursorPosition >= text.length) {
                                    root.moveSelection(1);
                                    event.accepted = true;
                                } else {
                                    event.accepted = false;
                                }
                            }
                            Keys.onPressed: function (event) {
                                if (event.key === Qt.Key_F
                                        && (event.modifiers & Qt.ControlModifier)) {
                                    root.focusSearch();
                                    event.accepted = true;
                                    return;
                                }
                                if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                    if (event.modifiers & Qt.ControlModifier) {
                                        if (root.visibleApps.length > 0) {
                                            const app = root.visibleApps[root.selected];
                                            SoundFX.enter();
                                            if (!app.installed)
                                                root.requestAction("install", app);
                                            else if (app.updateAvailable)
                                                root.requestAction("update", app);
                                            else
                                                root.openDetail(app);
                                        }
                                        event.accepted = true;
                                    }
                                }
                            }
                        }

                        Rectangle {
                            id: clearButton

                            width: field.text.length > 0 ? 24 : 0
                            height: 24
                            radius: Theme.m3Expressive ? height / 2 : 7
                            opacity: field.text.length > 0 ? 1 : 0
                            scale: field.text.length > 0 ? 1 : 0.35
                            visible: opacity > 0.01
                            anchors.right: hint.left
                            anchors.rightMargin: 6
                            anchors.verticalCenter: parent.verticalCenter
                            color: clearArea.containsMouse || activeFocus ? Theme.hover : "transparent"
                            activeFocusOnTab: field.text.length > 0

                            Behavior on width {
                                NumberAnimation {
                                    duration: Theme.m3Expressive
                                        ? Theme.motionSpringFast : Theme.motionFast
                                    easing.type: Theme.m3Expressive
                                        ? Theme.springEasing : Easing.OutCubic
                                    easing.overshoot: Theme.m3Expressive ? 1.18 : 1.0
                                }
                            }
                            Behavior on opacity {
                                NumberAnimation {
                                    duration: Theme.motionFast
                                    easing.type: Easing.OutCubic
                                }
                            }
                            Behavior on scale {
                                NumberAnimation {
                                    duration: Theme.m3Expressive
                                        ? Theme.motionSpringFast : Theme.motionFast
                                    easing.type: Theme.m3Expressive
                                        ? Theme.springEasing : Easing.OutCubic
                                    easing.overshoot: Theme.m3Expressive ? 1.3 : 1.0
                                }
                            }

                            PixelGlyph {
                                anchors.centerIn: parent
                                glyph: "󰅖"
                                fontFamily: Theme.iconFont
                                pixelSize: 11

                                pixelIconSize: 15

                                pixelArt: Theme.pixelIcons
                                color: clearArea.containsMouse ? Theme.text : Theme.subtext
                            }

                            MouseArea {
                                id: clearArea
                                anchors.fill: parent
                                enabled: field.text.length > 0
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    SoundFX.button();
                                    field.text = "";
                                    root.query = "";
                                    root.loadPopular(false);
                                    root.focusSearch();
                                }
                            }

                            Keys.onReturnPressed: {
                                event.accepted = true;
                                SoundFX.enter();
                                field.text = "";
                                root.query = "";
                                root.focusSearch();
                            }
                            Keys.onSpacePressed: {
                                event.accepted = true;
                                SoundFX.button();
                                field.text = "";
                                root.query = "";
                                root.focusSearch();
                            }
                        }

                        TypingFeedback {
                            anchors.fill: parent
                            z: 20
                            input: field
                            container: searchBox
                            accentColor: Theme.accent
                            placeholderColor: Theme.dim
                            placeholderText: "Search packages, AUR and Flathub…"
                            placeholderPixelSize: 11
                            cornerRadius: searchBox.radius
                            m3Expressive: Theme.m3Expressive
                            reducedMotion: Theme.reducedMotion
                            performanceMode: Theme.performanceMode
                        }

                        Rectangle {
                            id: hint

                            width: 38
                            height: 20
                            radius: 6
                            anchors.right: parent.right
                            anchors.rightMargin: 9
                            anchors.verticalCenter: parent.verticalCenter
                            color: Theme.withAlpha(Theme.bg, 0.45)
                            border.width: 1
                            border.color: Theme.border

                            Text {
                                anchors.centerIn: parent
                                text: "/"
                                font.family: Theme.mono
                                font.pixelSize: 9
                                color: Theme.dim
                            }
                        }

                        Shortcut {
                            sequence: "Ctrl+F"
                            context: Qt.WindowShortcut
                            onActivated: root.focusSearch()
                        }

                        // "/" focuses search from anywhere in the surface. While
                        // the field already has focus it is disabled so the
                        // character can still be typed.
                        Shortcut {
                            sequence: "/"
                            context: Qt.WindowShortcut
                            enabled: !field.activeFocus
                                && !root.passwordOpen && !root.confirmOpen
                            onActivated: root.focusSearch()
                        }
                    }

                    Item {
                        width: Math.max(0, header.width - 18 - 14 - 186
                            - searchBox.width - 34 - 34 - 14 * 4)
                        height: 1
                    }

                    // Refresh all databases
                    Rectangle {
                        id: refreshButton
                        width: 34
                        height: 34
                        radius: 9
                        anchors.verticalCenter: parent.verticalCenter
                        activeFocusOnTab: !root.actionRunning
                        enabled: !root.actionRunning
                        color: refreshArea.containsMouse || activeFocus
                            ? Theme.hover : "transparent"
                        opacity: root.actionRunning ? 0.45 : 1

                        PixelGlyph {
                            anchors.centerIn: parent
                            glyph: "󰑐"
                            fontFamily: Theme.iconFont
                            pixelSize: 14

                            pixelIconSize: 22

                            pixelArt: Theme.pixelIcons
                            color: refreshArea.containsMouse || refreshButton.activeFocus
                                ? Theme.text : Theme.subtext
                        }

                        MouseArea {
                            id: refreshArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            enabled: !root.actionRunning
                            onClicked: {
                                SoundFX.button();
                                root.requestAction("refresh",
                                    { "source": "pacman", "id": "pacman",
                                      "name": "pacman databases" });
                            }
                        }

                        Keys.onReturnPressed: {
                            event.accepted = true;
                            SoundFX.enter();
                            if (!root.actionRunning)
                                root.requestAction("refresh",
                                    { "source": "pacman", "id": "pacman",
                                      "name": "pacman databases" });
                        }
                        Keys.onSpacePressed: {
                            event.accepted = true;
                            SoundFX.button();
                            if (!root.actionRunning)
                                root.requestAction("refresh",
                                    { "source": "pacman", "id": "pacman",
                                      "name": "pacman databases" });
                        }

                        FocusRing {
                            focused: refreshButton.activeFocus
                            baseRadius: refreshButton.radius
                            ringColor: Theme.accent
                            m3Expressive: Theme.m3Expressive
                            ringInset: 0
                            pill: false
                        }
                    }

                    // Close
                    Rectangle {
                        id: closeButton
                        width: 34
                        height: 34
                        radius: 9
                        anchors.verticalCenter: parent.verticalCenter
                        activeFocusOnTab: true
                        color: closeArea.containsMouse || activeFocus
                            ? Theme.withAlpha(Theme.red, 0.16) : "transparent"

                        PixelGlyph {
                            anchors.centerIn: parent
                            glyph: "󰅖"
                            fontFamily: Theme.iconFont
                            pixelSize: 14

                            pixelIconSize: 22

                            pixelArt: Theme.pixelIcons
                            color: closeArea.containsMouse || closeButton.activeFocus
                                ? Theme.red : Theme.subtext
                        }

                        MouseArea {
                            id: closeArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.close()
                        }

                        Keys.onReturnPressed: {
                            event.accepted = true;
                            root.close();
                        }
                        Keys.onSpacePressed: {
                            event.accepted = true;
                            root.close();
                        }

                        FocusRing {
                            focused: closeButton.activeFocus
                            baseRadius: closeButton.radius
                            ringColor: Theme.red
                            m3Expressive: Theme.m3Expressive
                            ringInset: 0
                            pill: false
                        }
                    }
                }
            }

            Rectangle {
                anchors.top: header.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                height: 1
                color: Theme.border
            }

            // -----------------------------------------------------------------
            // Body: sidebar + content
            // -----------------------------------------------------------------
            Row {
                anchors.top: header.bottom
                anchors.topMargin: 1
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom

                // Sidebar
                Column {
                    id: sidebar

                    width: root.compactSidebar ? (root.sidebarOpen ? 216 : 0) : 216
                    height: parent.height
                    visible: width > 0
                    clip: true
                    spacing: 0
                    Behavior on width {
                        NumberAnimation {
                            duration: Theme.motionBase
                            easing.type: Easing.OutCubic
                        }
                    }

                    Item {
                        width: parent.width
                        height: 12
                    }

                    Column {
                        width: parent.width
                        spacing: 2

                        NavItem {
                            width: parent.width - 20
                            x: 10
                            icon: "󰀻"
                            label: "Browse"
                            shapeOffset: 0
                            active: root.view === "browse"
                            onClicked: root.selectView("browse")
                        }

                        NavItem {
                            width: parent.width - 20
                            x: 10
                            icon: "󰏗"
                            label: "Installed"
                            shapeOffset: 1
                            active: root.view === "installed"
                            badge: root.installedApps.length
                            onClicked: root.selectView("installed")
                        }

                        NavItem {
                            width: parent.width - 20
                            x: 10
                            icon: "󰚰"
                            label: "Updates"
                            shapeOffset: 2
                            active: root.view === "updates"
                            badge: root.updateCount
                            onClicked: root.selectView("updates")
                        }

                        NavItem {
                            width: parent.width - 20
                            x: 10
                            icon: "󰒓"
                            label: "Settings"
                            shapeOffset: 3
                            active: root.view === "settings"
                            onClicked: root.selectView("settings")
                        }
                    }

                    Item { width: 1; height: 14 }

                    Text {
                        x: 20
                        text: "REPOSITORIES"
                        font.family: Theme.mono
                        font.pixelSize: 8
                        font.letterSpacing: 1.1
                        color: Theme.dim
                    }

                    Item { width: 1; height: 7 }

                    Column {
                        width: parent.width
                        spacing: 1

                        Repeater {
                            model: root.repos

                            delegate: Item {
                                id: repoSidebarItem
                                required property var modelData
                                required property int index

                                width: sidebar.width
                                height: 32
                                activeFocusOnTab: modelData.available
                                enabled: modelData.available

                                Keys.onPressed: function (event) {
                                    if (event.key === Qt.Key_Up) {
                                        const p = repoSidebarItem.parent;
                                        for (let i = index - 1; i >= 0; i--) {
                                            const it = p.children[i];
                                            if (it && it.activeFocusOnTab && it.visible) {
                                                it.forceActiveFocus(Qt.TabFocusReason);
                                                break;
                                            }
                                        }
                                        event.accepted = true;
                                    } else if (event.key === Qt.Key_Down) {
                                        const p = repoSidebarItem.parent;
                                        for (let i = index + 1; i < p.children.length; i++) {
                                            const it = p.children[i];
                                            if (it && it.activeFocusOnTab && it.visible) {
                                                it.forceActiveFocus(Qt.TabFocusReason);
                                                break;
                                            }
                                        }
                                        event.accepted = true;
                                    } else if (event.key === Qt.Key_Return
                                            || event.key === Qt.Key_Enter
                                            || event.key === Qt.Key_Space) {
                                        if (modelData.available) {
                                            SoundFX.radio();
                                            root.openFilter(modelData.id);
                                        }
                                        event.accepted = true;
                                    }
                                }

                                FocusRing {
                                    focused: repoSidebarItem.activeFocus
                                    baseRadius: 8
                                    ringColor: Theme.accent
                                    m3Expressive: Theme.m3Expressive
                                    ringInset: 0
                                    pill: false
                                }

                                readonly property color dotColor:
                                    modelData.available ? Theme.green
                                    : (modelData.enabled ? Theme.yellow : Theme.red)

                                Rectangle {
                                    x: 20
                                    width: 5
                                    height: 5
                                    radius: 2.5
                                    anchors.verticalCenter: parent.verticalCenter
                                    color: dotColor
                                }

                                Text {
                                    x: 32
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: Theme.sourceLabel(modelData.id)
                                    font.family: Theme.mono
                                    font.pixelSize: 10
                                    color: root.filter === modelData.id
                                        ? Theme.text : Theme.subtext
                                }

                                Text {
                                    anchors.right: parent.right
                                    anchors.rightMargin: 18
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: modelData.available
                                        ? String(modelData.packages) : "off"
                                    font.family: Theme.mono
                                    font.pixelSize: 8
                                    color: modelData.available ? Theme.dim : dotColor
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: modelData.available
                                        ? Qt.PointingHandCursor : Qt.ArrowCursor
                                    onClicked: if (modelData.available) {
                                        SoundFX.radio();
                                        root.openFilter(modelData.id);
                                    }
                                }
                            }
                        }

                        // AUR
                        Item {
                            id: aurSidebarItem
                            width: sidebar.width
                            height: 32
                            activeFocusOnTab: true

                            Keys.onReturnPressed: {
                                event.accepted = true;
                                SoundFX.radio();
                                root.openFilter("aur");
                            }
                            Keys.onSpacePressed: {
                                event.accepted = true;
                                SoundFX.radio();
                                root.openFilter("aur");
                            }

                            FocusRing {
                                focused: aurSidebarItem.activeFocus
                                baseRadius: 8
                                ringColor: Theme.accent
                                m3Expressive: Theme.m3Expressive
                                ringInset: 0
                                pill: false
                            }

                            Rectangle {
                                x: 20
                                width: 5
                                height: 5
                                radius: 2.5
                                anchors.verticalCenter: parent.verticalCenter
                                color: root.tools.aurOnline && root.toolLabel().length > 0
                                    ? Theme.green
                                    : (root.toolLabel().length > 0
                                        ? Theme.yellow : Theme.red)
                            }

                            Text {
                                x: 32
                                anchors.verticalCenter: parent.verticalCenter
                                text: "AUR"
                                font.family: Theme.mono
                                font.pixelSize: 10
                                color: root.filter === "aur" ? Theme.text : Theme.subtext
                            }

                            Text {
                                anchors.right: parent.right
                                anchors.rightMargin: 18
                                anchors.verticalCenter: parent.verticalCenter
                                text: root.toolLabel().length > 0 ? root.toolLabel() : "none"
                                font.family: Theme.mono
                                font.pixelSize: 8
                                color: root.toolLabel().length > 0 ? Theme.dim : Theme.red
                            }

                            MouseArea {
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    SoundFX.radio();
                                    root.openFilter("aur");
                                }
                            }
                        }

                        // Flathub
                        Item {
                            id: flathubSidebarItem
                            width: sidebar.width
                            height: 32
                            activeFocusOnTab: true

                            Keys.onReturnPressed: {
                                event.accepted = true;
                                SoundFX.radio();
                                root.openFilter("flathub");
                            }
                            Keys.onSpacePressed: {
                                event.accepted = true;
                                SoundFX.radio();
                                root.openFilter("flathub");
                            }

                            FocusRing {
                                focused: flathubSidebarItem.activeFocus
                                baseRadius: 8
                                ringColor: Theme.accent
                                m3Expressive: Theme.m3Expressive
                                ringInset: 0
                                pill: false
                            }

                            Rectangle {
                                x: 20
                                width: 5
                                height: 5
                                radius: 2.5
                                anchors.verticalCenter: parent.verticalCenter
                                color: root.tools.flatpakBin ? Theme.green : Theme.red
                            }

                            Text {
                                x: 32
                                anchors.verticalCenter: parent.verticalCenter
                                text: "Flathub"
                                font.family: Theme.mono
                                font.pixelSize: 10
                                color: root.filter === "flathub" ? Theme.text : Theme.subtext
                            }

                            Text {
                                anchors.right: parent.right
                                anchors.rightMargin: 18
                                anchors.verticalCenter: parent.verticalCenter
                                text: root.tools.flatpakBin ? "flatpak" : "missing"
                                font.family: Theme.mono
                                font.pixelSize: 8
                                color: root.tools.flatpakBin ? Theme.dim : Theme.red
                            }

                            MouseArea {
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    SoundFX.radio();
                                    root.openFilter("flathub");
                                }
                            }
                        }
                    }

                    Item { width: 1; height: 16 }

                    Rectangle {
                        x: 10
                        width: parent.width - 20
                        height: 1
                        color: Theme.border
                    }

                    Item { width: 1; height: 14 }

                    // Footer status
                    Item {
                        x: 16
                        width: parent.width - 32
                        height: 46

                        Column {
                            width: parent.width
                            spacing: 3

                            Text {
                                text: root.installedLoading ? "Reading package databases…"
                                    : "cache"
                                font.family: Theme.mono
                                font.pixelSize: 8
                                color: Theme.dim
                            }

                            Text {
                                width: parent.width
                                text: root.cacheRoot
                                elide: Text.ElideMiddle
                                font.family: Theme.mono
                                font.pixelSize: 7
                                color: Theme.withAlpha(Theme.dim, 0.8)
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                SoundFX.button();
                                Quickshell.execDetached(["xdg-open", root.cacheRoot]);
                            }
                        }
                    }
                }

                // Divider
                Rectangle {
                    width: sidebar.visible ? 1 : 0
                    height: parent.height
                    color: Theme.border
                }

                // Main content
                Item {
                    id: contentArea

                    width: parent.width - sidebar.width - (sidebar.visible ? 1 : 0)
                    height: parent.height

                    // Page header
                    Item {
                        id: pageHeader

                        anchors.top: parent.top
                        anchors.left: parent.left
                        anchors.right: parent.right
                        height: 66

                        Column {
                            x: 18
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 3

                            Text {
                                text: root.view === "installed" ? "Installed"
                                    : root.view === "updates" ? "Updates"
                                    : root.view === "settings" ? "Settings"
                                    : (root.query.trim().length > 0
                                        ? "Search" : "Discover")
                                font.family: Theme.font
                                font.pixelSize: 20
                                font.weight: Font.Bold
                                color: Theme.text
                            }

                            Text {
                                text: root.subtitle
                                font.family: Theme.mono
                                font.pixelSize: 9
                                color: Theme.dim
                            }
                        }

                        Item {
                            id: sortBar

                            anchors.right: parent.right
                            anchors.rightMargin: 18
                            anchors.verticalCenter: parent.verticalCenter
                            width: sortRow.implicitWidth
                            height: 24
                            visible: root.view !== "settings"

                            readonly property int chipPadding: Theme.m3Expressive ? 12 : 8
                            // Direct reference to the selected delegate. The pill
                            // geometry below binds straight to this item's live
                            // x/width so it is correct on first layout and slides
                            // smoothly when the selection changes.
                            property Item activeItem: null
                            property bool highlightReady: false
                            property bool highlightAnimate: false

                            function refreshActiveItem() {
                                let next = null;
                                for (let i = 0; i < sortRepeater.count; i++) {
                                    const item = sortRepeater.itemAt(i);
                                    if (!item)
                                        continue;
                                    if (String(item.modelData.value)
                                            === String(root.sortMode)) {
                                        next = item;
                                        break;
                                    }
                                }
                                activeItem = next;
                            }

                            function armHighlight() {
                                // First layout/show must snap to the measured
                                // chip without animating from a stale 0 width.
                                highlightAnimate = false;
                                highlightReady = false;
                                refreshActiveItem();
                                Qt.callLater(function () {
                                    sortBar.refreshActiveItem();
                                    Qt.callLater(function () {
                                        if (sortBar.activeItem
                                                && sortBar.activeItem.width > 0) {
                                            sortBar.highlightReady = true;
                                            sortBar.highlightAnimate = true;
                                        }
                                    });
                                });
                            }

                            Connections {
                                target: root
                                function onSortModeChanged() {
                                    sortBar.refreshActiveItem();
                                }
                                function onSortOptionsChanged() {
                                    sortBar.armHighlight();
                                }
                                function onShownChanged() {
                                    if (root.shown)
                                        sortBar.armHighlight();
                                    else
                                        sortBar.highlightAnimate = false;
                                }
                            }

                            Connections {
                                target: Theme
                                ignoreUnknownSignals: true
                                function onM3ExpressiveChanged() { sortBar.armHighlight() }
                                function onUiStyleChanged() { sortBar.armHighlight() }
                                function onFontChanged() { sortBar.armHighlight() }
                                function onMonoChanged() { sortBar.armHighlight() }
                            }

                            onVisibleChanged: if (visible) armHighlight()
                            Component.onCompleted: armHighlight()

                            Rectangle {
                                z: 0
                                x: sortBar.activeItem ? sortBar.activeItem.x : 0
                                y: 0
                                width: sortBar.activeItem ? sortBar.activeItem.width : 0
                                height: sortBar.height
                                radius: Theme.m3Expressive ? height / 2 : Theme.controlRadius
                                color: Theme.m3Expressive
                                    ? Theme.secondaryContainer : Theme.active
                                border.width: Theme.m3Expressive ? 0 : 1
                                border.color: Theme.accent
                                visible: sortBar.activeItem !== null
                                    && sortBar.activeItem.width > 0

                                Behavior on x {
                                    enabled: sortBar.highlightAnimate && !Theme.motionOff
                                    SpringAnimation {
                                        spring: Theme.m3eSpring
                                        damping: Theme.m3eDamping
                                        mass: Theme.m3eMass
                                        epsilon: Theme.m3ePixelEpsilon
                                    }
                                }
                                Behavior on width {
                                    enabled: sortBar.highlightAnimate && !Theme.motionOff
                                    SpringAnimation {
                                        spring: Theme.m3eSpring
                                        damping: Theme.m3eDamping
                                        mass: Theme.m3eMass
                                        epsilon: Theme.m3ePixelEpsilon
                                    }
                                }
                                Behavior on radius {
                                    enabled: Theme.m3Expressive && !Theme.motionOff
                                    NumberAnimation {
                                        duration: Theme.m3eMorphDuration
                                        easing.type: Theme.springEasing
                                        easing.overshoot: Theme.m3eMorphOvershoot
                                    }
                                }
                            }

                            Row {
                                id: sortRow
                                z: 1
                                anchors.fill: parent
                                spacing: 4

                                Repeater {
                                    id: sortRepeater
                                    model: root.sortOptions

                                    delegate: Item {
                                        id: sortChip
                                        required property var modelData
                                        required property int index
                                        readonly property bool isActive:
                                            String(modelData.value) === String(root.sortMode)
                                        activeFocusOnTab: true

                                        function focusSortSibling(delta) {
                                            const nextIndex = (index + delta
                                                + sortRepeater.count)
                                                % sortRepeater.count;
                                            const item = sortRepeater.itemAt(nextIndex);
                                            if (item && item.forceActiveFocus)
                                                item.forceActiveFocus(Qt.TabFocusReason);
                                        }

                                        Keys.onPressed: function (event) {
                                            if (event.key === Qt.Key_Left) {
                                                focusSortSibling(-1);
                                                event.accepted = true;
                                            } else if (event.key === Qt.Key_Right) {
                                                focusSortSibling(1);
                                                event.accepted = true;
                                            } else if (event.key === Qt.Key_Return
                                                    || event.key === Qt.Key_Enter
                                                    || event.key === Qt.Key_Space) {
                                                SoundFX.radio();
                                                root.setSort(modelData.value);
                                                event.accepted = true;
                                            }
                                        }

                                        FocusRing {
                                            focused: sortChip.activeFocus
                                            baseRadius: Theme.m3Expressive
                                                ? sortChip.height / 2
                                                : Theme.controlRadius
                                            ringColor: Theme.accent
                                            m3Expressive: Theme.m3Expressive
                                            ringInset: 0
                                        }

                                        // Measure with the bold face so chip boxes
                                        // never grow/shrink into the active pill or
                                        // clip the label while switching sort mode.
                                        width: Math.ceil(sortMeasure.implicitWidth)
                                            + sortBar.chipPadding * 2
                                        height: sortBar.height

                                        function notifyActiveGeometry() {
                                            if (sortChip.isActive)
                                                sortBar.refreshActiveItem();
                                        }
                                        onIsActiveChanged: notifyActiveGeometry()
                                        onWidthChanged: notifyActiveGeometry()
                                        onXChanged: notifyActiveGeometry()
                                        Component.onCompleted: if (isActive) sortBar.refreshActiveItem()

                                        Behavior on width {
                                            NumberAnimation {
                                                duration: Theme.m3Expressive
                                                    ? Theme.m3eSpringBase : Theme.motionBase
                                                easing.type: Theme.m3Expressive
                                                    ? Theme.springEasing : Easing.OutCubic
                                                easing.overshoot: Theme.m3eOvershootSoft
                                            }
                                        }

                                        Text {
                                            id: sortMeasure
                                            visible: false
                                            text: modelData.label
                                            font.family: Theme.mono
                                            font.pixelSize: 9
                                            font.weight: Font.DemiBold
                                            wrapMode: Text.NoWrap
                                        }

                                        M3AnimatedText {
                                            id: sortText
                                            anchors.centerIn: parent
                                            width: implicitWidth
                                            height: implicitHeight
                                            horizontalAlignment: Text.AlignHCenter
                                            text: modelData.label
                                            font.family: Theme.mono
                                            font.pixelSize: 9
                                            font.weight: sortChip.isActive
                                                ? Font.DemiBold : Font.Normal
                                            color: sortChip.isActive
                                                ? (Theme.m3Expressive
                                                    ? Theme.onSecondaryContainer
                                                    : Theme.text)
                                                : Theme.dim
                                            m3Expressive: Theme.m3Expressive
                                            reducedMotion: Theme.reducedMotion
                                            performanceMode: Theme.performanceMode
                                        }

                                        MouseArea {
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                SoundFX.radio();
                                                root.setSort(modelData.value);
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Filter chips
                    Item {
                        id: filterBar

                        anchors.top: pageHeader.bottom
                        anchors.left: parent.left
                        anchors.right: parent.right
                        height: 40
                        visible: root.view !== "settings"

                        Flickable {
                            anchors.fill: parent
                            anchors.leftMargin: 18
                            anchors.rightMargin: 18
                            contentWidth: chipRow.width + 10
                            contentHeight: height
                            clip: true
                            boundsBehavior: Flickable.StopAtBounds
                            flickableDirection: Flickable.HorizontalFlick

                            Row {
                                id: chipRow
                                x: 4
                                y: 6
                                spacing: 7

                                Repeater {
                                    model: root.orderedFilterOptions

                                    delegate: FilterChip {
                                        required property var modelData

                                        label: modelData.label
                                        value: modelData.value
                                        active: root.filter === modelData.value
                                        count: root.countSource(modelData.value)
                                        enabled: modelData.value === "all"
                                            || root.sourceEnabled(modelData.value)
                                        onClicked: root.openFilter(modelData.value)
                                    }
                                }
                            }
                        }
                    }

                    // Error line
                    Rectangle {
                        id: errorLine

                        anchors.top: root.view === "settings"
                            ? pageHeader.bottom : filterBar.bottom
                        anchors.left: parent.left
                        anchors.right: parent.right
                        height: visible ? 26 : 0
                        visible: root.errorText.length > 0 && !root.viewLoading
                        color: Theme.withAlpha(Theme.yellow, 0.08)

                        Text {
                            anchors.left: parent.left
                            anchors.leftMargin: 18
                            anchors.right: parent.right
                            anchors.rightMargin: 18
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.errorText
                            elide: Text.ElideRight
                            font.family: Theme.mono
                            font.pixelSize: 8
                            color: Theme.yellow
                        }
                    }

                    // Content
                    Item {
                        id: resultArea

                        anchors.top: errorLine.visible ? errorLine.bottom
                            : (root.view === "settings"
                                ? pageHeader.bottom : filterBar.bottom)
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        // Leave room so the minimized log bar hides no cards.
                        anchors.bottomMargin: root.consoleOpen
                            && root.consoleMinimized && consoleLoader.item
                            ? consoleLoader.item.height + 20 : 12

                        // Package grid
                        GridView {
                            id: grid

                            anchors.fill: parent
                            anchors.leftMargin: 14
                            anchors.rightMargin: 14
                            visible: root.view !== "settings"
                                && !root.viewLoading && root.visibleApps.length > 0
                            clip: true
                            focus: false
                            activeFocusOnTab: true
                            model: root.visibleApps
                            cellWidth: Math.max(1, Math.floor(width
                                / Math.max(1, Math.floor(width / 266))))
                            // Leave vertical + horizontal breathing room in
                            // every cell so the hover scale/border expansion
                            // never reaches the clipped viewport edge.
                            cellHeight: 192
                            boundsBehavior: Flickable.StopAtBounds
                            cacheBuffer: 900

                            Keys.onPressed: function (event) {
                                if (event.key === Qt.Key_Right) {
                                    root.moveSelection(1); event.accepted = true;
                                } else if (event.key === Qt.Key_Left) {
                                    root.moveSelection(-1); event.accepted = true;
                                } else if (event.key === Qt.Key_Down) {
                                    root.moveSelection(root.gridColumns); event.accepted = true;
                                } else if (event.key === Qt.Key_Up) {
                                    root.moveSelection(-root.gridColumns); event.accepted = true;
                                } else if (event.key === Qt.Key_PageDown) {
                                    root.moveSelection(root.gridColumns * 3); event.accepted = true;
                                } else if (event.key === Qt.Key_PageUp) {
                                    root.moveSelection(-root.gridColumns * 3); event.accepted = true;
                                } else if (event.key === Qt.Key_Home) {
                                    root.moveSelection(-root.selected); event.accepted = true;
                                } else if (event.key === Qt.Key_End) {
                                    root.moveSelection(root.visibleApps.length - 1 - root.selected);
                                    event.accepted = true;
                                } else if (event.key === Qt.Key_J) {
                                    root.moveSelection(root.gridColumns); event.accepted = true;
                                } else if (event.key === Qt.Key_K) {
                                    root.moveSelection(-root.gridColumns); event.accepted = true;
                                } else if (event.key === Qt.Key_L) {
                                    root.moveSelection(1); event.accepted = true;
                                } else if (event.key === Qt.Key_H) {
                                    root.moveSelection(-1); event.accepted = true;
                                } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter
                                        || event.key === Qt.Key_Space) {
                                    if (root.visibleApps.length > 0 && root.selected >= 0
                                            && root.selected < root.visibleApps.length) {
                                        SoundFX.enter();
                                        root.openDetail(root.visibleApps[root.selected]);
                                    }
                                    event.accepted = true;
                                } else if (event.key === Qt.Key_Escape) {
                                    root.handleEscape();
                                    event.accepted = true;
                                }
                            }

                            delegate: Item {
                                id: cardCell
                                required property var modelData
                                required property int index

                                width: grid.cellWidth
                                height: grid.cellHeight

                                AppCard {
                                    anchors.centerIn: parent
                                    width: Math.max(220, grid.cellWidth - 24)
                                    height: 172
                                    modelData: cardCell.modelData
                                    index: cardCell.index
                                    selected: cardCell.index === root.selected
                                    onClicked: {
                                        root.selected = cardCell.index;
                                        root.openDetail(cardCell.modelData);
                                    }
                                }
                            }
                        }

                        // Skeleton grid
                        GridView {
                            id: skeletonGrid

                            anchors.fill: parent
                            anchors.leftMargin: 14
                            anchors.rightMargin: 14
                            visible: root.view !== "settings" && root.viewLoading
                            model: 8
                            interactive: false
                            cellWidth: Math.max(1, Math.floor(width
                                / Math.max(1, Math.floor(width / 266))))
                            cellHeight: 184

                            delegate: SkeletonCard {
                                width: Math.max(220, skeletonGrid.cellWidth - 14)
                                height: 172
                            }
                        }

                        // Empty / error / updates clear
                        Column {
                            anchors.centerIn: parent
                            width: Math.min(400, parent.width - 60)
                            spacing: 10
                            visible: root.view !== "settings" && !root.viewLoading
                                && root.visibleApps.length === 0

                            Item {
                                anchors.horizontalCenter: parent.horizontalCenter
                                visible: Theme.m3Expressive
                                width: 64
                                height: 64

                                M3AnimatedShape {
                                    anchors.fill: parent
                                    kinds: root.errorText.length > 0
                                        ? ["burst", "softburst", "boom"]
                                        : (root.view === "updates"
                                            ? ["clover", "clover8", "flower"]
                                            : ["cookie", "daisy", "scallop",
                                                "blob", "star4"])
                                    cycleInterval: 4800
                                    animate: Theme.m3Expressive
                                        && !Theme.motionOff
                                    color: Theme.withAlpha(
                                        root.errorText.length > 0
                                            ? Theme.red : Theme.primary, 0.18)
                                    line: Theme.withAlpha(
                                        root.errorText.length > 0
                                            ? Theme.red : Theme.primary, 0.38)
                                    lineWidth: 1
                                    spinDuration: 70000
                                    spinning: Theme.m3Expressive
                                        && !Theme.motionOff
                                }

                                PixelGlyph {
                                    anchors.centerIn: parent
                                    glyph: root.errorText.length > 0 ? "󰅚"
                                        : (root.view === "updates" ? "󰄬"
                                        : (root.query.length > 0 ? "󰍉" : "󰏗"))
                                    fontFamily: Theme.iconFont
                                    pixelSize: 28

                                    pixelIconSize: 32

                                    pixelArt: Theme.pixelIcons
                                    color: root.errorText.length > 0
                                        ? Theme.red : Theme.onPrimaryContainer
                                }
                            }

                            PixelGlyph {
                                anchors.horizontalCenter: parent.horizontalCenter
                                visible: !Theme.m3Expressive
                                glyph: root.errorText.length > 0 ? "󰅚"
                                    : (root.view === "updates" ? "󰄬"
                                    : (root.query.length > 0 ? "󰍉" : "󰏗"))
                                fontFamily: Theme.iconFont
                                pixelSize: 34

                                pixelIconSize: 38

                                pixelArt: Theme.pixelIcons
                                color: root.errorText.length > 0
                                    ? Theme.red : Theme.dim
                            }

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: parent.width
                                horizontalAlignment: Text.AlignHCenter
                                wrapMode: Text.WordWrap
                                text: root.errorText.length > 0
                                    ? "The backend could not complete that request."
                                    : (root.view === "updates"
                                        ? "All packages are up to date."
                                        : (root.query.length > 0
                                            ? "No packages matched “"
                                                + root.query.trim() + "”."
                                            : "No packages in this source."))
                                font.family: Theme.font
                                font.pixelSize: 13
                                color: Theme.subtext
                            }

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: parent.width
                                horizontalAlignment: Text.AlignHCenter
                                wrapMode: Text.WordWrap
                                visible: root.errorText.length > 0
                                text: root.errorText
                                font.family: Theme.mono
                                font.pixelSize: 8
                                color: Theme.dim
                            }

                            StoreButton {
                                anchors.horizontalCenter: parent.horizontalCenter
                                visible: root.errorText.length > 0
                                label: "Retry"
                                icon: "󰑐"
                                onClicked: {
                                    if (root.query.trim().length > 0)
                                        root.runSearch(root.query);
                                    else if (root.view === "installed"
                                            || root.view === "updates")
                                        root.loadInstalled(true);
                                    else
                                        root.loadPopular(true);
                                }
                            }
                        }

                        // Settings page (loaded only when opened)
                        Loader {
                            id: settingsLoader

                            anchors.fill: parent
                            active: root.view === "settings"
                            sourceComponent: Component {
    Flickable {
                                id: settingsView

                                anchors.fill: parent
                                visible: root.view === "settings"
                                contentWidth: width
                                contentHeight: settingsColumn.height + 40
                                clip: true
                                boundsBehavior: Flickable.StopAtBounds

                                Column {
                                    id: settingsColumn

                                    x: 22
                                    y: 8
                                    width: Math.min(720, settingsView.width - 44)
                                    spacing: 18

                                    // Source priority
                                    Column {
                                        width: parent.width
                                        spacing: 6

                                        Text {
                                            text: "SOURCE PRIORITY"
                                            font.family: Theme.mono
                                            font.pixelSize: 8
                                            font.letterSpacing: 1.2
                                            color: Theme.dim
                                        }

                                        Text {
                                            width: parent.width
                                            wrapMode: Text.WordWrap
                                            text: "Relevance ordering and default source selection. Use the arrows to move a source up or down; native Arch repositories win by default."
                                            font.family: Theme.font
                                            font.pixelSize: 9
                                            color: Theme.dim
                                        }

                                        Repeater {
                                            model: root.sourcePriority

                                            delegate: Rectangle {
                                                id: priorityCard

                                                required property string modelData
                                                required property int index

                                                readonly property var meta:
                                                    root.sourcePriorityMeta[modelData]
                                                    || ({})
                                                readonly property bool active:
                                                    root.sourceGroupEnabled(modelData)

                                                width: parent.width
                                                height: 52
                                                radius: Theme.m3Expressive ? 14 : 10
                                                color: Theme.withAlpha(Theme.surfaceAlt, 0.55)
                                                border.width: 1
                                                border.color: Theme.border

                                                Rectangle {
                                                    id: rankBadge

                                                    x: 12
                                                    width: 26
                                                    height: 26
                                                    radius: Theme.m3Expressive ? 13 : 8
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    color: Theme.m3Expressive
                                                        ? Theme.primaryContainer : Theme.active

                                                    Text {
                                                        anchors.centerIn: parent
                                                        text: String(priorityCard.index + 1)
                                                        font.family: Theme.mono
                                                        font.pixelSize: 10
                                                        font.weight: Font.DemiBold
                                                        color: Theme.m3Expressive
                                                            ? Theme.onPrimaryContainer : Theme.text
                                                    }
                                                }

                                                Column {
                                                    anchors.left: rankBadge.right
                                                    anchors.leftMargin: 10
                                                    anchors.right: priorityControls.left
                                                    anchors.rightMargin: 8
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    spacing: 2

                                                    Row {
                                                        width: parent.width
                                                        spacing: 7

                                                        Text {
                                                            text: priorityCard.meta.label
                                                                || priorityCard.modelData
                                                            font.family: Theme.font
                                                            font.pixelSize: 11
                                                            font.weight: Font.DemiBold
                                                            color: Theme.text
                                                        }

                                                        Text {
                                                            anchors.verticalCenter: parent.verticalCenter
                                                            text: priorityCard.active
                                                                ? "enabled" : "disabled"
                                                            font.family: Theme.mono
                                                            font.pixelSize: 8
                                                            color: priorityCard.active
                                                                ? Theme.green : Theme.dim
                                                        }
                                                    }

                                                    Text {
                                                        width: parent.width
                                                        text: priorityCard.meta.description || ""
                                                        elide: Text.ElideRight
                                                        maximumLineCount: 1
                                                        font.family: Theme.font
                                                        font.pixelSize: 9
                                                        color: Theme.dim
                                                    }
                                                }

                                                Row {
                                                    id: priorityControls

                                                    anchors.right: parent.right
                                                    anchors.rightMargin: 9
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    spacing: 5

                                                    Rectangle {
                                                        id: priorityUpButton
                                                        width: 30
                                                        height: 30
                                                        radius: Theme.m3Expressive ? 15 : 8
                                                        activeFocusOnTab: priorityCard.index > 0
                                                        enabled: priorityCard.index > 0
                                                        color: (upMouse.containsMouse || activeFocus)
                                                            && upMouse.enabled
                                                            ? Theme.hover : Theme.surface
                                                        border.width: priorityUpButton.activeFocus ? 2 : 1
                                                        border.color: priorityUpButton.activeFocus
                                                            ? Theme.accent : Theme.border
                                                        opacity: priorityCard.index > 0 ? 1 : 0.35

                                                        Text {
                                                            anchors.centerIn: parent
                                                            text: "↑"
                                                            font.family: Theme.mono
                                                            font.pixelSize: 14
                                                            color: Theme.text
                                                        }

                                                        MouseArea {
                                                            id: upMouse
                                                            anchors.fill: parent
                                                            hoverEnabled: true
                                                            enabled: priorityCard.index > 0
                                                            cursorShape: enabled
                                                                ? Qt.PointingHandCursor : Qt.ArrowCursor
                                                            onClicked: {
                                                                SoundFX.button();
                                                                root.moveSourcePriority(
                                                                    priorityCard.index, -1);
                                                            }
                                                        }

                                                        Keys.onReturnPressed: {
                                                            event.accepted = true;
                                                            if (priorityCard.index > 0) {
                                                                SoundFX.enter();
                                                                root.moveSourcePriority(
                                                                    priorityCard.index, -1);
                                                            }
                                                        }
                                                        Keys.onSpacePressed: {
                                                            event.accepted = true;
                                                            if (priorityCard.index > 0) {
                                                                SoundFX.button();
                                                                root.moveSourcePriority(
                                                                    priorityCard.index, -1);
                                                            }
                                                        }
                                                    }

                                                    Rectangle {
                                                        id: priorityDownButton
                                                        width: 30
                                                        height: 30
                                                        radius: Theme.m3Expressive ? 15 : 8
                                                        activeFocusOnTab: priorityCard.index
                                                            < root.sourcePriority.length - 1
                                                        enabled: priorityCard.index
                                                            < root.sourcePriority.length - 1
                                                        color: (downMouse.containsMouse || activeFocus)
                                                            && downMouse.enabled
                                                            ? Theme.hover : Theme.surface
                                                        border.width: priorityDownButton.activeFocus ? 2 : 1
                                                        border.color: priorityDownButton.activeFocus
                                                            ? Theme.accent : Theme.border
                                                        opacity: priorityCard.index
                                                            < root.sourcePriority.length - 1
                                                            ? 1 : 0.35

                                                        Text {
                                                            anchors.centerIn: parent
                                                            text: "↓"
                                                            font.family: Theme.mono
                                                            font.pixelSize: 14
                                                            color: Theme.text
                                                        }

                                                        MouseArea {
                                                            id: downMouse
                                                            anchors.fill: parent
                                                            hoverEnabled: true
                                                            enabled: priorityCard.index
                                                                < root.sourcePriority.length - 1
                                                            cursorShape: enabled
                                                                ? Qt.PointingHandCursor : Qt.ArrowCursor
                                                            onClicked: {
                                                                SoundFX.button();
                                                                root.moveSourcePriority(
                                                                    priorityCard.index, 1);
                                                            }
                                                        }

                                                        Keys.onReturnPressed: {
                                                            event.accepted = true;
                                                            if (priorityCard.index
                                                                    < root.sourcePriority.length - 1) {
                                                                SoundFX.enter();
                                                                root.moveSourcePriority(
                                                                    priorityCard.index, 1);
                                                            }
                                                        }
                                                        Keys.onSpacePressed: {
                                                            event.accepted = true;
                                                            if (priorityCard.index
                                                                    < root.sourcePriority.length - 1) {
                                                                SoundFX.button();
                                                                root.moveSourcePriority(
                                                                    priorityCard.index, 1);
                                                            }
                                                        }
                                                    }
                                                }
                                            }
                                        }

                                        Row {
                                            width: parent.width
                                            spacing: 10

                                            StoreButton {
                                                label: "Reset priority"
                                                icon: "󰑐"
                                                quiet: true
                                                onClicked: root.resetSourcePriority()
                                            }

                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                width: Math.max(0, parent.width - 120)
                                                text: root.sourcePrioritySummary
                                                elide: Text.ElideRight
                                                font.family: Theme.mono
                                                font.pixelSize: 8
                                                color: Theme.subtext
                                            }
                                        }
                                    }

                                    Rectangle { width: parent.width; height: 1; color: Theme.border }

                                    // Sources
                                    Column {
                                        width: parent.width
                                        spacing: 4

                                        Text {
                                            text: "SOURCES"
                                            font.family: Theme.mono
                                            font.pixelSize: 8
                                            font.letterSpacing: 1.2
                                            color: Theme.dim
                                        }

                                        SettingToggle {
                                            width: parent.width
                                            label: "core"
                                            description: "The Arch Linux base repository."
                                            checked: root.sourceEnabled("core")
                                            onToggled: function (value) {
                                                root.setSource("core", value);
                                            }
                                        }

                                        SettingToggle {
                                            width: parent.width
                                            label: "extra"
                                            description: "Most desktop applications and libraries."
                                            checked: root.sourceEnabled("extra")
                                            onToggled: function (value) {
                                                root.setSource("extra", value);
                                            }
                                        }

                                        SettingToggle {
                                            width: parent.width
                                            label: "multilib"
                                            description: multilibRepo.detail
                                            checked: root.sourceEnabled("multilib")
                                            onToggled: function (value) {
                                                root.setSource("multilib", value);
                                            }
                                        }

                                        SettingToggle {
                                            width: parent.width
                                            label: "AUR"
                                            description: "Community build scripts. Requires an AUR helper or base-devel + git."
                                            checked: root.sourceEnabled("aur")
                                            onToggled: function (value) {
                                                root.setSource("aur", value);
                                            }
                                        }

                                        SettingToggle {
                                            width: parent.width
                                            label: "Flathub"
                                            description: "Flatpak applications from the Flathub remote."
                                            checked: root.sourceEnabled("flathub")
                                            onToggled: function (value) {
                                                root.setSource("flathub", value);
                                            }
                                        }
                                    }

                                    Rectangle { width: parent.width; height: 1; color: Theme.border }

                                    // Repositories
                                    Column {
                                        width: parent.width
                                        spacing: 6

                                        Text {
                                            text: "REPOSITORY HEALTH"
                                            font.family: Theme.mono
                                            font.pixelSize: 8
                                            font.letterSpacing: 1.2
                                            color: Theme.dim
                                        }

                                        Repeater {
                                            model: root.repos

                                            delegate: Item {
                                                required property var modelData

                                                width: settingsColumn.width
                                                height: 48

                                                Rectangle {
                                                    anchors.fill: parent
                                                    radius: 8
                                                    color: Theme.withAlpha(Theme.surfaceAlt, 0.44)
                                                }

                                                Rectangle {
                                                    x: 12
                                                    width: 6
                                                    height: 6
                                                    radius: 3
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    color: modelData.available ? Theme.green
                                                        : (modelData.enabled ? Theme.yellow : Theme.red)
                                                }

                                                Column {
                                                    x: 26
                                                    width: parent.width - 130
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    spacing: 2

                                                    Text {
                                                        text: modelData.label + "  ·  "
                                                            + (modelData.available
                                                                ? modelData.packages + " packages"
                                                                : modelData.status)
                                                        font.family: Theme.mono
                                                        font.pixelSize: 9
                                                        color: Theme.text
                                                    }

                                                    Text {
                                                        width: parent.width
                                                        text: modelData.detail
                                                        elide: Text.ElideRight
                                                        font.family: Theme.font
                                                        font.pixelSize: 8
                                                        color: Theme.dim
                                                    }
                                                }

                                                Text {
                                                    anchors.right: parent.right
                                                    anchors.rightMargin: 12
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text: modelData.lastSync
                                                        ? modelData.lastSync.replace("T", " ")
                                                        : "never synced"
                                                    font.family: Theme.mono
                                                    font.pixelSize: 8
                                                    color: Theme.dim
                                                }
                                            }
                                        }

                                        Row {
                                            spacing: 8

                                            StoreButton {
                                                label: "Refresh pacman"
                                                icon: "󰑐"
                                                enabled: !root.actionRunning
                                                onClicked: root.requestAction("refresh",
                                                    { "source": "pacman", "id": "pacman",
                                                      "name": "pacman databases" })
                                            }

                                            StoreButton {
                                                label: "Refresh appstream"
                                                icon: "󰑐"
                                                enabled: !root.actionRunning
                                                    && !!root.tools.flatpakBin
                                                onClicked: root.requestAction("refresh",
                                                    { "source": "flathub", "id": "flathub",
                                                      "name": "Flatpak appstream" })
                                            }

                                            StoreButton {
                                                label: "Detect again"
                                                icon: "󰍉"
                                                onClicked: root.loadDetect()
                                            }
                                        }
                                    }

                                    Rectangle { width: parent.width; height: 1; color: Theme.border }

                                    // AUR
                                    Column {
                                        width: parent.width
                                        spacing: 8

                                        Text {
                                            text: "AUR"
                                            font.family: Theme.mono
                                            font.pixelSize: 8
                                            font.letterSpacing: 1.2
                                            color: Theme.dim
                                        }

                                        SettingChoice {
                                            width: parent.width
                                            label: "Helper"
                                            value: root.settings.aurHelper || "auto"
                                            options: [
                                                { "value": "auto", "label": "Auto" },
                                                { "value": "yay", "label": "yay" },
                                                { "value": "paru", "label": "paru" }
                                            ]
                                            onSelected: function (value) {
                                                root.setHelper(value);
                                            }
                                        }

                                        Text {
                                            width: parent.width
                                            wrapMode: Text.WordWrap
                                            text: {
                                                if (root.tools.aurMode === "makepkg")
                                                    return "No AUR helper found. The store will clone and build packages with makepkg.";
                                                if (root.tools.aurMode)
                                                    return "Using " + root.tools.aurMode
                                                        + ". AUR online: "
                                                        + (root.tools.aurOnline ? "yes" : "no") + ".";
                                                return "No AUR helper, makepkg or git found. Install yay or the base-devel + git group to enable AUR operations.";
                                            }
                                            font.family: Theme.font
                                            font.pixelSize: 9
                                            color: Theme.dim
                                        }
                                    }

                                    Rectangle { width: parent.width; height: 1; color: Theme.border }

                                    // Flatpak
                                    Column {
                                        width: parent.width
                                        spacing: 8

                                        Text {
                                            text: "FLATPAK"
                                            font.family: Theme.mono
                                            font.pixelSize: 8
                                            font.letterSpacing: 1.2
                                            color: Theme.dim
                                        }

                                        SettingChoice {
                                            width: parent.width
                                            label: "Install scope"
                                            value: root.settings.flatpakScope || "user"
                                            options: [
                                                { "value": "user", "label": "User" },
                                                { "value": "system", "label": "System" }
                                            ]
                                            onSelected: function (value) {
                                                root.setScope(value);
                                            }
                                        }

                                        Row {
                                            spacing: 8

                                            StoreButton {
                                                label: "Add Flathub"
                                                icon: "󰐕"
                                                enabled: !root.actionRunning
                                                    && !!root.tools.flatpakBin
                                                onClicked: root.requestAction("add-flathub",
                                                    { "source": "flathub", "id": "flathub",
                                                      "name": "Flathub" })
                                            }

                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: {
                                                    const remotes = root.tools.flatpakRemotes || [];
                                                    const scopes = [];
                                                    for (let i = 0; i < remotes.length; i++)
                                                        if (String(remotes[i].name) === "flathub")
                                                            scopes.push(remotes[i].scope);
                                                    return scopes.length > 0
                                                        ? "flathub remote: " + scopes.join(", ")
                                                        : "flathub remote not configured";
                                                }
                                                font.family: Theme.mono
                                                font.pixelSize: 8
                                                color: Theme.dim
                                            }
                                        }
                                    }

                                    Rectangle { width: parent.width; height: 1; color: Theme.border }

                                    // Privilege
                                    Column {
                                        width: parent.width
                                        spacing: 8

                                        Text {
                                            text: "EXECUTION"
                                            font.family: Theme.mono
                                            font.pixelSize: 8
                                            font.letterSpacing: 1.2
                                            color: Theme.dim
                                        }

                                        SettingChoice {
                                            width: parent.width
                                            label: "Elevation"
                                            value: root.settings.privilege || "polkit"
                                            options: [
                                                { "value": "polkit", "label": "Polkit" },
                                                { "value": "password", "label": "Password" }
                                            ]
                                            onSelected: function (value) {
                                                root.setPrivilege(value);
                                            }
                                        }

                                        Text {
                                            width: parent.width
                                            wrapMode: Text.WordWrap
                                            text: {
                                                if (root.tools.sudoPasswordless)
                                                    return "sudo works without a password here, so elevated actions run directly. Polkit is used as a fallback.";
                                                if (root.settings.privilege === "password")
                                                    return "The store asks for your sudo password in a focused dialog. It is kept in memory for this session and passed over stdin, never on the command line.";
                                                if (root.tools.polkit)
                                                    return "Polkit is selected. pkexec needs an authentication agent; if none is running, switch to Password.";
                                                return "Neither pkexec nor sudo was found. Elevated installs need one of them.";
                                            }
                                            font.family: Theme.font
                                            font.pixelSize: 9
                                            color: Theme.dim
                                        }

                                        Row {
                                            spacing: 8

                                            StoreButton {
                                                label: "Sort: " + root.sortMode
                                                icon: "󰒺"
                                                quiet: true
                                                onClicked: root.setSort(root.sortMode === "relevance"
                                                    ? "popularity"
                                                    : (root.sortMode === "popularity"
                                                        ? "name" : "relevance"))
                                            }

                                            StoreButton {
                                                label: "Reset password"
                                                icon: "󰌾"
                                                quiet: true
                                                enabled: root.passwordText.length > 0
                                                onClicked: {
                                                    root.passwordText = "";
                                                    root.showToast("Cached password cleared", "info");
                                                }
                                            }
                                        }
                                    }

                                    Rectangle { width: parent.width; height: 1; color: Theme.border }

                                    // Cache
                                    Column {
                                        width: parent.width
                                        spacing: 5

                                        Text {
                                            text: "CACHE"
                                            font.family: Theme.mono
                                            font.pixelSize: 8
                                            font.letterSpacing: 1.2
                                            color: Theme.dim
                                        }

                                        Text {
                                            width: parent.width
                                            text: root.cacheRoot
                                            elide: Text.ElideMiddle
                                            font.family: Theme.mono
                                            font.pixelSize: 9
                                            color: Theme.subtext
                                        }

                                        Text {
                                            width: parent.width
                                            wrapMode: Text.WordWrap
                                            text: "Icons and Flathub screenshots are cached here. Removing this folder only forces the next fetch to download them again."
                                            font.family: Theme.font
                                            font.pixelSize: 9
                                            color: Theme.dim
                                        }
                                    }

                                    Item { width: 1; height: 16 }
                                }
                            }
                            }
                        }

                        // Custom scroll indicator for settings
                        Rectangle {
                            id: settingsScrollIndicator
                            readonly property Item view: settingsLoader.item
                            width: 3
                            radius: 1.5
                            color: Theme.withAlpha(Theme.accent, 0.45)
                            visible: root.view === "settings" && view !== null
                                && view.contentHeight > view.height + 1
                            height: view
                                ? Math.max(28, view.height * view.height
                                    / Math.max(1, view.contentHeight)) : 28
                            x: view ? view.width - 8 : 0
                            y: view
                                ? view.contentY * (view.height - height)
                                    / Math.max(1, view.contentHeight - view.height)
                                : 0
                            opacity: view && view.moving ? 1 : 0.4
                        }
                    }

                    // Console (loaded only once an operation opens it)
                    Loader {
                        id: consoleLoader

                        // No height here: a sized Loader would stretch the
                        // panel over the whole page.
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14
                        anchors.bottomMargin: 14
                        active: root.consoleLoaded
                        sourceComponent: Component {
                            ConsolePanel {
                                id: consolePanel

                                reveal: root.consoleOpen ? 1 : 0
                                title: root.consoleTitle
                                status: root.actionStatus
                                running: root.actionRunning
                                ok: root.actionOk
                                progress: root.actionProgress
                                logs: root.logs
                                minimized: root.consoleMinimized
                                onMinimizedChanged: root.consoleMinimized = minimized
                                onClose: root.consoleOpen = false
                            }
                        }
                    }
                }
            }

            // Detail scrim
            Rectangle {
                anchors.fill: parent
                color: Qt.rgba(0, 0, 0, 0.32)
                visible: opacity > 0.01
                opacity: root.detailOpen ? 1 : 0
                z: 30

                Behavior on opacity { NumberAnimation { duration: Theme.motionFast } }

                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        SoundFX.button();
                        root.closeDetail();
                    }
                }
            }

            // Detail drawer
            Item {
                id: drawerWrap

                width: Math.min(470, card.width - 90)
                height: card.height
                z: 40
                x: card.width - width + (root.detailOpen ? 0 : width + 18)
                visible: root.detailOpen || x < card.width

                Behavior on x {
                    enabled: !Theme.motionOff
                    SpringAnimation {
                        spring: Theme.m3eSpring
                        damping: Theme.m3eDamping
                        mass: Theme.m3eMass
                        epsilon: Theme.m3ePixelEpsilon
                    }
                }

                Rectangle {
                    anchors.fill: parent
                    color: Theme.surface
                    border.width: 1
                    border.color: Theme.border
                }

                Rectangle {
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: 36
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0; color: "transparent" }
                        GradientStop { position: 1; color: Qt.rgba(0, 0, 0, 0.24) }
                    }
                }

                Loader {
                    id: detailLoader

                    anchors.fill: parent
                    active: root.detailLoaded
                    sourceComponent: Component {
                        DetailPanel {
                            anchors.fill: parent
                            app: root.detail || ({})
                            loading: root.detailLoading
                            busy: root.actionRunning
                            onClose: root.closeDetail()
                            onInstall: root.requestAction("install", root.detail)
                            onUpdate: root.requestAction("update", root.detail)
                            onRemove: root.requestAction("remove", root.detail)
                            onLaunch: root.launchApp(root.detail)
                            onOpenUrl: function (url) {
                                Quickshell.execDetached(["xdg-open", url]);
                            }
                        }
                    }
                }
            }

            // Toast
            Toast {
                id: toast

                anchors.right: parent.right
                anchors.rightMargin: 18
                anchors.top: parent.top
                anchors.topMargin: 78
                z: 90
                text: root.toastText
                kind: root.toastKind
                shown: root.toastShown
            }

            // -----------------------------------------------------------------
            // Confirmation
            // -----------------------------------------------------------------
            Rectangle {
                anchors.fill: parent
                z: 120
                visible: root.confirmOpen || root.passwordOpen
                color: Qt.rgba(0, 0, 0, 0.46)

                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        SoundFX.button();
                        root.confirmOpen = false;
                        root.passwordOpen = false;
                        root.pendingAction = null;
                    }
                }

                Rectangle {
                    width: Math.min(420, card.width - 60)
                    height: confirmColumn.implicitHeight + 34
                    anchors.centerIn: parent
                    radius: Theme.cardRadius
                    color: Theme.surface
                    border.width: 1
                    border.color: Theme.border
                    visible: root.confirmOpen
                    scale: root.confirmOpen ? 1 : (Theme.m3Expressive ? 0.9 : 0.97)
                    Behavior on scale {
                        enabled: !Theme.motionOff
                        NumberAnimation {
                            duration: Theme.m3Expressive
                                ? Theme.m3eSpringFast : Theme.motionFast
                            easing.type: Theme.m3Expressive
                                ? Theme.springEasing : Easing.OutCubic
                            easing.overshoot: Theme.m3eOvershootBounce
                        }
                    }

                    Column {
                        id: confirmColumn

                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 18
                        spacing: 12

                        Text {
                            text: "Remove package?"
                            font.family: Theme.font
                            font.pixelSize: 16
                            font.weight: Font.DemiBold
                            color: Theme.text
                        }

                        Text {
                            width: parent.width
                            wrapMode: Text.WordWrap
                            text: root.confirmApp
                                ? String(root.confirmApp.name || root.confirmApp.id)
                                    + " and its unneeded dependencies will be removed."
                                : ""
                            font.family: Theme.font
                            font.pixelSize: 10
                            color: Theme.subtext
                        }

                        Row {
                            anchors.right: parent.right
                            spacing: 8

                            StoreButton {
                                id: confirmCancelButton
                                label: "Cancel"
                                quiet: true
                                onClicked: root.confirmOpen = false
                            }

                            StoreButton {
                                id: confirmRemoveButton
                                label: "Remove"
                                icon: "󰆴"
                                danger: true
                                onClicked: {
                                    const app = root.confirmApp;
                                    root.confirmOpen = false;
                                    if (app)
                                        root.beginAction("remove", app);
                                }
                            }
                        }
                    }
                }

                Rectangle {
                    width: Math.min(420, card.width - 60)
                    height: passwordColumn.implicitHeight + 34
                    anchors.centerIn: parent
                    radius: Theme.cardRadius
                    color: Theme.surface
                    border.width: 1
                    border.color: Theme.border
                    visible: root.passwordOpen

                    Column {
                        id: passwordColumn

                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 18
                        spacing: 10

                        Text {
                            text: "sudo password"
                            font.family: Theme.font
                            font.pixelSize: 16
                            font.weight: Font.DemiBold
                            color: Theme.text
                        }

                        Text {
                            width: parent.width
                            wrapMode: Text.WordWrap
                            text: "Password mode asks once per session. It is passed over stdin and never written to disk or argv."
                            font.family: Theme.font
                            font.pixelSize: 9
                            color: Theme.dim
                        }

                        Rectangle {
                            id: passwordBox
                            width: parent.width
                            height: 38
                            radius: 9
                            color: Theme.bg
                            border.width: 1
                            border.color: passwordField.activeFocus
                                ? Theme.accent : Theme.border

                            Behavior on border.color { ColorAnimation { duration: Theme.motionFast } }

                            TextInput {
                                id: passwordField

                                anchors.fill: parent
                                leftPadding: 16
                                rightPadding: 16
                                verticalAlignment: TextInput.AlignVCenter
                                echoMode: TextInput.Password
                                passwordCharacter: "•"
                                font.family: Theme.mono
                                font.pixelSize: 12
                                color: Theme.text
                                selectionColor: Theme.withAlpha(Theme.accent, 0.4)
                                activeFocusOnTab: true

                                onAccepted: {
                                    SoundFX.enter();
                                    submitPassword();
                                }
                                Keys.onEscapePressed: function (event) {
                                    event.accepted = true;
                                    SoundFX.button();
                                    root.passwordOpen = false;
                                    root.pendingAction = null;
                                    root.passwordError = "";
                                }
                            }

                            TypingFeedback {
                                anchors.fill: parent
                                z: 20
                                input: passwordField
                                container: passwordBox
                                accentColor: Theme.accent
                                placeholderColor: Theme.dim
                                placeholderText: "Enter sudo password"
                                cornerRadius: passwordBox.radius
                                m3Expressive: Theme.m3Expressive
                                reducedMotion: Theme.reducedMotion
                                performanceMode: Theme.performanceMode
                            }
                        }

                        Text {
                            visible: root.passwordError.length > 0
                            text: root.passwordError
                            font.family: Theme.mono
                            font.pixelSize: 8
                            color: Theme.red
                        }

                        Row {
                            anchors.right: parent.right
                            spacing: 8

                            StoreButton {
                                id: passwordCancelButton
                                label: "Cancel"
                                quiet: true
                                onClicked: {
                                    root.passwordOpen = false;
                                    root.pendingAction = null;
                                    root.passwordError = "";
                                }
                            }

                            StoreButton {
                                label: "Unlock"
                                icon: "󰌾"
                                primary: true
                                onClicked: submitPassword()
                            }
                        }
                    }
                }
            }
        }
    }

    function submitPassword() {
        const value = passwordField.text;
        if (value.length === 0) {
            root.passwordError = "Enter your password or switch to polkit.";
            return;
        }
        root.passwordText = value;
        passwordField.text = "";
        root.passwordOpen = false;
        root.passwordError = "";
        const pending = root.pendingAction;
        root.pendingAction = null;
        if (pending)
            root.runAction(pending.kind, pending.app);
    }

    // Kept at the root for the settings page guidance text.
    readonly property var multilibRepo: {
        for (let i = 0; i < root.repos.length; i++) {
            if (root.repos[i].id === "multilib")
                return root.repos[i];
        }
        return { "detail": "Enable [multilib] in /etc/pacman.conf, then refresh databases." };
    }
}
