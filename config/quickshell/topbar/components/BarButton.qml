import QtQuick
import "shared"

Item {
    id: root

    property string icon: ""
    property string badgeText: ""
    property string label: ""
    property bool active: false
    // Set when the owning action plays its own open/close sound instead.
    property bool silent: false
    // When the bar owns a sliding active pill, individual buttons keep their
    // fill transparent so only the gliding pill is visible.
    property bool externalActiveFill: false
    property bool muted: false
    property bool vertical: false
    property string tooltip: ""
    property real press: 0
    // Optional animated status renderer. The default glyph Text remains in the
    // tree for sizing/center metrics, so layout stays identical across states.
    property string iconKind: ""
    property bool iconOn: false
    property bool iconConnected: false
    property bool iconBusy: false
    property bool iconMuted: false
    property bool iconCharging: false
    property bool iconLow: false
    property real iconValue: 0
    property real iconStrength: 0
    property string iconMode: ""
    property bool animationsActive: true
    readonly property bool customIcon: root.iconKind !== ""
    readonly property bool pixelMode: !Theme.m3Expressive
    readonly property Item activeIconItem: root.vertical ? verticalIcon : horizontalIcon

    // Optional hover-expanding inline progress pill (used by Volume/Brightness).
    property bool hoverExpand: false
    property real progressValue: 0
    property color progressColor: Theme.accent
    property bool progressMuted: false
    property bool wheelAdjustable: false
    property real expandProgressWidth: Theme.m3Expressive ? 48 : 42

    // Single authoritative hover-expansion state. Geometry and the inner
    // progress bar derive from this one boolean via the existing spring.
    property bool expanded: false
    property real hoverReveal: root.expanded ? 1 : 0
    // Once the closing spring reaches zero, keep the visual geometry closed
    // and ignore the underdamped positive rebound tail.
    property bool closingSettled: false
    readonly property real revealFactor: (!root.expanded && root.closingSettled)
        ? 0 : Math.max(0, Math.min(1.06, root.hoverReveal))
    readonly property real baseSpacing: ((root.icon !== "" && root.badgeText === "")
                || root.badgeText !== "") && root.label !== ""
        ? (root.customIcon ? 8 : 6) : 0
    property real wheelAccumulator: 0

    signal wheelScrolled(int direction)
    signal expansionGeometryChanged()

    FontMetrics {
        id: iconMetrics
        font.family: Theme.iconFont
        font.pixelSize: Theme.iconSize + 1
    }

    // Nerd Font glyphs have asymmetric side bearings. Centre on the painted
    // glyph instead of the Text item's advance box so the popup indicator lines
    // up with what the user actually sees.
    function iconVisualCenterX() {
        const target = root.activeIconItem;
        if (!target)
            return root.width / 2;
        if (root.pixelMode)
            return target.mapToItem(root, target.width / 2, 0).x;
        const ink = iconMetrics.tightBoundingRect(root.icon);
        const center = ink.width > 0
            ? ink.x + ink.width / 2
            : target.width / 2;
        return target.mapToItem(root, center, 0).x;
    }

    function iconVisualCenterY() {
        const target = root.activeIconItem;
        if (!target)
            return root.height / 2;
        if (root.pixelMode)
            return target.mapToItem(root, 0, target.height / 2).y;
        const ink = iconMetrics.tightBoundingRect(root.icon);
        if (ink.height > 0 && isFinite(ink.height)) {
            const center = iconMetrics.ascent + ink.y + ink.height / 2;
            return target.mapToItem(root, 0, center).y;
        }
        return target.mapToItem(root, 0, target.height / 2).y;
    }

    function iconVisualWidth() {
        if (root.customIcon) {
            switch (root.iconKind) {
            case "bluetooth": return 12;
            case "network":
                return root.iconMode === "ethernet" ? 14 : 15;
            case "volume": return 14;
            case "brightness": return 15;
            case "battery": return 16;
            case "power": return 13;
            default: return 14;
            }
        }
        if (root.pixelMode)
            return 16;
        const target = root.activeIconItem;
        const ink = iconMetrics.tightBoundingRect(root.icon);
        if (ink.width > 0)
            return Math.round(Math.min(18, Math.max(8, ink.width)));
        return target ? Math.round(Math.min(18, Math.max(10, target.width - 2))) : 10;
    }

    function iconYFor(item, boxHeight) {
        if (root.pixelMode)
            return item ? Math.round((boxHeight - item.height) / 2) : 0;
        const ink = iconMetrics.tightBoundingRect(root.icon);
        if (ink.height > 0 && isFinite(ink.height)) {
            const center = iconMetrics.ascent + ink.y + ink.height / 2;
            return boxHeight / 2 - center;
        }
        return item ? (boxHeight - item.height) / 2 : 0;
    }

    function iconXFor(item, boxWidth) {
        if (root.pixelMode)
            return item ? Math.round((boxWidth - item.width) / 2) : 0;
        const ink = iconMetrics.tightBoundingRect(root.icon);
        if (ink.width > 0 && isFinite(ink.width))
            return boxWidth / 2 - (ink.x + ink.width / 2);
        return item ? (boxWidth - item.width) / 2 : 0;
    }

    signal clicked()

    Behavior on hoverReveal {
        enabled: root.hoverExpand && !Theme.motionOff
        SpringAnimation {
            spring: Theme.m3eSpring
            damping: Theme.m3eDamping
            mass: Theme.m3eMass
            epsilon: Theme.m3eEpsilon
        }
    }

    onHoverRevealChanged: {
        if (!root.expanded && root.hoverReveal <= 0)
            root.closingSettled = true;
        if (root.hoverExpand)
            root.expansionGeometryChanged();
    }

    function expand() {
        if (!root.hoverExpand || root.vertical || !root.animationsActive)
            return;
        hoverExitTimer.stop();
        if (!root.expanded)
            root.expanded = true;
    }

    function collapse() {
        hoverExitTimer.stop();
        root.wheelAccumulator = 0;
        if (root.expanded)
            root.expanded = false;
    }

    function scheduleCollapse() {
        if (!root.expanded)
            return;
        if (!root.hoverExpand || root.vertical || !root.animationsActive) {
            root.collapse();
            return;
        }
        hoverExitTimer.restart();
    }

    onHoverExpandChanged: {
        if (!root.hoverExpand)
            root.collapse();
    }
    onAnimationsActiveChanged: {
        if (!root.animationsActive)
            root.collapse();
    }
    onVerticalChanged: if (root.vertical) root.collapse()
    onExpandedChanged: {
        if (root.expanded) {
            root.closingSettled = false;
        } else {
            hoverExitTimer.stop();
            if (root.hoverReveal <= 0)
                root.closingSettled = true;
        }
    }

    Timer {
        id: hoverExitTimer
        interval: 150
        repeat: false
        onTriggered: {
            if (!hoverHandler.hovered)
                root.collapse();
        }
    }

    // Explicit sizing targets computed from the content metrics. The animated
    // pill width never reads content.implicitWidth, so hiding/clipping the
    // progress bar can never jump the width or restart the spring.
    function measureContent(includeProgress) {
        let width = 0;
        let count = 0;
        if (root.badgeText !== "") {
            width += 18;
            count++;
        }
        if (root.icon !== "" && root.badgeText === "") {
            width += horizontalIcon.implicitWidth;
            count++;
        }
        if (includeProgress && root.hoverExpand && !root.vertical) {
            width += root.expandProgressWidth;
            count++;
        }
        if (root.label !== "") {
            width += horizontalLabel.implicitWidth;
            count++;
        }
        if (count > 1)
            width += (count - 1) * root.baseSpacing;
        return width;
    }
    readonly property real collapsedWidth: root.vertical ? 26
        : root.measureContent(false) + 18
    readonly property real expandedWidth: root.vertical ? 26
        : (root.hoverExpand ? root.measureContent(true) + 18
            : root.collapsedWidth)

    // Keep the pill clipped for the entire close animation; the progress bar
    // collapses via width to zero rather than flipping visible at a threshold.
    clip: true
    implicitWidth: root.vertical ? 26
        : (!root.hoverExpand ? root.collapsedWidth
            : root.collapsedWidth
                + (root.expandedWidth - root.collapsedWidth)
                    * root.revealFactor)
    implicitHeight: 26
    opacity: muted ? 0.55 : 1.0
    scale: root.press > 0.5
        ? Theme.m3ePressScale
        : (mouse.containsMouse && !root.muted && !root.active
            ? (Theme.m3Expressive ? Theme.m3eHoverScale : 1.010) : 1)

    Behavior on scale {
        enabled: !Theme.motionOff
        SpringAnimation {
            spring: Theme.m3eSpring
            damping: Theme.m3eDamping
            mass: Theme.m3eMass
            epsilon: Theme.m3eEpsilon
        }
    }
    Behavior on opacity { NumberAnimation { duration: Theme.motionFast } }

    Rectangle {
        anchors.fill: parent
        radius: Theme.m3Expressive
            ? (root.press > 0.5 ? 11 : height / 2)
            : Theme.controlRadiusFor(width, height)
        color: root.active && !root.externalActiveFill
            ? Theme.barActive
            : (mouse.containsMouse ? Theme.barHover : "transparent")
        border.width: 0
        scale: root.active && !root.externalActiveFill && Theme.m3Expressive ? 1.0 : 1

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
                duration: Theme.m3Expressive ? Theme.m3eMorphDuration : Theme.motionFast
            }
        }
    }

    // Horizontal edges show the icon and label side by side.
    Row {
        id: content
        visible: !root.vertical
        anchors.centerIn: parent
        spacing: root.hoverExpand && !root.vertical
            ? root.baseSpacing * (0.5 + 0.5 * root.revealFactor)
            : root.baseSpacing

        Behavior on spacing {
            enabled: !root.hoverExpand
            NumberAnimation {
                duration: Theme.m3Expressive ? Theme.motionBase : Theme.motionFast
                easing.type: Theme.m3Expressive ? Theme.springEasing : Easing.OutCubic
                easing.overshoot: Theme.m3Expressive ? 1.03 : 1.0
            }
        }

        Item {
            id: horizontalBadge

            property real pop: 1

            width: root.badgeText !== "" ? 18 : 0
            height: 26
            visible: width > 0 || root.badgeText !== ""
            opacity: root.badgeText !== "" ? 1 : 0
            scale: root.badgeText !== "" ? 1 : Theme.motionEnterScale
            transform: Scale {
                origin.x: horizontalBadge.width / 2
                origin.y: horizontalBadge.height / 2
                xScale: horizontalBadge.pop
                yScale: horizontalBadge.pop
            }

            Connections {
                target: root
                function onBadgeTextChanged() {
                    if (root.badgeText !== "" && !Theme.motionOff)
                        horizontalBadgePop.restart();
                }
            }

            SequentialAnimation {
                id: horizontalBadgePop
                NumberAnimation {
                    target: horizontalBadge
                    property: "pop"
                    from: 1
                    to: Theme.m3Expressive ? 1.22 : 1.06
                    duration: Theme.m3Expressive ? 110 : 60
                    easing.type: Easing.OutCubic
                }
                NumberAnimation {
                    target: horizontalBadge
                    property: "pop"
                    from: Theme.m3Expressive ? 1.22 : 1.06
                    to: 1
                    duration: Theme.m3Expressive ? Theme.m3eSpringFast : Theme.motionFast
                    easing.type: Theme.m3Expressive ? Theme.springEasing : Easing.OutCubic
                    easing.overshoot: Theme.m3eOvershootFast
                }
            }

            Behavior on width {
                NumberAnimation {
                    duration: Theme.m3Expressive ? Theme.motionBase : Theme.motionFast
                    easing.type: Theme.m3Expressive ? Theme.springEasing : Easing.OutCubic
                    easing.overshoot: Theme.m3Expressive ? 1.03 : 1.0
                }
            }
            Behavior on opacity {
                NumberAnimation {
                    duration: Theme.motionFast
                    easing.type: Easing.OutCubic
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

            Rectangle {
                anchors.centerIn: parent
                width: 18
                height: 18
                radius: width / 2
                color: root.active ? Theme.barActive : Theme.barSurfaceAlt
                border.width: 1
                border.color: root.active ? Theme.barInk : Theme.barBorder

                Behavior on color { ColorAnimation { duration: Theme.motionFast } }
                Behavior on border.color { ColorAnimation { duration: Theme.motionFast } }
            }

            Text {
                anchors.centerIn: parent
                text: root.badgeText
                font.family: Theme.mono
                font.pixelSize: 10
                font.weight: Font.DemiBold
                color: Theme.barInk

                Behavior on color { ColorAnimation { duration: Theme.motionFast } }
            }
        }

        Item {
            id: horizontalIconBox

            visible: root.icon !== "" && root.badgeText === ""
            width: horizontalIcon.implicitWidth
            height: 26

            PixelGlyph {
                id: horizontalIcon
                visible: !root.customIcon && root.icon !== "" && root.badgeText === ""
                glyph: root.icon
                fontFamily: Theme.iconFont
                pixelSize: Theme.iconSize + 1
                pixelIconSize: 22
                pixelArt: root.pixelMode
                color: Theme.barInk
                x: root.iconXFor(horizontalIcon, horizontalIconBox.width)
                y: root.iconYFor(horizontalIcon, horizontalIconBox.height)

                Behavior on color { ColorAnimation { duration: Theme.motionFast } }
            }

            AnimatedStatusIcon {
                id: horizontalStatusIcon
                anchors.fill: parent
                visible: root.customIcon && root.icon !== ""
                    && root.badgeText === "" && !root.vertical
                kind: root.iconKind
                glyph: root.icon
                vertical: false
                animationsActive: root.animationsActive
                iconOn: root.iconOn
                iconConnected: root.iconConnected
                iconBusy: root.iconBusy
                iconMuted: root.iconMuted
                iconCharging: root.iconCharging
                iconLow: root.iconLow
                iconValue: root.iconValue
                iconStrength: root.iconStrength
                iconMode: root.iconMode
                iconHovered: mouse.containsMouse
                iconPressed: mouse.containsPress
            }
        }

        Item {
            id: hoverProgressSlot

            visible: root.hoverExpand && !root.vertical
            width: root.expandProgressWidth * root.revealFactor
            height: 26
            clip: true

            Rectangle {
                id: hoverProgressTrack

                anchors.verticalCenter: parent.verticalCenter
                x: 0
                width: parent.width
                height: Theme.m3Expressive ? 6 : 4
                radius: height / 2
                color: Theme.withAlpha(Theme.barInk, 0.20)

                Rectangle {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width * Math.max(0, Math.min(1,
                        Number(root.progressValue) || 0))
                    height: parent.height
                    radius: height / 2
                    color: root.progressMuted
                        ? Theme.withAlpha(Theme.barInk, 0.45)
                        : root.progressColor

                    Behavior on width {
                        enabled: !Theme.motionOff
                        NumberAnimation {
                            duration: Theme.m3Expressive
                                ? Theme.motionFast : Theme.motionBase
                            easing.type: Easing.OutCubic
                        }
                    }
                }
            }
        }

        M3AnimatedText {
            id: horizontalLabel
            visible: root.label !== ""
            text: root.label
            font.family: Theme.mono
            font.pixelSize: Theme.barFontSize
            color: Theme.barInk
            height: 26
            verticalAlignment: Text.AlignVCenter
            m3Expressive: Theme.m3Expressive
            reducedMotion: Theme.reducedMotion
            performanceMode: Theme.performanceMode
        }
    }

    // Vertical edges stay compact and icon/badge-only.
    Item {
        id: verticalBadge

        property real pop: 1

        visible: root.vertical && root.badgeText !== ""
        width: 18
        height: 18
        anchors.centerIn: parent
        opacity: root.badgeText !== "" ? 1 : 0
        scale: root.badgeText !== "" ? 1 : Theme.motionEnterScale
        transform: Scale {
            origin.x: verticalBadge.width / 2
            origin.y: verticalBadge.height / 2
            xScale: verticalBadge.pop
            yScale: verticalBadge.pop
        }

        Connections {
            target: root
            function onBadgeTextChanged() {
                if (root.badgeText !== "" && !Theme.motionOff)
                    verticalBadgePop.restart();
            }
        }

        SequentialAnimation {
            id: verticalBadgePop
            NumberAnimation {
                target: verticalBadge
                property: "pop"
                from: 1
                to: Theme.m3Expressive ? 1.22 : 1.06
                duration: Theme.m3Expressive ? 110 : 60
                easing.type: Easing.OutCubic
            }
            NumberAnimation {
                target: verticalBadge
                property: "pop"
                from: Theme.m3Expressive ? 1.22 : 1.06
                to: 1
                duration: Theme.m3Expressive ? Theme.m3eSpringFast : Theme.motionFast
                easing.type: Theme.m3Expressive ? Theme.springEasing : Easing.OutCubic
                easing.overshoot: Theme.m3eOvershootFast
            }
        }

        Behavior on opacity { NumberAnimation { duration: Theme.motionFast } }
        Behavior on scale {
            enabled: !Theme.motionOff
            SpringAnimation {
                spring: Theme.m3eSpring
                damping: Theme.m3eDamping
                mass: Theme.m3eMass
                epsilon: Theme.m3eEpsilon
            }
        }

        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: root.active ? Theme.barActive : Theme.barSurfaceAlt
            border.width: 1
            border.color: root.active ? Theme.barInk : Theme.barBorder

            Behavior on color { ColorAnimation { duration: Theme.motionFast } }
            Behavior on border.color { ColorAnimation { duration: Theme.motionFast } }
        }

        Text {
            anchors.centerIn: parent
            text: root.badgeText
            font.family: Theme.mono
            font.pixelSize: 10
            font.weight: Font.DemiBold
            color: Theme.barInk

            Behavior on color { ColorAnimation { duration: Theme.motionFast } }
        }
    }

    PixelGlyph {
        id: verticalIcon
        visible: !root.customIcon && root.vertical && root.icon !== ""
            && root.badgeText === ""
        glyph: root.icon
        fontFamily: Theme.iconFont
        pixelSize: Theme.iconSize + 1
        pixelIconSize: 22
        pixelArt: root.pixelMode
        color: Theme.barInk
        x: root.iconXFor(verticalIcon, 26)
        y: root.iconYFor(verticalIcon, 26)

        Behavior on color { ColorAnimation { duration: Theme.motionFast } }
    }

    AnimatedStatusIcon {
        id: verticalStatusIcon
        anchors.fill: parent
        visible: root.customIcon && root.vertical && root.icon !== ""
            && root.badgeText === ""
        kind: root.iconKind
        glyph: root.icon
        vertical: true
        animationsActive: root.animationsActive
        iconOn: root.iconOn
        iconConnected: root.iconConnected
        iconBusy: root.iconBusy
        iconMuted: root.iconMuted
        iconCharging: root.iconCharging
        iconLow: root.iconLow
        iconValue: root.iconValue
        iconStrength: root.iconStrength
        iconMode: root.iconMode
        iconHovered: mouse.containsMouse
        iconPressed: mouse.containsPress
    }

    // Stable hover tracking: only actual pointer movement inside the hit area
    // can open the pill. Geometry-induced hover changes under a stationary
    // pointer (shrinking/closing pill edge) are ignored.
    HoverHandler {
        id: hoverHandler

        property real lastSceneX: NaN
        property real lastSceneY: NaN

        onPointChanged: {
            const p = point.scenePosition;
            const moved = !isFinite(lastSceneX)
                || Math.abs(p.x - lastSceneX) > 0.001
                || Math.abs(p.y - lastSceneY) > 0.001;
            lastSceneX = p.x;
            lastSceneY = p.y;
            if (moved && hovered
                    && root.hoverExpand && !root.vertical
                    && root.animationsActive)
                root.expand();
        }
        onHoveredChanged: {
            if (hovered) {
                hoverExitTimer.stop();
                if (isFinite(lastSceneX) && isFinite(lastSceneY))
                    root.expand();
            } else {
                lastSceneX = NaN;
                lastSceneY = NaN;
                if (root.expanded)
                    root.scheduleCollapse();
            }
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onPressedChanged: root.press = containsPress ? 1 : 0
        onWheel: function(event) {
            if (!root.wheelAdjustable || !root.hoverExpand
                    || root.vertical)
                return;
            const delta = event.angleDelta ? event.angleDelta.y : 0;
            if (delta === 0)
                return;
            event.accepted = true;
            // Wheel use keeps the expanded pill active while the pointer is
            // still over it and clears any pending collapse grace timer.
            if (root.animationsActive)
                root.expand();
            root.wheelAccumulator += delta;
            const notch = 120;
            while (Math.abs(root.wheelAccumulator) >= notch) {
                const dir = root.wheelAccumulator > 0 ? 1 : -1;
                root.wheelAccumulator -= dir * notch;
                root.wheelScrolled(dir);
            }
        }
        onClicked: {
            if (!root.silent)
                SoundFX.button();
            root.clicked();
        }
    }
}
