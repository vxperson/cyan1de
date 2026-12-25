import QtQuick
import QtQuick.Effects
import Quickshell

// Rounded cyan1de app icon resolved from the installed hicolor icon theme.
Item {
    id: root
    property string icon: ""
    property int size: 32
    property real radius: size * 0.24
    property color fallbackColor: "#7cc7f5"
    property string fallbackFont: "JetBrainsMono Nerd Font"
    readonly property bool softwareRenderer:
        (Quickshell.env("QT_QUICK_BACKEND") || "") === "software"
    implicitWidth: size
    implicitHeight: size

    readonly property string resolved: {
        let p = "";
        if (root.icon !== "") {
            if (root.icon.indexOf("cyan1de-") === 0) {
                p = Quickshell.env("HOME")
                    + "/.local/share/icons/hicolor/256x256/apps/"
                    + root.icon + ".png";
            } else {
                p = Quickshell.iconPath(root.icon, "");
            }
        }
        if (p === "")
            return "";
        return p.indexOf("://") >= 0 ? p
            : "file://" + p.split("/").map(encodeURIComponent).join("/");
    }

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
        source: root.resolved
        sourceSize.width: root.size * 2
        sourceSize.height: root.size * 2
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: true
        smooth: true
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
    Text {
        visible: img.status !== Image.Ready
        anchors.centerIn: parent
        text: "◆"
        color: root.fallbackColor
        font.family: root.fallbackFont
        font.pixelSize: Math.round(root.size * 0.42)
    }
}
