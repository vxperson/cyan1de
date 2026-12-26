import QtQuick
import "shared"

// A floating action button: 56 high, the primary container; with `text` it is an extended one.
Rectangle {
    id: f
    property string icon: "add"
    property string text: ""
    property bool small: false
    property bool expanded: true
    signal clicked(var mouse)
    implicitHeight: !Theme.m3Expressive ? 34 : (small ? 48 : 56)
    implicitWidth: text !== "" && expanded ? Math.ceil(row.implicitWidth) + 40 : implicitHeight
    Behavior on implicitWidth { NumberAnimation { duration: Theme.d(320); easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.emph } }
    radius: Theme.round(small ? 14 : 18)
    color: Theme.m3Expressive ? Theme.primaryContainer : Theme.surface
    border.width: Theme.m3Expressive ? 0 : 1
    border.color: Theme.border
    clip: true
    Rectangle { visible: Theme.m3Expressive; anchors.fill: parent; anchors.topMargin: 3; radius: Theme.round(parent.radius); color: Qt.rgba(0, 0, 0, 0.25); z: -1 }
    Layer { area: ma; ink: Theme.inkPrimaryC }
    Row {
        id: row
        anchors.verticalCenter: parent.verticalCenter
        x: f.text !== "" && f.expanded ? (Theme.m3Expressive ? 18 : 14) : (f.width - (Theme.m3Expressive ? 24 : 18)) / 2
        spacing: 10
        Ic { name: f.icon; size: Theme.m3Expressive ? 24 : 18; color: Theme.m3Expressive ? Theme.inkPrimaryC : Theme.accent; anchors.verticalCenter: parent.verticalCenter }
        T { text: f.text; role: "label"; color: Theme.m3Expressive ? Theme.inkPrimaryC : Theme.text; anchors.verticalCenter: parent.verticalCenter
            opacity: f.expanded ? 1 : 0; Behavior on opacity { NumberAnimation { duration: 160 } } }
    }
    MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
        onClicked: function(m) { SoundFX.button(); f.clicked(m) } }
    scale: ma.pressed ? 0.95 : 1
    Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutBack } }
}
