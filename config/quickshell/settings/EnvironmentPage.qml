import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import "shared"

ColumnLayout {
    id: root

    property var app

    spacing: 14

    Text {
        text: "Environment"
        font.family: Theme.mono
        font.pixelSize: 18
        font.weight: Font.DemiBold
        color: Theme.text
    }

    SettingLabel {
        text: "Variables exported into the Hyprland session. Written to env.lua on Apply."
        wrapMode: Text.WordWrap
        Layout.fillWidth: true
    }

    SectionCard {
        Layout.fillWidth: true
        title: "VARIABLES"

        Column {
            Layout.fillWidth: true
            spacing: 6

            Repeater {
                model: root.app.envVars

                delegate: RowLayout {
                    id: envRow

                    required property int index
                    required property var modelData

                    width: parent.width
                    spacing: 8

                    TextField {
                        id: envKeyField
                        TypingFeedback {
                            anchors.fill: parent
                            z: 20
                            input: envKeyField
                            container: envKeyField
                            accentColor: Theme.accent
                            placeholderColor: Theme.dim
                            cornerRadius: Theme.controlRadius
                            m3Expressive: Theme.m3Expressive
                            reducedMotion: Theme.reducedMotion
                            performanceMode: Theme.performanceMode
                        }
                        Layout.preferredWidth: 220
                        Layout.preferredHeight: 28
                        text: envRow.modelData.key
                        color: Theme.accentSoft
                        font.family: Theme.mono
                        font.pixelSize: 10
                        selectByMouse: true
                        leftPadding: 14
                        rightPadding: 14
                        background: Rectangle {
                            color: Theme.bg
                            radius: Theme.controlRadius
                            border.width: 1
                            border.color: envKeyField.activeFocus ? Theme.accent : Theme.border
                        }
                        onTextEdited: root.app.setEnv(envRow.index, "key", text)
                        onEditingFinished: root.app.setEnv(envRow.index, "key", text)
                    }

                    TextField {
                        id: envValueField
                        TypingFeedback {
                            anchors.fill: parent
                            z: 20
                            input: envValueField
                            container: envValueField
                            accentColor: Theme.accent
                            placeholderColor: Theme.dim
                            cornerRadius: Theme.controlRadius
                            m3Expressive: Theme.m3Expressive
                            reducedMotion: Theme.reducedMotion
                            performanceMode: Theme.performanceMode
                        }
                        Layout.fillWidth: true
                        Layout.preferredHeight: 28
                        text: envRow.modelData.value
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
                            border.color: envValueField.activeFocus ? Theme.accent : Theme.border
                        }
                        onTextEdited: root.app.setEnv(envRow.index, "value", text)
                        onEditingFinished: root.app.setEnv(envRow.index, "value", text)
                    }

                    SettingsButton {
                        icon: "󰅖"
                        danger: true
                        onClicked: root.app.removeEnv(envRow.index)
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            TextField {
                id: envKeyInput
                TypingFeedback {
                    anchors.fill: parent
                    z: 20
                    input: envKeyInput
                    container: envKeyInput
                    accentColor: Theme.accent
                    placeholderColor: Theme.dim
                    placeholderText: "VARIABLE"
                    cornerRadius: Theme.controlRadius
                    m3Expressive: Theme.m3Expressive
                    reducedMotion: Theme.reducedMotion
                    performanceMode: Theme.performanceMode
                }
                Layout.preferredWidth: 220
                Layout.preferredHeight: 28
                color: Theme.accentSoft
                font.family: Theme.mono
                font.pixelSize: 10
                selectByMouse: true
                leftPadding: 14
                rightPadding: 14
                background: Rectangle {
                    color: Theme.bg
                    radius: Theme.controlRadius
                    border.width: 1
                    border.color: envKeyInput.activeFocus ? Theme.accent : Theme.border
                }
            }

            TextField {
                id: envValueInput
                TypingFeedback {
                    anchors.fill: parent
                    z: 20
                    input: envValueInput
                    container: envValueInput
                    accentColor: Theme.accent
                    placeholderColor: Theme.dim
                    placeholderText: "value"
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
                    border.color: envValueInput.activeFocus ? Theme.accent : Theme.border
                }
                onAccepted: {
                    root.app.addEnv(envKeyInput.text, envValueInput.text);
                    envKeyInput.text = "";
                    text = "";
                }
            }

            SettingsButton {
                icon: "󰐕"
                text: "Add"
                onClicked: {
                    root.app.addEnv(envKeyInput.text, envValueInput.text);
                    envKeyInput.text = "";
                    envValueInput.text = "";
                }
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
            text: "hyprland/env.lua"
            font.family: Theme.mono
            font.pixelSize: 10
            color: Theme.dim
        }
    }
}
