import QtQuick
import Quickshell

// Package thumbnail with an async image path, a local icon-theme lookup and a
// repo-coloured monogram fallback. Remote URLs are additionally cached on disk
// by the Python backend, so repeat opens never hit the network.
Item {
    id: root

    property string source: ""
    property string name: ""
    property string sourceKey: ""
    property bool loading: false
    property int size: 48
    property real radius: Math.max(8, Math.round(size * 0.22))

    implicitWidth: size
    implicitHeight: size

    readonly property color repoColor: Theme.sourceColor(sourceKey)
    readonly property string iconUri: {
        const raw = String(root.source || "").trim();
        if (raw.length === 0 || raw === "None" || raw === "null")
            return "";
        if (raw.indexOf("http://") === 0 || raw.indexOf("https://") === 0
                || raw.indexOf("/") === 0 || raw.indexOf("file://") === 0)
            return raw;
        if (!Quickshell.hasThemeIcon(raw))
            return "";
        return Quickshell.iconPath(raw, "") || "";
    }
    readonly property bool hasImage: iconUri.length > 0
        && image.status === Image.Ready
    readonly property bool waiting: loading
        || (iconUri.length > 0 && (image.status === Image.Loading
            || image.status === Image.Null))

    function initials(value) {
        const words = String(value || "").replace(/[^A-Za-z0-9]+/g, " ").trim().split(/\s+/);
        if (words.length === 0 || words[0].length === 0)
            return "?";
        if (words.length === 1)
            return words[0].substring(0, 2).toUpperCase();
        return (words[0].charAt(0) + words[1].charAt(0)).toUpperCase();
    }

    Rectangle {
        anchors.fill: parent
        radius: root.radius
        border.width: Theme.m3Expressive ? 0 : 1
        border.color: Theme.withAlpha(root.repoColor, root.hasImage ? 0.28 : 0.42)
        gradient: Gradient {
            orientation: Gradient.Vertical
            GradientStop {
                position: 0.0
                color: Theme.mixColor(Theme.surfaceAlt, root.repoColor, 0.16)
            }
            GradientStop {
                position: 1.0
                color: Theme.mixColor(Theme.surface, root.repoColor, 0.05)
            }
        }
    }

    Text {
        anchors.centerIn: parent
        text: root.initials(root.name)
        font.family: Theme.mono
        font.pixelSize: Math.max(10, Math.round(root.size * (text.length > 1 ? 0.30 : 0.38)))
        font.weight: Font.Bold
        color: Theme.withAlpha(root.repoColor, 0.92)
        visible: !root.hasImage
    }

    Image {
        id: image

        anchors.fill: parent
        anchors.margins: Math.max(3, Math.round(root.size * 0.08))
        source: root.iconUri
        sourceSize.width: Math.round(root.size * 2)
        sourceSize.height: Math.round(root.size * 2)
        fillMode: Image.PreserveAspectFit
        smooth: true
        mipmap: true
        asynchronous: true
        cache: false
        opacity: root.hasImage ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.motionFast } }
    }

    Shimmer {
        anchors.fill: parent
        radius: root.radius
        active: root.waiting && !root.hasImage
        baseColor: Theme.sourceSoft(root.sourceKey, 0.10)
        highlightColor: Theme.withAlpha(root.repoColor, 0.12)
    }
}
