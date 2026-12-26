import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import "shared"

// QML-drawn SNI menu. The native QtWidgets QMenu used by item.display() cannot
// create a grabbing xdg_popup from a Wayland layer shell, so we render the
// DBusMenu contents ourselves instead.
PopupWindow {
    id: root


    property var handle: null
    property var anchorItem: null
    property var ownerWindow: null
    property var parentMenu: null
    property int edge: Edges.Bottom
    property var childMenu: null
    property real reveal: 0
    property bool closing: false

    // Snapshot of the screen behind the menu for the liquid-glass surface.
    readonly property var popupScreen: root.screen
    readonly property real popupScreenX: {
        const bar = root.ownerWindow;
        const origin = bar && bar.screenOriginX !== undefined
            ? bar.screenOriginX : 0;
        return origin + (root.relativeX !== undefined ? root.relativeX : 0);
    }
    readonly property real popupScreenY: {
        const bar = root.ownerWindow;
        const origin = bar && bar.screenOriginY !== undefined
            ? bar.screenOriginY : 0;
        return origin + (root.relativeY !== undefined ? root.relativeY : 0);
    }

    signal dismissed()

    Behavior on reveal {
        NumberAnimation {
            duration: root.closing ? Theme.motionFast : Theme.motionBase
            easing.type: Easing.OutCubic
        }
    }

    Timer {
        id: hideTimer
        interval: Theme.motionFast + 20
        onTriggered: {
            root.visible = false;
            root.closing = false;
            glassCapture.release();
        }
    }

    function open() {
        hideTimer.stop();
        root.closing = false;
        root.visible = true;
        SoundFX.topbarPopupOpen();
        if (Theme.glassEnabled && !root.glassCaptured)
            root.beginGlass();
        else
            root.reveal = 1;
        Qt.callLater(root.focusFirstRow);
    }

    function focusFirstRow() {
        const items = [];
        for (let i = 0; i < menuRepeater.count; i++) {
            const item = menuRepeater.itemAt(i);
            if (item && item.entry && !item.entry.isSeparator
                    && item.entry.enabled !== false
                    && item.forceActiveFocus)
                items.push(item);
        }
        if (items.length > 0)
            items[0].forceActiveFocus(Qt.PopupFocusReason);
    }

    function moveRow(from, delta) {
        const count = menuRepeater.count;
        if (count === 0)
            return;
        let index = from;
        for (let step = 0; step < count; step++) {
            index = (index + delta + count) % count;
            const item = menuRepeater.itemAt(index);
            if (item && item.entry && !item.entry.isSeparator
                    && item.entry.enabled !== false && item.forceActiveFocus) {
                item.forceActiveFocus(Qt.TabFocusReason);
                return;
            }
        }
    }

    function focusEdge(last) {
        const count = menuRepeater.count;
        if (count === 0)
            return;
        for (let step = 0; step < count; step++) {
            const index = last ? count - 1 - step : step;
            const item = menuRepeater.itemAt(index);
            if (item && item.entry && !item.entry.isSeparator
                    && item.entry.enabled !== false && item.forceActiveFocus) {
                item.forceActiveFocus(Qt.TabFocusReason);
                return;
            }
        }
    }

    function activateEntry(entry, rowItem) {
        if (!entry || !entry.enabled)
            return;
        SoundFX.button();
        if (entry.hasChildren) {
            if (rowItem)
                root.openSubmenu(rowItem);
        } else {
            entry.triggered();
            root.closeAll();
        }
    }

    function isOpen() {
        return root.visible && !root.closing;
    }

    visible: false
    // Qt's xdg popup grab cannot be created from a layer-shell parent on
    // wlroots. HyprlandFocusGrab handles outside-click dismissal instead.
    grabFocus: false
    color: "transparent"
    implicitWidth: 244
    implicitHeight: menuColumn.implicitHeight + 8

    Behavior on implicitHeight {
        NumberAnimation {
            duration: Theme.motionBase
            easing.type: Easing.OutCubic
        }
    }

    anchor.item: root.anchorItem
    anchor.edges: root.edge

    function hide() {
        if (!root.visible || root.closing)
            return;

        root.closing = true;
        glassSettleTimer.stop();
        glassCapture.end();
        root.glassCaptured = false;
        root.reveal = 0;
        hideTimer.start();
        if (root.childMenu)
            root.childMenu.hide();
        root.dismissed();
    }

    function closeAll() {
        let menu = root;
        while (menu) {
            const parent = menu.parentMenu;
            menu.hide();
            menu = parent;
        }
    }

    function openSubmenu(row) {
        if (!row || !row.entry || !row.entry.hasChildren)
            return;

        if (root.childMenu && root.childMenu.isOpen() && root.childMenu.handle === row.entry)
            return;

        if (root.childMenu)
            root.childMenu.hide();

        const component = Qt.createComponent(Qt.resolvedUrl("TrayMenu.qml"));
        if (component.status !== Component.Ready) {
            console.warn("TrayMenu: submenu component not ready", component.errorString());
            return;
        }

        const menu = component.createObject(null, {
            handle: row.entry,
            anchorItem: row,
            ownerWindow: root.ownerWindow,
            parentMenu: root,
            edge: Edges.Right
        });
        if (!menu) {
            console.warn("TrayMenu: could not create submenu");
            return;
        }

        root.childMenu = menu;
        menu.dismissed.connect(function () {
            if (root.childMenu === menu)
                root.childMenu = null;
        });
        menu.open();
    }

    onVisibleChanged: {
        if (visible) {
            // Submenus must not replace the top-level menu as the active one.
            if (root.parentMenu === null)
                TrayMenuState.show(root);
        } else {
            hideTimer.stop();
            root.closing = false;
            root.reveal = 0;
            TrayMenuState.clear(root);
        }
    }

    onClosed: {
        if (root.childMenu)
            root.childMenu.hide();
        root.dismissed();
    }

    HyprlandFocusGrab {
        id: focusGrab

        // Only the top-level menu grabs focus; its open submenus are included
        // in the window list so hovering into them does not dismiss the menu.
        active: root.visible && root.parentMenu === null
        windows: {
            const list = [];
            // The bar is intentionally excluded: including a layer-shell
            // window clears the grab almost immediately and breaks clicks.
            let menu = root;
            while (menu) {
                list.push(menu);
                menu = menu.childMenu;
            }
            return list;
        }
        onCleared: root.closeAll()
    }

    Item {
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: {
            SoundFX.button();
            root.hide();
        }
    }

    ScreenCapture {
        id: glassCapture
        screen: root.popupScreen
        originX: root.popupScreenX
        originY: root.popupScreenY
        onCaptured: root.primeGlass()
    }

    property bool glassCaptured: false

    // See PopupSurface: the menu stays transparent until the first capture
    // frame arrives, so its own pixels never end up inside the glass. The
    // capture itself is recreated for every open.
    Timer {
        id: glassSettleTimer
        interval: 100
        onTriggered: root.startGlassCapture()
    }

    // If liquid glass is enabled from Settings while this surface is already
    // open, recapture before showing the shader so it cannot contain itself.
    Connections {
        target: Theme
        function onGlassEnabledChanged() {
            if (Theme.glassEnabled && root.visible && !root.closing)
                root.beginGlass();
            else if (!Theme.glassEnabled) {
                glassSettleTimer.stop();
                glassCapture.release();
                root.glassCaptured = false;
                if (!root.closing)
                    root.reveal = 1;
            }
        }
    }

    function beginGlass() {
        if (!Theme.glassEnabled) {
            root.reveal = 1;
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
        glassSettleTimer.interval = wasVisible ? 100 : 50;
        glassSettleTimer.restart();
    }

    function startGlassCapture() {
        glassSettleTimer.stop();
        glassCapture.begin();
    }

    function primeGlass() {
        glassSettleTimer.stop();
        if (root.closing)
            return;
        root.glassCaptured = true;
        root.reveal = 1;
    }

    Rectangle {
        id: surface
        anchors.fill: parent
        radius: Theme.panelRadius
        color: Theme.popupFill(Theme.surface)
        border.width: Theme.glassEnabled || Theme.m3Expressive ? 0 : 1
        border.color: Theme.border

        opacity: root.reveal
        scale: Theme.motionEnterScale + (1 - Theme.motionEnterScale) * root.reveal
        transform: Translate {
            y: -(1 - root.reveal) * 6
        }

        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            visible: Theme.glassEnabled && !glassCapture.hasContent
            color: Qt.rgba(Theme.surface.r, Theme.surface.g, Theme.surface.b, 0.9)
        }

        GlassSurface {
            anchors.fill: parent
            radius: surface.radius
            active: Theme.glassEnabled && glassCapture.hasContent
            backdrop: glassCapture.view
            sourceRect: Qt.rect(root.popupScreenX, root.popupScreenY,
                width, height)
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
        }

        Behavior on color { ColorAnimation { duration: Theme.motionFast } }
        Behavior on border.color { ColorAnimation { duration: Theme.motionFast } }
    }

    Column {
        id: menuColumn

        x: 4
        y: 4
        opacity: root.reveal
        transform: Translate {
            y: -(1 - root.reveal) * 6
        }
        width: root.implicitWidth - 8
        spacing: 0

        QsMenuOpener {
            id: opener
            menu: root.handle
        }

        Repeater {
            id: menuRepeater
            model: opener.children

            delegate: Item {
                id: row

                property var entry: modelData
                property bool isSeparator: row.entry && row.entry.isSeparator
                activeFocusOnTab: !row.isSeparator && row.entry
                    && row.entry.enabled !== false
                property int visualIndex: index

                width: menuColumn.width
                implicitHeight: row.isSeparator ? 1 : 30

                Keys.onPressed: function (event) {
                    if (event.key === Qt.Key_Up) {
                        root.moveRow(row.visualIndex, -1);
                        event.accepted = true;
                    } else if (event.key === Qt.Key_Down) {
                        root.moveRow(row.visualIndex, 1);
                        event.accepted = true;
                    } else if (event.key === Qt.Key_Home) {
                        root.focusEdge(false);
                        event.accepted = true;
                    } else if (event.key === Qt.Key_End) {
                        root.focusEdge(true);
                        event.accepted = true;
                    } else if (event.key === Qt.Key_Right) {
                        if (row.entry && row.entry.hasChildren) {
                            SoundFX.button();
                            root.openSubmenu(row);
                        }
                        event.accepted = true;
                    } else if (event.key === Qt.Key_Left) {
                        SoundFX.button();
                        if (root.parentMenu)
                            root.closeAll();
                        else
                            root.hide();
                        event.accepted = true;
                    } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter
                            || event.key === Qt.Key_Space) {
                        root.activateEntry(row.entry, row);
                        event.accepted = true;
                    } else if (event.key === Qt.Key_Escape) {
                        SoundFX.button();
                        root.closeAll();
                        event.accepted = true;
                    }
                }

                Rectangle {
                    anchors {
                        left: parent.left
                        right: parent.right
                        verticalCenter: parent.verticalCenter
                    }
                    height: 1
                    color: Theme.border
                    visible: row.isSeparator
                }

                Rectangle {
                    anchors.fill: parent
                    radius: Theme.controlRadius
                    color: mouse.containsMouse || row.activeFocus
                        ? Theme.hover : "transparent"
                    border.width: row.activeFocus ? 1.5 : 0
                    border.color: Theme.accent
                    visible: !row.isSeparator

                    Behavior on color { ColorAnimation { duration: Theme.motionFast } }
                }

                PixelGlyph {
                    id: checkMark

                    anchors.left: parent.left
                    anchors.leftMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    width: 14
                    color: Theme.accent
                    fontFamily: Theme.iconFont
                    pixelSize: Theme.barFontSize
                    pixelIconSize: 16
                    pixelArt: Theme.pixelIcons
                    visible: !row.isSeparator && row.entry && row.entry.buttonType !== 0

                    glyph: row.entry && row.entry.checkState === Qt.Checked
                        ? "✓"
                        : (row.entry && row.entry.buttonType === 2 ? "○" : "")
                }

                Image {
                    id: itemIcon

                    anchors.left: parent.left
                    anchors.leftMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    width: 16
                    height: 16
                    sourceSize.width: 16
                    sourceSize.height: 16
                    cache: false
                    smooth: true
                    asynchronous: true
                    source: row.entry ? row.entry.icon : ""
                    visible: !row.isSeparator && source !== "" && row.entry.buttonType === 0
                }

                Text {
                    id: label

                    anchors {
                        left: itemIcon.visible ? itemIcon.right : parent.left
                        right: chevron.left
                        verticalCenter: parent.verticalCenter
                    }
                    anchors.leftMargin: itemIcon.visible ? 8 : (checkMark.visible ? 30 : 10)
                    anchors.rightMargin: 6
                    text: row.entry ? row.entry.text : ""
                    color: row.entry && !row.entry.enabled ? Theme.dim : Theme.text
                    font.family: Theme.font
                    font.pixelSize: Theme.barFontSize
                    elide: Text.ElideRight
                    verticalAlignment: Text.AlignVCenter
                    visible: !row.isSeparator

                    Behavior on color { ColorAnimation { duration: Theme.motionFast } }
                }

                Text {
                    id: chevron

                    anchors.right: parent.right
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    text: "›"
                    color: Theme.subtext
                    font.family: Theme.font
                    font.pixelSize: Theme.barFontSize + 2
                    visible: !row.isSeparator && row.entry && row.entry.hasChildren

                    Behavior on color { ColorAnimation { duration: Theme.motionFast } }
                }

                Timer {
                    id: hoverTimer
                    interval: 180
                    onTriggered: root.openSubmenu(row)
                }

                MouseArea {
                    id: mouse

                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton
                    visible: !row.isSeparator

                    onEntered: {
                        if (row.entry && row.entry.hasChildren)
                            hoverTimer.start();
                    }

                    onExited: hoverTimer.stop()

                    onClicked: root.activateEntry(row.entry, row)
                }
            }
        }
    }

    PopupDimOverlay {
        anchors.fill: surface
        radius: surface.radius
        reveal: root.reveal
    }
}
