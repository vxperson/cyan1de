import QtQuick
import "shared"

// Right-hand detail drawer. It is placed by shell.qml and receives the
// best-known record immediately, then swaps in richer backend metadata.
Item {
    id: root

    property var app: ({})
    property bool loading: false
    property bool busy: false

    signal close()
    signal install()
    signal update()
    signal remove()
    signal launch()
    signal openUrl(string url)

    readonly property string source: String(app.source || "")
    readonly property bool installed: app.installed === true
    readonly property bool updateAvailable: app.updateAvailable === true
    readonly property bool removable: installed && app.removable !== false
        && app.protected !== true
    readonly property bool installable: app.installable !== false
        && app.protected !== true
    readonly property string appId: String(app.id || "")
    readonly property string displayName: String(app.name || app.id || "")
    readonly property var shots: app.screenshots || []

    readonly property var metaRows: {
        const r = [];
        function add(label, value) {
            const text = String(value === undefined || value === null ? "" : value).trim();
            if (text.length > 0)
                r.push({ label: label, value: text });
        }
        add("Repository", Theme.sourceLabel(source));
        add("Version", app.version);
        add("Installed", app.installedVersion || (installed ? "yes" : ""));
        add("Maintainer", app.maintainer);
        add("License", Array.isArray(app.licenses) ? app.licenses.join(", ") : app.licenses);
        add("Architecture", app.arch);
        add("Installed size", app.size);
        add("Download size", app.downloadSize);
        add("Votes", source === "aur" && app.votes ? String(app.votes) : "");
        add("Installs / month", source === "flathub" && app.installs ? String(app.installs) : "");
        add("First submitted", source === "aur" && app.firstSubmitted
            ? new Date(Number(app.firstSubmitted) * 1000).toLocaleDateString() : "");
        add("Updated", source === "aur" && app.lastModified
            ? new Date(Number(app.lastModified) * 1000).toLocaleDateString() : "");
        add("Depends", app.depends);
        add("Optional deps", app.optionalDeps);
        add("Package base", app.packageBase);
        add("Scope", app.scope);
        add("Desktop id", app.desktopId);
        return r;
    }

    function focusInitial() {
        if (closeButton)
            closeButton.forceActiveFocus(Qt.PopupFocusReason);
    }

    function openUrlExternally(url) {
        const value = String(url || "").trim();
        if (value.length > 0)
            root.openUrl(value);
    }

    Column {
        anchors.fill: parent

        // ------------------------------------------------------------------
        // Header
        // ------------------------------------------------------------------
        Item {
            width: parent.width
            height: 46

            Row {
                anchors.left: parent.left
                anchors.leftMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8

                M3IconBadge {
                    visible: Theme.m3Expressive
                    width: 26
                    height: 26
                    anchors.verticalCenter: parent.verticalCenter
                    glyph: "󰈈"
                    kinds: ["cookie", "flower", "clover", "daisy", "blob"]
                    cycleInterval: 4600
                    animate: Theme.m3Expressive && !Theme.motionOff
                    spinDuration: 38000
                    color: Theme.primaryContainer
                    line: Theme.withAlpha(Theme.primary, 0.35)
                    lineWidth: 1
                    iconColor: Theme.onPrimaryContainer
                    iconSize: 13
                    fontFamily: Theme.font
                    iconFont: Theme.iconFont
                    pixelArt: Theme.pixelIcons
                }

                PixelGlyph {
                    visible: !Theme.m3Expressive
                    glyph: "󰈈"
                    fontFamily: Theme.iconFont
                    pixelSize: 13
                    pixelIconSize: 22
                    pixelArt: Theme.pixelIcons
                    color: Theme.accent
                    anchors.verticalCenter: parent.verticalCenter
                }

                Text {
                    text: "PACKAGE DETAILS"
                    font.family: Theme.mono
                    font.pixelSize: 8
                    font.letterSpacing: 1.1
                    color: Theme.dim
                    anchors.verticalCenter: parent.verticalCenter
                }
            }

            Rectangle {
                id: closeButton
                width: 28
                height: 28
                radius: 8
                anchors.right: parent.right
                anchors.rightMargin: 13
                anchors.verticalCenter: parent.verticalCenter
                activeFocusOnTab: true
                color: closeArea.containsMouse || activeFocus ? Theme.hover : "transparent"

                PixelGlyph {
                    anchors.centerIn: parent
                    glyph: "󰅖"
                    fontFamily: Theme.iconFont
                    pixelSize: 13
                    pixelIconSize: 22
                    pixelArt: Theme.pixelIcons
                    color: closeArea.containsMouse || closeButton.activeFocus
                        ? Theme.text : Theme.subtext
                }

                MouseArea {
                    id: closeArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        SoundFX.button();
                        closeButton.forceActiveFocus(Qt.MouseFocusReason);
                        root.close();
                    }
                }

                Keys.onReturnPressed: {
                    event.accepted = true;
                    SoundFX.enter();
                    root.close();
                }
                Keys.onEnterPressed: {
                    event.accepted = true;
                    SoundFX.enter();
                    root.close();
                }
                Keys.onSpacePressed: {
                    event.accepted = true;
                    SoundFX.button();
                    root.close();
                }

                FocusRing {
                    focused: closeButton.activeFocus
                    baseRadius: closeButton.radius
                    ringColor: Theme.accent
                    m3Expressive: Theme.m3Expressive
                    ringInset: 0
                    pill: false
                }
            }
        }

        Rectangle {
            width: parent.width
            height: 1
            color: Theme.border
        }

        // ------------------------------------------------------------------
        // Scrolling body
        // ------------------------------------------------------------------
        Flickable {
            id: body

            width: parent.width
            height: parent.height - 46 - 1 - footer.height
            contentWidth: width
            contentHeight: bodyColumn.height + 26
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            Column {
                id: bodyColumn

                width: body.width
                spacing: 14

                // Hero
                Item {
                    width: parent.width
                    height: hero.height + 28

                    Row {
                        id: hero

                        x: 18
                        y: 18
                        width: parent.width - 36
                        spacing: 14

                        AppIcon {
                            width: 74
                            height: 74
                            size: 74
                            source: root.app.icon || root.app.iconUrl || ""
                            name: root.displayName
                            sourceKey: root.source
                            loading: root.loading
                        }

                        Column {
                            width: hero.width - 88
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 5

                            Row {
                                spacing: 6

                                SourceBadge { source: root.source }

                                Rectangle {
                                    visible: root.updateAvailable
                                    width: updateLabel.implicitWidth + 12
                                    height: 21
                                    radius: 10
                                    color: Theme.withAlpha(Theme.yellow, 0.14)
                                    border.width: 1
                                    border.color: Theme.withAlpha(Theme.yellow, 0.34)

                                    Text {
                                        id: updateLabel
                                        anchors.centerIn: parent
                                        text: "update available"
                                        font.family: Theme.mono
                                        font.pixelSize: 8
                                        color: Theme.yellow
                                    }
                                }

                                Rectangle {
                                    visible: root.installed && !root.updateAvailable
                                    width: installedLabel.implicitWidth + 12
                                    height: 21
                                    radius: 10
                                    color: Theme.withAlpha(Theme.green, 0.12)
                                    border.width: 1
                                    border.color: Theme.withAlpha(Theme.green, 0.3)

                                    Text {
                                        id: installedLabel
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
                                text: root.displayName
                                elide: Text.ElideRight
                                maximumLineCount: 2
                                wrapMode: Text.WordWrap
                                font.family: Theme.font
                                font.pixelSize: 18
                                font.weight: Font.DemiBold
                                color: Theme.text
                            }

                            Text {
                                width: parent.width
                                text: root.appId
                                elide: Text.ElideRight
                                font.family: Theme.mono
                                font.pixelSize: 9
                                color: Theme.dim
                            }
                        }
                    }
                }

                Rectangle {
                    x: 18
                    width: parent.width - 36
                    height: 1
                    color: Theme.border
                }

                // Summary
                Text {
                    x: 18
                    width: parent.width - 36
                    text: root.app.summary || ""
                    visible: text.length > 0
                    wrapMode: Text.WordWrap
                    font.family: Theme.font
                    font.pixelSize: 12
                    lineHeight: 1.25
                    color: Theme.subtext
                }

                // Description skeleton
                Column {
                    x: 18
                    width: parent.width - 36
                    spacing: 7
                    visible: root.loading

                    Shimmer { width: parent.width; height: 10; radius: 4 }
                    Shimmer { width: parent.width * 0.94; height: 10; radius: 4 }
                    Shimmer { width: parent.width * 0.72; height: 10; radius: 4 }
                }

                // Long description
                Text {
                    x: 18
                    width: parent.width - 36
                    visible: !root.loading && text.length > 0
                    text: {
                        const description = String(root.app.description || "");
                        const summary = String(root.app.summary || "");
                        if (description.trim() === summary.trim())
                            return "";
                        return description;
                    }
                    textFormat: Text.PlainText
                    wrapMode: Text.WordWrap
                    font.family: Theme.font
                    font.pixelSize: 10
                    lineHeight: 1.38
                    color: Theme.subtext
                }

                // Screenshots
                Column {
                    x: 18
                    width: parent.width - 36
                    spacing: 8
                    visible: root.shots.length > 0

                    Text {
                        text: "SCREENSHOTS"
                        font.family: Theme.mono
                        font.pixelSize: 8
                        font.letterSpacing: 1
                        color: Theme.dim
                    }

                    Flickable {
                        width: parent.width
                        height: 112
                        contentWidth: shotRow.width
                        contentHeight: height
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds

                        Row {
                            id: shotRow
                            spacing: 8

                            Repeater {
                                model: root.shots

                                delegate: Rectangle {
                                    required property var modelData

                                    width: 190
                                    height: 112
                                    radius: 9
                                    color: Theme.surfaceAlt
                                    border.width: 1
                                    border.color: Theme.border
                                    clip: true

                                    Image {
                                        anchors.fill: parent
                                        anchors.margins: 1
                                        source: String(modelData || "")
                                        asynchronous: true
                                        cache: false
                                        sourceSize.width: Math.max(1, Math.round(width))
                                        sourceSize.height: Math.max(1, Math.round(height))
                                        fillMode: Image.PreserveAspectCrop
                                    }
                                }
                            }
                        }
                    }
                }

                // Meta grid
                Column {
                    x: 18
                    width: parent.width - 36
                    spacing: 0
                    visible: root.metaRows.length > 0

                    Text {
                        text: "METADATA"
                        font.family: Theme.mono
                        font.pixelSize: 8
                        font.letterSpacing: 1
                        color: Theme.dim
                    }

                    Item { width: 1; height: 6 }

                    Repeater {
                        model: root.metaRows

                        delegate: Item {
                            required property var modelData
                            required property int index

                            width: bodyColumn.width - 36
                            height: Math.max(26, valueText.implicitHeight + 10)

                            Rectangle {
                                anchors.fill: parent
                                color: index % 2 === 0
                                    ? Theme.withAlpha(Theme.surfaceAlt, 0.34)
                                    : "transparent"
                                radius: 5
                            }

                            Text {
                                x: 8
                                width: parent.width * 0.36
                                anchors.verticalCenter: parent.verticalCenter
                                text: modelData.label
                                elide: Text.ElideRight
                                font.family: Theme.mono
                                font.pixelSize: 8
                                color: Theme.dim
                            }

                            Text {
                                id: valueText
                                x: parent.width * 0.37
                                width: parent.width * 0.63 - 8
                                anchors.verticalCenter: parent.verticalCenter
                                text: modelData.value
                                elide: Text.ElideRight
                                maximumLineCount: 2
                                wrapMode: Text.WrapAnywhere
                                font.family: Theme.mono
                                font.pixelSize: 9
                                color: Theme.text
                            }
                        }
                    }
                }

                // Homepage
                Item {
                    id: urlRow
                    x: 18
                    width: parent.width - 36
                    height: urlText.implicitHeight + 10
                    visible: String(root.app.url || "").length > 0
                    activeFocusOnTab: visible

                    Text {
                        id: urlText
                        width: parent.width
                        text: root.app.url || ""
                        elide: Text.ElideRight
                        font.family: Theme.mono
                        font.pixelSize: 9
                        color: urlArea.containsMouse || urlRow.activeFocus
                            ? Theme.accentAlt : Theme.accent
                    }

                    MouseArea {
                        id: urlArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            SoundFX.button();
                            root.openUrlExternally(root.app.url);
                        }
                    }

                    Keys.onReturnPressed: {
                        event.accepted = true;
                        SoundFX.enter();
                        root.openUrlExternally(root.app.url);
                    }
                    Keys.onEnterPressed: {
                        event.accepted = true;
                        SoundFX.enter();
                        root.openUrlExternally(root.app.url);
                    }
                    Keys.onSpacePressed: {
                        event.accepted = true;
                        SoundFX.button();
                        root.openUrlExternally(root.app.url);
                    }

                    FocusRing {
                        focused: urlRow.activeFocus
                        baseRadius: 6
                        ringColor: Theme.accent
                        m3Expressive: Theme.m3Expressive
                        ringInset: 0
                        pill: false
                    }
                }

                Item { width: 1; height: 8 }
            }
        }

        // ------------------------------------------------------------------
        // Footer actions
        // ------------------------------------------------------------------
        Item {
            id: footer

            width: parent.width
            height: 66

            Rectangle {
                anchors.fill: parent
                color: Theme.withAlpha(Theme.surfaceAlt, 0.44)
            }

            Rectangle {
                anchors.top: parent.top
                width: parent.width
                height: 1
                color: Theme.border
            }

            Row {
                anchors.left: parent.left
                anchors.leftMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8

                StoreButton {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.installed && (root.app.desktopId || root.source === "flathub")
                    label: "Launch"
                    icon: "󰐊"
                    primary: false
                    enabled: !root.busy
                    onClicked: root.launch()
                }

                StoreButton {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.updateAvailable
                    label: "Update"
                    icon: "󰚰"
                    primary: true
                    busy: root.busy
                    enabled: !root.busy
                    onClicked: root.update()
                }

                StoreButton {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: !root.installed
                    label: "Install"
                    icon: "󰄬"
                    primary: true
                    busy: root.busy
                    enabled: !root.busy && root.installable
                    onClicked: root.install()
                }
            }

            StoreButton {
                anchors.right: parent.right
                anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                visible: root.installed
                label: "Remove"
                icon: "󰆴"
                danger: true
                enabled: !root.busy && root.removable
                onClicked: root.remove()
            }

            Text {
                anchors.right: parent.right
                anchors.rightMargin: 18
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 7
                visible: !root.installed && !root.installable
                text: root.app.protected === true ? "Protected package"
                    : (root.source === "aur" ? "Install an AUR helper or base-devel"
                        : "Not installable")
                font.family: Theme.mono
                font.pixelSize: 8
                color: Theme.yellow
            }
        }
    }

    // Thin scroll indicator
    Rectangle {
        width: 3
        radius: 1.5
        color: Theme.withAlpha(Theme.accent, 0.4)
        visible: body.contentHeight > body.height + 1
        height: Math.max(24, body.height * body.height / Math.max(1, body.contentHeight))
        x: root.width - 5
        y: 47 + body.contentY * (body.height - height)
             / Math.max(1, body.contentHeight - body.height)
        opacity: body.moving || body.flicking ? 1 : 0.4
        Behavior on opacity { NumberAnimation { duration: Theme.motionFast } }
    }
}
