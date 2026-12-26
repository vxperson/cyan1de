import QtQuick
import QtQuick.Layouts
import "shared"

// Quickshell appearance controls with a live, draggable pill preview.
ColumnLayout {
    id: root

    property var app
    property string section: "panel"

    // Visited appearance sections stay cached while BarPage is alive; closing
    // Settings destroys BarPage and releases the whole pool.
    readonly property var sectionOrder: [
        "style", "themes", "cursor", "panel", "wallpaper", "fonts"
    ]
    property int loadedSectionMask: 0
    function sectionBit(name) {
        const i = root.sectionOrder.indexOf(name);
        return i >= 0 ? (1 << i) : 0;
    }
    function markSection(name) {
        const bit = root.sectionBit(name);
        if (bit && (root.loadedSectionMask & bit) === 0)
            root.loadedSectionMask = root.loadedSectionMask | bit;
    }
    onSectionChanged: root.markSection(root.section)
    Component.onCompleted: root.markSection(root.section)

    readonly property var sectionHints: ({
        panel: "Layout, elements and the live drag preview.",
        style: "Theme mode, panel colours and sizing.",
        themes: "Save and reload complete appearance presets.",
        cursor: "Pointer theme and size, applied instantly.",
        wallpaper: "Choose the wallpaper and how it fills the screen.",
        fonts: "Material 3 Expressive style, font switcher and .ttf drag-and-drop."
    })

    // Displays offered by the panel placement controls. The saved value is
    // kept selectable even when that display is temporarily unplugged.
    readonly property var panelDisplayOptions: {
        const list = ["all"];
        for (let i = 0; i < root.app.monitorCount; i++) {
            const mon = root.app.monitorAt(i);
            if (mon && mon.name && list.indexOf(mon.name) < 0)
                list.push(mon.name);
        }
        if (root.app.barDisplay !== "all" &&
            list.indexOf(root.app.barDisplay) < 0)
            list.push(root.app.barDisplay);
        return list;
    }
    readonly property var panelDisplayLabels: {
        const labels = { "all": "All displays" };
        for (let i = 1; i < root.panelDisplayOptions.length; i++)
            labels[root.panelDisplayOptions[i]] = root.panelDisplayOptions[i];
        return labels;
    }

    spacing: 14

    SettingLabel {
        text: String(root.sectionHints[root.section] || "")
        wrapMode: Text.WordWrap
        Layout.fillWidth: true
    }


    Loader {
        Layout.fillWidth: true
        active: (root.loadedSectionMask & 1) !== 0
            || root.section === "style"
        visible: root.section === "style"
        asynchronous: true
        sourceComponent: Component {
            ColumnLayout {
                spacing: 14
                    SectionCard {
                        Layout.fillWidth: true
                        visible: root.section === "style"
                        title: "STYLE"
                        subtitle: "The accent colour also themes GTK, libadwaita and Qt applications."

                        ToggleRow {
                            Layout.fillWidth: true
                            label: "Light mode"
                            hint: "Quickshell, GTK and Qt"
                            checked: root.app.themeMode === "light"
                            onToggled: value => root.app.setThemeMode(value ? "light" : "dark")
                        }
                    }


                    Rectangle {
                        Layout.fillWidth: true
                        visible: root.section === "style"
                        implicitHeight: colorsColumn.implicitHeight + 28
                        radius: Theme.panelRadius
                        color: Theme.surfaceAlt
                        border.width: 1
                        border.color: Theme.border

                        ColumnLayout {
                            id: colorsColumn
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 14
                            spacing: 10

                            Text {
                                text: "COLOURS"
                                font.family: Theme.mono
                                font.pixelSize: 10
                                font.weight: Font.DemiBold
                                color: Theme.dim
                            }

                            SettingsButton {
                                Layout.fillWidth: true
                                icon: "󰈺"
                                text: "Use wallpaper colors"
                                tooltip: root.app.uiStyle === "m3_expressive"
                                    ? "Average the wallpaper and use it as the M3 Expressive accent"
                                    : "Average the current wallpaper and tint every Quickshell color"
                                enabled: root.app.resolvedWallpaperPath.length > 0
                                onClicked: root.app.applyWallpaperColors()
                            }

                            ColorField {
                                Layout.fillWidth: true
                                app: root.app
                                label: "Accent"
                                tooltip: "Accent drives the M3 Expressive palette, surfaces and derived text color."
                                value: root.app.barAccent
                                onEdited: value => root.app.setAccent(value)
                            }

                            ColorField {
                                Layout.fillWidth: true
                                app: root.app
                                label: "Font color"
                                enabled: root.app.uiStyle !== "m3_expressive"
                                tooltip: root.app.uiStyle === "m3_expressive"
                                    ? "Derived automatically from Accent for contrast in M3 Expressive."
                                    : "Text colour used across Quickshell surfaces."
                                value: root.app.barText
                                onEdited: value => { root.app.barText = value; root.app.queueSave() }
                            }

                            ColorField {
                                Layout.fillWidth: true
                                app: root.app
                                label: "Popup surface"
                                enabled: root.app.uiStyle !== "m3_expressive"
                                tooltip: root.app.uiStyle === "m3_expressive"
                                    ? "Tonal surfaces are derived from Accent in M3 Expressive."
                                    : "Surface colour of the calendar, notifications and popups."
                                value: root.app.barSurface
                                onEdited: value => root.app.setBarColor("surface", value)
                            }

                            ColorField {
                                Layout.fillWidth: true
                                app: root.app
                                label: "Background"
                                enabled: root.app.uiStyle !== "m3_expressive"
                                tooltip: root.app.uiStyle === "m3_expressive"
                                    ? "Tonal containers are derived from Accent in M3 Expressive."
                                    : "Background colour of the panel pills."
                                value: root.app.barPill
                                onEdited: value => root.app.setBarColor("pill", value)
                            }

                            ColorField {
                                Layout.fillWidth: true
                                app: root.app
                                label: "Border"
                                enabled: root.app.uiStyle !== "m3_expressive"
                                tooltip: root.app.uiStyle === "m3_expressive"
                                    ? "Outline and border tones are derived from Accent in M3 Expressive."
                                    : "Outline colour for panels, cards and popups."
                                value: root.app.barPillBorder
                                onEdited: value => { root.app.barPillBorder = value; root.app.queueSave() }
                            }
                        }
                    }

                    // ---- Geometry -----------------------------------------------------

                    Rectangle {
                        Layout.fillWidth: true
                        visible: root.section === "style"
                        implicitHeight: geometryColumn.implicitHeight + 28
                        radius: Theme.panelRadius
                        color: Theme.surfaceAlt
                        border.width: 1
                        border.color: Theme.border

                        ColumnLayout {
                            id: geometryColumn
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: 14
                            spacing: 10

                            Text {
                                text: "GEOMETRY"
                                font.family: Theme.mono
                                font.pixelSize: 10
                                font.weight: Font.DemiBold
                                color: Theme.dim
                            }

                            SliderField {
                                Layout.fillWidth: true
                                label: "Panel height"
                                from: 30
                                to: 56
                                value: root.app.barPanelHeight
                                suffix: "px"
                                onMoved: value => { root.app.barPanelHeight = Math.round(value); root.app.queueSave() }
                            }

                            SliderField {
                                Layout.fillWidth: true
                                label: "Corner radius"
                                enabled: root.app.uiStyle !== "m3_expressive"
                                tooltip: root.app.uiStyle === "m3_expressive"
                                    ? "Corner radius is locked while M3 Expressive is active. Switch to Default to adjust it."
                                    : "Roundness of the bar and popup pills."
                                from: 0
                                to: 18
                                value: root.app.barPillRadius
                                suffix: "px"
                                onMoved: value => {
                                    if (root.app.uiStyle === "m3_expressive")
                                        return;
                                    root.app.barPillRadius = Math.round(value);
                                    root.app.queueSave();
                                }
                            }

                            SliderField {
                                Layout.fillWidth: true
                                label: "Side margin"
                                from: 0
                                to: 24
                                value: root.app.barSideMargin
                                suffix: "px"
                                onMoved: value => { root.app.barSideMargin = Math.round(value); root.app.queueSave() }
                            }

                            SliderField {
                                Layout.fillWidth: true
                                label: "Text size"
                                from: 9
                                to: 15
                                value: root.app.barFontSize
                                suffix: "px"
                                onMoved: value => { root.app.barFontSize = Math.round(value); root.app.queueSave() }
                            }

                            SliderField {
                                Layout.fillWidth: true
                                label: "Icon size"
                                from: 11
                                to: 20
                                value: root.app.barIconSize
                                suffix: "px"
                                onMoved: value => { root.app.barIconSize = Math.round(value); root.app.queueSave() }
                            }

                            SliderField {
                                Layout.fillWidth: true
                                label: "Pill opacity"
                                from: 0.3
                                to: 1.0
                                stepSize: 0.05
                                decimals: 2
                                value: root.app.barPillOpacity
                                onMoved: value => { root.app.barPillOpacity = value; root.app.queueSave() }
                            }
                        }
                    }

            }
        }
    }

    Loader {
        Layout.fillWidth: true
        active: (root.loadedSectionMask & 2) !== 0
            || root.section === "themes"
        visible: root.section === "themes"
        asynchronous: true
        sourceComponent: Component {
                SectionCard {
                    Layout.fillWidth: true
                    visible: root.section === "themes"
                    title: "THEMES"
                    subtitle: "Save the current Quickshell appearance and Hyprland window styling, then load it back in one click."

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        TextFieldRow {
                            Layout.fillWidth: true
                            label: "Save as"
                            labelWidth: 90
                            placeholder: "Theme name"
                            value: root.app.newThemeName
                            onEdited: value => root.app.newThemeName = value
                        }

                        SettingsButton {
                            text: "Save"
                            primary: true
                            enabled: root.app.newThemeName.trim().length > 0
                            tooltip: "Save current appearance and window settings"
                            onClicked: root.app.saveTheme(root.app.newThemeName)
                        }
                    }

                    GridLayout {
                        Layout.fillWidth: true
                        columns: 4
                        rowSpacing: 10
                        columnSpacing: 10

                        Repeater {
                            model: root.app.themeNames

                            Rectangle {
                                id: themeCard
                                required property var modelData
                                required property int index
                                Layout.preferredWidth: 132
                                Layout.preferredHeight: 132
                                radius: Theme.panelRadius
                                color: Theme.surface
                                activeFocusOnTab: true
                                border.width: themeCard.activeFocus ? 2 : 1
                                border.color: themeCard.activeFocus || mouse.containsMouse
                                    ? Theme.accent : Theme.border

                                function focusTheme(delta) {
                                    const count = root.app.themeNames.length;
                                    if (count === 0)
                                        return;
                                    const next = Math.max(0,
                                        Math.min(count - 1, index + delta));
                                    Qt.callLater(function () {
                                        const parentItem = themeCard.parent;
                                        if (!parentItem)
                                            return;
                                        for (let i = 0; i < parentItem.children.length; i++) {
                                            const c = parentItem.children[i];
                                            if (c && c.index === next && c.forceActiveFocus) {
                                                c.forceActiveFocus(Qt.TabFocusReason);
                                                return;
                                            }
                                        }
                                    });
                                }

                                Keys.onPressed: function (event) {
                                    if (event.key === Qt.Key_Left) {
                                        focusTheme(-1);
                                        event.accepted = true;
                                    } else if (event.key === Qt.Key_Right) {
                                        focusTheme(1);
                                        event.accepted = true;
                                    } else if (event.key === Qt.Key_Up) {
                                        focusTheme(-4);
                                        event.accepted = true;
                                    } else if (event.key === Qt.Key_Down) {
                                        focusTheme(4);
                                        event.accepted = true;
                                    } else if (event.key === Qt.Key_Return
                                            || event.key === Qt.Key_Enter
                                            || event.key === Qt.Key_Space) {
                                        SoundFX.radio();
                                        root.app.selectedTheme = modelData;
                                        root.app.loadTheme(modelData);
                                        event.accepted = true;
                                    }
                                }

                                FocusRing {
                                    focused: themeCard.activeFocus
                                    baseRadius: themeCard.radius
                                    ringColor: Theme.accent
                                    m3Expressive: Theme.m3Expressive
                                    ringInset: 0
                                    pill: false
                                }

                                ColumnLayout {
                                    anchors.fill: parent
                                    anchors.margins: 10
                                    spacing: 6

                                    Text {
                                        Layout.fillWidth: true
                                        text: modelData
                                        font.family: Theme.mono
                                        font.pixelSize: 11
                                        font.weight: Font.DemiBold
                                        color: Theme.text
                                        elide: Text.ElideRight
                                        maximumLineCount: 2
                                    }

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 4

                                        Rectangle {
                                            Layout.preferredWidth: 24
                                            Layout.preferredHeight: 24
                                            radius: Theme.controlRadius
                                            color: root.app.themePreviews[modelData]
                                                ? root.app.themePreviews[modelData].accent : Theme.accent
                                            border.width: 1
                                            border.color: Theme.border
                                        }

                                        Rectangle {
                                            Layout.preferredWidth: 24
                                            Layout.preferredHeight: 24
                                            radius: Theme.controlRadius
                                            color: root.app.themePreviews[modelData]
                                                ? root.app.themePreviews[modelData].surface : Theme.surfaceAlt
                                            border.width: 1
                                            border.color: Theme.border
                                        }

                                        Rectangle {
                                            Layout.preferredWidth: 24
                                            Layout.preferredHeight: 24
                                            radius: Theme.controlRadius
                                            color: root.app.themePreviews[modelData]
                                                ? root.app.themePreviews[modelData].pill : Theme.bg
                                            border.width: 1
                                            border.color: Theme.border
                                        }

                                        Rectangle {
                                            Layout.preferredWidth: 24
                                            Layout.preferredHeight: 24
                                            radius: Theme.controlRadius
                                            color: root.app.themePreviews[modelData]
                                                ? root.app.themePreviews[modelData].border1 : Theme.accentAlt
                                            border.width: 1
                                            border.color: Theme.border
                                        }
                                    }

                                    Item { Layout.fillHeight: true }

                                    Text {
                                        Layout.fillWidth: true
                                        text: "Click to load"
                                        font.family: Theme.mono
                                        font.pixelSize: 9
                                        color: Theme.dim
                                    }
                                }

                                Rectangle {
                                    z: 2
                                    anchors.top: parent.top
                                    anchors.right: parent.right
                                    anchors.margins: 6
                                    width: 18
                                    height: 18
                                    radius: Theme.controlRadius
                                    activeFocusOnTab: true
                                    color: clearMouse.containsMouse || activeFocus
                                        ? Theme.hover : Theme.surfaceAlt
                                    border.width: activeFocus ? 1.5 : 1
                                    border.color: activeFocus
                                        ? Theme.accent : Theme.border
                                    property bool keyboardFocused: false

                                    PixelGlyph {
                                        anchors.centerIn: parent
                                        glyph: "✕"
                                        fontFamily: Theme.iconFont
                                        pixelSize: 9
                                        pixelIconSize: 14
                                        pixelArt: Theme.pixelIcons
                                        color: clearMouse.containsMouse ? Theme.red : Theme.dim
                                    }

                                    MouseArea {
                                        id: clearMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            SoundFX.button();
                                            root.app.deleteTheme(modelData);
                                        }
                                    }

                                    function keyboardActivate() {
                                        SoundFX.enter();
                                        root.app.deleteTheme(modelData);
                                    }
                                    Keys.onReturnPressed: {
                                        event.accepted = true;
                                        SoundFX.enter();
                                        root.app.deleteTheme(modelData);
                                    }
                                    Keys.onSpacePressed: {
                                        event.accepted = true;
                                        SoundFX.button();
                                        root.app.deleteTheme(modelData);
                                    }
                                }

                                MouseArea {
                                    id: mouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        SoundFX.radio();
                                        themeCard.forceActiveFocus(Qt.MouseFocusReason);
                                        root.app.selectedTheme = modelData;
                                        root.app.loadTheme(modelData);
                                    }
                                }
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            Layout.columnSpan: 4
                            visible: root.app.themeNames.length === 0
                            text: "No saved themes yet — enter a name above and press Save."
                            font.family: Theme.mono
                            font.pixelSize: 9
                            color: Theme.dim
                            wrapMode: Text.WordWrap
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        text: "Themes are stored in ~/.config/quickshell/themes.json. Loading also presses Apply so Hyprland window styling takes effect."
                        font.family: Theme.mono
                        font.pixelSize: 9
                        color: Theme.dim
                        wrapMode: Text.WordWrap
                    }
                }

        }
    }

    Loader {
        Layout.fillWidth: true
        active: (root.loadedSectionMask & 4) !== 0
            || root.section === "cursor"
        visible: root.section === "cursor"
        asynchronous: true
        sourceComponent: Component {
                SectionCard {
                    Layout.fillWidth: true
                    visible: root.section === "cursor"
                    title: "CURSOR"
                    subtitle: "Pointer theme and size apply immediately. Press Apply to write them into Hyprland's environment."

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        SettingLabel {
                            Layout.preferredWidth: 150
                            text: "Theme"
                        }

                        OptionCombo {
                            options: root.app.cursorThemeOptions
                            labels: root.app.cursorThemeLabels
                            selected: root.app.cursorTheme
                            onPicked: value => root.app.setCursorTheme(value)
                        }

                        SettingsButton {
                            text: "Rescan"
                            tooltip: "Look for installed cursor themes again"
                            onClicked: root.app.scanCursors(true)
                        }

                        Item { Layout.fillWidth: true }
                    }

                    SliderField {
                        Layout.fillWidth: true
                        label: "Pointer size"
                        from: 12
                        to: 64
                        stepSize: 2
                        value: root.app.cursorSize
                        suffix: "px"
                        onMoved: value => root.app.setCursorSize(Math.round(value))
                    }

                    Text {
                        Layout.fillWidth: true
                        text: "Some Qt apps pick up a new Xcursor theme only after they restart."
                        font.family: Theme.mono
                        font.pixelSize: 9
                        color: Theme.dim
                        wrapMode: Text.WordWrap
                    }
                }

        }
    }

    Loader {
        Layout.fillWidth: true
        active: (root.loadedSectionMask & 8) !== 0
            || root.section === "panel"
        visible: root.section === "panel"
        asynchronous: true
        sourceComponent: Component {
            ColumnLayout {
                spacing: 14
                    SectionCard {
                        Layout.fillWidth: true
                        visible: root.section === "panel"
                        title: "PANEL"
                        subtitle: "Choose how the bar is arranged, which screen edge it sits on, and where it appears."

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10

                            SettingLabel {
                                Layout.preferredWidth: 150
                                text: "Layout"
                                tooltipText: "Panel layout: floating pills, unified, wrap, corners or island."
                            }

                            OptionCombo {
                                options: root.app.barLayoutOptions
                                labels: root.app.barLayoutLabels
                                selected: root.app.barLayout
                                tooltip: "Panel layout: floating pills, unified, wrap, corners or island."
                                onPicked: value => { root.app.barLayout = value; root.app.queueManaged() }
                            }

                            RowLayout {
                                visible: root.app.barUnifiedLayout
                                spacing: 4

                                SettingLabel {
                                    Layout.alignment: Qt.AlignVCenter
                                    text: "Encapsulate sections"
                                    tooltipText: "Draw a separate pill backplate around each section in unified layouts."
                                }

                                ToggleRow {
                                    Layout.alignment: Qt.AlignVCenter
                                    Layout.preferredWidth: 44
                                    Layout.preferredHeight: 24
                                    label: ""
                                    labelWidth: 0
                                    checked: root.app.barEncapsulateSections
                                    tooltip: "Draw a separate pill backplate around each section in unified layouts."
                                    onToggled: value => {
                                        root.app.barEncapsulateSections = value;
                                        root.app.queueSave();
                                    }
                                }
                            }

                            Item { Layout.fillWidth: true }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10

                            SettingLabel {
                                Layout.preferredWidth: 150
                                text: "Edge"
                            }

                            OptionCombo {
                                options: root.app.barEdgeOptions
                                labels: root.app.barEdgeLabels
                                selected: root.app.barEdge
                                onPicked: value => { root.app.barEdge = value; root.app.queueManaged() }
                            }

                            Item { Layout.fillWidth: true }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10

                            SettingLabel {
                                Layout.preferredWidth: 150
                                text: "Display"
                            }

                            OptionCombo {
                                options: root.panelDisplayOptions
                                labels: root.panelDisplayLabels
                                selected: root.app.barDisplay
                                onPicked: value => { root.app.barDisplay = value; root.app.queueManaged() }
                            }

                            Item { Layout.fillWidth: true }
                        }
                    }


                    SectionCard {
                        Layout.fillWidth: true
                        visible: root.section === "panel"
                        title: "PANEL ELEMENTS"
                        subtitle: "Hidden elements are removed from the bar and from its layout."

                        ToggleRow {
                            Layout.fillWidth: true
                            label: "Application menu"
                            hint: "Launcher button"
                            checked: root.app.barShowAppMenu
                            onToggled: value => { root.app.barShowAppMenu = value; root.app.queueSave() }
                        }

                        ToggleRow {
                            Layout.fillWidth: true
                            label: "Workspaces"
                            hint: "Workspace switcher"
                            checked: root.app.barShowWorkspaces
                            onToggled: value => { root.app.barShowWorkspaces = value; root.app.queueSave() }
                        }

                        ToggleRow {
                            Layout.fillWidth: true
                            label: "Clock"
                            hint: "Opens the calendar pop-up"
                            checked: root.app.barShowClock
                            onToggled: value => { root.app.barShowClock = value; root.app.queueSave() }
                        }

                        ToggleRow {
                            Layout.fillWidth: true
                            label: "System tray"
                            hint: "Tray icons and their separator"
                            checked: root.app.barShowTray
                            onToggled: value => { root.app.barShowTray = value; root.app.queueSave() }
                        }

                        ToggleRow {
                            Layout.fillWidth: true
                            label: "Bluetooth"
                            checked: root.app.barShowBluetooth
                            onToggled: value => { root.app.barShowBluetooth = value; root.app.queueSave() }
                        }

                        ToggleRow {
                            Layout.fillWidth: true
                            label: "Network"
                            checked: root.app.barShowNetwork
                            onToggled: value => { root.app.barShowNetwork = value; root.app.queueSave() }
                        }

                        ToggleRow {
                            Layout.fillWidth: true
                            label: "Volume"
                            checked: root.app.barShowVolume
                            onToggled: value => { root.app.barShowVolume = value; root.app.queueSave() }
                        }

                        ToggleRow {
                            Layout.fillWidth: true
                            label: "Brightness"
                            checked: root.app.barShowBrightness
                            onToggled: value => { root.app.barShowBrightness = value; root.app.queueSave() }
                        }

                        ToggleRow {
                            Layout.fillWidth: true
                            label: "Battery"
                            checked: root.app.barShowBattery
                            onToggled: value => { root.app.barShowBattery = value; root.app.queueSave() }
                        }

                        ToggleRow {
                            Layout.fillWidth: true
                            label: "Power"
                            checked: root.app.barShowPower
                            onToggled: value => { root.app.barShowPower = value; root.app.queueSave() }
                        }
                    }


                    // ---- Live preview -------------------------------------------------

                    BarPreview {
                        Layout.fillWidth: true
                        visible: root.section === "panel"
                        width: parent.width
                        app: root.app
                        overlayHost: root.app.dragOverlayHost
                    }

                    // ---- Colours ------------------------------------------------------
            }
        }
    }

    Loader {
        Layout.fillWidth: true
        active: (root.loadedSectionMask & 16) !== 0
            || root.section === "wallpaper"
        visible: root.section === "wallpaper"
        asynchronous: true
        sourceComponent: Component {
                WallpaperPage {
                    Layout.fillWidth: true
                    visible: root.section === "wallpaper"
                    app: root.app
                }

                // ---- Typography / Font Switcher ----------------------------------
        }
    }

    Loader {
        Layout.fillWidth: true
        active: (root.loadedSectionMask & 32) !== 0
            || root.section === "fonts"
        visible: root.section === "fonts"
        asynchronous: true
        sourceComponent: Component {
                ColumnLayout {
                    spacing: 14

                    SectionCard {
                        Layout.fillWidth: true
                        title: "FONT SWITCHER"
                        subtitle: "Pick a family for every Quickshell surface and the desktop. M3 Expressive uses Google Sans; importing a .ttf or .otf adds it to the list and selects it."

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10

                            SettingLabel {
                                Layout.preferredWidth: 130
                                text: "Font family"
                                tooltipText: "System-wide font family. Icons keep Nerd Font and Noto Color Emoji fallbacks."
                            }

                            OptionCombo {
                                Layout.fillWidth: true
                                Layout.preferredWidth: 340
                                options: root.app.fontFamilyOptions
                                selected: root.app.fontFamily
                                tooltip: "System-wide font family"
                                onPicked: value => root.app.setFontFamily(value)
                            }

                            SettingsButton {
                                text: "Use style preset"
                                icon: "󰑐"
                                enabled: root.app.fontCustom
                                    || root.app.fontFamily !== root.app.presetFontFor(root.app.uiStyle)
                                tooltip: "Return to the font selected by Default or M3 Expressive"
                                onClicked: root.app.usePresetFont()
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            wrapMode: Text.WordWrap
                            text: {
                                const preset = root.app.presetFontFor(root.app.uiStyle);
                                const google = root.app.fontGoogleSans || "Google Sans";
                                let line = "Default preset: JetBrainsMono Nerd Font  ·  M3 Expressive preset: "
                                    + google;
                                if (root.app.fontCustom)
                                    line += "  ·  Custom override active";
                                else if (root.app.fontFamily !== preset
                                        && root.app.fontFamily !== root.app.fontGoogleSans)
                                    line += "  ·  Using fallback " + root.app.fontFamily;
                                return line;
                            }
                            font.family: Theme.mono
                            font.pixelSize: 9
                            color: Theme.dim
                        }

                        // Drag-and-drop .ttf/.otf target with accessible browse fallback.
                        Rectangle {
                            id: dropZone

                            readonly property bool dropActive: dropArea.containsDrag
                                || root.app.fontDragActive

                            Layout.fillWidth: true
                            implicitHeight: 112
                            radius: Theme.m3Expressive ? Theme.rowRadius : Theme.panelRadius
                            color: dropActive
                                ? (Theme.m3Expressive ? Theme.primaryContainer : Theme.active)
                                : Theme.surface
                            border.width: 1
                            border.color: dropActive ? Theme.primary : Theme.outlineVariant

                            Behavior on color { ColorAnimation { duration: Theme.motionFast } }
                            Behavior on border.color { ColorAnimation { duration: Theme.motionFast } }

                            ColumnLayout {
                                anchors.centerIn: parent
                                width: parent.width - 24
                                spacing: 4

                                PixelGlyph {
                                    Layout.alignment: Qt.AlignHCenter
                                    glyph: "󰉏"
                                    fontFamily: Theme.iconFont
                                    pixelSize: 24
                                    pixelIconSize: 28
                                    pixelArt: Theme.pixelIcons
                                    color: dropZone.dropActive ? Theme.primary : Theme.accent
                                }

                                Text {
                                    Layout.fillWidth: true
                                    horizontalAlignment: Text.AlignHCenter
                                    text: root.app.fontImportBusy
                                        ? "Validating font…"
                                        : (dropZone.dropActive
                                            ? "Drop to install and apply"
                                            : "Drag and drop a .ttf or .otf font here")
                                    font.family: Theme.mono
                                    font.pixelSize: 11
                                    font.weight: Font.DemiBold
                                    color: dropZone.dropActive && Theme.m3Expressive
                                        ? Theme.onPrimaryContainer : Theme.text
                                    elide: Text.ElideRight
                                }

                                Text {
                                    Layout.fillWidth: true
                                    horizontalAlignment: Text.AlignHCenter
                                    text: "Installed into ~/.local/share/fonts/cyan1de-custom/"
                                    font.family: Theme.mono
                                    font.pixelSize: 8
                                    color: Theme.dim
                                    elide: Text.ElideRight
                                }
                            }

                            DropArea {
                                id: dropArea
                                anchors.fill: parent
                                onEntered: function(drag) {
                                    root.app.fontDragActive = true;
                                    if (drag && drag.acceptProposedAction)
                                        drag.acceptProposedAction();
                                }
                                onExited: root.app.fontDragActive = false
                                onDropped: function(drop) {
                                    if (drop && drop.acceptProposedAction)
                                        drop.acceptProposedAction();
                                    root.app.fontDragActive = false;
                                    if (drop && drop.hasUrls && drop.urls.length > 0)
                                        root.app.importFontFile(drop.urls[0]);
                                    else if (drop && drop.text)
                                        root.app.importFontFile(drop.text);
                                }
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10

                            SettingsButton {
                                text: "Browse .ttf File"
                                icon: "󰈙"
                                enabled: !root.app.fontImportBusy
                                tooltip: "Choose a .ttf or .otf font file to import"
                                onClicked: root.app.openFontDialog()
                            }

                            SettingsButton {
                                text: root.app.fontGoogleSans.length > 0
                                    ? "Google Sans ready" : "Install Google Sans"
                                icon: "󰊤"
                                enabled: !root.app.fontProvisionBusy
                                tooltip: "Check local fonts and the AUR for Google Sans"
                                onClicked: root.app.provisionGoogleSans(false)
                            }

                            Item { Layout.fillWidth: true }

                            Text {
                                visible: root.app.fontStatus.length > 0
                                text: root.app.fontStatus
                                font.family: Theme.mono
                                font.pixelSize: 9
                                color: root.app.fontStatusColor
                                elide: Text.ElideRight
                                Layout.maximumWidth: 420
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            wrapMode: Text.WordWrap
                            text: "Changing the font updates settings.json live for every Quickshell session and rewrites managed blocks in fontconfig (99-cyan1de-font.conf), GTK 3/4, Qt6CT, Alacritty and Firefox profiles. A proportional UI font is paired with a monospace terminal fallback."
                            font.family: Theme.mono
                            font.pixelSize: 9
                            color: Theme.dim
                        }
                    }

                    SectionCard {
                        Layout.fillWidth: true
                        title: "ICON SET"
                        subtitle: "Pixel art icons belong to Default and regular icons to M3 Expressive, but either set works in both styles."

                        ToggleRow {
                            Layout.fillWidth: true
                            label: "Automatic icon set switching"
                            labelWidth: 260
                            hint: "Icons follow the interface style"
                            tooltip: SettingHelp.textFor("Automatic icon set switching")
                            checked: root.app.iconSetAuto
                            onToggled: value => root.app.setIconSetAuto(value)
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10
                            enabled: !root.app.iconSetAuto
                            opacity: enabled ? 1 : 0.42

                            SettingLabel {
                                Layout.preferredWidth: 130
                                text: "Icon set"
                                tooltipText: SettingHelp.textFor("Icon set")
                            }

                            Segmented {
                                options: [
                                    { label: "Pixel art", value: "pixel" },
                                    { label: "Regular", value: "regular" }
                                ]
                                // While automatic, show the set in use.
                                value: Theme.pixelIcons ? "pixel" : "regular"
                                onSelected: value => root.app.setIconSet(value)
                            }
                        }
                    }
                }
        }
    }
}
