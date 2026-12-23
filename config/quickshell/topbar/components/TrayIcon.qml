import QtQuick
import "."
import "shared"

Item {
    id: root

    property var item: null
    property var ownerBar: null
    property bool menuWasOpen: false
    property alias menuOpen: menu.visible

    implicitWidth: 24
    implicitHeight: 24
    activeFocusOnTab: true
    property bool keyboardFocused: false
    scale: mouse.containsPress
        ? Theme.m3ePressScale
        : (mouse.containsMouse ? (Theme.m3Expressive ? 1.08 : 1.04) : 1)

    Behavior on scale {
        enabled: !Theme.motionOff
        SpringAnimation {
            spring: Theme.m3eSpring
            damping: Theme.m3eDamping
            mass: Theme.m3eMass
            epsilon: Theme.m3eEpsilon
        }
    }

    TrayMenu {
        id: menu
        anchorItem: root
        ownerWindow: root.ownerBar
        handle: root.item ? root.item.menu : null
    }

    Rectangle {
        anchors.fill: parent
        radius: Theme.m3Expressive && mouse.containsPress
            ? 9 : Theme.controlRadiusFor(width, height)
        color: mouse.containsMouse || root.activeFocus || root.keyboardFocused
            ? Theme.barHover : "transparent"

        Behavior on radius {
            enabled: Theme.m3Expressive && !Theme.motionOff
            NumberAnimation {
                duration: Theme.m3eMorphDuration
                easing.type: Theme.springEasing
                easing.overshoot: Theme.m3eMorphOvershoot
            }
        }
        Behavior on color { ColorAnimation { duration: Theme.motionFast } }
    }

    Image {
        anchors.centerIn: parent
        source: root.item ? root.item.icon : ""
        sourceSize.width: 16
        sourceSize.height: 16
        cache: false
        smooth: true
        asynchronous: true
    }

    FocusRing {
        focused: root.activeFocus || root.keyboardFocused
        baseRadius: Theme.controlRadiusFor(root.width, root.height)
        ringColor: Theme.accent
        m3Expressive: Theme.m3Expressive
        ringInset: 0
    }

    Keys.onPressed: function (event) {
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter
                || event.key === Qt.Key_Space) {
            event.accepted = true;
            if (!root.item)
                return;
            SoundFX.button();
            if (root.item.onlyMenu && root.item.hasMenu)
                root.showMenu();
            else
                root.item.activate();
        } else if (event.key === Qt.Key_Menu
                || (event.key === Qt.Key_F10 && (event.modifiers & Qt.ShiftModifier))) {
            event.accepted = true;
            SoundFX.button();
            root.showMenu();
        } else if (event.key === Qt.Key_Left || event.key === Qt.Key_Right) {
            const p = root.parent;
            if (!p)
                return;
            const items = [];
            for (let i = 0; i < p.children.length; i++) {
                const c = p.children[i];
                if (c && c.activeFocusOnTab && c.visible !== false)
                    items.push(c);
            }
            const idx = items.indexOf(root);
            if (idx >= 0 && items.length > 0) {
                const next = items[(idx + (event.key === Qt.Key_Left ? -1 : 1)
                    + items.length) % items.length];
                if (next && next.forceActiveFocus)
                    next.forceActiveFocus(Qt.TabFocusReason);
            }
            event.accepted = true;
        }
    }

    function keyboardActivate() {
        if (root.item) {
            SoundFX.button();
            root.item.activate();
        }
    }

    MouseArea {
        id: mouse

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton

        onPressed: function (event) {
            if (event.button === Qt.RightButton ||
                (event.button === Qt.LeftButton && root.item && root.item.onlyMenu && root.item.hasMenu)) {
                // Capture this before any focus-grab side effects can close it.
                root.menuWasOpen = TrayMenuState.current === menu && menu.isOpen();
            }
        }

        onClicked: function (event) {
            if (!root.item)
                return;

            SoundFX.button();
            if (event.button === Qt.LeftButton && root.item.onlyMenu && root.item.hasMenu) {
                root.showMenu();
            } else if (event.button === Qt.LeftButton) {
                root.item.activate();
            } else if (event.button === Qt.MiddleButton) {
                root.item.secondaryActivate();
            } else if (event.button === Qt.RightButton && root.item.hasMenu) {
                root.showMenu();
            }
        }

        onWheel: function (event) {
            if (root.item)
                root.item.scroll(event.angleDelta.y > 0 ? 1 : -1, false);
        }
    }

    function showMenu() {
        if (!root.item || !root.item.hasMenu || !root.item.menu)
            return;

        if (root.menuWasOpen || (TrayMenuState.current === menu && menu.isOpen())) {
            menu.hide();
            root.menuWasOpen = false;
            return;
        }

        root.menuWasOpen = false;
        menu.handle = root.item.menu;
        menu.open();
    }
}
