import QtQuick
import QtQuick.Layouts
import "shared"

// Header pill between the clock block and the upcoming-events pill. Shows
// strictly today's previous / active / next timetable slots. Only the slot
// whose [start, end) window contains now is color-highlighted; gaps and the
// after-hours state stay neutral/muted and never wrap into tomorrow.
Rectangle {
    id: root

    property var store: null
    property var now: new Date()
    property bool active: true

    readonly property int storeRevision: root.store ? root.store.revision : 0
    readonly property int themeRevision: (Theme.m3Expressive ? 1 : 0)
        + (Theme.lightMode ? 2 : 0)
    readonly property var context: {
        const revision = root.storeRevision;
        if (!root.store || !root.store.ready || !root.store.timetableReady)
            return null;
        return root.store.timetableContext(root.now);
    }
    readonly property var currentEntry: root.context ? root.context.current : null
    readonly property var previousEntry: root.context ? root.context.previous : null
    readonly property var nextEntry: root.context ? root.context.next : null
    readonly property bool hasActive: root.context
        ? root.context.active === true && root.currentEntry !== null : false
    readonly property bool hasTodaySchedule: root.context
        ? (root.context.todayCount || 0) > 0 : false
    readonly property bool hasAnyTimetable: root.store
        ? root.store.timetable.length > 0 : false
    readonly property bool hasAdjacent: root.previousEntry !== null
        || root.nextEntry !== null
    readonly property color currentColor: {
        const revision = root.storeRevision;
        const themeTick = root.themeRevision;
        if (!root.store || !root.currentEntry)
            return Theme.accent;
        return root.store.resolveColor(root.currentEntry.color);
    }
    readonly property string timeText: root.hasActive
        ? (root.currentEntry.time + " – " + root.currentEntry.endTime) : ""
    readonly property string note1Text: root.hasActive
        ? (root.currentEntry.note1 || "") : ""
    readonly property string note2Text: root.hasActive
        ? (root.currentEntry.note2 || "") : ""
    readonly property string note3Text: root.hasActive
        ? (root.currentEntry.note3 || "") : ""
    readonly property bool hasNotes: root.hasActive
        && (root.note1Text.length > 0 || root.note2Text.length > 0
            || root.note3Text.length > 0)
    readonly property string statusTitle: {
        if (root.hasActive)
            return root.currentEntry.title;
        if (root.nextEntry !== null)
            return "Free";
        if (root.previousEntry !== null)
            return "Done for today";
        return "No active slot";
    }
    readonly property string statusHint: {
        if (root.hasActive)
            return "No notes";
        if (root.nextEntry !== null)
            return "Next at " + root.nextEntry.time;
        if (root.previousEntry !== null)
            return "No more slots today";
        return "Nothing scheduled today";
    }

    signal activated(string dateKey, string entryId)
    signal setupRequested()

    implicitWidth: 220
    implicitHeight: 46
    radius: Theme.m3Expressive
        ? (pillMouse.containsPress ? 16 : height / 2) : Theme.controlRadius
    color: {
        const base = Theme.m3Expressive
            ? Theme.surfaceContainerHigh : Theme.surfaceAlt;
        if (!root.hasTodaySchedule) {
            return Theme.m3Expressive
                ? Theme.withAlpha(base, 0.55)
                : Theme.withAlpha(base, 0.42);
        }
        if (!root.hasActive) {
            return Theme.m3Expressive
                ? Theme.withAlpha(base, 0.80)
                : base;
        }
        const amount = pillMouse.containsMouse ? 0.20 : 0.12;
        return Theme.mixColor(base, root.currentColor, amount);
    }
    border.width: root.activeFocus || root.keyboardFocused ? 2 : 1
    border.color: root.activeFocus || root.keyboardFocused
        ? Theme.accent
        : (root.hasActive
            ? Theme.withAlpha(root.currentColor,
                pillMouse.containsMouse ? 0.82 : 0.46)
            : Theme.withAlpha(Theme.border,
                root.hasTodaySchedule ? 0.86 : 0.72))
    opacity: root.hasTodaySchedule
        ? 1 : (pillMouse.containsMouse ? 0.95 : 0.78)
    scale: pillMouse.containsPress
        ? Theme.m3ePressScale
        : (pillMouse.containsMouse
            ? (Theme.m3Expressive ? Theme.m3eHoverScale : 1.012) : 1)

    activeFocusOnTab: true
    property bool keyboardFocused: false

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

    function activate(occurrence) {
        if (!occurrence) {
            root.setupRequested();
            return;
        }
        root.activated(occurrence.date,
            occurrence.entryId || occurrence.id || "");
    }

    function trigger() {
        SoundFX.button();
        const focus = root.currentEntry || root.nextEntry
            || root.previousEntry;
        if (root.hasTodaySchedule && focus)
            root.activate(focus);
        else
            root.setupRequested();
    }

    MouseArea {
        id: pillMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.trigger()
    }

    // Empty state for days without slots or an empty timetable.
    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 10
        anchors.rightMargin: 10
        spacing: 7
        visible: !root.hasTodaySchedule

        Text {
            text: "󰃭"
            font.family: Theme.iconFont
            font.pixelSize: 13
            color: Theme.dim
        }

        M3AnimatedText {
            Layout.fillWidth: true
            text: root.store && root.store.timetableReady
                ? (root.hasAnyTimetable ? "No slots today"
                    : "No timetable entries")
                : "Timetable"
            font.family: Theme.mono
            font.pixelSize: 10
            color: Theme.subtext
            elide: Text.ElideRight
            maximumLineCount: 1
            m3Expressive: Theme.m3Expressive
            reducedMotion: Theme.reducedMotion
            performanceMode: Theme.performanceMode
        }

        M3AnimatedText {
            text: root.hasAnyTimetable ? "Free today" : "Set up"
            font.family: Theme.mono
            font.pixelSize: 9
            color: pillMouse.containsMouse ? Theme.accent : Theme.dim
            m3Expressive: Theme.m3Expressive
            reducedMotion: Theme.reducedMotion
            performanceMode: Theme.performanceMode
        }
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 8
        anchors.rightMargin: 9
        anchors.topMargin: 3
        anchors.bottomMargin: 3
        spacing: 6
        visible: root.hasTodaySchedule

        // Previous (most recently ended today) and next (remaining today)
        // entries: compact, muted, stacked on the left.
        ColumnLayout {
            Layout.preferredWidth: 32
            Layout.maximumWidth: 34
            Layout.fillHeight: true
            spacing: 0
            visible: root.hasAdjacent

            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: 15
                visible: root.previousEntry !== null

                M3AnimatedText {
                    anchors.fill: parent
                    verticalAlignment: Text.AlignVCenter
                    text: root.previousEntry
                        ? "‹" + root.previousEntry.title : ""
                    font.family: Theme.mono
                    font.pixelSize: 7
                    color: Theme.dim
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    m3Expressive: Theme.m3Expressive
                    reducedMotion: Theme.reducedMotion
                    performanceMode: Theme.performanceMode
                }

                MouseArea {
                    anchors.fill: parent
                    enabled: root.previousEntry !== null
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        SoundFX.tab();
                        mouse.accepted = true;
                        root.activate(root.previousEntry);
                    }
                }
            }

            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: 15
                visible: root.nextEntry !== null

                M3AnimatedText {
                    anchors.fill: parent
                    verticalAlignment: Text.AlignVCenter
                    text: root.nextEntry ? "›" + root.nextEntry.title : ""
                    font.family: Theme.mono
                    font.pixelSize: 7
                    color: Theme.dim
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    m3Expressive: Theme.m3Expressive
                    reducedMotion: Theme.reducedMotion
                    performanceMode: Theme.performanceMode
                }

                MouseArea {
                    anchors.fill: parent
                    enabled: root.nextEntry !== null
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        SoundFX.tab();
                        mouse.accepted = true;
                        root.activate(root.nextEntry);
                    }
                }
            }
        }

        // Center: colored only while a slot is actually active; otherwise
        // neutral Free / Done for today status with no tomorrow bleed.
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.alignment: Qt.AlignVCenter
            spacing: 1

            RowLayout {
                Layout.fillWidth: true
                spacing: 4

                Rectangle {
                    Layout.preferredWidth: 7
                    Layout.preferredHeight: 7
                    radius: 3.5
                    color: root.hasActive ? root.currentColor : Theme.dim

                    Behavior on color { ColorAnimation { duration: Theme.motionFast } }
                }

                M3AnimatedText {
                    Layout.fillWidth: true
                    text: root.statusTitle
                    font.family: Theme.mono
                    font.pixelSize: Theme.m3Expressive ? 11 : 9
                    font.weight: Font.DemiBold
                    color: root.hasActive ? root.currentColor : Theme.subtext
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    m3Expressive: Theme.m3Expressive
                    reducedMotion: Theme.reducedMotion
                    performanceMode: Theme.performanceMode
                }

                M3AnimatedText {
                    visible: root.hasActive
                    Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                    text: root.timeText
                    font.family: Theme.mono
                    font.pixelSize: Theme.m3Expressive ? 8 : 7
                    color: Theme.subtext
                    horizontalAlignment: Text.AlignRight
                    maximumLineCount: 1
                    m3Expressive: Theme.m3Expressive
                    reducedMotion: Theme.reducedMotion
                    performanceMode: Theme.performanceMode
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 14
                spacing: 3
                visible: root.hasActive && root.hasNotes

                Rectangle {
                    visible: root.note1Text.length > 0
                    Layout.preferredHeight: 14
                    Layout.preferredWidth: note1Label.implicitWidth + 7
                    radius: 7
                    color: Theme.withAlpha(root.currentColor,
                        Theme.m3Expressive ? 0.20 : 0.14)
                    border.width: 1
                    border.color: Theme.withAlpha(root.currentColor, 0.36)

                    M3AnimatedText {
                        id: note1Label
                        anchors.centerIn: parent
                        text: root.note1Text
                        font.family: Theme.mono
                        font.pixelSize: 7
                        color: Theme.text
                        m3Expressive: Theme.m3Expressive
                        reducedMotion: Theme.reducedMotion
                        performanceMode: Theme.performanceMode
                    }
                }

                Rectangle {
                    visible: root.note2Text.length > 0
                    Layout.preferredHeight: 14
                    Layout.preferredWidth: note2Label.implicitWidth + 7
                    radius: 7
                    color: Theme.withAlpha(root.currentColor,
                        Theme.m3Expressive ? 0.16 : 0.11)
                    border.width: 1
                    border.color: Theme.withAlpha(root.currentColor, 0.30)

                    M3AnimatedText {
                        id: note2Label
                        anchors.centerIn: parent
                        text: root.note2Text
                        font.family: Theme.mono
                        font.pixelSize: 7
                        color: Theme.text
                        m3Expressive: Theme.m3Expressive
                        reducedMotion: Theme.reducedMotion
                        performanceMode: Theme.performanceMode
                    }
                }

                Rectangle {
                    visible: root.note3Text.length > 0
                    Layout.preferredHeight: 14
                    Layout.preferredWidth: note3Label.implicitWidth + 7
                    radius: 7
                    color: Theme.withAlpha(root.currentColor,
                        Theme.m3Expressive ? 0.14 : 0.10)
                    border.width: 1
                    border.color: Theme.withAlpha(root.currentColor, 0.26)

                    M3AnimatedText {
                        id: note3Label
                        anchors.centerIn: parent
                        text: root.note3Text
                        font.family: Theme.mono
                        font.pixelSize: 7
                        color: Theme.text
                        m3Expressive: Theme.m3Expressive
                        reducedMotion: Theme.reducedMotion
                        performanceMode: Theme.performanceMode
                    }
                }

                Item { Layout.fillWidth: true }
            }

            M3AnimatedText {
                Layout.fillWidth: true
                visible: !root.hasActive || !root.hasNotes
                text: root.statusHint
                font.family: Theme.mono
                font.pixelSize: 8
                color: Theme.dim
                elide: Text.ElideRight
                maximumLineCount: 1
                m3Expressive: Theme.m3Expressive
                reducedMotion: Theme.reducedMotion
                performanceMode: Theme.performanceMode
            }
        }
    }

    Keys.onReturnPressed: {
        event.accepted = true;
        root.trigger();
    }

    Keys.onSpacePressed: {
        event.accepted = true;
        root.trigger();
    }

    function keyboardActivate() { root.trigger(); }
}
