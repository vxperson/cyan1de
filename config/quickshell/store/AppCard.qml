import QtQuick
import "shared"

Item {
    id: root

    required property var modelData
    required property int index

    property bool selected: false
    property real entrance: 0

    readonly property var app: modelData || ({})
    readonly property bool hovered: hover.containsMouse
    readonly property color repoColor: Theme.sourceColor(app.source)

    signal clicked()

    height: 172
    opacity: entrance
    scale: Theme.m3Expressive ? 0.88 + 0.12 * root.entrance : 1

    function compactNumber(value) {
        const n = Number(value) || 0;
        if (n >= 1000000) return (n / 1000000).toFixed(1) + "m";
        if (n >= 1000) return (n / 1000).toFixed(n >= 10000 ? 0 : 1) + "k";
        return String(n);
    }

    function restartEntrance() {
        entrance = 0;
        intro.restart();
    }

    SequentialAnimation {
        id: intro
        PauseAnimation {
            duration: Theme.reducedMotion ? 0
                : Math.min(root.index, 14) * Theme.motionStagger
        }
        NumberAnimation {
            target: root
            property: "entrance"
            from: 0
            to: 1
            duration: Theme.m3Expressive
                ? Theme.motionSpringBase : Theme.motionBase
            easing.type: Theme.m3Expressive
                ? Theme.springEasing : Easing.OutCubic
            easing.overshoot: Theme.m3Expressive ? 1.16 : 1.0
        }
    }

    Component.onCompleted: restartEntrance()
    onIndexChanged: restartEntrance()

    Rectangle {
        visible: !Theme.m3Expressive
        anchors.fill: parent
        anchors.margins: -1
        anchors.topMargin: 5 + (root.hovered || root.selected ? 4 : 0)
        radius: Theme.cardRadius + 1
        color: Theme.withAlpha(Theme.shadow, root.hovered || root.selected ? 0.42 : 0.16)
        Behavior on color { ColorAnimation { duration: Theme.motionFast } }
    }

    Rectangle {
        id: surface

        anchors.fill: parent
        radius: Theme.cardRadius
        color: Theme.m3Expressive
            ? (root.selected ? Theme.secondaryContainer
                : (root.hovered ? Theme.surfaceContainerHighest
                    : Theme.surfaceContainerHigh))
            : root.selected
            ? Theme.mixColor(Theme.innerFillStrong, root.repoColor, 0.12)
            : (root.hovered ? Theme.mixColor(Theme.innerFillStrong, root.repoColor, 0.06)
                : Theme.innerFill)
        border.width: Theme.m3Expressive ? 0 : 1
        border.color: root.selected
            ? Theme.withAlpha(root.repoColor, 0.78)
            : (root.hovered ? Theme.withAlpha(root.repoColor, 0.42) : Theme.border)

        scale: hover.containsPress
            ? Theme.m3ePressScale
            : (root.hovered
                ? (Theme.m3Expressive ? 1.03 : 1.016) : 1)
        Behavior on radius {
            enabled: Theme.m3Expressive && !Theme.motionOff
            NumberAnimation {
                duration: Theme.m3eMorphDuration
                easing.type: Theme.springEasing
                easing.overshoot: Theme.m3eMorphOvershoot
            }
        }
        Behavior on color { ColorAnimation { duration: Theme.motionFast } }
        Behavior on border.color { ColorAnimation { duration: Theme.motionFast } }
        Behavior on scale {
            enabled: !Theme.motionOff
            SpringAnimation {
                spring: Theme.m3eSpring
                damping: Theme.m3eDamping
                mass: Theme.m3eMass
                epsilon: Theme.m3eEpsilon
            }
        }

        M3StateLayer {
            active: Theme.m3Expressive
            area: hover
            ink: Theme.text
            hoverOpacity: 0.05
            pressOpacity: 0.11
        }

        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            color: "transparent"
            border.width: !Theme.m3Expressive
                && (root.selected || root.hovered) ? 5 : 0
            border.color: Theme.withAlpha(root.repoColor, 0.07)
            opacity: root.selected || root.hovered ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Theme.motionFast } }
        }
    }

    transform: Translate {
        y: (1 - root.entrance) * Theme.motionEnterOffset
    }

    Column {
        anchors.fill: parent
        anchors.margins: 13
        spacing: 8

        Row {
            width: parent.width
            height: 56
            spacing: 11

            AppIcon {
                width: 56
                height: 56
                source: root.app.icon || ""
                name: root.app.name || root.app.id || ""
                sourceKey: root.app.source || ""
            }

            Column {
                width: parent.width - 67
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4

                Row {
                    width: parent.width
                    spacing: 6

                    SourceBadge {
                        source: root.app.source || ""
                        compact: true
                    }

                    Rectangle {
                        visible: root.app.updateAvailable === true
                        width: updateText.implicitWidth + 12
                        height: 18
                        radius: 9
                        color: Theme.withAlpha(Theme.yellow, 0.14)
                        Text {
                            id: updateText
                            anchors.centerIn: parent
                            text: "update"
                            font.family: Theme.mono
                            font.pixelSize: 8
                            color: Theme.yellow
                        }
                    }

                    Rectangle {
                        visible: root.app.installed === true
                            && root.app.updateAvailable !== true
                        width: installedText.implicitWidth + 12
                        height: 18
                        radius: 9
                        color: Theme.withAlpha(Theme.green, 0.12)
                        Text {
                            id: installedText
                            anchors.centerIn: parent
                            text: "installed"
                            font.family: Theme.mono
                            font.pixelSize: 8
                            color: Theme.green
                        }
                    }
                }

                Text {
                    width: parent.width
                    text: root.app.name || root.app.id || ""
                    elide: Text.ElideRight
                    font.family: Theme.font
                    font.pixelSize: 14
                    font.weight: Font.DemiBold
                    color: root.selected ? Theme.text : Theme.text
                }

                Text {
                    width: parent.width
                    text: root.app.id && root.app.id !== root.app.name ? root.app.id : ""
                    elide: Text.ElideRight
                    font.family: Theme.mono
                    font.pixelSize: 8
                    color: Theme.dim
                }
            }
        }

        Text {
            width: parent.width
            height: 34
            text: root.app.summary || root.app.description || "No description"
            elide: Text.ElideRight
            maximumLineCount: 2
            wrapMode: Text.WordWrap
            lineHeight: 1.25
            font.family: Theme.font
            font.pixelSize: 10
            color: Theme.subtext
        }

        Item { width: 1; height: 1 }

        Row {
            width: parent.width
            spacing: 8

            Text {
                text: root.app.version ? root.app.version : ""
                font.family: Theme.mono
                font.pixelSize: 8
                color: Theme.dim
                elide: Text.ElideRight
                width: Math.min(implicitWidth, parent.width * 0.46)
            }

            Item { width: 1; height: 1 }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: {
                    if (root.app.source === "aur")
                        return root.compactNumber(root.app.votes) + " votes";
                    if (root.app.source === "flathub") {
                        const installs = Number(root.app.installs) || 0;
                        if (installs > 0)
                            return root.compactNumber(installs) + " installs";
                        return root.app.verified === true ? "verified" : "";
                    }
                    if (root.app.outOfDate === true)
                        return "out of date";
                    return root.app.arch || "";
                }
                font.family: Theme.mono
                font.pixelSize: 8
                color: root.app.outOfDate === true ? Theme.red : Theme.dim
                elide: Text.ElideRight
            }
        }
    }

    MouseArea {
        id: hover
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            SoundFX.button();
            root.clicked();
        }
    }
}
