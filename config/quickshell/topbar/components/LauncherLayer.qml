import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "shared"

// Warm application launcher hosted in the topbar Quickshell process. The
// component stays instantiated (window unmapped) so SUPER+SPACE only toggles
// visibility/focus instead of cold-starting Quickshell or parsing QML again.
Item {
    id: root

    property bool shown: false
    property real reveal: 0
    property bool closing: false
    property bool glassCaptured: false
    property string query: ""
    property int selected: 0

    readonly property string home: Quickshell.env("HOME") || ""
    readonly property bool webMode: root.query.trim().charAt(0) === "'"
    readonly property bool calcMode: !root.webMode && root.query.trim().charAt(0) === "="
    readonly property bool fileMode: !root.webMode && !root.calcMode && root.query.trim().charAt(0) === ":"
    readonly property string webTerm: root.webMode
        ? root.query.trim().slice(1).trim()
        : ""
    readonly property string calcExpr: root.calcMode
        ? root.query.trim().slice(1).trim()
        : ""
    readonly property string fileTerm: root.fileMode
        ? root.query.trim().slice(1).trim()
        : ""
    property var fileResults: []
    property bool searching: false

    // Application entries and icon paths are warmed asynchronously after
    // startup. The SUPER+SPACE open path only reads these caches.
    property var appEntries: []
    property bool appCacheReady: false
    property real appCacheTime: 0
    property bool appCacheDirty: false
    property var iconCache: ({})
    property var iconQueue: []
    property int iconCacheGeneration: 0
    property string iconFallback: ""

    readonly property real enterScale: Theme.m3Expressive
        ? 0.86 : Theme.motionEnterScale
    readonly property real enterOffset: Theme.m3Expressive
        ? 28 : Theme.motionEnterOffset

    // M3E drives the shared reveal value with real spring physics so scale,
    // y and opacity bounce together. Default/performance modes keep the
    // restrained tween and reduced-motion behavior.
    NumberAnimation {
        id: revealTween
        target: root
        property: "reveal"
        duration: root.closing ? Theme.motionFast
            : (Theme.m3Expressive ? Theme.motionSpringSlow : Theme.motionBase)
        easing.type: root.closing ? Easing.OutCubic
            : (Theme.m3Expressive ? Theme.springEasing : Easing.OutCubic)
        easing.overshoot: root.closing ? 1.0
            : (Theme.m3Expressive ? Theme.m3eOvershootFast : 1.0)
    }

    SpringAnimation {
        id: revealSpring
        target: root
        property: "reveal"
        spring: Theme.m3eSpring
        damping: Theme.m3eDamping
        mass: Theme.m3eMass
        epsilon: Theme.m3eEpsilon
    }

    function stopRevealAnimations() {
        revealTween.stop();
        revealSpring.stop();
    }

    function animateReveal(to) {
        revealTween.stop();
        revealSpring.stop();
        if (Theme.m3Expressive && !Theme.motionOff && !Theme.reducedMotion) {
            revealSpring.to = to;
            revealSpring.start();
        } else {
            revealTween.to = to;
            revealTween.start();
        }
    }

    // Defaults mirror Settings -> Programs; refreshed from programs.lua on open.
    property string terminalCmd: "alacritty"
    property string fileManagerCmd: Quickshell.env("HOME") + "/.config/quickshell/files/toggle.sh"
    property string browserCmd: "firefox"
    property string textEditorCmd: Quickshell.env("HOME") + "/.config/quickshell/files/toggle.sh"
    property string imageViewerCmd: Quickshell.env("HOME") + "/.config/quickshell/files/toggle.sh"
    property string pdfViewerCmd: Quickshell.env("HOME") + "/.config/quickshell/files/toggle.sh"

    readonly property var results: {
        if (root.webMode) {
            if (root.webTerm === "")
                return [];
            return [{
                name: "Search the web for “" + root.webTerm + "”",
                genericName: "Open in " + (root.command("browser")[0] || "default browser"),
                icon: "󰖟",
                isWeb: true,
                term: root.webTerm
            }];
        }
        if (root.calcMode) {
            if (root.calcExpr === "")
                return [];
            const calc = root.calculate(root.calcExpr);
            return [{
                name: calc.text,
                genericName: calc.ok ? root.calcExpr + " = " + calc.text : calc.error,
                icon: "󰓎",
                isCalc: true,
                result: calc.ok ? calc.text : ""
            }];
        }

        if (root.fileMode)
            return root.fileResults;

        const source = root.appEntries;
        const q = root.query.trim().toLowerCase();
        const matches = [];

        for (let i = 0; i < source.length; i++) {
            const entry = source[i];
            if (!entry || entry.noDisplay)
                continue;

            if (q === "") {
                matches.push(entry);
                continue;
            }

            const name = (entry.name || "").toLowerCase();
            const generic = (entry.genericName || "").toLowerCase();
            const comment = (entry.comment || "").toLowerCase();

            if (name.includes(q) || generic.includes(q) || comment.includes(q))
                matches.push(entry);
        }

        function score(entry) {
            if (q === "")
                return 0;
            const name = (entry.name || "").toLowerCase();
            if (name.startsWith(q))
                return 0;
            if (name.includes(q))
                return 1;
            return 2;
        }

        matches.sort(function (a, b) {
            return score(a) - score(b) || a.name.localeCompare(b.name);
        });

        return matches;
    }

    function open() {
        if (root.shown && !root.closing) {
            focusTimer.restart();
            return;
        }

        exitTimer.stop();
        if (!root.shown) {
            field.text = "";
            root.query = "";
            root.selected = 0;
        }
        root.closing = false;
        root.shown = true;
        SoundFX.openCloseApplet();
        // Never scan the desktop database or icon theme on the hot path:
        // if the cache is not ready yet it warms just after this frame; stale
        // caches refresh in the background without delaying the open.
        if (!root.appCacheReady) {
            Qt.callLater(root.warmup);
        } else if (root.appCacheDirty
                || Date.now() - root.appCacheTime > 300000) {
            coldRefreshTimer.restart();
        }
        // Liquid glass needs one clean frame of the desktop behind the card.
        // Keep the card hidden until it arrives, then reveal as usual.
        if (Theme.glassEnabled && !root.glassCaptured) {
            root.beginGlass();
        } else {
            root.animateReveal(1);
        }
        focusTimer.restart();
    }

    function beginGlass() {
        if (!Theme.glassEnabled) {
            root.animateReveal(1);
            return;
        }
        const wasVisible = root.reveal > 0.01;
        root.reveal = 0;
        glassSettleTimer.stop();
        glassCapture.end();
        root.glassCaptured = false;
        // A fresh open can capture immediately; the window is still
        // hidden. Only a surface that was already visible needs one
        // presented frame with the old content cleared first, or the
        // capture would contain the surface itself.
        // 50 ms lets the compositor map the transparent surface; an
        // already-visible surface needs a little longer to clear.
        // The live backdrop is already available; no priming needed.
        root.startGlassCapture();
    }

    function startGlassCapture() {
        glassSettleTimer.stop();
        glassCapture.begin();
    }

    function primeGlass() {
        glassSettleTimer.stop();
        if (root.closing || !root.shown)
            return;
        root.glassCaptured = true;
        root.animateReveal(1);
    }

    function close(quiet) {
        if (!root.shown || root.closing)
            return;
        root.closing = true;
        glassSettleTimer.stop();
        glassCapture.end();
        root.glassCaptured = false;
        root.animateReveal(0);
        focusTimer.stop();
        if (quiet !== true)
            SoundFX.openCloseApplet();
        exitTimer.interval = Theme.m3Expressive && !Theme.motionOff
            ? Theme.m3eSpringFast : Theme.motionFast + 20;
        exitTimer.restart();
    }

    Timer {
        id: exitTimer
        interval: Theme.motionFast + 20
        onTriggered: {
            if (fileSearchProcess.running)
                fileSearchProcess.running = false;
            root.stopRevealAnimations();
            root.reveal = 0;
            shown = false;
            closing = false;
            glassCapture.release();
            fileSearchDebounce.stop();
            if (scrollSettleTimer)
                scrollSettleTimer.stop();
            searching = false;
            fileResults = [];
            field.text = "";
            query = "";
            selected = 0;
            if (root.appCacheDirty) {
                root.appCacheDirty = false;
                coldRefreshTimer.restart();
            }
        }
    }

    function toggle() {
        if (root.shown && !root.closing)
            root.close();
        else
            root.open();
    }

    // Pre-cache desktop entries and icon paths off the input path.
    function refreshAppCache() {
        const model = DesktopEntries.applications;
        const source = model && model.values ? model.values : [];
        const out = [];
        for (let i = 0; i < source.length; i++) {
            const entry = source[i];
            if (entry && !entry.noDisplay)
                out.push(entry);
        }
        out.sort(function (a, b) {
            return String(a.name || "").localeCompare(String(b.name || ""));
        });
        root.appEntries = out;
        root.appCacheReady = true;
        root.appCacheDirty = false;
        root.appCacheTime = Date.now();
        root.queueIconWarmup(out);
    }

    function queueIconWarmup(entries) {
        const next = (root.iconQueue || []).slice();
        const seen = {};
        for (let j = 0; j < next.length; j++)
            seen[next[j]] = true;
        for (let i = 0; i < entries.length; i++) {
            const raw = entries[i] ? String(entries[i].icon || "") : "";
            if (!raw || raw.charCodeAt(0) > 0xd7ff)
                continue;
            if (root.iconCache[raw] !== undefined || seen[raw])
                continue;
            seen[raw] = true;
            next.push(raw);
        }
        root.iconQueue = next;
        if (next.length > 0) {
            iconWarmTimer.stop();
            iconWarmTimer.start();
        }
    }

    function resolveIconPath(name) {
        const raw = String(name || "");
        if (raw.indexOf("cyan1de-") === 0) {
            // Resolve bundled cyan1de icons directly so a long-running topbar
            // does not keep a stale icon-theme lookup after an update.
            const path = root.home
                + "/.local/share/icons/hicolor/256x256/apps/" + raw + ".png";
            return "file://" + path.split("/").map(encodeURIComponent).join("/");
        }
        return Quickshell.iconPath(raw, "application-x-executable")
            || root.iconFallback;
    }

    function resolveIconChunk() {
        const queue = root.iconQueue || [];
        if (queue.length === 0) {
            iconWarmTimer.stop();
            return;
        }
        const next = queue.slice();
        const cache = Object.assign({}, root.iconCache);
        let budget = 8;
        while (budget-- > 0 && next.length > 0) {
            const name = next.shift();
            cache[name] = root.resolveIconPath(name);
        }
        root.iconCache = cache;
        root.iconQueue = next;
        root.iconCacheGeneration++;
        if (next.length === 0)
            iconWarmTimer.stop();
    }

    function enqueueIcon(key) {
        if (!key || root.iconCache[key] !== undefined)
            return;
        const current = root.iconQueue || [];
        if (current.indexOf(key) >= 0)
            return;
        const next = current.slice();
        next.push(key);
        root.iconQueue = next;
        if (!iconWarmTimer.running)
            iconWarmTimer.start();
    }

    function iconSourceFor(name) {
        const key = String(name || "");
        if (!key)
            return root.iconFallback;
        const cached = root.iconCache[key];
        if (cached !== undefined)
            return cached;
        Qt.callLater(function () { root.enqueueIcon(key); });
        return root.iconFallback;
    }

    function warmup() {
        if (!root.appCacheReady || root.appCacheDirty)
            root.refreshAppCache();
    }

    function move(delta) {
        if (root.results.length === 0)
            return;

        root.selected = Math.max(0, Math.min(root.results.length - 1, root.selected + delta));
        list.positionViewAtIndex(root.selected, ListView.Contain);
    }

    function expandHome(path) {
        const s = String(path || "");
        return s.indexOf("~/") === 0 ? root.home + s.slice(1) : s;
    }

    function splitCommand(raw) {
        const src = String(raw || "").trim();
        const parts = [];
        let cur = "";
        let quote = "";

        for (let i = 0; i < src.length; i++) {
            const c = src.charAt(i);
            if (quote.length > 0) {
                if (c === quote) quote = "";
                else cur += c;
            } else if (c === '"' || c === "'") {
                quote = c;
            } else if (c === " " || c === "\t") {
                if (cur.length > 0) {
                    parts.push(root.expandHome(cur));
                    cur = "";
                }
            } else {
                cur += c;
            }
        }
        if (cur.length > 0) parts.push(root.expandHome(cur));
        return parts;
    }

    // Small recursive-descent calculator. Supports + - * /, ^, parentheses,
    // sqrt() and mod() without handing user input to a shell or eval().
    function formatCalcNumber(value) {
        if (!isFinite(value))
            return value > 0 ? "∞" : "-∞";
        if (value % 1 === 0)
            return String(value);
        return String(Number(value.toPrecision(12)));
    }

    function calculate(expression) {
        const src = String(expression || "").trim();
        if (src === "")
            return { ok: false, text: "Empty expression", error: "Type an expression" };

        let pos = 0;

        function skip() {
            while (pos < src.length && /\s/.test(src.charAt(pos)))
                pos++;
        }

        function consume(text) {
            skip();
            if (src.substr(pos, text.length) === text) {
                pos += text.length;
                return true;
            }
            return false;
        }

        function expect(text) {
            if (!consume(text))
                throw new Error("Expected “" + text + "”");
        }

        function parseExpression() {
            let value = parseTerm();
            while (true) {
                skip();
                const c = src.charAt(pos);
                if (c === "+") {
                    pos++;
                    value += parseTerm();
                } else if (c === "-") {
                    pos++;
                    value -= parseTerm();
                } else {
                    break;
                }
            }
            return value;
        }

        function parseTerm() {
            let value = parseUnary();
            while (true) {
                skip();
                const c = src.charAt(pos);

                if (c === "*" || c === "/") {
                    pos++;
                    const rhs = parseUnary();
                    if (c === "/" && rhs === 0)
                        throw new Error("Division by zero");
                    value = c === "*" ? value * rhs : value / rhs;
                } else if (src.substr(pos, 3).toLowerCase() === "mod") {
                    pos += 3;
                    const rhs = parseUnary();
                    if (rhs === 0)
                        throw new Error("Modulo by zero");
                    value %= rhs;
                } else {
                    break;
                }
            }
            return value;
        }

        function parseUnary() {
            skip();
            if (src.charAt(pos) === "-") {
                pos++;
                return -parseUnary();
            }
            if (src.charAt(pos) === "+") {
                pos++;
                return parseUnary();
            }
            return parsePower();
        }

        function parsePower() {
            const base = parsePrimary();
            skip();
            if (src.charAt(pos) === "^") {
                pos++;
                return Math.pow(base, parseUnary());
            }
            return base;
        }

        function parsePrimary() {
            skip();
            const c = src.charAt(pos);

            if (c === "(") {
                pos++;
                const value = parseExpression();
                expect(")");
                return value;
            }

            if (/[0-9.]/.test(c))
                return parseNumber();

            const rest = src.slice(pos).toLowerCase();
            const names = ["sqrt", "mod"];
            for (let i = 0; i < names.length; i++) {
                const name = names[i];
                if (rest.indexOf(name) !== 0)
                    continue;

                pos += name.length;
                expect("(");
                const a = parseExpression();
                let value;

                if (name === "sqrt") {
                    if (a < 0)
                        throw new Error("Square root of a negative number");
                    value = Math.sqrt(a);
                } else {
                    expect(",");
                    const b = parseExpression();
                    if (b === 0)
                        throw new Error("Modulo by zero");
                    value = a % b;
                }

                expect(")");
                return value;
            }

            throw new Error(c === "" ? "Incomplete expression" : "Unexpected “" + c + "”");
        }

        function parseNumber() {
            const m = src.slice(pos).match(/^(?:\d+\.?\d*|\.\d+)(?:[eE][+-]?\d+)?/);
            if (!m)
                throw new Error("Expected a number");
            pos += m[0].length;
            return parseFloat(m[0]);
        }

        try {
            const value = parseExpression();
            skip();
            if (pos !== src.length)
                throw new Error("Unexpected “" + src.slice(pos) + "”");
            if (!isFinite(value))
                throw new Error("Result is not finite");
            return { ok: true, text: root.formatCalcNumber(value), error: "" };
        } catch (err) {
            return { ok: false, text: "Invalid expression", error: err.message || "Invalid expression" };
        }
    }

    function copyToClipboard(text) {
        const script = "printf '%s' \"$1\" | (wl-copy 2>/dev/null || xclip -selection clipboard 2>/dev/null || xsel --clipboard --input 2>/dev/null)";
        Quickshell.execDetached(["sh", "-c", script, "launcher-copy", String(text || "")]);
    }

    function command(name) {
        return root.splitCommand(root[name + "Cmd"] || "");
    }

    function luaField(text, key) {
        const re = new RegExp("^[ \\t]*" + key.replace(/\./g, "\\.") + "[ \\t]*=[ \\t]*(.+?)[ \\t]*$", "m");
        const m = String(text || "").match(re);
        return m ? m[1].trim() : "";
    }

    function luaValue(raw, fallback) {
        const s = String(raw || "").trim();
        let m = s.match(/^"(.*)"$/);
        if (m) return m[1].replace(/\\"/g, '"');
        m = s.match(/^'(.*)'$/);
        if (m) return m[1];
        m = s.match(/os\.getenv\("HOME"\)\s*\.\.\s*"(.*)"$/);
        if (m) return root.home + m[1];
        return s.length > 0 ? s : fallback;
    }

    function parsePrograms(text) {
        const t = String(text || "");
        root.terminalCmd = root.luaValue(root.luaField(t, "M.terminal"), "alacritty");
        root.fileManagerCmd = root.luaValue(root.luaField(t, "M.fileManager"), root.home + "/.config/quickshell/files/toggle.sh");
        root.browserCmd = root.luaValue(root.luaField(t, "M.browser"), "firefox");
        root.textEditorCmd = root.luaValue(root.luaField(t, "M.textEditor"), root.home + "/.config/quickshell/files/toggle.sh");
        root.imageViewerCmd = root.luaValue(root.luaField(t, "M.imageViewer"), root.home + "/.config/quickshell/files/toggle.sh");
        root.pdfViewerCmd = root.luaValue(root.luaField(t, "M.pdfViewer"), root.home + "/.config/quickshell/files/toggle.sh");
    }

    function launchFile(entry) {
        const path = entry.path;
        const kind = entry.kind || "file";
        let cmd = [];

        if (kind === "dir") {
            cmd = root.command("fileManager");
        } else if (kind === "exec") {
            const term = root.command("terminal");
            if (term.length > 0) {
                Quickshell.execDetached(term.concat(["-e", path]));
                return;
            }
        } else {
            const bits = path.split(".");
            const ext = bits.length > 1 ? bits[bits.length - 1].toLowerCase() : "";
            const images = ["png", "jpg", "jpeg", "webp", "gif", "bmp", "svg", "ico",
                            "tif", "tiff", "heic", "avif", "ppm", "pgm"];
            const texts = ["txt", "md", "rst", "log", "conf", "config", "cfg", "ini",
                           "json", "jsonc", "yaml", "yml", "toml", "xml", "csv", "tsv",
                           "env", "sh", "bash", "zsh", "fish", "py", "js", "jsx", "ts",
                           "tsx", "qml", "lua", "c", "h", "cpp", "hpp", "cc", "rs", "go",
                           "java", "kt", "rb", "pl", "php", "html", "htm", "css", "scss",
                           "sql", "desktop", "service", "socket", "timer", "rules",
                           "properties", "nix", "vim", "tex", "diff", "patch", "lock"];

            if (images.indexOf(ext) >= 0)
                cmd = root.command("imageViewer");
            else if (ext === "pdf")
                cmd = root.command("pdfViewer");
            else if (texts.indexOf(ext) >= 0)
                cmd = root.command("textEditor");
        }

        if (cmd.length > 0)
            Quickshell.execDetached(cmd.concat([path]));
        else
            Quickshell.execDetached(["xdg-open", path]);
    }

    function openWebSearch(term) {
        const browser = root.command("browser");
        const url = "https://www.google.com/search?q=" + encodeURIComponent(term);

        if (browser.length > 0) {
            const exe = browser[0].split("/").pop().toLowerCase();
            if (exe.indexOf("firefox") >= 0)
                Quickshell.execDetached(browser.concat(["--search", term]));
            else
                Quickshell.execDetached(browser.concat([url]));
        } else {
            Quickshell.execDetached(["xdg-open", url]);
        }
    }

    function launchCurrent() {
        const entry = root.results[root.selected];
        if (!entry)
            return;

        root.close();

        if (entry.isWeb) {
            root.openWebSearch(entry.term);
            return;
        }

        if (entry.isCalc) {
            if (entry.result !== "")
                root.copyToClipboard(entry.result);
            return;
        }

        if (entry.isFile) {
            root.launchFile(entry);
            return;
        }

        const command = Array.from(entry.command);
        if (command.length === 0)
            return;

        if (entry.runInTerminal) {
            const term = root.command("terminal");
            const prefix = term.length > 0 ? term : ["alacritty"];
            Quickshell.execDetached(prefix.concat(["-e"], command));
        } else {
            Quickshell.execDetached(command);
        }
    }

    onResultsChanged: root.selected = 0

    function runFileSearch() {
        if (!root.fileMode || root.fileTerm === "") {
            root.fileResults = [];
            root.searching = false;
            return;
        }

        root.searching = true;
        fileSearchProcess.running = false;
        fileSearchProcess.running = true;
    }

    readonly property string fileSearchScript:
        "term=\"$1\"\n"
        + "[ -z \"$term\" ] && exit 0\n"
        + "{\n"
        + "  rg --files --hidden --no-messages -g '!.cache/**' -g '!.git/**' -g '!node_modules/**' -g '!.local/share/Trash/**' -g '!target/**' \"$HOME\" 2>/dev/null | grep -i -F -- \"$term\" | head -n 40\n"
        + "  rg -i -l -F --hidden --no-messages --max-depth 8 --max-filesize 1M -g '!.git/**' -g '!node_modules/**' -g '!target/**' -- \"$term\" \"$HOME/Documents\" \"$HOME/Desktop\" \"$HOME/Projects\" \"$HOME/cyan1de\" \"$HOME/.config\" \"$HOME/Downloads\" 2>/dev/null | head -n 40\n"
        + "  find \"$HOME\" -maxdepth 3 -type d 2>/dev/null | grep -i -F -- \"$term\" | head -n 15\n"
        + "} | awk '!seen[$0]++' | head -n 60 | while IFS= read -r p; do\n"
        + "  [ -n \"$p\" ] || continue\n"
        + "  kind=file\n"
        + "  if [ -d \"$p\" ]; then kind=dir\n"
        + "  elif [ -f \"$p\" ]; then\n"
        + "    case \"${p##*/}\" in *.AppImage|*.appimage|*.APPIMAGE) kind=exec ;; esac\n"
        + "    if [ \"$kind\" = file ] && [ -x \"$p\" ]; then\n"
        + "      magic=$(LC_ALL=C head -c 4 \"$p\" 2>/dev/null | od -An -tx1 2>/dev/null | tr -d ' \\n')\n"
        + "      [ \"$magic\" = 7f454c46 ] && kind=exec\n"
        + "    fi\n"
        + "  fi\n"
        + "  printf '%s\\t%s\\n' \"$kind\" \"$p\"\n"
        + "done\n"

    Timer {
        id: fileSearchDebounce
        interval: 180
        onTriggered: root.runFileSearch()
    }

    Process {
        id: fileSearchProcess
        running: false

        command: ["sh", "-c", root.fileSearchScript, "launcher-file-search", root.fileTerm]

        stdout: StdioCollector {
            onStreamFinished: {
                root.searching = false;
                if (!root.fileMode)
                    return;

                const query = root.fileTerm.toLowerCase();
                const lines = text.trim().length > 0 ? text.trim().split("\n") : [];
                root.fileResults = lines
                    .map(function(line) {
                        const fields = line.split("\t");
                        const kind = fields.length > 1 ? fields[0] : "file";
                        const full = (fields.length > 1 ? fields[1] : fields[0]).trim();
                        if (full.length === 0)
                            return null;
                        const parts = full.split("/");
                        const name = parts[parts.length - 1] || full;
                        const short = full.indexOf(root.home + "/") === 0
                            ? "~" + full.slice(root.home.length)
                            : full;
                        const byName = name.toLowerCase().includes(query);
                        const icon = kind === "dir" ? "󰉋" : (kind === "exec" ? "󰀻" : "󰈤");
                        return {
                            path: full,
                            name: name,
                            kind: kind,
                            genericName: short + (byName ? "" : "  · text match"),
                            icon: icon,
                            isFile: true
                        };
                    })
                    .filter(Boolean);
            }
        }
    }

    // programs.lua is watched instead of spawned on every open; Settings
    // Apply updates the cached commands without adding hot-path processes.
    FileView {
        id: programsFile
        path: root.home + "/.config/hypr/hyprland/programs.lua"
        preload: true
        blockLoading: true
        watchChanges: true
        printErrors: false
        onLoadedChanged: if (loaded) root.parsePrograms(programsFile.text())
        onFileChanged: root.parsePrograms(programsFile.text())
    }

    Timer {
        id: coldRefreshTimer
        interval: 450
        onTriggered: root.refreshAppCache()
    }

    Timer {
        id: iconWarmTimer
        interval: 1
        repeat: true
        running: false
        onTriggered: root.resolveIconChunk()
    }

    Connections {
        target: DesktopEntries
        function onApplicationsChanged() {
            root.appCacheDirty = true;
            if (!root.shown) {
                root.appCacheDirty = false;
                coldRefreshTimer.restart();
            }
        }
    }

    Component.onCompleted: {
        root.iconFallback = Quickshell.iconPath("application-x-executable", "");
        // Warm desktop entries after the shell event loop starts so startup is
        // never blocked; the cache is ready well before the first shortcut.
        Qt.callLater(root.warmup);
    }

    IpcHandler {
        target: "launcher"

        function open(): void { root.open() }
        function close(): void { root.close() }
        function toggle(): void { root.toggle() }
        function debug(): string {
            return "shown=" + root.shown
                + " ready=" + root.appCacheReady
                + " apps=" + root.appEntries.length
                + " icons=" + Object.keys(root.iconCache).length
                + " queued=" + (root.iconQueue ? root.iconQueue.length : 0)
                + " reveal=" + Number(root.reveal).toFixed(3)
                + " scale=" + Number(root.enterScale
                    + (1 - root.enterScale) * root.reveal).toFixed(3)
                + " query=" + JSON.stringify(root.query)
                + " selected=" + root.selected;
        }
    }

    Timer {
        id: focusTimer
        interval: 40
        onTriggered: field.forceActiveFocus()
    }

    PanelWindow {
        id: window

        visible: root.shown
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        exclusiveZone: 0
        color: "transparent"
        focusable: true

        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "quickshell-launcher-surface"

        Loader {
            anchors.fill: card
            opacity: Math.max(0, Math.min(1, root.reveal))
            z: 1000
            source: "SoftwareDimOverlay.qml"
            onLoaded: item.radius = Qt.binding(function() { return card.radius; })
        }
        WlrLayershell.keyboardFocus: root.shown
            ? WlrKeyboardFocus.Exclusive
            : WlrKeyboardFocus.None

        MouseArea {
            anchors.fill: parent
            onClicked: root.close()
        }

        // Liquid glass backdrop. The launcher window covers the whole output,
        // so the capture is simply screen-sized: the shader reads the card's
        // rectangle out of it. The window stays fully transparent while the
        // first frame arrives (see open()), so the card is never captured, and
        // the capture is rebuilt for every open so it tracks the wallpaper and
        // whatever is on the current workspace.
        DesktopBackdrop {
            id: glassCapture
            screen: window.screen
                        wallpaperSource: Theme.resolvedWallpaper.length > 0
                            ? "file://" + Theme.resolvedWallpaper : ""
                        wallpaperMode: Theme.wallpaperMode
                        backgroundColor: Theme.bg
                        opacity: 0.001
            active: root.shown && !root.closing && Theme.glassEnabled
            onCaptured: root.primeGlass()
        }

        Timer {
            id: glassSettleTimer
            interval: 100
            onTriggered: root.startGlassCapture()
        }

        // Turning the setting on while this surface is already open must hide
        // it for one capture frame, otherwise the frozen backdrop would contain
        // the surface itself.
        Connections {
            target: Theme
            function onGlassEnabledChanged() {
                if (Theme.glassEnabled && root.shown && !root.closing) {
                    root.beginGlass();
                } else if (!Theme.glassEnabled && !root.closing) {
                    glassSettleTimer.stop();
                    glassCapture.release();
                    root.glassCaptured = false;
                    root.animateReveal(1);
                }
            }
        }

        Rectangle {
            anchors.fill: card
            anchors.margins: -1
            radius: card.radius + 1
            color: "#66000000"
            opacity: Math.max(0, Math.min(1, root.reveal))
            z: -1
        }

        Rectangle {
            id: card

            width: 550
            height: 500
            anchors.centerIn: parent
            anchors.verticalCenterOffset: -30
            radius: Theme.panelRadius
            color: Theme.panelFill(Theme.surface, "launcher")
            border.width: Theme.glassEnabled ? 0 : 1
            border.color: Theme.border
            clip: true

            // Flat pane while the shader compiles or the capture is missing.
            Rectangle {
                anchors.fill: parent
                radius: card.radius
                visible: Theme.glassEnabled && !glassCapture.hasContent
                color: Qt.rgba(Theme.surface.r, Theme.surface.g, Theme.surface.b, 0.9)
                z: -2
            }

                        Loader {
                anchors.fill: parent
                // A fresh shader/FBO per open: a panel window drops its scene-graph
                // textures when it is unmapped, and an old source can then look stuck.
                active: Theme.glassEnabled && root.shown
                sourceComponent: Component {
    GlassSurface {
                    anchors.fill: parent
                    radius: card.radius
                    active: Theme.glassEnabled
                    backdrop: glassCapture
                    hideBackdrop: false
                    sourceRect: Qt.rect(card.x, card.y, width, height)
                    margin: 48
                    pad: 10
                    blur: Theme.glassPaneBlur
                    tint: Theme.glassPaneTint
                    tintColor: Theme.surface
                    lighten: 0
                    grain: 0
                    lift: Theme.glassPaneLift
                    strength: Theme.glassPaneStrength
                    dark: !Theme.lightMode
                    fallbackColor: Qt.rgba(Theme.surface.r, Theme.surface.g, Theme.surface.b, 0.9)
                    z: -1
                }
                }
            }

            M3AnimatedShape {
                visible: Theme.m3Expressive
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.rightMargin: 28
                anchors.topMargin: 22
                width: 140
                height: 140
                opacity: 0.55
                kinds: ["cookie", "flower", "clover", "daisy", "scallop",
                    "blob"]
                cycleInterval: 7200
                animate: Theme.m3Expressive && root.shown && !Theme.motionOff
                color: Theme.withAlpha(Theme.primary, 0.07)
                line: Theme.withAlpha(Theme.primary, 0.14)
                lineWidth: 1.5
                RotationAnimator on rotation {
                    from: 0
                    to: 360
                    duration: 120000
                    loops: Animation.Infinite
                    running: Theme.m3Expressive && root.shown
                        && !root.closing && !Theme.motionOff
                }
            }

            M3AnimatedShape {
                visible: Theme.m3Expressive
                anchors.left: parent.left
                anchors.bottom: parent.bottom
                anchors.leftMargin: 20
                anchors.bottomMargin: 18
                width: 104
                height: 104
                opacity: 0.45
                kinds: ["clover8", "star4", "sun8", "puffy"]
                cycleInterval: 8200
                animate: Theme.m3Expressive && root.shown && !Theme.motionOff
                color: Theme.withAlpha(Theme.accentAlt, 0.07)
                line: Theme.withAlpha(Theme.accentAlt, 0.14)
                lineWidth: 1.3
                RotationAnimator on rotation {
                    from: 360
                    to: 0
                    duration: 150000
                    loops: Animation.Infinite
                    running: Theme.m3Expressive && root.shown
                        && !root.closing && !Theme.motionOff
                }
            }

            opacity: Math.max(0, Math.min(1,
                root.reveal * (Theme.m3Expressive ? 1.25 : 1.0)))
            scale: root.enterScale + (1 - root.enterScale) * root.reveal
            transform: Translate {
                y: -(1 - root.reveal) * root.enterOffset
            }

            Behavior on color { ColorAnimation { duration: Theme.motionFast } }
            Behavior on border.color { ColorAnimation { duration: Theme.motionFast } }

            MouseArea {
                anchors.fill: parent
            }

            Keys.onPressed: function (event) {
                if (event.key === Qt.Key_Escape) {
                    if (field.text.length > 0 || root.query.length > 0) {
                        SoundFX.button();
                        field.text = "";
                        root.query = "";
                        root.selected = 0;
                    } else {
                        root.close();
                    }
                    event.accepted = true;
                }
            }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 18
                spacing: 12

                Rectangle {
                    id: searchBar
                    Layout.fillWidth: true
                    Layout.preferredHeight: Theme.m3Expressive ? 44 : 34
                    radius: Theme.m3Expressive ? height / 2 : 0
                    color: Theme.m3Expressive
                        ? (field.activeFocus ? Theme.surfaceContainerHighest
                            : Theme.surfaceContainerHigh)
                        : "transparent"
                    border.width: Theme.m3Expressive ? 1 : 0
                    border.color: Theme.m3Expressive
                        ? (field.activeFocus ? Theme.primary
                            : Theme.outlineVariant)
                        : "transparent"

                    Behavior on color { ColorAnimation { duration: Theme.motionFast } }
                    Behavior on border.color { ColorAnimation { duration: Theme.motionFast } }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: Theme.m3Expressive ? 14 : 0
                        anchors.rightMargin: Theme.m3Expressive ? 6 : 0
                        spacing: 10

                        M3IconBadge {
                            visible: Theme.m3Expressive
                            Layout.preferredWidth: 32
                            Layout.preferredHeight: 32
                            Layout.alignment: Qt.AlignVCenter
                            glyph: root.webMode
                                ? "󰖟"
                                : (root.calcMode ? "󰓎"
                                    : (root.fileMode ? "󰱽" : "󰍉"))
                            kinds: root.webMode
                                ? ["star4", "cookie", "blob"]
                                : (root.calcMode
                                    ? ["cookie", "diamond", "star4"]
                                    : (root.fileMode
                                        ? ["clover", "scallop", "cookie"]
                                        : ["cookie", "flower", "clover",
                                            "daisy", "blob"]))
                            cycleInterval: 4400
                            animate: Theme.m3Expressive && root.shown
                                && !Theme.motionOff
                            spinDuration: 36000
                            color: Theme.withAlpha(Theme.primary, 0.22)
                            line: Theme.withAlpha(Theme.primary, 0.45)
                            lineWidth: 1.1
                            iconColor: Theme.primary
                            iconSize: 15
                            fontFamily: Theme.font
                            iconFont: Theme.iconFont
                            rotation: Theme.m3Expressive
                                && (root.webMode || root.calcMode
                                    || root.fileMode || root.query.length > 0)
                                ? -10 : 0
                            Behavior on rotation {
                                enabled: Theme.m3Expressive && !Theme.motionOff
                                NumberAnimation {
                                    duration: Theme.motionSpringFast
                                    easing.type: Easing.OutBack
                                    easing.overshoot: 1.3
                                }
                            }
                        }

                        PixelGlyph {
                            id: searchIcon
                            visible: !Theme.m3Expressive
                            glyph: root.webMode
                                ? "󰖟"
                                : (root.calcMode ? "󰓎"
                                    : (root.fileMode ? "󰱽" : "󰍉"))
                            fontFamily: Theme.iconFont
                            pixelSize: 18

                            pixelIconSize: 22

                            pixelArt: !Theme.m3Expressive
                            color: Theme.dim
                        }

                    TextField {
                        id: field

                        Layout.fillWidth: true
                        Layout.preferredHeight: 34
                        color: Theme.text
                        font.family: Theme.mono
                        font.pixelSize: 15
                        selectionColor: Theme.accent
                        selectedTextColor: Theme.bg
                        activeFocusOnTab: true
                        leftPadding: 14
                        rightPadding: 14
                        background: Rectangle { color: "transparent" }

                        TypingFeedback {
                            anchors.fill: parent
                            z: 20
                            input: field
                            container: field
                            accentColor: Theme.accent
                            placeholderColor: Theme.dim
                            placeholderText: root.webMode
                                ? "Search the web…"
                                : (root.calcMode
                                    ? "Calculate — e.g. =16*11 or =sqrt(9)^2"
                                    : (root.fileMode
                                        ? "Search files by name or content…"
                                        : "Search applications…"))
                            cornerRadius: Theme.controlRadius
                            m3Expressive: Theme.m3Expressive
                            reducedMotion: Theme.reducedMotion
                            performanceMode: Theme.performanceMode
                            active: root.shown
                        }

                        onTextChanged: {
                            root.query = text;
                            if (!root.fileMode || root.fileTerm === "") {
                                fileSearchDebounce.stop();
                                root.fileResults = [];
                                root.searching = false;
                                return;
                            }
                            fileSearchDebounce.restart();
                        }
                        onAccepted: root.launchCurrent()

                        Keys.onEscapePressed: function (event) {
                            if (field.text.length > 0 || root.query.length > 0) {
                                SoundFX.button();
                                field.text = "";
                                root.query = "";
                                root.selected = 0;
                            } else {
                                root.close();
                            }
                            event.accepted = true;
                        }
                        Keys.onUpPressed: function (event) {
                            root.move(-1);
                            event.accepted = true;
                        }
                        Keys.onDownPressed: function (event) {
                            root.move(1);
                            event.accepted = true;
                        }
                        Keys.onPressed: function (event) {
                            if (event.key === Qt.Key_PageUp) {
                                root.move(-6);
                                event.accepted = true;
                            } else if (event.key === Qt.Key_PageDown) {
                                root.move(6);
                                event.accepted = true;
                            } else if ((event.key === Qt.Key_Home
                                        || event.key === Qt.Key_End)
                                    && ((event.modifiers & Qt.ControlModifier)
                                        || text.length === 0)) {
                                const count = root.results.length;
                                if (count > 0) {
                                    root.selected = event.key === Qt.Key_Home
                                        ? 0 : count - 1;
                                    list.positionViewAtIndex(root.selected,
                                        ListView.Contain);
                                }
                                event.accepted = true;
                            }
                        }
                    }

                    LauncherToolButton {
                        visible: Theme.m3Expressive && field.text.length > 0
                        icon: "󰅖"
                        onClicked: {
                            field.text = "";
                            root.query = "";
                            root.selected = 0;
                            field.forceActiveFocus();
                        }
                    }

                    LauncherToolButton {
                        icon: "󰏗"
                        silent: true
                        onClicked: {
                            root.close(true);
                            Quickshell.execDetached([root.home + "/.config/quickshell/store/toggle.sh"]);
                        }
                    }

                    LauncherToolButton {
                        icon: "󰒓"
                        silent: true
                        spin: true
                        onClicked: {
                            root.close(true);
                            Quickshell.execDetached([root.home + "/.config/quickshell/settings/toggle.sh"]);
                        }
                    }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 1
                    color: Theme.m3Expressive ? Theme.outlineVariant : Theme.border
                }

                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true

                    // Selection pill tracks the selected delegate's actual
                    // visual position via mapToItem(). During any scroll/flick
                    // it snaps to that position with no positional Behavior so
                    // it can never drift behind the rows; selection changes
                    // while idle still glide smoothly.
                    Rectangle {
                        id: selectionHighlight

                        property real targetY: 0
                        property bool visibleTarget: false
                        property bool animateY: false
                        property real pop: 1
                        readonly property real rowStep: 46 + list.spacing
                        readonly property bool scrollingNow: list.moving
                            || list.flicking || list.dragging
                            || scrollSettleTimer.running

                        x: 0
                        y: targetY
                        width: list.width
                        height: 46
                        radius: Theme.m3Expressive
                            ? height / 2 : Theme.controlRadius
                        color: Theme.m3Expressive
                            ? Theme.secondaryContainer : Theme.active
                        border.width: 0
                        opacity: visibleTarget ? 1 : 0
                        scale: Theme.m3Expressive ? pop : 1
                        transformOrigin: Item.Center
                        z: 0

                        Behavior on color { ColorAnimation { duration: Theme.motionFast } }
                        SequentialAnimation {
                            id: selectionPop
                            NumberAnimation {
                                target: selectionHighlight
                                property: "pop"
                                from: 0.78
                                to: 1
                                duration: Theme.motionSpringBase
                                easing.type: Theme.springEasing
                                easing.overshoot: Theme.m3eOvershootBounce
                            }
                        }

                        Behavior on y {
                            enabled: selectionHighlight.animateY
                                && !selectionHighlight.scrollingNow
                            NumberAnimation {
                                duration: Theme.m3Expressive
                                    ? Theme.motionSpringFast : Theme.motionBase
                                easing.type: Theme.m3Expressive
                                    ? Theme.springEasing : Easing.OutCubic
                                easing.overshoot: Theme.m3Expressive ? 1.06 : 1.0
                            }
                        }
                        Behavior on opacity {
                            NumberAnimation {
                                duration: Theme.motionFast
                                easing.type: Easing.OutCubic
                            }
                        }

                        function targetGeometry() {
                            if (!list || root.selected < 0
                                    || root.selected >= root.results.length)
                                return null;
                            const item = list.itemAtIndex(root.selected);
                            if (item) {
                                const p = item.mapToItem(
                                    selectionHighlight.parent, 0, 0);
                                if (p && isFinite(p.y))
                                    return p.y;
                            }
                            return Math.max(0, root.selected) * rowStep
                                - list.contentY;
                        }

                        function sync(snap) {
                            const target = targetGeometry();
                            if (target === null) {
                                visibleTarget = false;
                                animateY = false;
                                return;
                            }
                            const shouldAnimate = !snap && animateY
                                && visibleTarget && !scrollingNow;
                            if (!shouldAnimate) {
                                animateY = false;
                                targetY = target;
                                visibleTarget = true;
                                if (!scrollingNow) {
                                    Qt.callLater(function () {
                                        if (selectionHighlight.visibleTarget
                                                && !selectionHighlight.scrollingNow)
                                            selectionHighlight.animateY = true;
                                    });
                                }
                            } else {
                                targetY = target;
                                visibleTarget = true;
                            }
                        }

                        Connections {
                            target: root
                            function onSelectedChanged() {
                                selectionHighlight.sync(false);
                                if (Theme.m3Expressive && !Theme.motionOff)
                                    selectionPop.restart();
                            }
                            function onResultsChanged() {
                                if (list)
                                    list.positionViewAtBeginning();
                                selectionHighlight.sync(true);
                            }
                        }

                        Connections {
                            target: list
                            function onContentYChanged() {
                                scrollSettleTimer.restart();
                                selectionHighlight.sync(true);
                            }
                            function onMovingChanged() {
                                if (list.moving || list.flicking || list.dragging) {
                                    scrollSettleTimer.restart();
                                    selectionHighlight.sync(true);
                                }
                            }
                            function onFlickingChanged() {
                                selectionHighlight.sync(true);
                            }
                            function onDraggingChanged() {
                                selectionHighlight.sync(true);
                            }
                            function onMovementEnded() {
                                scrollSettleTimer.restart();
                                selectionHighlight.sync(true);
                            }
                            function onFlickEnded() {
                                scrollSettleTimer.restart();
                                selectionHighlight.sync(true);
                            }
                            function onWidthChanged() {
                                selectionHighlight.sync(true);
                            }
                            function onHeightChanged() {
                                selectionHighlight.sync(true);
                            }
                            function onCountChanged() {
                                selectionHighlight.sync(true);
                            }
                            function onContentHeightChanged() {
                                selectionHighlight.sync(true);
                            }
                        }

                        Timer {
                            id: scrollSettleTimer
                            interval: 120
                            repeat: false
                            onTriggered: {
                                selectionHighlight.sync(true);
                                if (selectionHighlight.visibleTarget)
                                    selectionHighlight.animateY = true;
                            }
                        }

                        Component.onCompleted: selectionHighlight.sync(true)
                    }

                    ListView {
                        id: list
                        z: 1

                        anchors.fill: parent
                        clip: true
                        model: root.results
                        spacing: 2.0
                        boundsBehavior: Flickable.StopAtBounds
                        reuseItems: true

                        // No add/remove/displaced y animations on recycled
                        // delegates: ListView creates delegates while scrolling,
                        // and animating their position caused overlapping rows
                        // and ghosting. Hover/selection feedback stays on
                        // non-layout properties inside the delegate.

                        delegate: Rectangle {
                            id: row

                            required property var modelData
                            required property int index

                            readonly property bool highlighted: root.selected === index
                            readonly property string iconName: row.modelData.icon || ""
                            // Nerd Font glyphs live outside the BMP (or in the
                            // private use area); render those as text instead
                            // of handing them to the icon provider.
                            readonly property bool iconIsGlyph: iconName.length > 0 &&
                                iconName.charCodeAt(0) > 0xd7ff
                            readonly property string iconSource: {
                                root.iconCacheGeneration;
                                return root.iconSourceFor(row.iconName);
                            }
                            readonly property bool nativeApp: {
                                const id = String(row.modelData.id || "").toLowerCase();
                                return id === "cyan1de" || id.startsWith("cyan1de-")
                                    || id.startsWith("cyan1de_");
                            }

                            width: list.width
                            height: 46
                            radius: Theme.controlRadius
                            color: rowMouse.containsMouse && !highlighted
                                ? Theme.hover : "transparent"
                            scale: rowMouse.containsPress ? 0.985 : 1
                            opacity: 1

                            // Recycled rows can keep transient hover/press
                            // visuals from their previous model item. Reset the
                            // non-bound visual state whenever the view pools or
                            // reuses the delegate.
                            ListView.onPooled: {
                                row.opacity = 1;
                                row.fillReset();
                            }
                            ListView.onReused: {
                                row.opacity = 1;
                                row.fillReset();
                            }

                            function fillReset() {
                                // No persistent animation state survives a
                                // recycle; hover/press are live MouseArea state.
                            }

                            Behavior on color { ColorAnimation { duration: Theme.motionFast } }
                            Behavior on scale {
                                NumberAnimation {
                                    duration: Theme.m3Expressive
                                        ? Theme.motionSpringFast : Theme.motionFast
                                    easing.type: Theme.m3Expressive
                                        ? Theme.springEasing : Easing.OutCubic
                                    easing.overshoot: Theme.m3Expressive ? 1.1 : 1.0
                                }
                            }

                            // Full-row backplate marks every cyan1de native app.
                            Rectangle {
                                visible: row.nativeApp
                                anchors.fill: parent
                                radius: Theme.m3Expressive ? height / 2 : Theme.controlRadius
                                color: Theme.withAlpha(Theme.accent,
                                    row.highlighted ? 0.20
                                    : (rowMouse.containsMouse ? 0.15 : 0.10))
                                border.width: 1
                                border.color: Theme.withAlpha(Theme.accent,
                                    row.highlighted ? 0.80 : 0.48)
                                Behavior on color { ColorAnimation { duration: Theme.motionFast } }
                                Behavior on border.color { ColorAnimation { duration: Theme.motionFast } }
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 12
                                spacing: 12

                                Item {
                                    Layout.preferredWidth: 30
                                    Layout.preferredHeight: 30
                                    Layout.alignment: Qt.AlignVCenter

                                    PixelGlyph {
                                        visible: row.iconIsGlyph
                                        anchors.centerIn: parent
                                        glyph: row.iconName
                                        fontFamily: Theme.iconFont
                                        pixelSize: 20
                                        pixelIconSize: 24
                                        pixelArt: !Theme.m3Expressive
                                        color: row.highlighted && Theme.m3Expressive
                                            ? Theme.onSecondaryContainer : Theme.accent
                                        scale: row.highlighted && Theme.m3Expressive ? 1.06 : 1
                                        Behavior on scale {
                                            NumberAnimation {
                                                duration: Theme.m3Expressive
                                                    ? Theme.motionSpringFast : Theme.motionFast
                                                easing.type: Theme.m3Expressive
                                                    ? Theme.springEasing : Easing.OutCubic
                                                easing.overshoot: Theme.m3Expressive ? 1.15 : 1.0
                                            }
                                        }
                                    }

                                    Image {
                                        visible: !row.iconIsGlyph
                                        anchors.centerIn: parent
                                        width: 26
                                        height: 26
                                        sourceSize.width: 52
                                        sourceSize.height: 52
                                        fillMode: Image.PreserveAspectFit
                                        smooth: true
                                        asynchronous: true
                                        cache: false
                                        source: row.iconIsGlyph ? "" : row.iconSource
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 0

                                    Text {
                                        Layout.fillWidth: true
                                        text: row.modelData.name
                                        font.family: Theme.mono
                                        font.pixelSize: 13
                                        font.weight: row.highlighted ? Font.DemiBold : Font.Normal
                                        color: row.highlighted ? Theme.accentSoft : Theme.text
                                        elide: Text.ElideRight
                                        Behavior on color { ColorAnimation { duration: Theme.motionFast } }
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        visible: text !== ""
                                        text: row.modelData.genericName || row.modelData.comment || ""
                                        font.family: Theme.mono
                                        font.pixelSize: 10
                                        color: Theme.subtext
                                        elide: Text.ElideRight
                                    }
                                }
                            }

                            MouseArea {
                                id: rowMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor

                                onContainsMouseChanged: {
                                    if (containsMouse && !list.moving
                                            && !list.flicking && !list.dragging)
                                        root.selected = row.index;
                                }

                                onClicked: {
                                    root.selected = row.index;
                                    root.launchCurrent();
                                }
                            }
                        }
                    }

                    ColumnLayout {
                        anchors.centerIn: parent
                        visible: list.count === 0
                        spacing: 10

                        M3AnimatedShape {
                            Layout.alignment: Qt.AlignHCenter
                            Layout.preferredWidth: 58
                            Layout.preferredHeight: 58
                            visible: Theme.m3Expressive
                            width: 58
                            height: 58
                            kinds: ["cookie", "flower", "clover", "star4",
                                "blob", "scallop"]
                            cycleInterval: 4800
                            animate: Theme.m3Expressive && !Theme.motionOff
                                && root.shown && list.count === 0
                            color: Theme.primaryContainer
                            line: Theme.withAlpha(Theme.primary, 0.35)
                            lineWidth: 1
                            RotationAnimator on rotation {
                                from: 0
                                to: 360
                                duration: 60000
                                loops: Animation.Infinite
                                running: Theme.m3Expressive && !Theme.motionOff
                                    && root.shown && list.count === 0
                            }
                        }

                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: {
                                if (root.webMode) {
                                    if (root.webTerm === "")
                                        return "Type a query to search the web…";
                                    return "Press ↵ to search…";
                                }
                                if (root.calcMode) {
                                    if (root.calcExpr === "")
                                        return "Type an expression — e.g. =16*11…";
                                    return "Press ↵ to copy the result…";
                                }
                                if (root.fileMode) {
                                    if (root.fileTerm === "")
                                        return "Type a file name or text to search…";
                                    if (root.searching)
                                        return "Searching files…";
                                    return "No files match “" + root.fileTerm + "”";
                                }
                                return root.query === ""
                                    ? "Loading applications…"
                                    : "No applications match “" + root.query + "”";
                            }
                            font.family: Theme.m3Expressive
                                ? Theme.font : Theme.mono
                            font.pixelSize: Theme.m3Expressive ? 13 : 12
                            color: Theme.subtext
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12

                    Text {
                        text: {
                            const unit = root.webMode || root.calcMode
                                ? (root.results.length === 1 ? " result" : " results")
                                : root.fileMode
                                    ? (root.results.length === 1 ? " file" : " files")
                                    : (root.results.length === 1 ? " application" : " applications");
                            return root.results.length + unit;
                        }
                        font.family: Theme.mono
                        font.pixelSize: 10
                        color: Theme.dim
                    }

                    Item { Layout.fillWidth: true }

                    RowLayout {
                        spacing: 12

                        Item {
                            id: calcHint
                            Layout.preferredWidth: calcHintText.width
                                + (Theme.m3Expressive ? 16 : 0)
                            Layout.preferredHeight: Theme.m3Expressive
                                ? 22 : calcHintText.height
                            Layout.alignment: Qt.AlignVCenter

                            Rectangle {
                                anchors.fill: parent
                                visible: Theme.m3Expressive
                                radius: 7
                                color: Theme.surfaceContainerHigh
                                border.width: 1
                                border.color: Theme.outlineVariant
                            }

                            Text {
                                id: calcHintText
                                anchors.centerIn: parent
                                text: "= calc"
                                font.family: Theme.mono
                                font.pixelSize: 10
                                color: Theme.dim
                            }

                            MouseArea {
                                id: calcHintArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.HelpCursor
                            }

                            ToolTip {
                                visible: calcHintArea.containsMouse
                                text: "Calculator — + - * / ^ sqrt() mod()"
                                delay: 250
                            }
                        }

                        Item {
                            id: fileHint
                            Layout.preferredWidth: fileHintText.width
                                + (Theme.m3Expressive ? 16 : 0)
                            Layout.preferredHeight: Theme.m3Expressive
                                ? 22 : fileHintText.height
                            Layout.alignment: Qt.AlignVCenter

                            Rectangle {
                                anchors.fill: parent
                                visible: Theme.m3Expressive
                                radius: 7
                                color: Theme.surfaceContainerHigh
                                border.width: 1
                                border.color: Theme.outlineVariant
                            }

                            Text {
                                id: fileHintText
                                anchors.centerIn: parent
                                text: ": files"
                                font.family: Theme.mono
                                font.pixelSize: 10
                                color: Theme.dim
                            }

                            MouseArea {
                                id: fileHintArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.HelpCursor
                            }

                            ToolTip {
                                visible: fileHintArea.containsMouse
                                text: "File search — find files by name or contents in your home folder"
                                delay: 250
                            }
                        }

                        Item {
                            id: webHint
                            Layout.preferredWidth: webHintText.width
                                + (Theme.m3Expressive ? 16 : 0)
                            Layout.preferredHeight: Theme.m3Expressive
                                ? 22 : webHintText.height
                            Layout.alignment: Qt.AlignVCenter

                            Rectangle {
                                anchors.fill: parent
                                visible: Theme.m3Expressive
                                radius: 7
                                color: Theme.surfaceContainerHigh
                                border.width: 1
                                border.color: Theme.outlineVariant
                            }

                            Text {
                                id: webHintText
                                anchors.centerIn: parent
                                text: "' web"
                                font.family: Theme.mono
                                font.pixelSize: 10
                                color: Theme.dim
                            }

                            MouseArea {
                                id: webHintArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.HelpCursor
                            }

                            ToolTip {
                                visible: webHintArea.containsMouse
                                text: "Web search — open the query in your default browser"
                                delay: 250
                            }
                        }

                        Text {
                            text: "↑↓ navigate    ↵ open    esc close"
                            font.family: Theme.mono
                            font.pixelSize: 10
                            color: Theme.dim
                        }
                    }
                }
            }
        }
    }
}
