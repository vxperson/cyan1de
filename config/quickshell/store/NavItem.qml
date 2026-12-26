import QtQuick
import "shared"

Item {
    id: root

    property string icon: ""
    property string label: ""
    property bool active: false
    property int badge: 0
    property int shapeOffset: 0
    signal clicked()

    implicitHeight: Theme.m3Expressive ? 46 : 44
    activeFocusOnTab: true

    function focusSibling(delta) {
        const p = root.parent;
        if (!p)
            return;
        const list = [];
        for (let i = 0; i < p.children.length; i++) {
            const c = p.children[i];
            if (c && c.activeFocusOnTab && c.visible !== false)
                list.push(c);
        }
        const idx = list.indexOf(root);
        if (idx < 0 || list.length === 0)
            return;
        const next = list[(idx + delta + list.length) % list.length];
        if (next && next.forceActiveFocus)
            next.forceActiveFocus(Qt.TabFocusReason);
    }

    Keys.onPressed: function (event) {
        if (event.key === Qt.Key_Up) {
            focusSibling(-1); event.accepted = true;
        } else if (event.key === Qt.Key_Down) {
            focusSibling(1); event.accepted = true;
        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter
                || event.key === Qt.Key_Space) {
            SoundFX.tab();
            root.clicked(); event.accepted = true;
        }
    }

    scale: hover.containsPress
        ? Theme.m3ePressScale
        : (hover.containsMouse && Theme.m3Expressive ? Theme.m3eHoverScale : 1)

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
        radius: Theme.m3Expressive ? (root.active ? height / 2 : 14) : Theme.controlRadius
        color: root.active
            ? (Theme.m3Expressive ? Theme.secondaryContainer
                : Theme.withAlpha(Theme.accent, 0.12))
            : (hover.containsMouse && Theme.m3Expressive
                ? Theme.surfaceContainerHigh
                : (hover.containsMouse ? Theme.hover : "transparent"))
        border.width: Theme.m3Expressive && root.active ? 0 : (root.active ? 1 : 0)
        border.color: Theme.withAlpha(Theme.accent, 0.35)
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

        M3StateLayer {
            active: Theme.m3Expressive
            area: hover
            ink: root.active ? Theme.onSecondaryContainer : Theme.text
        }
    }

    Row {
        anchors.left: parent.left
        anchors.leftMargin: Theme.m3Expressive ? 9 : 12
        anchors.right: parent.right
        anchors.rightMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        spacing: Theme.m3Expressive ? 8 : 11

        M3IconBadge {
            visible: Theme.m3Expressive
            width: 28
            height: 28
            anchors.verticalCenter: parent.verticalCenter
            glyph: root.icon
            shapeOffset: root.shapeOffset
            kinds: root.active
                ? ["cookie", "flower", "clover", "daisy", "blob"]
                : ["cookie", "clover", "scallop", "blob"]
            cycleInterval: root.active ? 3600 : 6400
            animate: root.active && !Theme.motionOff
            spinDuration: root.active ? 24000 : 72000
            color: root.active
                ? Theme.primaryContainer : Theme.surfaceContainerHigh
            line: root.active
                ? Theme.withAlpha(Theme.primary, 0.35) : Theme.outlineVariant
            lineWidth: 1
            iconColor: root.active
                ? Theme.onPrimaryContainer : Theme.subtext
            iconSize: 14
            fontFamily: Theme.font
            iconFont: Theme.iconFont
            pixelArt: Theme.pixelIcons
        }

        PixelGlyph {
            visible: !Theme.m3Expressive
            glyph: root.icon
            width: 20
            fontFamily: Theme.iconFont
            pixelSize: 16
            pixelIconSize: 22
            pixelArt: Theme.pixelIcons
            color: root.active ? Theme.accent : Theme.dim
            Behavior on color { ColorAnimation { duration: Theme.motionFast } }
        }

        M3AnimatedText {
            text: root.label
            font.family: Theme.font
            font.pixelSize: 12
            font.weight: root.active ? Font.DemiBold : Font.Normal
            color: root.active
                ? (Theme.m3Expressive ? Theme.onSecondaryContainer : Theme.text)
                : Theme.subtext
            m3Expressive: Theme.m3Expressive
            reducedMotion: Theme.reducedMotion
            performanceMode: Theme.performanceMode
        }

        Item { width: 1; height: 1 }

        Rectangle {
            visible: root.badge > 0
            width: Math.max(18, badgeText.implicitWidth + 8)
            height: 18
            radius: 9
            color: root.active
                ? (Theme.m3Expressive ? Theme.primaryContainer
                    : Theme.withAlpha(Theme.accent, 0.18))
                : Theme.withAlpha(Theme.yellow, 0.11)
            anchors.verticalCenter: parent.verticalCenter

            Text {
                id: badgeText
                anchors.centerIn: parent
                text: root.badge > 99 ? "99+" : String(root.badge)
                font.family: Theme.mono
                font.pixelSize: 8
                color: root.active
                    ? (Theme.m3Expressive ? Theme.onPrimaryContainer : Theme.accent)
                    : Theme.yellow
            }
        }
    }

    FocusRing {
        focused: root.activeFocus
        baseRadius: Theme.m3Expressive ? height / 2 : Theme.controlRadius
        ringColor: Theme.accent
        m3Expressive: Theme.m3Expressive
        ringInset: -2
    }

    MouseArea {
        id: hover
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            SoundFX.tab();
            root.clicked();
        }
    }
}
