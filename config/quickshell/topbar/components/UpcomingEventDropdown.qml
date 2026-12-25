import QtQuick
import QtQuick.Layouts
import "shared"

// Scrollable upcoming-events dropdown anchored below the header pill. The
// viewport shows at most four rows and scrolls smoothly for longer lists.
Rectangle {
    id: root

    property var store: null
    property var now: new Date()
    property real anchorX: 0
    property real anchorY: 0
    property real anchorWidth: 0
    property real anchorHeight: 0
    property real boundsWidth: 0
    property real boundsHeight: 0
    property bool opened: false

    readonly property int menuWidth: 304
    readonly property int margin: 12
    readonly property int rowHeight: 44
    readonly property int rowSpacing: 4
    readonly property int pad: 8
    readonly property int maxRows: 4
    readonly property int storeRevision: root.store ? root.store.revision : 0
    readonly property int themeRevision: (Theme.m3Expressive ? 1 : 0)
        + (Theme.lightMode ? 2 : 0)
    readonly property var events: {
        const revision = root.storeRevision;
        const themeTick = root.themeRevision;
        if (!root.store || !root.store.ready)
            return [];
        return root.store.upcomingEvents(root.now);
    }
    readonly property real fullListHeight: root.events.length > 0
        ? root.events.length * root.rowHeight
            + Math.max(0, root.events.length - 1) * root.rowSpacing
        : root.rowHeight
    readonly property real visibleListHeight: Math.min(
        root.maxRows * root.rowHeight + (root.maxRows - 1) * root.rowSpacing,
        root.fullListHeight)
    readonly property real menuHeight: root.visibleListHeight + root.pad * 2
    readonly property real maxX: Math.max(root.margin,
        root.boundsWidth - root.menuWidth - root.margin)
    readonly property real maxY: Math.max(root.margin,
        root.boundsHeight - root.menuHeight - root.margin)
    readonly property real menuX: {
        const desired = root.anchorX + root.anchorWidth - root.menuWidth;
        return Math.max(root.margin, Math.min(root.maxX, desired));
    }
    readonly property real menuY: {
        const below = root.anchorY + root.anchorHeight + 6;
        const above = root.anchorY - root.menuHeight - 6;
        let y = below;
        if (y + root.menuHeight > root.boundsHeight - root.margin)
            y = above;
        return Math.max(root.margin, Math.min(root.maxY, y));
    }

    signal activated(string dateKey, string eventId)

    x: root.menuX
    y: root.menuY
    width: root.menuWidth
    height: root.menuHeight
    visible: root.opened || root.opacity > 0.001
    enabled: root.opened
    z: 2
    radius: Theme.m3Expressive ? Theme.rowRadius : Theme.controlRadius
    color: Theme.m3Expressive ? Theme.surfaceContainerHigh : Theme.surfaceAlt
    border.width: 1
    border.color: Theme.m3Expressive ? Theme.outlineVariant : Theme.border
    clip: true
    opacity: root.opened ? 1 : 0
    scale: Theme.motionOff ? 1
        : (Theme.m3Expressive ? 0.94 : 0.97)
            + (1 - (Theme.m3Expressive ? 0.94 : 0.97)) * root.opacity
    transformOrigin: Item.TopRight
    transform: Translate {
        y: (1 - root.opacity) * (Theme.m3Expressive ? -6 : -4)
    }

    Behavior on opacity {
        enabled: !Theme.motionOff
        NumberAnimation {
            duration: Theme.m3Expressive ? Theme.m3eSpringBase : Theme.motionBase
            easing.type: Theme.m3Expressive ? Theme.springEasing : Easing.OutCubic
            easing.overshoot: Theme.m3eOvershootFast
        }
    }

    function openFor(ax, ay, aw, ah, bw, bh) {
        root.anchorX = ax;
        root.anchorY = ay;
        root.anchorWidth = aw;
        root.anchorHeight = ah;
        root.boundsWidth = bw;
        root.boundsHeight = bh;
        root.opened = true;
        list.contentY = 0;
    }

    function closeMenu() {
        root.opened = false;
    }

    function activate(event) {
        if (!event)
            return;
        SoundFX.button();
        root.opened = false;
        root.activated(event.date, event.id);
    }

    // Swallow clicks on dropdown padding/background.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
    }

    ListView {
        id: list

        anchors.fill: parent
        anchors.margins: root.pad
        anchors.rightMargin: root.pad + (list.contentHeight > list.height ? 7 : 0)
        clip: true
        spacing: root.rowSpacing
        model: root.events
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick
        interactive: contentHeight > height
        pressDelay: 0

        delegate: Rectangle {
            id: row

            required property var modelData
            required property int index
            readonly property var ev: modelData
            activeFocusOnTab: true
            property bool keyboardFocused: false

            function keyboardActivate() { root.activate(row.ev); }
            function keyboardEnsureVisible() {
                list.positionViewAtIndex(row.index, ListView.Contain);
            }
            readonly property color eventColor: {
                const revision = root.storeRevision;
                const themeTick = root.themeRevision;
                return root.store
                    ? root.store.resolveColor(row.ev.color) : Theme.accent;
            }

            width: list.width
            height: root.rowHeight
            radius: Theme.controlRadiusFor(width, height)
            color: rowMouse.containsMouse || row.activeFocus || row.keyboardFocused
                ? Theme.hover : "transparent"
            border.width: row.activeFocus || row.keyboardFocused ? 2 : 1
            border.color: row.activeFocus || row.keyboardFocused
                ? Theme.accent
                : (rowMouse.containsMouse ? Theme.outlineVariant : "transparent")

            FocusRing {
                focused: row.activeFocus || row.keyboardFocused
                baseRadius: row.radius
                ringColor: Theme.accent
                m3Expressive: Theme.m3Expressive
                ringInset: 0
                pill: false
            }

            Behavior on color { ColorAnimation { duration: Theme.motionFast } }
            Behavior on border.color { ColorAnimation { duration: Theme.motionFast } }

            MouseArea {
                id: rowMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.activate(row.ev)
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 9
                anchors.rightMargin: 9
                spacing: 8

                Rectangle {
                    Layout.preferredWidth: 8
                    Layout.preferredHeight: 8
                    radius: 4
                    color: row.eventColor
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    spacing: 1

                    Text {
                        Layout.fillWidth: true
                        text: row.ev.title
                        font.family: Theme.mono
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                        color: Theme.text
                        elide: Text.ElideRight
                        maximumLineCount: 1
                    }

                    Text {
                        Layout.fillWidth: true
                        text: root.store
                            ? root.store.formatEventWhen(row.ev, root.now) : ""
                        font.family: Theme.mono
                        font.pixelSize: 8
                        color: Theme.subtext
                        elide: Text.ElideRight
                        maximumLineCount: 1
                    }
                }

                PixelGlyph {
                    visible: row.ev.notify === true
                    glyph: "󰂚"
                    fontFamily: Theme.iconFont
                    pixelSize: 10
                    pixelIconSize: 16
                    pixelArt: !Theme.m3Expressive
                    color: Theme.accent
                }
            }
        }
    }

    // Slim scroll indicator for lists longer than the four-row viewport.
    Rectangle {
        visible: list.contentHeight > list.height + 0.5
        x: root.width - 5
        y: root.pad + (list.contentHeight > list.height
            ? list.contentY / (list.contentHeight - list.height)
                * Math.max(0, list.height - height)
            : 0)
        width: 3
        height: Math.max(18,
            list.height * list.height / Math.max(1, list.contentHeight))
        radius: 1.5
        color: Theme.outline
        opacity: 0.7
    }
}
