import QtQuick
import "shared"

// State-driven status glyphs for the topbar action buttons. BarButton owns the
// layout width/height; this component paints inside a fixed visual box so
// pulses, slashes and pop-out badges never shift neighboring slots.
Item {
    id: root

    property string kind: ""
    property string glyph: ""
    property bool vertical: false
    property bool animationsActive: true

    // State supplied by Bar. Values follow the existing icon/state mappings.
    property bool iconOn: false
    property bool iconConnected: false
    property bool iconBusy: false
    property bool iconMuted: false
    property bool iconCharging: false
    property bool iconLow: false
    property real iconValue: 0
    property real iconStrength: 0
    property string iconMode: ""
    property bool iconHovered: false
    property bool iconPressed: false

    readonly property color ink: Theme.barInk
    readonly property color mutedInk: Theme.barMutedInk
    readonly property color accent: Theme.accent
    readonly property color danger: Theme.red
    readonly property int visualSize: 18
    readonly property int iconFast: Theme.motionOff ? 1 : Math.max(160, Theme.motionFast)
    readonly property int iconBase: Theme.motionOff ? 1 : Math.max(190, Theme.motionBase)
    readonly property int iconSpringFast: Theme.motionOff ? 1 : Theme.motionSpringFast
    readonly property int iconSpring: Theme.motionOff ? 1 : Theme.motionSpringBase
    readonly property bool motionOn: !Theme.motionOff && root.animationsActive
    readonly property bool springy: Theme.m3Expressive

    // Repaint canvases when theme tokens switch between Default/M3/light/dark.
    property int themeRevision: 0

    FontMetrics {
        id: glyphMetrics
        font.family: Theme.iconFont
        font.pixelSize: Theme.iconSize + 1
    }

    function clamp01(value) {
        return Math.max(0, Math.min(1, value));
    }

    function withAlpha(color, alpha) {
        return Qt.rgba(color.r, color.g, color.b,
            Math.max(0, Math.min(1, alpha)));
    }

    function glyphX(text, boxWidth) {
        const value = String(text || " ");
        const inkRect = glyphMetrics.tightBoundingRect(value);
        if (inkRect.width > 0 && isFinite(inkRect.width))
            return boxWidth / 2 - (inkRect.x + inkRect.width / 2);
        return (boxWidth - glyphMetrics.advanceWidth(value)) / 2;
    }

    function glyphY(text, boxHeight) {
        const value = String(text || " ");
        const inkRect = glyphMetrics.tightBoundingRect(value);
        if (inkRect.height > 0 && isFinite(inkRect.height)) {
            const center = glyphMetrics.ascent + inkRect.y + inkRect.height / 2;
            return boxHeight / 2 - center;
        }
        return (boxHeight - glyphMetrics.height) / 2;
    }

    Connections {
        target: Theme

        function onAccentChanged() { root.themeRevision++; }
        function onBarInkChanged() { root.themeRevision++; }
        function onBarMutedInkChanged() { root.themeRevision++; }
        function onRedChanged() { root.themeRevision++; }
        function onLightModeChanged() { root.themeRevision++; }
        function onUiStyleChanged() { root.themeRevision++; }
    }

    function pixelGlyph() {
        switch (root.kind) {
        case "bluetooth": return root.glyph || "󰂯";
        case "network": return root.glyph || "󰤨";
        case "volume": return root.glyph || "󰕾";
        case "brightness": return root.glyph || "󰃠";
        case "battery": return root.glyph || "󰁹";
        case "power": return root.glyph || "⏻";
        }
        return root.glyph;
    }

    function pixelColor() {
        switch (root.kind) {
        case "bluetooth":
            return root.iconOn
                ? (root.iconConnected ? root.accent : root.ink)
                : root.mutedInk;
        case "network":
            return root.iconOn && (root.iconConnected || root.iconBusy)
                ? root.accent : root.mutedInk;
        case "volume":
            return root.iconMuted ? root.danger
                : (root.iconOn ? root.accent : root.mutedInk);
        case "brightness": return root.ink;
        case "battery":
            if (root.iconCharging) return root.accent;
            return root.iconLow ? root.danger : root.ink;
        case "power":
            return root.iconHovered || root.iconPressed
                ? root.danger : root.ink;
        }
        return root.ink;
    }

    // Default mode uses crisp pixel-art icons; M3 Expressive keeps the
    // animated vector glyphs below.
    Item {
        id: pixelLayer

        visible: !Theme.m3Expressive
        anchors.fill: parent

        PixelIcon {
            anchors.centerIn: parent
            iconSize: 22
            glyph: root.pixelGlyph()
            color: root.pixelColor()
            accentColor: root.accent
            fallbackFamily: Theme.iconFont
            fallbackFontSize: Theme.iconSize + 1

            Behavior on color {
                ColorAnimation {
                    duration: root.iconFast
                    easing.type: Easing.OutCubic
                }
            }
        }
    }

    // ---- Bluetooth: drawn slash retracts on toggle, pulses on state change --
    Item {
        id: bluetoothIcon

        visible: Theme.m3Expressive && root.kind === "bluetooth"
        anchors.centerIn: parent
        width: root.visualSize
        height: root.visualSize

        property real slash: root.iconOn ? 0 : 1
        property real pulse: 1
        property bool ready: false
        readonly property string displayGlyph: root.iconOn
            ? (root.glyph || "󰂯") : "󰂯"

        Behavior on slash {
            enabled: !Theme.motionOff
            NumberAnimation {
                duration: root.iconSpringFast
                easing.type: root.springy ? Theme.springEasing : Easing.OutCubic
                easing.overshoot: root.springy ? 1.03 : 1.0
            }
        }

        function pulseNow() {
            if (!ready || !root.motionOn || Theme.motionOff)
                return;
            bluetoothPulseAnim.restart();
        }

        Connections {
            target: root

            function onIconOnChanged() {
                if (root.kind === "bluetooth")
                    bluetoothIcon.pulseNow();
            }
            function onIconConnectedChanged() {
                if (root.kind === "bluetooth")
                    bluetoothIcon.pulseNow();
            }
            function onGlyphChanged() {
                if (root.kind === "bluetooth" && root.iconOn && root.iconConnected)
                    bluetoothIcon.pulseNow();
            }
        }

        Component.onCompleted: Qt.callLater(function () {
            bluetoothIcon.ready = true;
        })

        SequentialAnimation {
            id: bluetoothPulseAnim

            NumberAnimation {
                target: bluetoothIcon
                property: "pulse"
                from: 1
                to: root.springy ? 1.16 : 1.07
                duration: root.iconFast * 0.55
                easing.type: Easing.OutCubic
            }
            NumberAnimation {
                target: bluetoothIcon
                property: "pulse"
                from: root.springy ? 1.16 : 1.07
                to: 1
                duration: root.iconSpringFast
                easing.type: root.springy ? Theme.springEasing : Easing.OutCubic
                easing.overshoot: root.springy ? 1.04 : 1.0
            }
        }

        Item {
            id: bluetoothVisual

            anchors.fill: parent
            scale: bluetoothIcon.pulse
            transformOrigin: Item.Center

            Text {
                text: bluetoothIcon.displayGlyph
                font.family: Theme.iconFont
                font.pixelSize: Theme.iconSize + 1
                color: root.iconOn
                    ? (root.iconConnected ? root.accent : root.ink)
                    : root.mutedInk
                x: root.glyphX(text, root.visualSize)
                y: root.glyphY(text, root.visualSize)

                Behavior on color {
                    ColorAnimation {
                        duration: root.iconFast
                        easing.type: Easing.OutCubic
                    }
                }
            }

            Item {
                id: bluetoothSlashClip

                anchors.centerIn: parent
                width: root.visualSize - 1
                height: 2.4
                clip: true
                rotation: -38

                Rectangle {
                    width: Math.max(0, bluetoothSlashClip.width
                        * root.clamp01(bluetoothIcon.slash))
                    height: parent.height
                    radius: height / 2
                    color: root.iconOn ? root.accent : root.mutedInk
                }
            }
        }
    }

    // ---- Network: animated Wi-Fi arcs and assembling Ethernet plug --------
    Item {
        id: networkIcon

        visible: Theme.m3Expressive && root.kind === "network"
        anchors.centerIn: parent
        width: root.visualSize
        height: root.visualSize

        property real ethernetPresence: root.iconMode === "ethernet" ? 1 : 0
        property real wifiPresence: root.iconMode === "ethernet" ? 0 : 1

        Behavior on ethernetPresence {
            enabled: !Theme.motionOff
            NumberAnimation {
                duration: root.iconSpring
                easing.type: root.springy ? Theme.springEasing : Easing.OutCubic
                easing.overshoot: root.springy ? 1.04 : 1.0
            }
        }

        Behavior on wifiPresence {
            enabled: !Theme.motionOff
            NumberAnimation {
                duration: root.iconBase
                easing.type: Easing.OutCubic
            }
        }

        Item {
            id: ethernetLayer

            visible: Theme.m3Expressive && root.kind === "network"
                && networkIcon.ethernetPresence > 0.001
            anchors.fill: parent

            readonly property real a: networkIcon.ethernetPresence
            readonly property real bodyP: root.clamp01(a * 1.8)
            readonly property real clipP: root.clamp01((a - 0.10) / 0.65)
            readonly property real pinP: root.clamp01((a - 0.25) / 0.50)
            readonly property real cableP: root.clamp01((a - 0.45) / 0.50)
            readonly property real ledP: root.clamp01((a - 0.55) / 0.45)

            // RJ45 plug body slides/forms into the socket.
            Rectangle {
                id: ethernetBody

                x: 2
                y: 4 + (1 - root.clamp01(ethernetLayer.a)) * 4
                width: 13
                height: 9
                radius: 2.4
                color: root.withAlpha(root.accent,
                    0.14 * ethernetLayer.bodyP)
                border.width: 1.5
                border.color: root.ink
                opacity: root.clamp01(ethernetLayer.a * 1.8)
                scale: Math.max(0.001, 0.55 + 0.45 * ethernetLayer.a)
                transformOrigin: Item.Center
            }

            // Top latch drops into the connector.
            Rectangle {
                x: (root.visualSize - width) / 2
                y: 1.4 - (1 - ethernetLayer.clipP) * 3.6
                width: 5.4
                height: 3.2
                radius: 1.2
                color: root.ink
                opacity: ethernetLayer.clipP
                scale: 0.6 + 0.4 * ethernetLayer.clipP
                transformOrigin: Item.Center
            }

            // Contact pins rise into the body with a small stagger.
            Repeater {
                model: 4

                Rectangle {
                    required property int index

                    readonly property real p: root.clamp01(
                        (networkIcon.ethernetPresence - 0.25 - index * 0.06)
                        / 0.45)
                    x: 2 + 1.5 + index * 2.9
                    y: 9.3 + (1 - p) * 2.4
                    width: 1.3
                    height: 2.7
                    radius: 0.65
                    color: root.accent
                    opacity: p
                    scale: 0.35 + 0.65 * p
                    transformOrigin: Item.Center
                }
            }

            // Cable tail extends below the plug, retracting when unplugged.
            Rectangle {
                x: 8
                y: 12.6
                width: 2
                height: 4.2
                radius: 1
                color: root.ink
                opacity: ethernetLayer.cableP
                transform: Scale {
                    origin.x: 0
                    origin.y: 0
                    yScale: ethernetLayer.cableP
                }
            }

            // Link LED blooms beside the connector once the plug seats.
            Rectangle {
                x: 13.9
                y: 5.4
                width: 4.2
                height: 4.2
                radius: 2.1
                color: root.accent
                opacity: 0.16 * ethernetLayer.ledP
                scale: 1 + 0.6 * ethernetLayer.ledP
            }

            Rectangle {
                x: 14.8
                y: 6.3
                width: 2.4
                height: 2.4
                radius: 1.2
                color: root.accent
                opacity: ethernetLayer.ledP
                scale: 0.4 + 0.6 * ethernetLayer.ledP
                transformOrigin: Item.Center
            }
        }

        Item {
            id: wifiLayer

            visible: Theme.m3Expressive && root.kind === "network"
                && networkIcon.wifiPresence > 0.001
            anchors.fill: parent
            opacity: root.clamp01(networkIcon.wifiPresence)

            property real active: root.iconConnected
                && root.iconMode === "wifi" ? 1 : 0
            property real signal: root.clamp01(root.iconStrength / 100)
            property real slash: root.iconMode === "wifi" && !root.iconOn ? 1 : 0
            property real scanPhase: 0
            readonly property bool scanning: root.kind === "network"
                && root.iconMode === "wifi" && root.iconOn
                && !root.iconConnected && root.iconBusy
                && root.visible && root.animationsActive
                && !Theme.motionOff

            Behavior on active {
                enabled: !Theme.motionOff
                NumberAnimation {
                    duration: root.iconBase
                    easing.type: Easing.OutCubic
                }
            }
            Behavior on signal {
                enabled: !Theme.motionOff
                NumberAnimation {
                    duration: root.iconBase
                    easing.type: root.springy
                        ? Theme.springEasing : Easing.OutCubic
                    easing.overshoot: root.springy ? 1.03 : 1.0
                }
            }
            Behavior on slash {
                enabled: !Theme.motionOff
                NumberAnimation {
                    duration: root.iconSpringFast
                    easing.type: root.springy
                        ? Theme.springEasing : Easing.OutCubic
                    easing.overshoot: root.springy ? 1.03 : 1.0
                }
            }

            NumberAnimation on scanPhase {
                running: wifiLayer.scanning
                loops: Animation.Infinite
                from: 0
                to: 1
                duration: 1500
                easing.type: Easing.Linear
            }

            onActiveChanged: wifiCanvas.requestPaint()
            onSignalChanged: wifiCanvas.requestPaint()
            onSlashChanged: wifiCanvas.requestPaint()
            onScanPhaseChanged: wifiCanvas.requestPaint()

            Canvas {
                id: wifiCanvas

                anchors.fill: parent
                antialiasing: true
                Component.onCompleted: requestPaint()
                renderStrategy: Canvas.Cooperative

                onVisibleChanged: if (visible) requestPaint()

                onPaint: {
                    const ctx = getContext("2d");
                    const w = width;
                    const h = height;
                    if (!ctx || w <= 0 || h <= 0)
                        return;
                    ctx.clearRect(0, 0, w, h);

                    const active = root.clamp01(wifiLayer.active);
                    const sig = root.clamp01(wifiLayer.signal);
                    const scanning = wifiLayer.scanning;
                    const phase = wifiLayer.scanPhase;
                    const cx = w / 2;
                    const cy = h - 3.9;
                    const radii = [3.1, 6.0, 8.9, 11.8];

                    ctx.lineCap = "round";
                    ctx.lineJoin = "round";

                    for (let i = 0; i < radii.length; i++) {
                        const arcP = root.clamp01(sig * 4 - i);
                        const mixed = active * arcP;
                        let alpha = 0.24 + 0.76 * mixed;
                        if (scanning) {
                            const wave = 0.5 + 0.5 * Math.sin(
                                phase * Math.PI * 2 - i * 0.7);
                            alpha = Math.min(1,
                                alpha + (0.42 - 0.18 * mixed) * wave);
                        }
                        const color = Theme.mixColor(root.mutedInk,
                            root.accent, mixed);
                        ctx.beginPath();
                        ctx.arc(cx, cy, radii[i],
                            -Math.PI * 0.78, -Math.PI * 0.22);
                        ctx.lineWidth = 1.65;
                        ctx.strokeStyle = root.withAlpha(color, alpha);
                        ctx.stroke();
                    }

                    const dotColor = Theme.mixColor(root.mutedInk,
                        root.accent, active);
                    ctx.beginPath();
                    ctx.arc(cx, cy, 1.45, 0, Math.PI * 2);
                    ctx.fillStyle = root.withAlpha(dotColor,
                        0.34 + 0.66 * active);
                    ctx.fill();

                    const slash = root.clamp01(wifiLayer.slash);
                    if (slash > 0.01) {
                        const x1 = 3.0;
                        const y1 = 3.4;
                        const x2 = 15.0;
                        const y2 = 14.6;
                        ctx.beginPath();
                        ctx.moveTo(x1, y1);
                        ctx.lineTo(x1 + (x2 - x1) * slash,
                            y1 + (y2 - y1) * slash);
                        ctx.lineWidth = 1.9;
                        ctx.strokeStyle = root.mutedInk;
                        ctx.stroke();
                    }
                }

                Connections {
                    target: root
                    function onThemeRevisionChanged() { wifiCanvas.requestPaint(); }
                }
            }
        }
    }

    // ---- Volume: smooth wave tiers, mute slash draw/retract ----------------
    Item {
        id: volumeLayer

        visible: Theme.m3Expressive && root.kind === "volume"
        anchors.centerIn: parent
        width: root.visualSize
        height: root.visualSize

        property real level: (root.iconOn && !root.iconMuted)
            ? root.clamp01(root.iconValue) : 0
        property real mute: (root.iconMuted || !root.iconOn) ? 1 : 0
        property real pulse: 1
        property bool ready: false
        readonly property bool mutedLook: root.iconMuted || !root.iconOn

        Behavior on level {
            enabled: !Theme.motionOff
            NumberAnimation {
                duration: root.iconBase
                easing.type: Easing.OutCubic
            }
        }
        Behavior on mute {
            enabled: !Theme.motionOff
            NumberAnimation {
                duration: root.iconSpringFast
                easing.type: root.springy
                    ? Theme.springEasing : Easing.OutCubic
                easing.overshoot: root.springy ? 1.03 : 1.0
            }
        }

        function pulseNow() {
            if (!ready || !root.motionOn || Theme.motionOff)
                return;
            volumePulseAnim.restart();
        }

        Connections {
            target: root

            function onIconValueChanged() {
                if (root.kind === "volume")
                    volumeLayer.pulseNow();
            }
            function onIconMutedChanged() {
                if (root.kind === "volume")
                    volumeLayer.pulseNow();
            }
            function onIconOnChanged() {
                if (root.kind === "volume")
                    volumeLayer.pulseNow();
            }
            function onIconConnectedChanged() {
                if (root.kind === "volume")
                    volumeLayer.pulseNow();
            }
        }

        Component.onCompleted: Qt.callLater(function () {
            volumeLayer.ready = true;
        })

        SequentialAnimation {
            id: volumePulseAnim

            NumberAnimation {
                target: volumeLayer
                property: "pulse"
                from: 1
                to: root.springy ? 1.12 : 1.06
                duration: root.iconFast * 0.55
                easing.type: Easing.OutCubic
            }
            NumberAnimation {
                target: volumeLayer
                property: "pulse"
                from: root.springy ? 1.12 : 1.06
                to: 1
                duration: root.iconSpringFast
                easing.type: root.springy ? Theme.springEasing : Easing.OutCubic
                easing.overshoot: root.springy ? 1.04 : 1.0
            }
        }

        onLevelChanged: volumeCanvas.requestPaint()
        onMuteChanged: volumeCanvas.requestPaint()

        Item {
            id: volumeVisual

            anchors.fill: parent
            scale: volumeLayer.pulse
            transformOrigin: Item.Center

            Canvas {
                id: volumeCanvas

                anchors.fill: parent
                antialiasing: true
                Component.onCompleted: requestPaint()
                renderStrategy: Canvas.Cooperative

                onVisibleChanged: if (visible) requestPaint()

                onPaint: {
                    const ctx = getContext("2d");
                    const w = width;
                    const h = height;
                    if (!ctx || w <= 0 || h <= 0)
                        return;
                    ctx.clearRect(0, 0, w, h);

                    const muted = root.clamp01(volumeLayer.mute);
                    const level = root.clamp01(volumeLayer.level);
                    const base = volumeLayer.mutedLook
                        ? root.mutedInk : root.ink;
                    const wave = root.iconMuted
                        ? root.mutedInk : root.accent;

                    ctx.lineCap = "round";
                    ctx.lineJoin = "round";

                    // Speaker body.
                    ctx.beginPath();
                    ctx.moveTo(2.2, 7.0);
                    ctx.lineTo(5.0, 7.0);
                    ctx.lineTo(8.4, 3.9);
                    ctx.lineTo(8.4, 14.1);
                    ctx.lineTo(5.0, 11.0);
                    ctx.lineTo(2.2, 11.0);
                    ctx.closePath();
                    ctx.fillStyle = base;
                    ctx.fill();
                    ctx.lineWidth = 0.9;
                    ctx.strokeStyle = base;
                    ctx.stroke();

                    // Volume tiers fade/expand smoothly with the level.
                    const cx = 8.1;
                    const cy = 9.0;
                    const radii = [3.0, 5.6, 8.2];
                    for (let i = 0; i < radii.length; i++) {
                        const amount = root.clamp01(
                            (level - i * 0.32) / 0.12);
                        if (amount <= 0.01)
                            continue;
                        const radius = radii[i] * (0.86 + 0.14 * amount);
                        ctx.beginPath();
                        ctx.arc(cx, cy, radius, -0.82, 0.82);
                        ctx.lineWidth = 1.35 + 0.45 * amount;
                        ctx.strokeStyle = root.withAlpha(wave,
                            0.25 + 0.75 * amount);
                        ctx.stroke();
                    }

                    // Mute slash draws in, then retracts on unmute.
                    if (muted > 0.01) {
                        const p = root.clamp01(muted);
                        const x1 = 3.2;
                        const y1 = 3.6;
                        const x2 = 14.8;
                        const y2 = 14.4;
                        ctx.beginPath();
                        ctx.moveTo(x1, y1);
                        ctx.lineTo(x1 + (x2 - x1) * p,
                            y1 + (y2 - y1) * p);
                        ctx.lineWidth = 1.9;
                        ctx.strokeStyle = root.iconMuted
                            ? root.danger : root.mutedInk;
                        ctx.stroke();
                    }
                }

                Connections {
                    target: root
                    function onThemeRevisionChanged() { volumeCanvas.requestPaint(); }
                }
            }
        }
    }

    // ---- Brightness: directional rotation + ray pulse ----------------------
    Item {
        id: brightnessIcon

        visible: Theme.m3Expressive && root.kind === "brightness"
        anchors.centerIn: parent
        width: root.visualSize
        height: root.visualSize

        property real spin: 0
        property real rayPulse: 0
        property real lastValue: 0
        property bool ready: false

        function handleValueChange() {
            const raw = Number(root.iconValue);
            const next = isFinite(raw) ? raw : lastValue;
            const delta = next - lastValue;
            lastValue = next;
            if (!ready || !root.motionOn || Theme.motionOff)
                return;
            if (Math.abs(delta) < 0.01)
                return;

            const direction = delta > 0 ? 1 : -1;
            const amount = Math.min(70,
                16 + Math.min(54, Math.abs(delta) * 2.2));
            spin += direction * amount;
            rayFeedback.restart();
        }

        Connections {
            target: root

            function onIconValueChanged() {
                if (root.kind === "brightness")
                    brightnessIcon.handleValueChange();
            }
        }

        Component.onCompleted: {
            lastValue = Number(root.iconValue) || 0;
            Qt.callLater(function () {
                brightnessIcon.lastValue = Number(root.iconValue) || 0;
                brightnessIcon.ready = true;
            });
        }

        Behavior on spin {
            enabled: !Theme.motionOff
            NumberAnimation {
                duration: root.iconSpring
                easing.type: root.springy ? Theme.springEasing : Easing.OutCubic
                easing.overshoot: root.springy ? 1.06 : 1.0
            }
        }

        SequentialAnimation {
            id: rayFeedback

            NumberAnimation {
                target: brightnessIcon
                property: "rayPulse"
                from: 0
                to: 1
                duration: root.iconFast * 0.6
                easing.type: Easing.OutCubic
            }
            NumberAnimation {
                target: brightnessIcon
                property: "rayPulse"
                from: 1
                to: 0
                duration: root.iconSpringFast
                easing.type: root.springy ? Theme.springEasing : Easing.OutCubic
                easing.overshoot: root.springy ? 1.05 : 1.0
            }
        }

        Rectangle {
            anchors.centerIn: parent
            width: 15
            height: 15
            radius: 7.5
            color: root.accent
            opacity: 0.16 * brightnessIcon.rayPulse
            scale: 0.8 + 0.5 * brightnessIcon.rayPulse
        }

        Item {
            id: brightnessGlyph

            anchors.fill: parent
            rotation: brightnessIcon.spin
            scale: 1 + 0.09 * brightnessIcon.rayPulse
            transformOrigin: Item.Center

            Text {
                text: root.glyph || "󰃠"
                font.family: Theme.iconFont
                font.pixelSize: Theme.iconSize + 1
                color: root.ink
                x: root.glyphX(text, root.visualSize)
                y: root.glyphY(text, root.visualSize)
            }
        }
    }

    // ---- Battery: smooth fill + spring bolt badge while charging -----------
    Item {
        id: batteryIcon

        visible: Theme.m3Expressive && root.kind === "battery"
        anchors.centerIn: parent
        width: root.visualSize
        height: root.visualSize

        property real shownLevel: Math.max(0, Math.min(100,
            Number(root.iconValue) || 0))
        property real boltPresence: root.iconCharging ? 1 : 0
        property real chargePulse: 0
        readonly property bool lowLook: root.iconLow && !root.iconCharging
        readonly property color bodyColor: root.iconCharging
            ? root.accent : (lowLook ? root.danger : root.ink)

        Behavior on shownLevel {
            enabled: !Theme.motionOff
            NumberAnimation {
                duration: root.iconBase
                easing.type: root.springy ? Theme.springEasing : Easing.OutCubic
                easing.overshoot: root.springy ? 1.02 : 1.0
            }
        }
        Behavior on boltPresence {
            enabled: !Theme.motionOff
            NumberAnimation {
                duration: root.iconBase
                easing.type: root.springy ? Theme.springEasing : Easing.OutCubic
                easing.overshoot: root.springy ? 1.35 : 1.0
            }
        }

        SequentialAnimation {
            id: chargePulseAnim

            loops: Animation.Infinite
            running: root.kind === "battery" && root.iconCharging
                && root.visible && root.animationsActive && !Theme.motionOff

            NumberAnimation {
                target: batteryIcon
                property: "chargePulse"
                from: 0
                to: 1
                duration: 600
                easing.type: Easing.InOutSine
            }
            NumberAnimation {
                target: batteryIcon
                property: "chargePulse"
                from: 1
                to: 0
                duration: 600
                easing.type: Easing.InOutSine
            }

            onRunningChanged: if (!running) batteryIcon.chargePulse = 0
        }

        Rectangle {
            id: batteryShell

            x: 1
            y: 5
            width: 14.2
            height: 10
            radius: 3
            color: "transparent"
            border.width: 1.55
            border.color: batteryIcon.bodyColor

            Behavior on border.color {
                ColorAnimation {
                    duration: root.iconFast
                    easing.type: Easing.OutCubic
                }
            }
        }

        Rectangle {
            x: batteryShell.x + batteryShell.width + 0.6
            y: 7.7
            width: 1.8
            height: 4.6
            radius: 0.9
            color: batteryIcon.bodyColor

            Behavior on color {
                ColorAnimation {
                    duration: root.iconFast
                    easing.type: Easing.OutCubic
                }
            }
        }

        Rectangle {
            id: batteryFill

            readonly property real clamped: root.clamp01(
                batteryIcon.shownLevel / 100)
            x: batteryShell.x + 2.3
            y: batteryShell.y + 2.3
            width: Math.max(0,
                (batteryShell.width - 4.6) * clamped)
            height: batteryShell.height - 4.6
            radius: Math.min(1.2, width / 2, height / 2)
            color: batteryIcon.bodyColor
            opacity: width > 0.2 ? 1 : 0

            Behavior on color {
                ColorAnimation {
                    duration: root.iconFast
                    easing.type: Easing.OutCubic
                }
            }
        }

        Item {
            id: batteryBolt

            visible: batteryIcon.boltPresence > 0.001
            width: 8
            height: 12
            x: 10 + (1 - batteryIcon.boltPresence) * -4
            y: 0 + (1 - batteryIcon.boltPresence) * 4
            opacity: root.clamp01(batteryIcon.boltPresence * 1.6)
            scale: Math.max(0.001, batteryIcon.boltPresence
                * (1 + 0.05 * batteryIcon.chargePulse))
            transformOrigin: Item.Center

            Rectangle {
                anchors.centerIn: parent
                width: 10
                height: 10
                radius: 5
                color: root.accent
                opacity: 0.16 + 0.22 * batteryIcon.chargePulse
                scale: 0.75 + 0.4 * batteryIcon.chargePulse
            }

            Canvas {
                id: boltCanvas

                anchors.fill: parent
                antialiasing: true
                Component.onCompleted: requestPaint()
                onVisibleChanged: if (visible) requestPaint()

                onPaint: {
                    const ctx = getContext("2d");
                    if (!ctx || width <= 0 || height <= 0)
                        return;
                    ctx.clearRect(0, 0, width, height);
                    ctx.beginPath();
                    ctx.moveTo(4.9, 0.3);
                    ctx.lineTo(0.9, 6.6);
                    ctx.lineTo(3.4, 6.6);
                    ctx.lineTo(2.7, 11.6);
                    ctx.lineTo(7.4, 4.9);
                    ctx.lineTo(4.6, 4.9);
                    ctx.closePath();
                    ctx.fillStyle = root.accent;
                    ctx.fill();
                    ctx.lineWidth = 0.6;
                    ctx.lineJoin = "round";
                    ctx.strokeStyle = root.accent;
                    ctx.stroke();
                }

                Connections {
                    target: root
                    function onThemeRevisionChanged() { boltCanvas.requestPaint(); }
                }
            }
        }
    }

    // ---- Power: lightweight hover/press response ---------------------------
    Item {
        id: powerIcon

        visible: Theme.m3Expressive && root.kind === "power"
        anchors.centerIn: parent
        width: root.visualSize
        height: root.visualSize

        property real lift: root.iconHovered ? 1 : 0
        property real press: root.iconPressed ? 1 : 0

        Behavior on lift {
            enabled: !Theme.motionOff
            NumberAnimation {
                duration: root.iconFast
                easing.type: root.springy ? Theme.springEasing : Easing.OutCubic
                easing.overshoot: root.springy ? 1.05 : 1.0
            }
        }
        Behavior on press {
            enabled: !Theme.motionOff
            NumberAnimation {
                duration: root.iconFast
                easing.type: Easing.OutCubic
            }
        }

        Rectangle {
            anchors.centerIn: parent
            width: 17
            height: 17
            radius: 8.5
            color: root.danger
            opacity: 0.12 * powerIcon.lift + 0.10 * powerIcon.press
            scale: 0.82 + 0.25 * powerIcon.lift - 0.12 * powerIcon.press
        }

        Item {
            id: powerGlyph

            anchors.fill: parent
            // Power stays upright; only its scale reacts.
            rotation: 0
            scale: root.iconPressed
                ? (root.iconHovered ? 1.04 : 0.94)
                : (root.iconHovered ? (root.springy ? 1.12 : 1.08) : 1.0)
            transformOrigin: Item.Center

            Behavior on scale {
                enabled: !Theme.motionOff
                NumberAnimation {
                    duration: root.springy
                        ? Theme.motionSpringFast : Theme.motionBase
                    easing.type: root.springy
                        ? Theme.springEasing : Easing.OutCubic
                    easing.overshoot: root.springy ? 1.10 : 1.0
                }
            }

            Text {
                text: root.glyph || "⏻"
                font.family: Theme.iconFont
                font.pixelSize: Theme.iconSize + 1
                color: root.iconHovered || root.iconPressed
                    ? root.danger : root.ink
                x: root.glyphX(text, root.visualSize)
                y: root.glyphY(text, root.visualSize)

                Behavior on color {
                    ColorAnimation {
                        duration: root.iconFast
                        easing.type: Easing.OutCubic
                    }
                }
            }
        }
    }
}
