import QtQuick
import QtQuick.Effects
import Quickshell

// A rounded picture that fills its box (crop) or fits inside it.
Item {
    id: root
    property string source: ""
    property real radius: 12
    property int res: 256
    property bool fit: false
    readonly property alias status: img.status
    readonly property bool softwareRenderer:
        (Quickshell.env("QT_QUICK_BACKEND") || "") === "software"

    Rectangle {
        id: mask
        anchors.fill: parent
        radius: root.radius
        color: "black"
        visible: false
        layer.enabled: true
    }
    Image {
        id: img
        anchors.fill: parent
        source: root.source
        fillMode: root.fit ? Image.PreserveAspectFit : Image.PreserveAspectCrop
        asynchronous: true
        cache: true
        smooth: true
        sourceSize.width: root.res
        sourceSize.height: root.res
        visible: root.softwareRenderer && img.status === Image.Ready
    }
    MultiEffect {
        anchors.fill: parent
        source: img
        visible: !root.softwareRenderer && img.status === Image.Ready
        autoPaddingEnabled: false
        maskEnabled: true
        maskSource: mask
    }
}
