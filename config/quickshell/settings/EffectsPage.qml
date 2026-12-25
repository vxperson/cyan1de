import QtQuick
import QtQuick.Layouts

// Animation and blur settings. These affect Hyprland and Alacritty rather than
// the shell itself, so they get their own page instead of a hidden tab.
ColumnLayout {
    id: root

    property var app

    spacing: 14

    Text {
        text: "Effects"
        font.family: Theme.mono
        font.pixelSize: 20
        font.weight: Font.DemiBold
        color: Theme.text
    }

    SettingLabel {
        text: "Animations and blur. Press Apply to write hyprland/animations.lua and the blur configs."
    }

    SectionCard {
        Layout.fillWidth: true
        title: "ANIMATIONS"
        subtitle: "Choose a motion feel and style per window space; speed scales all durations. Press Apply to write hyprland/animations.lua."

        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            SettingLabel {
                Layout.preferredWidth: 150
                text: "Window open"
            }

            OptionCombo {
                options: root.app.windowAnimStyles
                labels: root.app.animStyleLabels
                selected: root.app.animWindowOpen
                tooltip: SettingHelp.textFor("Window open")
                hoverEnabled: true
                onPicked: value => root.app.animWindowOpen = value
            }

            Item { Layout.fillWidth: true }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            SettingLabel {
                Layout.preferredWidth: 150
                text: "Window close"
            }

            OptionCombo {
                options: root.app.windowAnimStyles
                labels: root.app.animStyleLabels
                selected: root.app.animWindowClose
                tooltip: SettingHelp.textFor("Window close")
                hoverEnabled: true
                onPicked: value => root.app.animWindowClose = value
            }

            Item { Layout.fillWidth: true }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            SettingLabel {
                Layout.preferredWidth: 150
                text: "Workspace switch"
            }

            OptionCombo {
                options: root.app.workspaceAnimStyles
                labels: root.app.animStyleLabels
                selected: root.app.animWorkspace
                tooltip: SettingHelp.textFor("Workspace switch")
                hoverEnabled: true
                onPicked: value => root.app.animWorkspace = value
            }

            Item { Layout.fillWidth: true }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            SettingLabel {
                Layout.preferredWidth: 150
                text: "Layer / popup"
            }

            OptionCombo {
                options: root.app.layerAnimStyles
                labels: root.app.animStyleLabels
                selected: root.app.animLayer
                tooltip: SettingHelp.textFor("Layer / popup")
                hoverEnabled: true
                onPicked: value => root.app.animLayer = value
            }

            Item { Layout.fillWidth: true }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            SettingLabel {
                Layout.preferredWidth: 150
                text: "Motion feel"
            }

            OptionCombo {
                options: root.app.animPresetOptions
                labels: root.app.animPresetLabels
                selected: root.app.animPreset
                tooltip: SettingHelp.textFor("Motion feel")
                hoverEnabled: true
                onPicked: value => root.app.animPreset = value
            }

            Item { Layout.fillWidth: true }
        }

        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 28

            SettingLabel {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: root.app.animSummaryText
                tooltipText: root.app.animSummaryText
                font.pixelSize: 10
                color: Theme.dim
                elide: Text.ElideRight
            }
        }

        SliderField {
            Layout.fillWidth: true
            label: "Animation speed"
            tooltip: SettingHelp.textFor("Animation speed")
            from: 1
            to: 20
            value: root.app.animSpeed
            suffix: "×"
            onMoved: value => root.app.animSpeed = Math.round(value)
        }
    }

    SectionCard {
        Layout.fillWidth: true
        title: "QUICKSHELL GLASS"
        subtitle: "Liquid glass is drawn by Quickshell itself behind the bar and its popups, with real backdrop blur and edge refraction. It does not use Hyprland's window blur."

        ToggleRow {
            Layout.fillWidth: true
            label: "Liquid glass"
            hint: "Frosted translucent panels with refracted edges"
            checked: root.app.glassEnabled
            onToggled: value => {
                root.app.glassEnabled = value
                root.app.queueGlassSettings()
                root.app.refreshGlassSurface()
            }
        }

        SliderField {
            Layout.fillWidth: true
            label: "Glass strength"
            from: 25
            to: 200
            value: root.app.glassStrength
            suffix: "%"
            enabled: root.app.glassEnabled
            opacity: enabled ? 1 : 0.45
            onMoved: value => {
                root.app.glassStrength = Math.round(value)
                root.app.queueGlassSettings()
            }
        }

        SliderField {
            Layout.fillWidth: true
            label: "Glass blur"
            from: 2
            to: 48
            value: root.app.glassBlur
            suffix: "px"
            enabled: root.app.glassEnabled
            opacity: enabled ? 1 : 0.45
            onMoved: value => {
                root.app.glassBlur = Math.round(value)
                root.app.queueGlassSettings()
            }
        }

        SliderField {
            Layout.fillWidth: true
            label: "Glass tint"
            from: 0
            to: 80
            value: root.app.glassTint
            suffix: "%"
            enabled: root.app.glassEnabled
            opacity: enabled ? 1 : 0.45
            onMoved: value => {
                root.app.glassTint = Math.round(value)
                root.app.queueGlassSettings()
            }
        }
    }

    SectionCard {
        Layout.fillWidth: true
        title: "BEAT EFFECTS"
        subtitle: "M3 Expressive progress bars, shape decorations and optional edge ribbons react to the music that is playing."

        ToggleRow {
            Layout.fillWidth: true
            label: "Beat effects"
            hint: root.app.uiStyle === "m3_expressive"
                ? "Progress bars, shapes and ribbons bounce and spin to the beat"
                : "Unavailable in Default design — switch to M3 Expressive"
            tooltip: SettingHelp.textFor("Beat effects")
            checked: root.app.beatEffects
            enabled: root.app.uiStyle === "m3_expressive"
            opacity: root.app.uiStyle === "m3_expressive" ? 1 : 0.42
            onToggled: value => {
                root.app.beatEffects = value
                root.app.queueGlassSettings()
            }
        }

        ToggleRow {
            Layout.fillWidth: true
            label: "Edge waves"
            hint: "Wavy ribbons along the left and right screen edges while music plays"
            tooltip: SettingHelp.textFor("Edge waves")
            checked: root.app.beatEdgeWaves
            enabled: root.app.uiStyle === "m3_expressive" && root.app.beatEffects
            opacity: enabled ? 1 : 0.42
            onToggled: value => {
                root.app.beatEdgeWaves = value
                root.app.queueGlassSettings()
            }
        }
    }

    SectionCard {
        Layout.fillWidth: true
        title: "UI SOUNDS"
        subtitle: "Button clicks, typing, tab and toggle feedback, notifications, calendar reminders and low-battery warnings."

        ToggleRow {
            Layout.fillWidth: true
            label: "Interface sounds"
            hint: "Play sound feedback across cyan1de apps"
            tooltip: SettingHelp.textFor("Interface sounds")
            checked: root.app.uiSounds
            onToggled: value => {
                root.app.uiSounds = value
                root.app.queueSave()
            }
        }

        SliderField {
            Layout.fillWidth: true
            label: "Sound volume"
            tooltip: SettingHelp.textFor("Sound volume")
            from: 0
            to: 100
            value: root.app.uiSoundVolume
            suffix: "%"
            enabled: root.app.uiSounds
            opacity: enabled ? 1 : 0.45
            onMoved: value => {
                root.app.uiSoundVolume = Math.round(value)
                root.app.queueSave()
            }
        }
    }

    SectionCard {
        Layout.fillWidth: true
        title: "BLUR"

        ToggleRow {
            Layout.fillWidth: true
            label: "Hyprland blur"
            hint: "Blur behind transparent windows"
            checked: root.app.hyprBlur
            onToggled: value => {
                root.app.hyprBlur = value
                root.app.queueSave()
            }
        }

        ToggleRow {
            Layout.fillWidth: true
            label: "Alacritty blur"
            hint: "Transparent terminal shows the desktop blur"
            checked: root.app.alacrittyBlur
            onToggled: value => {
                root.app.alacrittyBlur = value
                root.app.queueSave()
            }
        }

        SliderField {
            Layout.fillWidth: true
            label: "Alacritty blur strength"
            from: 0
            to: 100
            value: root.app.alacrittyBlurStrength
            suffix: "%"
            enabled: root.app.alacrittyBlur
            opacity: enabled ? 1 : 0.45
            onMoved: value => {
                root.app.alacrittyBlurStrength = Math.round(value)
                root.app.queueSave()
            }
        }

        SliderField {
            Layout.fillWidth: true
            label: "Hyprland blur radius"
            from: 1
            to: 20
            value: root.app.hyprBlurSize
            suffix: "px"
            enabled: root.app.hyprBlur
            opacity: enabled ? 1 : 0.45
            onMoved: value => {
                root.app.hyprBlurSize = Math.round(value)
                root.app.queueSave()
            }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 10

        SettingsButton {
            icon: "󰉋"
            text: "Open config folder"
            onClicked: root.app.openHyprFolder()
        }

        Item { Layout.fillWidth: true }

        Text {
            text: "hyprland/ui_overrides.lua + animations.lua"
            font.family: Theme.mono
            font.pixelSize: 10
            color: Theme.dim
        }

        SettingsButton {
            icon: "󰄬"
            text: "Apply all settings"
            primary: true
            sound: "apply"
            onClicked: root.app.applyAll()
        }
    }
}
