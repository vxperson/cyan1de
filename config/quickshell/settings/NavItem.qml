import QtQuick
import "shared"

// Navigation entry in the settings sidebar.
Rectangle {
    id: root

    property string icon: ""
    property string label: ""
    property bool active: false
    property bool hovered: false
    property real press: 0
    property int shapeOffset: 0

    signal clicked()

    activeFocusOnTab: true

    implicitHeight: 36
    radius: Theme.m3Expressive ? (active ? height / 2 : 14) : Theme.controlRadius
    // The sliding highlight is the only fill while active. Hover must not
    // cover it on the active row.
    //
    // A transparent Rectangle with border properties hits QTBUG-137166 and
    // punches a hole through the window. When the focus ring is on, use the
    // opaque surface that is already behind the row so the fill stays solid.
    color: root.activeFocus
        ? (active ? Theme.active : (hovered ? Theme.hover : Theme.surface))
        : (active || !hovered ? "transparent" : Theme.hover)
    // M3 Expressive uses a clean tonal active indicator without an outline;
    // Default keeps its focus border and inactive rows keep keyboard focus.
    border.width: root.activeFocus
        && !(Theme.m3Expressive && root.active) ? 1 : 0
    border.color: Theme.accent
    scale: root.press > 0.5
        ? Theme.m3ePressScale
        : (root.hovered && Theme.m3Expressive ? Theme.m3eHoverScale : 1)

    // Keep hover feedback light. Tab switching must not start long spring
    // chains on all nav rows, so active-state changes snap instantly.
    Behavior on scale {
        enabled: !Theme.motionOff
        NumberAnimation {
            duration: Theme.motionFast
            easing.type: Easing.OutCubic
        }
    }

    M3StateLayer {
        active: Theme.m3Expressive
        area: navMouse
        ink: root.active ? Theme.onSecondaryContainer : Theme.text
    }

    Row {
        anchors.verticalCenter: parent.verticalCenter
        anchors.left: parent.left
        anchors.leftMargin: Theme.m3Expressive ? 9 : 12
        spacing: Theme.m3Expressive ? 8 : 10

        M3IconBadge {
            visible: Theme.m3Expressive
            width: 24
            height: 24
            anchors.verticalCenter: parent.verticalCenter
            glyph: root.icon
            shapeOffset: root.shapeOffset
            kinds: root.active
                ? ["cookie", "flower", "clover", "daisy", "blob"]
                : ["cookie", "clover", "scallop", "blob"]
            cycleInterval: root.active ? 3600 : 6400
            animate: root.active && !Theme.motionOff
            spin: true
            spinDuration: root.active ? 24000 : 72000
            color: root.active
                ? Theme.primaryContainer : Theme.surfaceContainerHigh
            line: root.active
                ? Theme.withAlpha(Theme.primary, 0.35) : Theme.outlineVariant
            lineWidth: 1
            iconColor: root.active
                ? Theme.onPrimaryContainer : Theme.subtext
            iconSize: 13
            fontFamily: Theme.font
            iconFont: Theme.iconFont
            pixelArt: Theme.pixelIcons
        }

        PixelGlyph {
            id: iconText
            visible: !Theme.m3Expressive
            glyph: root.icon
            fontFamily: Theme.iconFont
            pixelSize: 16
            pixelIconSize: 22
            pixelArt: Theme.pixelIcons
            color: root.active ? Theme.accent : Theme.subtext
            anchors.verticalCenter: parent.verticalCenter
        }

        Text {
            id: labelText
            text: root.label
            font.family: Theme.mono
            font.pixelSize: Theme.m3Expressive ? 12 : 11
            font.weight: root.active ? (Theme.m3Expressive ? Font.Bold : Font.DemiBold)
                : Font.Normal
            font.letterSpacing: Theme.m3Expressive ? 0.18 : 0.0
            color: root.active
                ? (Theme.m3Expressive ? Theme.onSecondaryContainer : Theme.accentSoft)
                : Theme.text
            anchors.verticalCenter: parent.verticalCenter
        }
    }

    MouseArea {
        id: navMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onContainsMouseChanged: root.hovered = containsMouse
        onPressedChanged: root.press = containsPress ? 1 : 0
        onClicked: {
            root.forceActiveFocus();
            SoundFX.tab();
            root.clicked();
        }
    }

    function focusSibling(delta) {
        const p = root.parent;
        if (!p)
            return;
        const items = [];
        for (let i = 0; i < p.children.length; i++) {
            const c = p.children[i];
            if (c && c.activeFocusOnTab && c.visible !== false
                    && c.enabled !== false)
                items.push(c);
        }
        const idx = items.indexOf(root);
        if (idx < 0 || items.length === 0)
            return;
        const next = items[(idx + delta + items.length) % items.length];
        if (next && next.forceActiveFocus)
            next.forceActiveFocus(Qt.TabFocusReason);
    }

    Keys.onPressed: function (event) {
        if (event.key === Qt.Key_Up) {
            focusSibling(-1);
            event.accepted = true;
        } else if (event.key === Qt.Key_Down) {
            focusSibling(1);
            event.accepted = true;
        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter
                || event.key === Qt.Key_Space) {
            SoundFX.tab();
            root.clicked();
            event.accepted = true;
        }
    }

    FocusRing {
        focused: root.activeFocus
        baseRadius: root.radius
        ringColor: Theme.accent
        m3Expressive: Theme.m3Expressive
        ringInset: 0
    }
}
