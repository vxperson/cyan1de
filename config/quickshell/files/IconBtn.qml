import QtQuick
import "shared"

// A round icon button. `kind`: standard (no fill), tonal, filled, outlined. `toggled` fills a standard one.
Rectangle {
    id: b
    property string icon: ""
    property string tip: ""
    property string kind: "standard"
    property bool toggled: false
    property bool enabledBtn: true
    property real iconSize: Theme.m3Expressive ? 22 : 20
    property string sound: "button"
    property color ink: kind === "filled" ? Theme.inkPrimary : (kind === "tonal" || toggled ? Theme.inkSecondaryC : Theme.inkVar)
    signal clicked(var mouse)
    signal rightClicked(var mouse)
    function playSound() {
        switch (b.sound) {
        case "none": break
        case "tab": SoundFX.tab(); break
        case "radio": SoundFX.radio(); break
        case "enter": SoundFX.enter(); break
        case "apply": SoundFX.apply(); break
        case "backspace": SoundFX.backspace(); break
        case "key": SoundFX.key(); break
        case "toggleOn": SoundFX.toggle(true); break
        case "toggleOff": SoundFX.toggle(false); break
        default: SoundFX.button()
        }
    }
    implicitWidth: Theme.m3Expressive ? 36 : 32
    implicitHeight: implicitWidth
    radius: Theme.round(ma.pressed ? Math.min(width, height) * 0.32 : Math.min(width, height) / 2)
    Behavior on radius { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
    color: kind === "filled" ? Theme.primary : (kind === "tonal" || toggled ? Theme.secondaryContainer : "transparent")
    border.width: kind === "outlined" || (!Theme.m3Expressive && toggled) ? 1 : 0
    border.color: Theme.outlineVariant
    opacity: enabledBtn ? 1 : 0.38
    Behavior on color { ColorAnimation { duration: 160 } }
    Layer { area: ma; ink: b.ink }
    Ic { anchors.centerIn: parent; name: b.icon; size: b.iconSize; color: b.ink
        scale: ma.pressed ? 0.88 : 1; Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutBack } } }
    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        enabled: b.enabledBtn
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onClicked: function(m) {
            Ui.untip(b)
            if (m.button === Qt.RightButton) b.rightClicked(m)
            else { if (m.button === Qt.LeftButton) b.playSound(); b.clicked(m) }
        }
        onContainsMouseChanged: if (b.tip !== "") { if (containsMouse) Ui.tip(b, b.tip); else Ui.untip(b) }
    }
}
