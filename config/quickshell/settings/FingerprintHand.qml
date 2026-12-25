import QtQuick
import "shared"

// Stylised clickable hand for the fingerprint enrollment picker. Fingers are
// real Items/MouseAreas so they stay crisp under the software renderer and
// each finger maps directly to an fprintd fingerprint name.
Item {
    id: root

    property string side: "left"
    property var enrolledFingers: []
    property string activeFinger: ""
    property bool interactive: true
    signal fingerChosen(string finger)
    signal fingerHovered(string finger, bool hovered)

    readonly property bool rightSide: root.side === "right"
    readonly property string prefix: root.rightSide ? "right-" : "left-"
    readonly property bool enrolling: root.activeFinger.length > 0
    readonly property color handFill: Theme.m3Expressive
        ? Theme.surfaceContainerHighest : Theme.surfaceAlt
    readonly property color handStroke: Theme.m3Expressive
        ? Theme.outlineVariant : Theme.border

    readonly property real handWidth: 220
    readonly property real handHeight: 238
    implicitWidth: handWidth
    implicitHeight: handHeight

    function mx(x, w) {
        return root.rightSide ? root.handWidth - x - w : x;
    }
    function rt(r) {
        return root.rightSide ? -r : r;
    }
    function isEnrolled(name) {
        return root.enrolledFingers.indexOf(name) >= 0;
    }
    function choose(name) {
        if (!root.interactive || root.isEnrolled(name))
            return;
        root.fingerChosen(name);
    }

    component FpFinger: Rectangle {
        id: finger

        property string fingerName: ""
        property string fingerLabel: ""
        property real tilt: 0
        property bool enrolled: false
        property bool active: false
        property bool interactive: true

        signal chosen()
        signal hoverChanged(bool hovered)

        width: 30
        radius: width / 2
        transformOrigin: Item.Bottom
        rotation: root.rt(finger.tilt)
        color: finger.active
            ? (Theme.m3Expressive ? Theme.primary : Theme.accent)
            : (mouse.containsMouse && finger.interactive && !finger.enrolled
                ? (Theme.m3Expressive ? Theme.primaryContainer : Theme.hover)
                : root.handFill)
        border.width: 1
        border.color: finger.active
            ? (Theme.m3Expressive ? Theme.onPrimary : Theme.bg)
            : (mouse.containsMouse && finger.interactive && !finger.enrolled
                ? Theme.primary : root.handStroke)
        opacity: finger.enrolled && !finger.active ? 0.42 : 1
        scale: mouse.pressed && finger.interactive && !finger.enrolled ? 0.96
            : (mouse.containsMouse && finger.interactive && !finger.enrolled ? 1.035 : 1)

        Behavior on color { ColorAnimation { duration: Theme.motionFast } }
        Behavior on border.color { ColorAnimation { duration: Theme.motionFast } }
        Behavior on scale {
            NumberAnimation {
                duration: Theme.motionFast
                easing.type: Easing.OutCubic
            }
        }

        MouseArea {
            id: mouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: finger.interactive && !finger.enrolled
                ? Qt.PointingHandCursor : Qt.ArrowCursor
            onEntered: finger.hoverChanged(true)
            onExited: finger.hoverChanged(false)
            onClicked: if (finger.interactive && !finger.enrolled)
                finger.chosen()
        }

        Rectangle {
            visible: finger.enrolled && !finger.active
            anchors.horizontalCenter: parent.horizontalCenter
            y: 6
            width: 15
            height: 15
            radius: 7.5
            color: Theme.m3Expressive
                ? Theme.secondaryContainer : Theme.accent

            PixelGlyph {
                anchors.centerIn: parent
                glyph: "󰄬"
                fontFamily: Theme.iconFont
                pixelSize: 8
                pixelIconSize: 12
                pixelArt: !Theme.m3Expressive
                color: Theme.m3Expressive
                    ? Theme.onSecondaryContainer : Theme.bg
            }
        }
    }

    // Wrist and palm sit behind the fingers; the palm is drawn last so the
    // finger bases tuck cleanly underneath the solid hand silhouette.
    Rectangle {
        x: root.mx(72, 76)
        y: 192
        width: 76
        height: 46
        radius: 16
        color: root.handFill
    }

    FpFinger {
        x: root.mx(58, width)
        y: 58
        width: 23
        height: 86
        tilt: -9
        fingerName: root.prefix + "little-finger"
        fingerLabel: "Little finger"
        enrolled: root.isEnrolled(fingerName)
        active: root.activeFinger === fingerName
        interactive: root.interactive
        onChosen: root.choose(fingerName)
        onHoverChanged: hovered => root.fingerHovered(fingerName, hovered)
    }

    FpFinger {
        x: root.mx(84, width)
        y: 30
        width: 24
        height: 114
        tilt: -3
        fingerName: root.prefix + "ring-finger"
        fingerLabel: "Ring finger"
        enrolled: root.isEnrolled(fingerName)
        active: root.activeFinger === fingerName
        interactive: root.interactive
        onChosen: root.choose(fingerName)
        onHoverChanged: hovered => root.fingerHovered(fingerName, hovered)
    }

    FpFinger {
        x: root.mx(111, width)
        y: 16
        width: 25
        height: 128
        tilt: 0
        fingerName: root.prefix + "middle-finger"
        fingerLabel: "Middle finger"
        enrolled: root.isEnrolled(fingerName)
        active: root.activeFinger === fingerName
        interactive: root.interactive
        onChosen: root.choose(fingerName)
        onHoverChanged: hovered => root.fingerHovered(fingerName, hovered)
    }

    FpFinger {
        x: root.mx(139, width)
        y: 32
        width: 24
        height: 112
        tilt: 4
        fingerName: root.prefix + "index-finger"
        fingerLabel: "Index finger"
        enrolled: root.isEnrolled(fingerName)
        active: root.activeFinger === fingerName
        interactive: root.interactive
        onChosen: root.choose(fingerName)
        onHoverChanged: hovered => root.fingerHovered(fingerName, hovered)
    }

    FpFinger {
        x: root.mx(150, width)
        y: 86
        width: 27
        height: 88
        tilt: 28
        fingerName: root.prefix + "thumb"
        fingerLabel: "Thumb"
        enrolled: root.isEnrolled(fingerName)
        active: root.activeFinger === fingerName
        interactive: root.interactive
        onChosen: root.choose(fingerName)
        onHoverChanged: hovered => root.fingerHovered(fingerName, hovered)
    }

    Rectangle {
        x: root.mx(46, 128)
        y: 108
        width: 128
        height: 112
        radius: 44
        color: root.handFill
    }
}
