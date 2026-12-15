import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import "shared"

// Structured, readable view of hl.bind() statements. Shortcuts are presented
// in a virtualized ListView (bounded to the Settings viewport) so large
// keybinding sets never instantiate every row at once.
ListView {
    id: root

    property var app
    property int expandedBindIndex: -1

    readonly property var categories: [
        "APPLICATIONS & WINDOWS",
        "CAPTURE & UTILITIES",
        "NAVIGATION & WORKSPACES",
        "MEDIA & HARDWARE",
        "CUSTOM"
    ]

    function matchesFilter(bind) {
        const item = bind || {};
        const text = root.app.friendlyKey(item.bind || "") + " "
            + String(item.label || "") + " "
            + root.app.friendlyAction(item.command || "");
        return root.app.keyFilter.length === 0
            || text.toLowerCase().indexOf(root.app.keyFilter) !== -1;
    }

    // Flattened, category-sorted model. Recomputed only when the keybind list
    // or filter text changes; ListView instantiates just the visible window.
    readonly property var flatBinds: {
        const out = [];
        const binds = root.app.keybinds || [];
        for (let c = 0; c < root.categories.length; c++) {
            const category = root.categories[c];
            for (let i = 0; i < binds.length; i++) {
                const bind = binds[i];
                if (!bind || bind.removed) continue;
                if (!root.matchesFilter(bind)) continue;
                if (root.app.keybindCategory(bind) !== category) continue;
                out.push({
                    index: i,
                    bind: bind,
                    category: category
                });
            }
        }
        return out;
    }

    implicitHeight: root.app.pageViewportHeight
    height: root.app.pageViewportHeight
    clip: true
    spacing: 4
    cacheBuffer: 600
    boundsBehavior: Flickable.StopAtBounds
    model: root.flatBinds
    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

    section.property: "category"
    section.delegate: Item {
        width: ListView.view ? ListView.view.width : 0
        height: 38

        Text {
            anchors.left: parent.left
            anchors.leftMargin: 2
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 6
            text: section
            font.family: Theme.mono
            font.pixelSize: 10
            font.weight: Font.DemiBold
            color: Theme.dim
        }
    }

    delegate: ColumnLayout {
        id: bindRow

        required property var modelData
        readonly property int bindIndex: modelData.index
        readonly property var bindData: modelData.bind
        property bool expanded: root.expandedBindIndex === bindRow.bindIndex
        property string rawBind: bindRow.bindData.bind
        property string rawCommand: bindRow.bindData.command
        property string rawLabel: bindRow.bindData.label || ""
        readonly property string flags: root.app.bindFlags(bindRow.bindData)

        width: ListView.view ? ListView.view.width : 0
        height: implicitHeight
        spacing: 4

        // ---- Readable summary ---------------------------------
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 30
            radius: Theme.controlRadius
            color: bindRow.expanded ? Theme.active
                : (summaryMouse.containsMouse ? Theme.hover : Theme.bg)
            border.width: 1
            border.color: bindRow.expanded ? Theme.accent : Theme.border

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 8
                spacing: 10

                Text {
                    Layout.preferredWidth: 200
                    text: root.app.friendlyKey(bindRow.rawBind)
                    font.family: Theme.mono
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                    color: Theme.accentSoft
                    elide: Text.ElideRight
                }

                Text {
                    text: "→"
                    font.family: Theme.mono
                    font.pixelSize: 11
                    color: Theme.dim
                }

                Text {
                    Layout.fillWidth: true
                    text: bindRow.rawLabel || root.app.friendlyAction(bindRow.rawCommand)
                    font.family: Theme.mono
                    font.pixelSize: 11
                    color: Theme.text
                    elide: Text.ElideRight
                }

                Text {
                    visible: bindRow.flags.length > 0
                    text: "[" + bindRow.flags + "]"
                    font.family: Theme.mono
                    font.pixelSize: 9
                    color: Theme.dim
                    elide: Text.ElideRight
                    maximumLineCount: 1
                }

                Text {
                    text: bindRow.expanded ? "⌄" : "›"
                    font.family: Theme.mono
                    font.pixelSize: 13
                    color: Theme.subtext
                }
            }

            MouseArea {
                id: summaryMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.expandedBindIndex = bindRow.expanded
                    ? -1 : bindRow.bindIndex
            }
        }

        // ---- Three-parameter editor (lazy while collapsed) -----------
        Loader {
            id: editorLoader

            Layout.fillWidth: true
            Layout.preferredHeight: bindRow.expanded && item
                ? item.implicitHeight + 8 : 0
            active: bindRow.expanded
            visible: bindRow.expanded
            sourceComponent: Component {
                ColumnLayout {
                    id: editorInner
                    width: editorLoader.width
                    spacing: 6

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        ColumnLayout {
                            Layout.preferredWidth: 190
                            spacing: 2

                            Text {
                                text: "BIND"
                                font.family: Theme.mono
                                font.pixelSize: 8
                                color: Theme.dim
                            }

                            KeyCapture {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 26
                                app: root.app
                                label: root.app.friendlyKey(bindRow.rawBind)
                                onCaptured: function (expression) {
                                    root.app.setKeybind(bindRow.bindIndex, "bind", expression);
                                    bindRow.rawBind = expression;
                                }
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2

                            Text {
                                text: "COMMAND"
                                font.family: Theme.mono
                                font.pixelSize: 8
                                color: Theme.dim
                            }

                            TextField {
                                id: commandField
                                TypingFeedback {
                                    anchors.fill: parent
                                    z: 20
                                    input: commandField
                                    container: commandField
                                    accentColor: Theme.accent
                                    placeholderColor: Theme.dim
                                    cornerRadius: Theme.controlRadius
                                    m3Expressive: Theme.m3Expressive
                                    reducedMotion: Theme.reducedMotion
                                    performanceMode: Theme.performanceMode
                                }
                                Layout.fillWidth: true
                                Layout.preferredHeight: 26
                                text: bindRow.rawCommand
                                color: Theme.text
                                font.family: Theme.mono
                                font.pixelSize: 10
                                selectByMouse: true
                                leftPadding: 14
                                rightPadding: 14
                                background: Rectangle {
                                    color: Theme.bg
                                    radius: Theme.controlRadius
                                    border.width: 1
                                    border.color: commandField.activeFocus ? Theme.accent : Theme.border
                                }
                                onTextEdited: {
                                    bindRow.rawCommand = text;
                                    root.app.setKeybind(bindRow.bindIndex, "command", text);
                                }
                            }
                        }

                        ColumnLayout {
                            Layout.preferredWidth: 190
                            spacing: 2

                            Text {
                                text: "LABEL"
                                font.family: Theme.mono
                                font.pixelSize: 8
                                color: Theme.dim
                            }

                            TextField {
                                id: labelField
                                TypingFeedback {
                                    anchors.fill: parent
                                    z: 20
                                    input: labelField
                                    container: labelField
                                    accentColor: Theme.accent
                                    placeholderColor: Theme.dim
                                    placeholderText: "description…"
                                    cornerRadius: Theme.controlRadius
                                    m3Expressive: Theme.m3Expressive
                                    reducedMotion: Theme.reducedMotion
                                    performanceMode: Theme.performanceMode
                                }
                                Layout.fillWidth: true
                                Layout.preferredHeight: 26
                                text: bindRow.rawLabel
                                color: Theme.text
                                font.family: Theme.mono
                                font.pixelSize: 10
                                selectByMouse: true
                                leftPadding: 14
                                rightPadding: 14
                                background: Rectangle {
                                    color: Theme.bg
                                    radius: Theme.controlRadius
                                    border.width: 1
                                    border.color: labelField.activeFocus ? Theme.accent : Theme.border
                                }
                                onTextEdited: {
                                    bindRow.rawLabel = text;
                                    root.app.setKeybind(bindRow.bindIndex, "label", text);
                                }
                            }
                        }

                        SettingsButton {
                            icon: "󰅖"
                            danger: true
                            Layout.alignment: Qt.AlignBottom
                            onClicked: {
                                root.expandedBindIndex = -1;
                                root.app.removeKeybind(bindRow.bindIndex);
                            }
                        }
                    }
                }
            }
        }
    }

    header: Item {
        width: root.width
        height: headerColumn.implicitHeight + 10

        ColumnLayout {
            id: headerColumn
            width: parent.width
            spacing: 14

            Text {
                text: "Keybindings"
                font.family: Theme.mono
                font.pixelSize: 18
                font.weight: Font.DemiBold
                color: Theme.text
            }

            SettingLabel {
                text: "Shortcuts are grouped by category. Each has a bind, a command and a label. Click a bind to record keys; Esc cancels. Labels appear in Hyprland as bind descriptions."
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                TextField {
                    id: search
                    TypingFeedback {
                        anchors.fill: parent
                        z: 20
                        input: search
                        container: search
                        accentColor: Theme.accent
                        placeholderColor: Theme.dim
                        placeholderText: "filter shortcuts…"
                        cornerRadius: Theme.controlRadius
                        m3Expressive: Theme.m3Expressive
                        reducedMotion: Theme.reducedMotion
                        performanceMode: Theme.performanceMode
                    }
                    Layout.fillWidth: true
                    Layout.preferredHeight: 28
                    color: Theme.text
                    font.family: Theme.mono
                    font.pixelSize: 10
                    selectByMouse: true
                    leftPadding: 14
                    rightPadding: 14
                    background: Rectangle {
                        color: Theme.bg
                        radius: Theme.controlRadius
                        border.width: 1
                        border.color: search.activeFocus ? Theme.accent : Theme.border
                    }
                    onTextChanged: root.app.keyFilter = text.trim().toLowerCase()
                }

                Text {
                    text: root.app.keybinds.length + " shortcuts"
                    font.family: Theme.mono
                    font.pixelSize: 10
                    color: Theme.dim
                }
            }
        }
    }

    footer: Item {
        width: root.width
        height: footerRow.implicitHeight + 8

        RowLayout {
            id: footerRow
            width: parent.width
            spacing: 10

            SettingsButton {
                icon: "󰉋"
                text: "Open config folder"
                onClicked: root.app.openHyprFolder()
            }

            Item { Layout.fillWidth: true }

            Text {
                text: "hyprland/keybindings.lua"
                font.family: Theme.mono
                font.pixelSize: 10
                color: Theme.dim
            }
        }
    }
}
