import QtQuick
import QtQuick.Layouts

// Titled surface used to group settings on the Hyprland tabs.
Rectangle {
    id: root

    property string title: ""
    property string subtitle: ""
    property real entrance: 1
    default property alias content: body.data

    implicitWidth: 120
    implicitHeight: body.implicitHeight + 28
    radius: Theme.cardRadius
    color: Theme.m3Expressive
        ? Theme.surfaceContainerHigh : Theme.surfaceAlt
    border.width: 1
    border.color: Theme.m3Expressive
        ? Theme.outlineVariant : Theme.border
    opacity: root.entrance
    transform: Translate {
        y: (1 - root.entrance) * (Theme.m3Expressive ? 12 : 6)
    }

    function staggerDelay() {
        if (Theme.reducedMotion || Theme.performanceMode)
            return 0;
        const p = root.parent;
        if (!p || !p.children)
            return 0;
        let order = 0;
        for (let i = 0; i < p.children.length; i++) {
            const child = p.children[i];
            if (child === root)
                break;
            if (child.visible && child.opacity > 0.01)
                order++;
        }
        return Math.min(5, order) * Theme.motionStagger;
    }

    SequentialAnimation {
        id: revealAnim
        PauseAnimation { duration: root.staggerDelay() }
        NumberAnimation {
            target: root
            property: "entrance"
            from: 0
            to: 1
            duration: Theme.m3Expressive ? Theme.motionSpringSlow : Theme.motionBase
            easing.type: Theme.m3Expressive ? Theme.springEasing : Easing.OutCubic
            easing.overshoot: Theme.m3Expressive ? 1.06 : 1.0
        }
    }

    onVisibleChanged: {
        if (visible) {
            root.entrance = 0;
            revealAnim.restart();
        }
    }
    Component.onCompleted: {
        if (visible) {
            root.entrance = 0;
            revealAnim.restart();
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
