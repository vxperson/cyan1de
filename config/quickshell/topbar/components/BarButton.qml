import QtQuick

Item {
    id: root

    property string icon: ""
    property string badgeText: ""
    property string label: ""
    property bool active: false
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
    readonly property Item activeIconItem: root.vertical ? verticalIcon : horizontalIcon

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
        const target = root.activeIconItem;
        const ink = iconMetrics.tightBoundingRect(root.icon);
        if (ink.width > 0)
            return Math.round(Math.min(18, Math.max(8, ink.width)));
        return target ? Math.round(Math.min(18, Math.max(10, target.width - 2))) : 10;
    }

    function iconYFor(item, boxHeight) {
        const ink = iconMetrics.tightBoundingRect(root.icon);
        if (ink.height > 0 && isFinite(ink.height)) {
            const center = iconMetrics.ascent + ink.y + ink.height / 2;
            return boxHeight / 2 - center;
        }
        return item ? (boxHeight - item.height) / 2 : 0;
    }

    function iconXFor(item, boxWidth) {
        const ink = iconMetrics.tightBoundingRect(root.icon);
        if (ink.width > 0 && isFinite(ink.width))
            return boxWidth / 2 - (ink.x + ink.width / 2);
        return item ? (boxWidth - item.width) / 2 : 0;
    }

    signal clicked()

    implicitWidth: root.vertical ? 26 : content.implicitWidth + 18
    implicitHeight: 26
    opacity: muted ? 0.55 : 1.0
    scale: 1 + ((mouse.containsMouse && !root.muted && !root.active && !root.press)
            ? (Theme.m3Expressive ? 0.018 : 0.010) : 0)
        - (Theme.m3Expressive ? 0.04 : 0.025) * root.press

    Behavior on scale {
        NumberAnimation {
            duration: Theme.m3Expressive ? Theme.motionBase : Theme.motionFast
            easing.type: Theme.m3Expressive ? Theme.springEasing : Easing.OutCubic
            easing.overshoot: Theme.m3Expressive ? 1.05 : 1.0
        }
    }
    Behavior on opacity { NumberAnimation { duration: Theme.motionFast } }

    Rectangle {
        anchors.fill: parent
        radius: Theme.m3Expressive ? height / 2 : Theme.controlRadiusFor(width, height)
        color: root.active && !root.externalActiveFill
            ? Theme.barActive
            : (mouse.containsMouse ? Theme.barHover : "transparent")
        border.width: 0
        scale: root.active && !root.externalActiveFill && Theme.m3Expressive ? 1.0 : 1

        Behavior on color { ColorAnimation { duration: Theme.motionFast } }
    }

    // Horizontal edges show the icon and label side by side.
    Row {
        id: content
        visible: !root.vertical
        anchors.centerIn: parent
        spacing: ((root.icon !== "" && root.badgeText === "")
                    || root.badgeText !== "") && root.label !== ""
            ? (root.customIcon ? 8 : 6) : 0

        Behavior on spacing {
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
                    to: Theme.m3Expressive ? 1.14 : 1.06
                    duration: Theme.m3Expressive ? 110 : 60
                    easing.type: Easing.OutCubic
                }
                NumberAnimation {
                    target: horizontalBadge
                    property: "pop"
                    from: Theme.m3Expressive ? 1.14 : 1.06
                    to: 1
                    duration: Theme.m3Expressive ? Theme.motionBase : Theme.motionFast
                    easing.type: Theme.m3Expressive ? Theme.springEasing : Easing.OutCubic
                    easing.overshoot: Theme.m3Expressive ? 1.04 : 1.0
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
                NumberAnimation {
                    duration: Theme.m3Expressive ? Theme.motionBase : Theme.motionFast
                    easing.type: Easing.OutCubic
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

            Text {
                id: horizontalIcon
                visible: !root.customIcon && root.icon !== "" && root.badgeText === ""
                text: root.icon
                font.family: Theme.iconFont
                font.pixelSize: Theme.iconSize + 1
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

        Text {
            id: horizontalLabel
            visible: root.label !== ""
            text: root.label
            font.family: Theme.mono
            font.pixelSize: Theme.barFontSize
            color: Theme.barInk
            height: 26
            verticalAlignment: Text.AlignVCenter

            Behavior on color { ColorAnimation { duration: Theme.motionFast } }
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
                to: Theme.m3Expressive ? 1.14 : 1.06
                duration: Theme.m3Expressive ? 110 : 60
                easing.type: Easing.OutCubic
            }
            NumberAnimation {
                target: verticalBadge
                property: "pop"
                from: Theme.m3Expressive ? 1.14 : 1.06
                to: 1
                duration: Theme.m3Expressive ? Theme.motionBase : Theme.motionFast
                easing.type: Theme.m3Expressive ? Theme.springEasing : Easing.OutCubic
                easing.overshoot: Theme.m3Expressive ? 1.04 : 1.0
            }
        }

        Behavior on opacity { NumberAnimation { duration: Theme.motionFast } }
        Behavior on scale {
            NumberAnimation {
                duration: Theme.m3Expressive ? Theme.motionSpringFast : Theme.motionBase
                easing.type: Theme.m3Expressive ? Theme.springEasing : Easing.OutCubic
                easing.overshoot: Theme.m3Expressive ? 1.12 : 1.0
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

    Text {
        id: verticalIcon
        visible: !root.customIcon && root.vertical && root.icon !== ""
            && root.badgeText === ""
        text: root.icon
        font.family: Theme.iconFont
        font.pixelSize: Theme.iconSize + 1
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

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onPressedChanged: root.press = containsPress ? 1 : 0
        onClicked: root.clicked()
    }
}
