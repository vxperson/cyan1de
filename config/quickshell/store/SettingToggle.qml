import QtQuick

// Settings row with a compact animated switch.
Item {
    id: root

    property string label: ""
    property string description: ""
    property bool checked: false
    property bool enabled: true

    signal toggled(bool value)

    implicitHeight: Math.max(44, textColumn.implicitHeight + 12)
    opacity: enabled ? 1 : 0.45

    Column {
        id: textColumn

        anchors.left: parent.left
        anchors.right: toggle.left
        anchors.rightMargin: 16
        anchors.verticalCenter: parent.verticalCenter
        spacing: 3

        Text {
            width: parent.width
            text: root.label
            elide: Text.ElideRight
            font.family: Theme.font
            font.pixelSize: 12
            color: Theme.text
        }

        Text {
            width: parent.width
            visible: root.description.length > 0
            text: root.description
            wrapMode: Text.WordWrap
            font.family: Theme.font
            font.pixelSize: 9
            lineHeight: 1.2
            color: Theme.dim
        }
    }

    Rectangle {
        id: toggle

        width: 40
        height: 22
        radius: 11
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        color: root.checked
            ? Theme.withAlpha(Theme.accent, 0.82)
            : Theme.withAlpha(Theme.surfaceAlt, 0.95)
        border.width: 1
        border.color: root.checked
            ? Theme.withAlpha(Theme.accent, 0.95) : Theme.border

        Behavior on color { ColorAnimation { duration: Theme.motionFast } }
        Behavior on border.color { ColorAnimation { duration: Theme.motionFast } }

        Rectangle {
            id: knob

            width: 16
            height: 16
            radius: 8
            y: 3
            x: root.checked ? toggle.width - width - 3 : 3
            color: root.checked ? Theme.accentInk : Theme.subtext

            Behavior on x {
                NumberAnimation { duration: Theme.motionFast; easing.type: Easing.OutCubic }
            }
            Behavior on color { ColorAnimation { duration: Theme.motionFast } }
        }

        MouseArea {
            anchors.fill: parent
            enabled: root.enabled
            cursorShape: Qt.PointingHandCursor
            onClicked: root.toggled(!root.checked)
        }
    }
}
