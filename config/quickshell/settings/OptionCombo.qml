import QtQuick
import QtQuick.Controls.Basic
import "shared"

// Compact dark-styled dropdown used for monitor mode / refresh choices.
ComboBox {
    id: root

    property var options: []
    property string selected: ""
    // Optional canonical-value -> display-name map (used by animation styles).
    property var labels: ({})
    property string tooltip: ""
    signal picked(string value)

    function labelFor(value) {
        return root.labels[value] || value;
    }

    // Dropdowns live in the window overlay, so they do not move with the
    // control when the Settings scroll view scrolls. Close immediately when an
    // enclosing Flickable starts scrolling or changes contentY; this keeps the
    // menu from floating outside the Settings card.
    property var enclosingFlickable: null

    function findEnclosingFlickable() {
        let p = root.parent;
        while (p) {
            if (typeof p.contentY === "number"
                    && typeof p.moving === "boolean")
                return p;
            p = p.parent;
        }
        return null;
    }

    function closeDropdown() {
        if (root.popup && root.popup.visible)
            root.popup.close();
    }

    Component.onCompleted: root.enclosingFlickable = root.findEnclosingFlickable()

    Connections {
        target: root.enclosingFlickable
        ignoreUnknownSignals: true
        function onContentYChanged() { root.closeDropdown(); }
        function onFlickStarted() { root.closeDropdown(); }
        function onMovementStarted() { root.closeDropdown(); }
    }

    model: root.options
    currentIndex: Math.max(0, root.options.indexOf(root.selected))

    // Only emit picked from an actual popup selection. Listening to
    // currentIndexChanged also fires when an async options list is replaced,
    // which could silently overwrite a saved value with the first option.

    implicitHeight: 28
    implicitWidth: 220
    activeFocusOnTab: true
    onActivated: function (index) {
        if (index >= 0 && index < root.options.length) {
            SoundFX.radio();
            root.picked(root.options[index]);
        }
    }

    background: Rectangle {
        radius: Theme.controlRadius
        color: Theme.m3Expressive ? Theme.surfaceContainerHighest : Theme.surfaceAlt
        border.width: 1
        border.color: root.activeFocus || root.hovered
            ? Theme.primary : (Theme.m3Expressive ? Theme.outlineVariant : Theme.border)
    }

    contentItem: Text {
        text: root.labelFor(root.currentText)
        font.family: Theme.mono
        font.pixelSize: 11
        color: Theme.text
        verticalAlignment: Text.AlignVCenter
        leftPadding: 8
        rightPadding: 22
        elide: Text.ElideRight
    }

    indicator: PixelGlyph {
        glyph: "󰸾"
        fontFamily: Theme.iconFont
        pixelSize: 12
        pixelIconSize: 18
        pixelArt: !Theme.m3Expressive
        color: Theme.subtext
        anchors.right: parent.right
        anchors.rightMargin: 7
        anchors.verticalCenter: parent.verticalCenter
    }

    // The dropdown opens in the window overlay above surrounding controls.
    // opaque card, enter/exit transforms, and colour transitions keep text and
    // borders clean while the menu expands.
    popup: Popup {
        id: comboPopup
        y: root.height + 4
        width: root.width
        implicitHeight: Math.min(300, listView.contentHeight + 20)
        // Generous inset keeps hovered/selected option pills clear of the
        // outer menu border on both sides.
        leftPadding: 10
        rightPadding: 10
        topPadding: 10
        bottomPadding: 10
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutsideParent

        enter: Transition {
            ParallelAnimation {
                NumberAnimation {
                    property: "opacity"
                    from: 0
                    to: 1
                    duration: Theme.m3Expressive
                        ? Theme.motionSpringFast : Theme.motionFast
                    easing.type: Theme.m3Expressive
                        ? Theme.springEasing : Easing.OutCubic
                    easing.overshoot: Theme.m3Expressive ? 1.05 : 1.0
                }
                NumberAnimation {
                    property: "scale"
                    from: Theme.m3Expressive ? 0.9 : 0.97
                    to: 1
                    duration: Theme.m3Expressive
                        ? Theme.motionSpringBase : Theme.motionBase
                    easing.type: Theme.m3Expressive
                        ? Theme.springEasing : Easing.OutCubic
                    easing.overshoot: Theme.m3Expressive ? 1.18 : 1.0
                }
            }
        }
        exit: Transition {
            ParallelAnimation {
                NumberAnimation {
                    property: "opacity"
                    from: 1
                    to: 0
                    duration: Theme.motionFast
                    easing.type: Easing.InCubic
                }
                NumberAnimation {
                    property: "scale"
                    from: 1
                    to: 0.96
                    duration: Theme.motionFast
                    easing.type: Easing.InCubic
                }
            }
        }

        onOpened: listView.positionViewAtIndex(root.currentIndex, ListView.Contain)

        contentItem: ListView {
            id: listView
            width: comboPopup.availableWidth
            model: root.model
            clip: true
            spacing: 2
            cacheBuffer: 240
            boundsBehavior: Flickable.StopAtBounds

            delegate: ItemDelegate {
                id: optionRow
                width: listView.width
                height: 32
                highlighted: root.currentIndex === index
                hoverEnabled: true

                contentItem: Text {
                    text: root.labelFor(modelData)
                    font.family: Theme.mono
                    font.pixelSize: 11
                    font.weight: optionRow.highlighted ? Font.DemiBold : Font.Normal
                    color: optionRow.highlighted
                        ? (Theme.m3Expressive ? Theme.onSecondaryContainer
                            : Theme.accentSoft)
                        : (optionRow.hovered ? Theme.text : Theme.subtext)
                    verticalAlignment: Text.AlignVCenter
                    leftPadding: 10
                    rightPadding: 10
                    elide: Text.ElideRight

                    Behavior on color { ColorAnimation { duration: Theme.motionFast } }
                }

                background: Rectangle {
                    color: optionRow.highlighted
                        ? Theme.active
                        : (optionRow.hovered ? Theme.hover : "transparent")
                    radius: Theme.m3Expressive ? Theme.rowRadius : 4
                    scale: optionRow.pressed ? 0.985 : 1

                    Behavior on color { ColorAnimation { duration: Theme.motionFast } }
                    Behavior on scale {
                        NumberAnimation {
                            duration: Theme.m3Expressive
                                ? Theme.motionSpringFast : Theme.motionFast
                            easing.type: Theme.m3Expressive
                                ? Theme.springEasing : Easing.OutCubic
                            easing.overshoot: Theme.m3Expressive ? 1.1 : 1.0
                        }
                    }
                }

                onClicked: {
                    root.currentIndex = index;
                    root.popup.close();
                    SoundFX.radio();
                    root.picked(root.options[index]);
                }
            }
        }

        background: Rectangle {
            color: Theme.m3Expressive ? Theme.surfaceContainerHigh : Theme.surface
            radius: Theme.m3Expressive ? Theme.dialogRadius : Theme.controlRadius
            border.width: 1
            border.color: Theme.m3Expressive ? Theme.outlineVariant : Theme.border

            // Soft rim/shadow distinguishes the menu from labels beneath it.
            Rectangle {
                anchors.fill: parent
                anchors.margins: -1
                z: -1
                radius: parent.radius + 1
                color: "#55000000"
                visible: !Theme.m3Expressive
            }
        }
    }

    FocusRing {
        anchors.fill: parent
        anchors.margins: 0
        focused: root.activeFocus || root.popup.visible
        baseRadius: Theme.controlRadius
        ringColor: Theme.accent
        m3Expressive: Theme.m3Expressive
        ringInset: 0
        pill: false
    }

    ToolTip {
        visible: root.hovered && root.tooltip !== ""
        text: root.tooltip
        delay: 250
    }
}
