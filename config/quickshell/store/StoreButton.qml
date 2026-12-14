import QtQuick

Item {
    id: root

    property string label: ""
    property string icon: ""
    property bool primary: true
    property bool danger: false
    property bool quiet: false
    property bool busy: false
    property string tooltip: ""
    signal clicked()

    implicitWidth: Math.max(96, content.implicitWidth + 26)
    implicitHeight: 38
    opacity: enabled ? 1 : 0.44

    Rectangle {
        anchors.fill: parent
        radius: Theme.controlRadius
        color: {
            if (!root.enabled)
                return Theme.withAlpha(Theme.surfaceAlt, 0.5);
            if (root.danger)
                return hover.containsMouse ? Theme.withAlpha(Theme.red, 0.22)
                    : Theme.withAlpha(Theme.red, 0.10);
            if (root.primary)
                return Theme.m3Expressive
                    ? (hover.containsMouse ? Theme.primaryContainer : Theme.primary)
                    : (hover.containsMouse ? Theme.accentAlt : Theme.accent);
            if (root.quiet)
                return hover.containsMouse ? Theme.hover : "transparent";
            return hover.containsMouse ? Theme.hover : Theme.withAlpha(Theme.surfaceAlt, 0.7);
        }
        border.width: root.primary && !Theme.m3Expressive ? 0 : 1
        border.color: root.danger
            ? Theme.withAlpha(Theme.red, 0.38)
            : (Theme.m3Expressive ? Theme.outlineVariant : Theme.border)
        scale: hover.containsPress ? 0.96 : 1
        Behavior on color { ColorAnimation { duration: Theme.motionFast } }
        Behavior on scale {
            NumberAnimation {
                duration: Theme.m3Expressive
                    ? Theme.motionSpringFast : Theme.motionFast
                easing.type: Theme.m3Expressive
                    ? Theme.springEasing : Easing.OutCubic
            }
        }
    }

    Row {
        id: content

        anchors.centerIn: parent
        spacing: 7

        Spinner {
            width: 14
            height: 14
            size: 14
            running: root.busy
            color: root.primary
                ? (Theme.m3Expressive ? Theme.onPrimary : Theme.accentInk)
                : Theme.accent
            anchors.verticalCenter: parent.verticalCenter
        }

        Text {
            visible: root.icon.length > 0 && !root.busy
            text: root.icon
            font.family: Theme.font
            font.pixelSize: 13
            color: root.primary
                ? (Theme.m3Expressive ? Theme.onPrimary : Theme.accentInk)
                : (root.danger ? Theme.red : Theme.text)
            anchors.verticalCenter: parent.verticalCenter
        }

        Text {
            text: root.label
            font.family: Theme.font
            font.pixelSize: 11
            font.weight: Font.DemiBold
            color: root.primary
                ? (Theme.m3Expressive ? Theme.onPrimary : Theme.accentInk)
                : (root.danger ? Theme.red : (root.quiet ? Theme.subtext : Theme.text))
            anchors.verticalCenter: parent.verticalCenter
        }
    }

    MouseArea {
        id: hover
        anchors.fill: parent
        enabled: root.enabled
        hoverEnabled: true
        cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: root.clicked()
    }
}
