import QtQuick
import "shared"

// Small segmented control with a single sliding highlight.
Item {
    id: root

    property var options: []       // [{ label: "Crop", value: "crop" }, ...]
    property string value: ""
    property int spacing: 6
    property color baseColor: Theme.surfaceAlt
    property int segmentHeight: 28
    property int segmentHorizontalPadding: 24
    property int segmentMinWidth: 0

    signal selected(string value)

    // One sliding highlight, mirroring the top bar's action indicator.
    property rect segmentHighlightRect: Qt.rect(0, 0, 0, 0)
    property bool segmentHighlightVisible: false
    property bool segmentHighlightAnimate: false
    property bool syncQueued: false
    property bool syncSnapPending: false
    property real highlightPop: 1

    function segmentHighlightGeometry() {
        for (let i = 0; i < segmentRepeater.count; i++) {
            const item = segmentRepeater.itemAt(i);
            if (!item || item.modelData.value !== root.value)
                continue;
            const origin = item.mapToItem(track, 0, 0);
            return Qt.rect(origin.x, origin.y, item.width, item.height);
        }
        return null;
    }

    function syncSegmentHighlight(snap) {
        const rect = root.segmentHighlightGeometry();
        if (!rect) {
            root.segmentHighlightVisible = false;
            root.segmentHighlightAnimate = false;
            return;
        }

        const shouldSnap = snap === true || !root.segmentHighlightVisible;
        if (shouldSnap) {
            root.segmentHighlightAnimate = false;
            root.segmentHighlightRect = rect;
            root.segmentHighlightVisible = true;
            Qt.callLater(function () {
                if (root.segmentHighlightVisible && !root.syncQueued)
                    root.segmentHighlightAnimate = true;
            });
        } else {
            root.segmentHighlightRect = rect;
        }
    }

    // Coalesce geometry refreshes triggered by font/theme changes or label
    // metric updates. Theme/font switches snap the pill immediately so text
    // and highlight never disagree for a frame.
    function queueSync(snap) {
        if (snap === true)
            root.syncSnapPending = true;
        if (root.syncQueued)
            return;
        root.syncQueued = true;
        Qt.callLater(function () {
            const snapNow = root.syncSnapPending;
            root.syncQueued = false;
            root.syncSnapPending = false;
            root.syncSegmentHighlight(snapNow);
        });
    }

    function focusSegment(currentIndex, delta) {
        if (!root.enabled || root.options.length === 0)
            return;
        const nextIndex = (currentIndex + delta + root.options.length)
            % root.options.length;
        const item = labelRepeater.itemAt(nextIndex);
        if (item) {
            SoundFX.radio();
            root.selected(String(root.options[nextIndex].value));
            item.forceActiveFocus(Qt.TabFocusReason);
        }
    }

    onValueChanged: {
        root.queueSync(false);
        if (Theme.m3Expressive && !Theme.motionOff
                && root.segmentHighlightVisible)
            highlightPopAnim.restart();
    }

    SequentialAnimation {
        id: highlightPopAnim
        NumberAnimation {
            target: root
            property: "highlightPop"
            from: 1
            to: 1.045
            duration: 85
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            target: root
            property: "highlightPop"
            from: 1.045
            to: 1
            duration: Theme.m3eSpringFast
            easing.type: Theme.springEasing
            easing.overshoot: Theme.m3eOvershootBounce
        }
    }
    onOptionsChanged: root.queueSync(true)
    onVisibleChanged: if (visible) root.queueSync(true)
    Component.onCompleted: Qt.callLater(function () { root.syncSegmentHighlight(true) })

    Connections {
        target: Theme
        ignoreUnknownSignals: true
        function onM3ExpressiveChanged() { root.queueSync(true) }
        function onFontChanged() { root.queueSync(true) }
        function onMonoChanged() { root.queueSync(true) }
        function onUiStyleChanged() { root.queueSync(true) }
        function onControlRadiusChanged() { root.queueSync(true) }
    }

    implicitWidth: track.implicitWidth
    implicitHeight: track.implicitHeight

    Item {
        id: track

        anchors.fill: parent
        implicitWidth: segmentRow.implicitWidth
        implicitHeight: segmentRow.implicitHeight

        // Opaque segment fills and input. They stay below the highlight.
        Row {
            id: segmentRow

            anchors.fill: parent
            spacing: root.spacing

            Repeater {
                id: segmentRepeater
                model: root.options

                delegate: Rectangle {
                    required property var modelData

                    height: root.segmentHeight
                    width: Math.max(root.segmentMinWidth,
                        Math.ceil(measure.implicitWidth)
                            + root.segmentHorizontalPadding + 2
                            + (Theme.m3Expressive ? 20 : 0))
                    color: root.value === modelData.value
                        ? (mouse.containsMouse ? Theme.active : "transparent")
                        : (mouse.containsMouse ? Theme.hover : root.baseColor)
                    // A transparent fill with an animated border hits
                    // QTBUG-137166 and punches a hole through the window.
                    // Inactive segments use the opaque surface behind them.
                    border.width: root.value === modelData.value
                        || Theme.m3Expressive ? 0 : 1
                    border.color: Theme.m3Expressive ? "transparent" : Theme.border
                    radius: Theme.m3Expressive
                        ? (mouse.containsPress ? 12 : height / 2)
                        : Theme.controlRadius
                    scale: mouse.containsPress
                        ? Theme.m3ePressScale
                        : (mouse.containsMouse && Theme.m3Expressive
                            ? Theme.m3eHoverScale : 1)

                    Behavior on radius {
                        enabled: Theme.m3Expressive && !Theme.motionOff
                        NumberAnimation {
                            duration: Theme.m3eMorphDuration
                            easing.type: Theme.springEasing
                            easing.overshoot: Theme.m3eMorphOvershoot
                        }
                    }
                    Behavior on color { ColorAnimation { duration: Theme.motionFast } }
                    Behavior on scale {
                        enabled: !Theme.motionOff
                        SpringAnimation {
                            spring: Theme.m3eSpring
                            damping: Theme.m3eDamping
                            mass: Theme.m3eMass
                            epsilon: Theme.m3eEpsilon
                        }
                    }

                    M3StateLayer {
                        active: Theme.m3Expressive
                        area: mouse
                        ink: Theme.text
                    }

                    // Same metrics as the visible label, used only for width.
                    Text {
                        id: measure
                        visible: false
                        text: modelData.label
                        font.family: Theme.mono
                        font.pixelSize: 11
                        // Always measure the bold label so segment widths never
                        // jump when the active item changes.
                        font.weight: Font.DemiBold
                        onImplicitWidthChanged: root.queueSync(false)
                    }

                    MouseArea {
                        id: mouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            SoundFX.radio();
                            root.selected(modelData.value);
                        }
                    }
                }
            }
        }

        // The highlight has to sit above the opaque segment fills or the slide
        // is hidden behind them. Labels are painted above it below.
        Rectangle {
            z: 1
            x: root.segmentHighlightRect.x
            y: root.segmentHighlightRect.y
            width: root.segmentHighlightRect.width
            height: root.segmentHighlightRect.height
            radius: Theme.m3Expressive
                ? height / 2 : Theme.controlRadius
            color: Theme.m3Expressive
                ? Theme.primary : Theme.active
            border.width: Theme.m3Expressive ? 0 : 1
            border.color: Theme.m3Expressive ? "transparent" : Theme.accent
            visible: root.segmentHighlightVisible
            scale: root.highlightPop
            transformOrigin: Item.Center

            Behavior on x {
                enabled: root.segmentHighlightAnimate && !Theme.motionOff
                SpringAnimation {
                    spring: Theme.m3eSpring
                    damping: Theme.m3eDamping
                    mass: Theme.m3eMass
                    epsilon: Theme.m3ePixelEpsilon
                }
            }
            Behavior on y {
                enabled: root.segmentHighlightAnimate && !Theme.motionOff
                SpringAnimation {
                    spring: Theme.m3eSpring
                    damping: Theme.m3eDamping
                    mass: Theme.m3eMass
                    epsilon: Theme.m3ePixelEpsilon
                }
            }
            Behavior on width {
                enabled: root.segmentHighlightAnimate && !Theme.motionOff
                SpringAnimation {
                    spring: Theme.m3eSpring
                    damping: Theme.m3eDamping
                    mass: Theme.m3eMass
                    epsilon: Theme.m3ePixelEpsilon
                }
            }
            Behavior on height {
                enabled: root.segmentHighlightAnimate && !Theme.motionOff
                SpringAnimation {
                    spring: Theme.m3eSpring
                    damping: Theme.m3eDamping
                    mass: Theme.m3eMass
                    epsilon: Theme.m3ePixelEpsilon
                }
            }
            Behavior on radius {
                enabled: Theme.m3Expressive && !Theme.motionOff
                NumberAnimation {
                    duration: Theme.m3eMorphDuration
                    easing.type: Theme.springEasing
                    easing.overshoot: Theme.m3eMorphOvershoot
                }
            }
        }

        // Labels live above the highlight so it never covers the text while
        // sliding between segments.
        Row {
            z: 2
            anchors.fill: parent
            spacing: root.spacing

            Repeater {
                id: labelRepeater
                model: root.options

                delegate: Item {
                    id: segmentLabelItem
                    required property var modelData
                    required property int index

                    activeFocusOnTab: root.enabled
                    enabled: root.enabled

                    Keys.onPressed: function (event) {
                        if (event.key === Qt.Key_Left) {
                            root.focusSegment(index, -1);
                            event.accepted = true;
                        } else if (event.key === Qt.Key_Right) {
                            root.focusSegment(index, 1);
                            event.accepted = true;
                        } else if (event.key === Qt.Key_Return
                                || event.key === Qt.Key_Enter
                                || event.key === Qt.Key_Space) {
                            SoundFX.radio();
                            root.selected(String(modelData.value));
                            event.accepted = true;
                        }
                    }

                    FocusRing {
                        anchors.fill: parent
                        anchors.margins: 0
                        focused: segmentLabelItem.activeFocus
                        baseRadius: Theme.controlRadius
                        ringColor: Theme.accent
                        m3Expressive: Theme.m3Expressive
                        ringInset: 0
                    }

                    height: root.segmentHeight
                    width: Math.max(root.segmentMinWidth,
                        Math.ceil(labelMeasure.implicitWidth)
                            + root.segmentHorizontalPadding + 2
                            + (Theme.m3Expressive ? 20 : 0))

                    Text {
                        id: labelMeasure
                        visible: false
                        text: modelData.label
                        font.family: Theme.mono
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                        onImplicitWidthChanged: root.queueSync(false)
                    }

                    Row {
                        anchors.centerIn: parent
                        spacing: 0

                        Item {
                            visible: Theme.m3Expressive && root.value === modelData.value
                            width: visible ? 19 : 0
                            height: 14
                            anchors.verticalCenter: parent.verticalCenter

                            Behavior on width {
                                enabled: Theme.m3Expressive && !Theme.motionOff
                                NumberAnimation {
                                    duration: Theme.m3eMorphDuration
                                    easing.type: Theme.springEasing
                                    easing.overshoot: Theme.m3eOvershootBounce
                                }
                            }

                            PixelGlyph {
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                glyph: "✓"
                                fontFamily: Theme.iconFont
                                pixelSize: 11
                                pixelIconSize: 15
                                pixelArt: Theme.pixelIcons
                                color: Theme.onPrimary
                                opacity: root.value === modelData.value ? 1 : 0
                                scale: root.value === modelData.value ? 1 : 0.3
                                Behavior on opacity {
                                    NumberAnimation { duration: Theme.motionBase }
                                }
                                Behavior on scale {
                                    enabled: !Theme.motionOff
                                    NumberAnimation {
                                        duration: Theme.m3eMorphDuration
                                        easing.type: Theme.springEasing
                                        easing.overshoot: Theme.m3eOvershootBounce
                                    }
                                }
                            }
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: modelData.label
                            font.family: Theme.mono
                            font.pixelSize: Theme.m3Expressive ? 12 : 11
                            font.weight: root.value === modelData.value
                                ? Font.DemiBold : Font.Normal
                            color: root.value === modelData.value
                                ? (Theme.m3Expressive
                                    ? Theme.onPrimary : Theme.accentSoft)
                                : Theme.text
                            wrapMode: Text.NoWrap
                            clip: false
                            elide: Text.ElideNone
                            Behavior on color {
                                ColorAnimation { duration: Theme.motionFast }
                            }
                        }
                    }
                }
            }
        }
    }
}
