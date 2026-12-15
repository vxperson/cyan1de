import QtQuick

// Navigation entry in the settings sidebar.
Rectangle {
    id: root

    property string icon: ""
    property string label: ""
    property bool active: false
    property bool hovered: false
    property real press: 0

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

    Row {
        anchors.verticalCenter: parent.verticalCenter
        anchors.left: parent.left
        anchors.leftMargin: 12
        spacing: 10

        Text {
            id: iconText
            text: root.icon
            font.family: Theme.font
            font.pixelSize: 16
            color: root.active
                ? (Theme.m3Expressive ? Theme.onSecondaryContainer : Theme.accent)
                : Theme.subtext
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
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onContainsMouseChanged: root.hovered = containsMouse
        onPressedChanged: root.press = containsPress ? 1 : 0
        onClicked: {
            root.forceActiveFocus();
            root.clicked();
        }
    }

    Keys.onReturnPressed: root.clicked()
    Keys.onSpacePressed: root.clicked()
}
