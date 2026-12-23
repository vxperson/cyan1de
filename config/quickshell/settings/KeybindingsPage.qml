import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import "shared"

// Structured, readable view of hl.bind() statements. Shortcuts are presented
// in a virtualized ListView (bounded to the Settings viewport) so large
// keybinding sets never instantiate every row at once.
Item {
    id: root

    focus: false

    property var app
    property int expandedBindIndex: -1
    property int currentRow: -1

    function focusFilter() {
        search.forceActiveFocus(Qt.TabFocusReason);
        search.selectAll();
    }

    function clearFilter() {
        if (search.text.length > 0)
            search.text = "";
        if (root.app && root.app.keyFilter.length > 0)
            root.app.keyFilter = "";
        root.currentRow = -1;
    }

    function focusRow(index) {
        const count = root.flatBinds.length;
        if (count === 0)
            return false;
        const next = Math.max(0, Math.min(count - 1, index));
        root.currentRow = next;
        listView.positionViewAtIndex(next, ListView.Contain);
        Qt.callLater(function () {
            const item = listView.itemAtIndex(next);
            if (item && typeof item.focusRow === "function")
                item.focusRow();
        });
        return true;
    }

    function moveRow(delta) {
        if (root.flatBinds.length === 0)
            return false;
        if (root.currentRow < 0)
            return root.focusRow(delta > 0 ? 0 : root.flatBinds.length - 1);
        return root.focusRow(root.currentRow + delta);
    }

    function activateRow(index) {
        const entry = root.flatBinds[index];
        if (!entry)
            return;
        root.currentRow = index;
        root.expandedBindIndex = root.expandedBindIndex === entry.index
            ? -1 : entry.index;
    }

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

    implicitWidth: 1
    implicitHeight: root.app.pageViewportHeight
    height: root.app.pageViewportHeight

    ColumnLayout {
        id: pageColumn
        anchors.fill: parent
        spacing: 0

        // Static header: the filter TextField lives outside the ListView so
        // filtering the model can never destroy/recreate the focused input.
        Item {
            id: headerBox
            Layout.fillWidth: true
            implicitHeight: headerColumn.implicitHeight + 24
            height: implicitHeight

            ColumnLayout {
                id: headerColumn
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                anchors.topMargin: 4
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
                        Layout.preferredHeight: 30
                        color: Theme.text
                        font.family: Theme.mono
                        font.pixelSize: 10
                        selectByMouse: true
                        activeFocusOnTab: true
                        leftPadding: 16
                        rightPadding: 16
                        background: Rectangle {
                            color: Theme.bg
                            radius: Theme.controlRadius
                            border.width: 1
                            border.color: search.activeFocus ? Theme.accent : Theme.border
                        }
                        onTextChanged: {
                            const next = text.trim().toLowerCase();
                            if (root.app.keyFilter !== next)
                                root.app.keyFilter = next;
                            if (root.currentRow >= root.flatBinds.length)
                                root.currentRow = -1;
                        }
                        Keys.onDownPressed: function (event) {
                            root.moveRow(1);
                            event.accepted = true;
                        }
                        Keys.onUpPressed: function (event) {
                            root.moveRow(-1);
                            event.accepted = true;
                        }
                        Keys.onPressed: function (event) {
                            if (event.key === Qt.Key_PageDown) {
                                root.moveRow(6);
                                event.accepted = true;
                            } else if (event.key === Qt.Key_PageUp) {
                                root.moveRow(-6);
                                event.accepted = true;
                            }
                        }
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

        ListView {
            id: listView

            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            // Never let focusing/re-filtering the list steal keyboard focus from
            // the static filter field above.
            focus: false
            activeFocusOnTab: false
            currentIndex: -1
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
                    anchors.leftMargin: 10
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
                required property int index
                readonly property int bindIndex: modelData.index
                function focusRow() {
                    bindSummary.forceActiveFocus(Qt.TabFocusReason);
                }
                function rowKey(event) {
                    const count = root.flatBinds.length;
                    const plain = !(event.modifiers & (Qt.ControlModifier
                        | Qt.AltModifier | Qt.MetaModifier));
                    let key = event.key;
                    if (plain && key === Qt.Key_J) key = Qt.Key_Down;
                    else if (plain && key === Qt.Key_K) key = Qt.Key_Up;
                    else if (plain && key === Qt.Key_H) key = Qt.Key_Left;
                    else if (plain && key === Qt.Key_L) key = Qt.Key_Right;

                    if (key === Qt.Key_Up) {
                        root.moveRow(-1);
                        return true;
                    }
                    if (key === Qt.Key_Down) {
                        root.moveRow(1);
                        return true;
                    }
                    if (event.key === Qt.Key_PageUp) {
                        root.moveRow(-6);
                        return true;
                    }
                    if (event.key === Qt.Key_PageDown) {
                        root.moveRow(6);
                        return true;
                    }
                    if (event.key === Qt.Key_Home) {
                        root.focusRow(0);
                        return true;
                    }
                    if (event.key === Qt.Key_End) {
                        root.focusRow(count - 1);
                        return true;
                    }
                    if (key === Qt.Key_Left) {
                        if (root.expandedBindIndex === bindRow.bindIndex)
                            root.expandedBindIndex = -1;
                        return true;
                    }
                    if (key === Qt.Key_Right) {
                        root.expandedBindIndex = bindRow.bindIndex;
                        return true;
                    }
                    if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter
                            || event.key === Qt.Key_Space) {
                        SoundFX.tab();
                        root.activateRow(bindRow.index);
                        return true;
                    }
                    return false;
                }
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
                    id: bindSummary
                    Layout.fillWidth: true
                    Layout.leftMargin: 10
                    Layout.rightMargin: 10
                    implicitHeight: 30
                    radius: Theme.controlRadius
                    activeFocusOnTab: true
                    color: bindSummary.activeFocus
                        ? (bindRow.expanded ? Theme.active : Theme.hover)
                        : (bindRow.expanded ? Theme.active
                            : (summaryMouse.containsMouse ? Theme.hover : Theme.bg))
                    border.width: bindSummary.activeFocus ? 2 : 1
                    border.color: bindSummary.activeFocus
                        ? Theme.accent
                        : (bindRow.expanded ? Theme.accent : Theme.border)
                    Keys.onPressed: function (event) {
                        if (bindRow.rowKey(event))
                            event.accepted = true;
                    }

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
                        onClicked: {
                            SoundFX.tab();
                            bindSummary.forceActiveFocus(Qt.MouseFocusReason);
                            root.activateRow(bindRow.index);
                        }
                    }
                }

                // ---- Three-parameter editor (lazy while collapsed) -----------
                Loader {
                    id: editorLoader

                    Layout.fillWidth: true
                    Layout.leftMargin: 10
                    Layout.rightMargin: 10
                    Layout.preferredHeight: bindRow.expanded && item
                        ? item.implicitHeight + 14 : 0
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
                                        Layout.preferredHeight: 28
                                        text: bindRow.rawCommand
                                        color: Theme.text
                                        font.family: Theme.mono
                                        font.pixelSize: 10
                                        selectByMouse: true
                                        activeFocusOnTab: true
                                        leftPadding: 15
                                        rightPadding: 15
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
                                        Layout.preferredHeight: 28
                                        text: bindRow.rawLabel
                                        color: Theme.text
                                        font.family: Theme.mono
                                        font.pixelSize: 10
                                        selectByMouse: true
                                        activeFocusOnTab: true
                                        leftPadding: 15
                                        rightPadding: 15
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

        }

        Item {
            id: footerBox
            Layout.fillWidth: true
            implicitHeight: footerRow.implicitHeight + 14
            height: implicitHeight

            RowLayout {
                id: footerRow
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                anchors.topMargin: 2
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
}
