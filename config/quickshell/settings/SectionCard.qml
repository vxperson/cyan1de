import QtQuick
import QtQuick.Layouts
import "shared"

// Titled surface used to group settings on the Hyprland tabs.
// Cards are static surfaces: cached tab switches must not restart entrance
// animations for every card on the page.
Rectangle {
    id: root

    property string title: ""
    property string subtitle: ""
    default property alias content: body.data

    implicitWidth: 120
    implicitHeight: body.implicitHeight + 28
    radius: Theme.cardRadius
    color: Theme.m3Expressive
        ? Theme.surfaceContainerHigh : Theme.surfaceAlt
    border.width: 1
    border.color: Theme.m3Expressive
        ? Theme.outlineVariant : Theme.border

    M3AnimatedShape {
        visible: Theme.m3Expressive
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.rightMargin: 10
        anchors.topMargin: 8
        width: 30
        height: 30
        opacity: 0.7
        kinds: ["cookie", "flower", "clover", "daisy", "scallop",
            "blob", "star4"]
        cycleInterval: 5600
        animate: Theme.m3Expressive && !Theme.motionOff
        color: Theme.withAlpha(Theme.primary, 0.12)
        line: Theme.withAlpha(Theme.primary, 0.26)
        lineWidth: 1
        RotationAnimator on rotation {
            from: 0
            to: 360
            duration: 52000
            loops: Animation.Infinite
            running: Theme.m3Expressive && !Theme.motionOff
        }
    }

    ColumnLayout {
        id: body
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 14
        spacing: 10

        Text {
            Layout.fillWidth: true
            text: root.title
            font.family: Theme.mono
            font.pixelSize: 10
            font.weight: Font.DemiBold
            color: Theme.dim
        }

        Text {
            Layout.fillWidth: true
            visible: root.subtitle !== ""
            text: root.subtitle
            font.family: Theme.mono
            font.pixelSize: 9
            color: Theme.dim
            wrapMode: Text.WordWrap
        }
    }
}
