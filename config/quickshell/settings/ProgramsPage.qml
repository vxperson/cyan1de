import QtQuick
import QtQuick.Layouts

// Default applications exported by programs.lua to the other modules.
ColumnLayout {
    id: root

    property var app

    readonly property var programModes: ["cyan1de-files", "custom"]
    readonly property var programModeLabels: ({ "cyan1de-files": "cyan1de Files", "custom": "Custom" })

    function programMode(raw) {
        return root.app.isFilesProgram(raw) ? "cyan1de-files" : "custom"
    }
    function pickProgramMode(field, value) {
        if (value === "cyan1de-files") {
            root.app.setFilesProgram(field)
        } else if (root.app.isFilesProgram(root.app[field])) {
            root.app.setProgram(field, "")
        }
    }

    spacing: 14

    Text {
        text: "Default Programs"
        font.family: Theme.mono
        font.pixelSize: 18
        font.weight: Font.DemiBold
        color: Theme.text
    }

    SettingLabel {
        text: "Applications used by the bar, launcher and keybindings."
        wrapMode: Text.WordWrap
        Layout.fillWidth: true
    }

    SectionCard {
        Layout.fillWidth: true
        title: "APPLICATIONS"
        subtitle: "Use a command name, or a ~/ path for scripts in your home directory."

        TextFieldRow {
            Layout.fillWidth: true
            label: "Terminal"
            value: root.app.displayProgram(root.app.progTerminal)
            placeholder: "alacritty"
            onEdited: value => root.app.setProgram("progTerminal", value)
        }

        TextFieldRow {
            Layout.fillWidth: true
            label: "File manager"
            value: root.app.displayProgram(root.app.progFileManager)
            placeholder: "file manager command"
            choiceOptions: root.programModes
            choiceLabels: root.programModeLabels
            choice: root.programMode(root.app.progFileManager)
            fieldEnabled: root.programMode(root.app.progFileManager) === "custom"
            onEdited: value => root.app.setProgram("progFileManager", value)
            onChoicePicked: value => root.pickProgramMode("progFileManager", value)
        }

        TextFieldRow {
            Layout.fillWidth: true
            label: "Launcher"
            value: root.app.displayProgram(root.app.progMenu)
            placeholder: "~/.config/quickshell/launcher/toggle.sh"
            onEdited: value => root.app.setProgram("progMenu", value)
        }

        TextFieldRow {
            Layout.fillWidth: true
            label: "Browser"
            value: root.app.displayProgram(root.app.progBrowser)
            placeholder: "firefox"
            onEdited: value => root.app.setProgram("progBrowser", value)
        }

        TextFieldRow {
            Layout.fillWidth: true
            label: "Text editor"
            value: root.app.displayProgram(root.app.progTextEditor)
            placeholder: "text editor command"
            choiceOptions: root.programModes
            choiceLabels: root.programModeLabels
            choice: root.programMode(root.app.progTextEditor)
            fieldEnabled: root.programMode(root.app.progTextEditor) === "custom"
            onEdited: value => root.app.setProgram("progTextEditor", value)
            onChoicePicked: value => root.pickProgramMode("progTextEditor", value)
        }

        TextFieldRow {
            Layout.fillWidth: true
            label: "Image viewer"
            value: root.app.displayProgram(root.app.progImageViewer)
            placeholder: "image viewer command"
            choiceOptions: root.programModes
            choiceLabels: root.programModeLabels
            choice: root.programMode(root.app.progImageViewer)
            fieldEnabled: root.programMode(root.app.progImageViewer) === "custom"
            onEdited: value => root.app.setProgram("progImageViewer", value)
            onChoicePicked: value => root.pickProgramMode("progImageViewer", value)
        }

        TextFieldRow {
            Layout.fillWidth: true
            label: "PDF viewer"
            value: root.app.displayProgram(root.app.progPdfViewer)
            placeholder: "pdf viewer command"
            choiceOptions: root.programModes
            choiceLabels: root.programModeLabels
            choice: root.programMode(root.app.progPdfViewer)
            fieldEnabled: root.programMode(root.app.progPdfViewer) === "custom"
            onEdited: value => root.app.setProgram("progPdfViewer", value)
            onChoicePicked: value => root.pickProgramMode("progPdfViewer", value)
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
            text: "hyprland/programs.lua"
            font.family: Theme.mono
            font.pixelSize: 10
            color: Theme.dim
        }
    }
}
