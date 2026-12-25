import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import "shared"

// Wallpaper picker. Selection applies instantly through the Quickshell
// background daemon.
ColumnLayout {
    id: root

    property var app

    spacing: 14

    function focusWallpaper(index) {
        if (!root.app.wallpapers || root.app.wallpapers.length === 0)
            return;
        const next = Math.max(0, Math.min(root.app.wallpapers.length - 1, index));
        wallpaperList.positionViewAtIndex(next, ListView.Contain);
        Qt.callLater(function () {
            const item = wallpaperList.itemAtIndex(next);
            if (item && item.forceActiveFocus)
                item.forceActiveFocus(Qt.TabFocusReason);
        });
    }

    Text {
        text: "WALLPAPER"
        font.family: Theme.mono
        font.pixelSize: 10
        font.weight: Font.DemiBold
        color: Theme.dim
    }

    // Current wallpaper preview
    Rectangle {
        Layout.fillWidth: true
        Layout.preferredHeight: 232
        radius: 12
        color: Theme.surfaceAlt
        border.width: 1
        border.color: Theme.border
        clip: true

        Image {
            anchors.fill: parent
            source: root.app.resolvedWallpaperPath.length > 0
                ? "file://" + root.app.resolvedWallpaperPath
                : ""
            fillMode: root.app.wallpaperMode === "fit"
                ? Image.PreserveAspectFit
                : (root.app.wallpaperMode === "stretch" ? Image.Stretch : Image.PreserveAspectCrop)
            asynchronous: true
            cache: false
            smooth: true
            sourceSize.width: Math.max(1, Math.round(width))
            sourceSize.height: Math.max(1, Math.round(height))
        }

        Text {
            anchors.centerIn: parent
            visible: root.app.wallpaperPath === ""
            text: "No wallpaper selected"
            font.family: Theme.mono
            font.pixelSize: 12
            color: Theme.dim
        }

        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 34
            color: "#aa05070a"

            Text {
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.leftMargin: 12
                anchors.right: parent.right
                anchors.rightMargin: 12
                text: root.app.wallpaperPath
                font.family: Theme.mono
                font.pixelSize: 10
                color: Theme.subtext
                elide: Text.ElideMiddle
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 12

        SettingLabel {
            text: "Scaling"
        }

        Segmented {
            baseColor: Theme.surface
            options: [
                { label: "Crop", value: "crop" },
                { label: "Fit", value: "fit" },
                { label: "Stretch", value: "stretch" }
            ]
            value: root.app.wallpaperMode
            onSelected: value => root.app.setWallpaperMode(value)
        }

        Item { Layout.fillWidth: true }

        SettingsButton {
            icon: "󰉋"
            text: "Pictures folder"
            onClicked: root.app.openPictures()
        }
    }

    Rectangle {
        Layout.fillWidth: true
        implicitHeight: libraryColumn.implicitHeight + 28
        radius: Theme.panelRadius
        color: Theme.surfaceAlt
        border.width: 1
        border.color: Theme.border

        ColumnLayout {
            id: libraryColumn
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 14
            spacing: 10

            RowLayout {
                Layout.fillWidth: true

                Text {
                    text: "LIBRARY"
                    font.family: Theme.mono
                    font.pixelSize: 10
                    font.weight: Font.DemiBold
                    color: Theme.dim
                }

                Item { Layout.fillWidth: true }

                Text {
                    text: root.app.wallpapers.length + " image"
                        + (root.app.wallpapers.length === 1 ? "" : "s") + " in ~/Pictures"
                    font.family: Theme.mono
                    font.pixelSize: 10
                    color: Theme.dim
                }
            }

            // Virtualized library strip: only visible wallpaper cards are
            // instantiated, so large ~/Pictures libraries never build a giant
            // Row of Image + Text items.
            ListView {
                id: wallpaperList

                Layout.fillWidth: true
                Layout.preferredHeight: 104
                clip: true
                orientation: ListView.Horizontal
                spacing: 10
                cacheBuffer: 400
                boundsBehavior: Flickable.StopAtBounds
                model: root.app.wallpapers
                ScrollBar.horizontal: ScrollBar { policy: ScrollBar.AsNeeded }
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AlwaysOff }

                delegate: Rectangle {
                    required property string modelData
                    required property int index

                    width: 150
                    height: 84
                    radius: 9
                    color: Theme.bg
                    activeFocusOnTab: true
                    border.width: root.app.wallpaperPath === modelData || activeFocus ? 2 : 1
                    border.color: activeFocus
                        ? Theme.accentSoft
                        : (root.app.wallpaperPath === modelData ? Theme.accent : Theme.border)
                    clip: true

                    Keys.onPressed: function (event) {
                        const count = root.app.wallpapers.length;
                        if (event.key === Qt.Key_Left) {
                            root.focusWallpaper(index - 1);
                            event.accepted = true;
                        } else if (event.key === Qt.Key_Right) {
                            root.focusWallpaper(index + 1);
                            event.accepted = true;
                        } else if (event.key === Qt.Key_Home) {
                            root.focusWallpaper(0);
                            event.accepted = true;
                        } else if (event.key === Qt.Key_End) {
                            root.focusWallpaper(count - 1);
                            event.accepted = true;
                        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter
                                || event.key === Qt.Key_Space) {
                            SoundFX.radio();
                            root.app.selectWallpaper(modelData);
                            event.accepted = true;
                        }
                    }

                    Image {
                        anchors.fill: parent
                        source: "file://" + root.app.resolveWallpaperPath(modelData)
                        sourceSize.width: 300
                        sourceSize.height: 168
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        cache: false
                        smooth: true
                    }

                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        height: 20
                        color: "#bb05070a"

                        Text {
                            anchors.fill: parent
                            anchors.leftMargin: 6
                            anchors.rightMargin: 6
                            verticalAlignment: Text.AlignVCenter
                            text: modelData.split("/").pop()
                            font.family: Theme.mono
                            font.pixelSize: 9
                            color: Theme.subtext
                            elide: Text.ElideMiddle
                        }
                    }

                    Rectangle {
                        visible: root.app.wallpaperPath === modelData
                        anchors.top: parent.top
                        anchors.right: parent.right
                        anchors.margins: 5
                        width: 18
                        height: 18
                        radius: 9
                        color: Theme.accent

                        PixelGlyph {
                            anchors.centerIn: parent
                            glyph: "✓"
                            fontFamily: Theme.iconFont
                            pixelSize: 10
                            pixelIconSize: 14
                            pixelArt: !Theme.m3Expressive
                            color: Theme.bg
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            SoundFX.radio();
                            root.app.selectWallpaper(modelData);
                            forceActiveFocus(Qt.MouseFocusReason);
                        }
                    }
                }
            }

            Text {
                visible: root.app.wallpapers.length === 0
                text: "No images found in ~/Pictures."
                font.family: Theme.mono
                font.pixelSize: 11
                color: Theme.dim
            }
        }
    }

    Rectangle {
        Layout.fillWidth: true
        implicitHeight: pathColumn.implicitHeight + 28
        radius: Theme.panelRadius
        color: Theme.surfaceAlt
        border.width: 1
        border.color: Theme.border

        ColumnLayout {
            id: pathColumn
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 14
            spacing: 10

            Text {
                text: "CUSTOM PATH"
                font.family: Theme.mono
                font.pixelSize: 10
                font.weight: Font.DemiBold
                color: Theme.dim
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                TextField {
                    id: pathField
                    TypingFeedback {
                        anchors.fill: parent
                        z: 20
                        input: pathField
                        container: pathField
                        accentColor: Theme.accent
                        placeholderColor: Theme.dim
                        placeholderText: "~/Pictures/wallpaper.png"
                        cornerRadius: Theme.controlRadius
                        m3Expressive: Theme.m3Expressive
                        reducedMotion: Theme.reducedMotion
                        performanceMode: Theme.performanceMode
                    }
                    Layout.fillWidth: true
                    Layout.preferredHeight: 30
                    text: root.app.wallpaperPath
                    color: Theme.text
                    font.family: Theme.mono
                    font.pixelSize: 11
                    selectByMouse: true
                    activeFocusOnTab: true
                    leftPadding: 14
                    rightPadding: 14
                    background: Rectangle {
                        color: Theme.bg
                        radius: Theme.controlRadius
                        border.width: 1
                        border.color: pathField.activeFocus ? Theme.accent : Theme.border
                    }

                    onEditingFinished: {
                        const v = text.trim();
                        // Don't save an empty path just because the field lost
                        // focus (e.g. when this page is unloaded by the sidebar).
                        if (v !== "" && v !== root.app.wallpaperPath)
                            root.app.selectWallpaper(v);
                    }
                }

                SettingsButton {
                    text: "Set wallpaper"
                    onClicked: root.app.selectWallpaper(pathField.text.trim())
                }
            }
        }
    }

}
