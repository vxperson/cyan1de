import QtQuick
import "shared"

// Bottom console for package operations. Logs arrive as JSON lines from the
// backend; the panel keeps the newest line in view unless the user scrolled up.
Item {
    id: root

    property string title: ""
    property string status: ""
    property bool running: false
    property bool ok: false
    property int progress: -1
    property var logs: []
    property real reveal: 0
    // Follow new output at the bottom until the user manually scrolls up.
    property bool followTail: true

    readonly property int horizontalPadding: 16

    // Minimized keeps only the header and the progress bar.
    property bool minimized: false

    signal close()

    height: minimized ? header.height + progressSection.height + 6 : 214
    opacity: reveal
    visible: opacity > 0.01
    y: (1 - reveal) * 18
    clip: true

    Behavior on reveal {
        NumberAnimation { duration: Theme.motionBase; easing.type: Easing.OutCubic }
    }

    function focusInitial() {
        if (hideButton)
            hideButton.forceActiveFocus(Qt.PopupFocusReason);
    }

    function jumpToEnd() {
        if (!logView)
            return;
        logView.contentY = Math.max(0,
            logView.contentHeight - logView.height);
    }

    function scheduleFollow() {
        if (!root.followTail)
            return;
        Qt.callLater(root.jumpToEnd);
    }

    onLogsChanged: {
        if (root.logs.length <= 1)
            root.followTail = true;
        if (root.followTail)
            Qt.callLater(root.jumpToEnd);
    }
    onHeightChanged: scheduleFollow()
    onRevealChanged: if (root.reveal > 0.01) scheduleFollow()
    Component.onCompleted: scheduleFollow()

    Rectangle {
        anchors.fill: parent
        radius: Theme.cardRadius
        color: Theme.mixColor(Theme.surface, Theme.bg, 0.34)
        border.width: 1
        border.color: root.running
            ? Theme.withAlpha(Theme.accent, 0.34) : Theme.border
        clip: true

        Behavior on border.color { ColorAnimation { duration: Theme.motionFast } }
    }

    // The whole minimized bar expands the log; the header buttons sit above.
    MouseArea {
        anchors.fill: parent
        enabled: root.minimized
        cursorShape: Qt.PointingHandCursor
        onClicked: root.minimized = false
    }

    // Header
    Item {
        id: header

        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: 42

        Row {
            anchors.left: parent.left
            anchors.leftMargin: root.horizontalPadding
            anchors.right: closeControls.left
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            spacing: 9

            Spinner {
                width: 14
                height: 14
                size: 14
                running: root.running
                color: Theme.accent
                anchors.verticalCenter: parent.verticalCenter
            }

            Rectangle {
                visible: !root.running
                width: 7
                height: 7
                radius: 3.5
                anchors.verticalCenter: parent.verticalCenter
                color: root.ok ? Theme.green : Theme.red
            }

            Text {
                width: Math.min(280, implicitWidth)
                text: root.title
                elide: Text.ElideRight
                font.family: Theme.font
                font.pixelSize: 11
                font.weight: Font.DemiBold
                color: Theme.text
                anchors.verticalCenter: parent.verticalCenter
            }

            Text {
                visible: root.status.length > 0
                text: root.status
                font.family: Theme.mono
                font.pixelSize: 8
                color: root.running ? Theme.accent
                    : (root.ok ? Theme.green : Theme.red)
                anchors.verticalCenter: parent.verticalCenter
            }
        }

        Row {
            id: closeControls

            anchors.right: parent.right
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            spacing: 4

            HeaderButton {
                id: hideButton
                glyph: "󰅀"
                flipped: root.minimized
                onActivated: root.minimized = !root.minimized
            }

            // Dismissing is only offered once nothing is running.
            HeaderButton {
                visible: !root.running
                glyph: "󰅖"
                onActivated: root.close()
            }
        }
    }

    component HeaderButton: Rectangle {
        id: button

        property string glyph: ""
        property bool flipped: false

        signal activated()

        function press() {
            SoundFX.button();
            button.activated();
        }

        width: 26
        height: 26
        radius: 7
        activeFocusOnTab: visible
        color: area.containsMouse || activeFocus ? Theme.hover : "transparent"

        PixelGlyph {
            anchors.centerIn: parent
            rotation: button.flipped ? 180 : 0
            glyph: button.glyph
            fontFamily: Theme.iconFont
            pixelSize: 11
            pixelIconSize: 16
            pixelArt: Theme.pixelIcons
            color: area.containsMouse || button.activeFocus
                ? Theme.text : Theme.subtext
        }

        MouseArea {
            id: area
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: button.press()
        }

        Keys.onReturnPressed: button.press()
        Keys.onEnterPressed: button.press()
        Keys.onSpacePressed: button.press()

        FocusRing {
            focused: button.activeFocus
            baseRadius: button.radius
            ringColor: Theme.accent
            m3Expressive: Theme.m3Expressive
            ringInset: 0
            pill: false
        }
    }

    // Progress: padded horizontally from the drawer edges and vertically from
    // the header above and the log viewport below so the M3E wave never clips.
    Item {
        id: progressSection

        anchors.top: header.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        height: Theme.m3Expressive ? 22 : 12

        Rectangle {
            visible: !Theme.m3Expressive
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: root.horizontalPadding
            anchors.rightMargin: root.horizontalPadding
            height: 6
            radius: 3
            color: Theme.withAlpha(Theme.surfaceAlt, 0.7)
            clip: true

            Rectangle {
                id: fill

                // Position of the sliding segment while progress is unknown.
                property real sweep: 0

                x: root.running && root.progress < 0 ? sweep * parent.width : 0
                width: root.progress >= 0
                    ? parent.width * Math.max(0, Math.min(100, root.progress)) / 100
                    : (root.running ? parent.width * 0.35 : 0)
                height: parent.height
                color: root.running ? Theme.accent : (root.ok ? Theme.green : Theme.red)
                radius: 3

                Behavior on width {
                    NumberAnimation { duration: Theme.motionFast; easing.type: Easing.OutCubic }
                }

                NumberAnimation on sweep {
                    running: root.running && root.progress < 0 && !Theme.reducedMotion
                    loops: Animation.Infinite
                    from: -0.35
                    to: 1
                    duration: 1200
                    easing.type: Easing.InOutQuad
                }
            }
        }

        WavyProgress {
            visible: Theme.m3Expressive
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: root.horizontalPadding
            anchors.rightMargin: root.horizontalPadding
            height: 16
            value: root.progress >= 0
                ? Math.max(0, Math.min(100, root.progress)) / 100
                : (root.running ? 0.35 : (root.ok ? 1 : 0))
            active: root.running && !Theme.reducedMotion
            wave: Theme.m3Expressive
            reducedMotion: Theme.reducedMotion
            performanceMode: Theme.performanceMode
            settleDuration: Theme.motionBase
            animateValue: Theme.m3Expressive
            valueDuration: Theme.motionBase
            valueEasing: Easing.OutCubic
            valueOvershoot: 1.0
            trackThickness: 4
            amplitude: 3
            wavelength: 18
            activeColor: root.running
                ? Theme.primary : (root.ok ? Theme.green : Theme.red)
            trackColor: Theme.surfaceContainerHighest
            showEdge: true
            edgeColor: Theme.outlineVariant
        }
    }

    // Log viewport: stays strictly between the drawer's inner horizontal and
    // bottom bounds; long lines wrap and the newest output follows until the
    // user scrolls up.
    Flickable {
        id: logView

        visible: !root.minimized
        anchors.top: progressSection.bottom
        anchors.topMargin: 2
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.leftMargin: root.horizontalPadding
        anchors.rightMargin: root.horizontalPadding
        anchors.bottomMargin: 8
        clip: true
        contentWidth: width
        contentHeight: logColumn.height + 24
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick
        interactive: contentHeight > height
        pressDelay: 0

        onContentHeightChanged: if (root.followTail) Qt.callLater(root.jumpToEnd)
        onMovementStarted: {
            if (!logView.atYEnd)
                root.followTail = false;
        }
        onMovementEnded: root.followTail = logView.atYEnd

        Column {
            id: logColumn

            x: 0
            y: 8
            width: logView.width
            spacing: 2

            Repeater {
                model: root.logs

                delegate: Text {
                    required property var modelData

                    width: logColumn.width
                    text: String(modelData || "")
                    wrapMode: Text.WrapAnywhere
                    textFormat: Text.PlainText
                    font.family: Theme.mono
                    font.pixelSize: 9
                    lineHeight: 1.2
                    color: text.indexOf("error") >= 0
                            || text.indexOf("warning") >= 0
                            || text.indexOf("failed") >= 0
                        ? Theme.red : Theme.subtext
                }
            }
        }
    }
}
