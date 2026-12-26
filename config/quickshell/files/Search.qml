import QtQuick
import "shared"

// A Material 3 search bar: a full pill, a leading icon, the text, and a clear button.
Rectangle {
    id: s
    property alias text: input.text
    property string hint: "Search"
    property string icon: "search"
    property alias input: input
    signal accepted()
    signal escaped()
    implicitHeight: Theme.m3Expressive ? 48 : 34
    radius: Theme.round(height / 2)
    color: !Theme.m3Expressive ? Theme.bg
        : (input.activeFocus ? Theme.surfaceHighest : Theme.surfaceHigh)
    border.width: Theme.m3Expressive ? 0 : 1
    border.color: input.activeFocus ? Theme.accent : Theme.border
    Behavior on color { ColorAnimation { duration: 160 } }
    Ic { id: lead; name: s.icon; size: Theme.m3Expressive ? 22 : 16; color: Theme.inkVar; anchors.left: parent.left; anchors.leftMargin: Theme.m3Expressive ? 16 : 10; anchors.verticalCenter: parent.verticalCenter }
    TextInput {
        id: input
        anchors.left: lead.right; anchors.leftMargin: 12
        anchors.right: clear.left; anchors.rightMargin: 6
        anchors.verticalCenter: parent.verticalCenter
        font.family: Theme.font
        font.pixelSize: Theme.m3Expressive ? 15 : 12
        color: Theme.ink
        selectionColor: Theme.alpha(Theme.primary, 0.4)
        selectedTextColor: Theme.ink
        clip: true
        selectByMouse: true
        onAccepted: { SoundFX.enter(); s.accepted() }
        Keys.onEscapePressed: { SoundFX.button(); s.escaped() }
        Keys.onPressed: function(e) {
            if (e.key === Qt.Key_Backspace || e.key === Qt.Key_Delete) SoundFX.backspace()
            else if (e.text && e.text.length > 0) SoundFX.key()
        }
        T { visible: input.text === ""; text: s.hint; color: Theme.inkVar; font.pixelSize: input.font.pixelSize; anchors.verticalCenter: parent.verticalCenter; width: parent.width }
    }
    MouseArea { anchors.fill: parent; z: -1; cursorShape: Qt.IBeamCursor; onClicked: input.forceActiveFocus() }
    IconBtn { id: clear; icon: "close"; anchors.right: parent.right; anchors.rightMargin: 4; anchors.verticalCenter: parent.verticalCenter
        visible: input.text !== ""; onClicked: { input.text = ""; input.forceActiveFocus() } }
}
