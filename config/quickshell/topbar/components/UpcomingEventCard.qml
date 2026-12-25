import QtQuick
import QtQuick.Layouts
import "shared"

// Compact next-upcoming-event card in the calendar popup header. Clicking it
// jumps the grid to that event's month and opens its edit menu; the chevron
// toggles a scrollable upcoming-events dropdown owned by CalendarPopup.
Rectangle {
    id: root

    property var store: null
    property var now: new Date()
    property bool active: true
    property bool dropdownOpen: false

    signal activated(string dateKey, string eventId)
    signal dropdownToggleRequested()

    readonly property int storeRevision: root.store ? root.store.revision : 0
    readonly property int themeRevision: (Theme.m3Expressive ? 1 : 0)
        + (Theme.lightMode ? 2 : 0)
    readonly property var upcomingEvents: {
        const revision = root.storeRevision;
        const themeTick = root.themeRevision;
        if (!root.store || !root.store.ready)
            return [];
        return root.store.upcomingEvents(root.now);
    }
    readonly property int upcomingCount: root.upcomingEvents.length
    readonly property bool multiple: root.upcomingCount > 1
    readonly property var nextEvent: root.upcomingCount > 0
        ? root.upcomingEvents[0] : null
    readonly property bool hasEvent: root.nextEvent !== null
    readonly property string titleText: root.hasEvent
        ? root.nextEvent.title : "No upcoming events"
    readonly property string whenText: {
        const revision = root.storeRevision;
        if (!root.hasEvent || !root.store)
            return "Click to add an event";
        return root.store.formatEventWhen(root.nextEvent, root.now);
    }
    readonly property color markerColor: {
        const revision = root.storeRevision;
        const themeTick = root.themeRevision;
        if (!root.hasEvent || !root.store)
            return Theme.dim;
        return root.store.resolveColor(root.nextEvent.color);
    }
    readonly property bool notifyOn: root.hasEvent && root.nextEvent.notify === true

    implicitWidth: !root.hasEvent ? 216 : (root.multiple ? 306 : 266)
    implicitHeight: 46
    radius: Theme.m3Expressive
        ? (pillMouse.containsPress ? 16 : height / 2) : Theme.controlRadius
    color: pillMouse.containsMouse
        ? (Theme.m3Expressive ? Theme.surfaceContainerHighest : Theme.hover)
        : (root.hasEvent
            ? (Theme.m3Expressive ? Theme.surfaceContainerHigh : Theme.surfaceAlt)
            : Theme.withAlpha(Theme.surfaceAlt, Theme.m3Expressive ? 0.55 : 0.42))
    border.width: root.activeFocus || root.keyboardFocused ? 2 : 1
    border.color: pillMouse.containsMouse || root.activeFocus
        || root.keyboardFocused || root.dropdownOpen
        ? Theme.outline
        : Theme.withAlpha(root.hasEvent ? Theme.outlineVariant : Theme.border,
            root.hasEvent ? 1.0 : 0.72)
    opacity: root.hasEvent ? 1.0 : (pillMouse.containsMouse ? 0.96 : 0.78)
    scale: pillMouse.containsPress
        ? Theme.m3ePressScale
        : (pillMouse.containsMouse
            ? (Theme.m3Expressive ? Theme.m3eHoverScale : 1.008) : 1)

    activeFocusOnTab: true
    property bool keyboardFocused: false

    Behavior on implicitWidth {
        NumberAnimation {
            duration: Theme.motionBase
            easing.type: Easing.OutCubic
        }
    }
    Behavior on color { ColorAnimation { duration: Theme.motionFast } }
    Behavior on border.color { ColorAnimation { duration: Theme.motionFast } }
    Behavior on opacity { NumberAnimation { duration: Theme.motionFast } }
    Behavior on radius {
        enabled: Theme.m3Expressive && !Theme.motionOff
        NumberAnimation {
            duration: Theme.m3eMorphDuration
            easing.type: Theme.springEasing
            easing.overshoot: Theme.m3eMorphOvershoot
        }
    }
    Behavior on scale {
        enabled: !Theme.motionOff
        NumberAnimation {
            duration: Theme.m3Expressive
                ? Theme.m3eSpringFast : Theme.motionFast
            easing.type: Theme.m3Expressive ? Theme.springEasing : Easing.OutCubic
            easing.overshoot: Theme.m3eOvershootBounce
        }
    }

    function trigger() {
        if (!root.store)
            return;
        SoundFX.button();
        if (root.hasEvent) {
            root.activated(root.nextEvent.date, root.nextEvent.id);
            return;
        }
        root.activated(root.store.dateKeyFromDate(root.now), "");
    }

    MouseArea {
        id: pillMouse

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.trigger()
    }

    RowLayout {
        id: content

        anchors.fill: parent
        anchors.leftMargin: 10
        anchors.rightMargin: 9
        spacing: 8

        Rectangle {
            visible: root.multiple
            Layout.preferredWidth: 20
            Layout.preferredHeight: 20
            radius: 10
            color: Theme.m3Expressive
                ? Theme.primaryContainer : Theme.active
            border.width: 1
            border.color: Theme.m3Expressive
                ? Theme.outlineVariant : Theme.accent

            Text {
                anchors.centerIn: parent
                text: root.upcomingCount > 99
                    ? "99+" : String(root.upcomingCount)
                font.family: Theme.mono
                font.pixelSize: root.upcomingCount > 9 ? 7 : 9
                font.weight: Font.DemiBold
                color: Theme.m3Expressive
                    ? Theme.onPrimaryContainer : Theme.accent
            }
        }

        Rectangle {
            visible: root.hasEvent
            Layout.preferredWidth: 8
            Layout.preferredHeight: 8
            radius: 4
            color: root.markerColor

            Behavior on color { ColorAnimation { duration: Theme.motionFast } }
        }

        PixelGlyph {
            visible: !root.hasEvent
            glyph: "󰐕"
            fontFamily: Theme.iconFont
            pixelSize: 12
            pixelIconSize: 18
            pixelArt: !Theme.m3Expressive
            color: pillMouse.containsMouse ? Theme.accent : Theme.dim
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            spacing: 1

            M3AnimatedText {
                Layout.fillWidth: true
                text: root.titleText
                font.family: Theme.mono
                font.pixelSize: 11
                font.weight: root.hasEvent ? Font.DemiBold : Font.Normal
                color: root.hasEvent ? Theme.text : Theme.subtext
                elide: Text.ElideRight
                maximumLineCount: 1
                m3Expressive: Theme.m3Expressive
                reducedMotion: Theme.reducedMotion
                performanceMode: Theme.performanceMode
            }

            M3AnimatedText {
                Layout.fillWidth: true
                text: root.whenText
                font.family: Theme.mono
                font.pixelSize: 9
                color: root.hasEvent ? Theme.subtext : Theme.dim
                elide: Text.ElideRight
                maximumLineCount: 1
                m3Expressive: Theme.m3Expressive
                reducedMotion: Theme.reducedMotion
                performanceMode: Theme.performanceMode
            }
        }

        PixelGlyph {
            visible: root.notifyOn
            glyph: "󰂚"
            fontFamily: Theme.iconFont
            pixelSize: 12
            pixelIconSize: 18
            pixelArt: !Theme.m3Expressive
            color: Theme.accent
        }

        Item {
            id: dropdownToggle

            visible: root.hasEvent
            Layout.preferredWidth: 22
            Layout.preferredHeight: 22

            Rectangle {
                anchors.fill: parent
                radius: width / 2
                color: toggleMouse.containsMouse || root.dropdownOpen
                    ? Theme.hover : "transparent"
                border.width: root.dropdownOpen ? 1 : 0
                border.color: Theme.outlineVariant

                Behavior on color { ColorAnimation { duration: Theme.motionFast } }
            }

            Item {
                anchors.fill: parent
                rotation: root.dropdownOpen ? 180 : 0
                transformOrigin: Item.Center

                Behavior on rotation {
                    enabled: !Theme.motionOff
                    NumberAnimation {
                        duration: Theme.m3Expressive
                            ? Theme.motionSpringFast : Theme.motionFast
                        easing.type: Theme.m3Expressive
                            ? Theme.springEasing : Easing.OutCubic
                        easing.overshoot: Theme.m3Expressive ? 1.12 : 1.0
                    }
                }

                PixelGlyph {
                    anchors.centerIn: parent
                    glyph: "󰅃"
                    fontFamily: Theme.iconFont
                    pixelSize: 12
                    pixelIconSize: 18
                    pixelArt: !Theme.m3Expressive
                    color: toggleMouse.containsMouse || root.dropdownOpen
                        ? Theme.accent : Theme.subtext
                }
            }

            MouseArea {
                id: toggleMouse

                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    SoundFX.button();
                    root.dropdownToggleRequested();
                }
            }
        }
    }

    function keyboardActivate() { root.trigger(); }

    Keys.onReturnPressed: {
        event.accepted = true;
        root.trigger();
    }

    Keys.onSpacePressed: {
        event.accepted = true;
        root.trigger();
    }
}
