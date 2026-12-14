import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.SystemTray

// Dropdown for action-section elements that do not fit beside the clock on a
// narrow screen. It lives inside ActionPopupHost like the other action panels:
// mapping a second PopupWindow on click cleared the bar's focus grab and made
// the menu close immediately after opening.
Item {
    id: popup

    readonly property string actionKey: "overflow"
    property var host
    property var bar: host ? host.bar : null
    property var keys: bar ? bar.overflowKeys : []

    property alias popupSurface: surface

    visible: false

    function prepare() {}
    function cleanup() {}

    function open() {
        if (popup.host)
            popup.host.openPopup(popup);
    }

    function close() {
        if (popup.host)
            popup.host.closePopup(popup);
    }

    // A tray menu opened from this surface is its own window, so close the
    // dropdown instead of leaving it underneath the menu.
    Connections {
        target: TrayMenuState
        ignoreUnknownSignals: true

        function onCurrentChanged() {
            const menu = TrayMenuState.current;
            if (menu && menu.ownerWindow === popup.bar)
                popup.close();
        }
    }

    function activate(key) {
        bar.activateOverflowKey(key);
        if (key === "tray" || key === "status")
            popup.close();
    }

    function rowFor(key) {
        if (key === "tray") return trayRow;
        if (key === "status") return statusRow;
        return buttonRow;
    }

    Component {
        id: buttonRow

        PillButton {
            property string entryKey: ""

            width: parent ? parent.width : implicitWidth
            icon: popup.bar.overflowIcon(entryKey)
            label: popup.bar.overflowLabel(entryKey)

            onClicked: popup.activate(entryKey)
        }
    }

    Component {
        id: statusRow

        Item {
            implicitHeight: indicators.implicitHeight

            StatusIndicators {
                id: indicators
                anchors.centerIn: parent
                vertical: false
                showSeparator: false
            }
        }
    }

    Component {
        id: trayRow

        Item {
            implicitHeight: trayFlow.implicitHeight

            Flow {
                id: trayFlow
                width: parent.width
                flow: Flow.LeftToRight
                spacing: 2

                Repeater {
                    model: SystemTray.items

                    delegate: TrayIcon {
                        ownerBar: popup.bar
                        item: modelData
                    }
                }
            }
        }
    }

    PopupSurface {
        id: surface
        window: popup.host
        controller: popup.host
        owner: popup
        manageWindow: false
        anchors.fill: parent
        padding: 12

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 10

            Text {
                text: "More actions"
                font.family: Theme.mono
                font.pixelSize: 12
                font.weight: Font.DemiBold
                color: Theme.subtext
            }

            Repeater {
                model: popup.keys

                delegate: Loader {
                    Layout.fillWidth: true
                    sourceComponent: popup.rowFor(modelData)

                    onLoaded: {
                        if (item && "entryKey" in item)
                            item.entryKey = modelData;
                    }
                }
            }
        }
    }
}
