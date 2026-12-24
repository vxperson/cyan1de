import QtQuick

// Material 3 Expressive clock: hours and minutes side by side in a heavy
// display face, with the hours in the accent tone and rolling digits whenever
// a minute changes. Adapted from DarkShadowShell's ClockWidget.qml.
Item {
    id: root

    property date now: new Date()
    property int pixelSize: 96
    property int fontWeight: Font.Black
    property string fontFamily: "sans-serif"
    property color hourColor: "#7cc7f5"
    property color minuteColor: "#ffffff"
    property bool animate: true
    property real pairSpacing: Math.round(root.pixelSize * 0.16)
    property real digitSpacing: -Math.round(root.pixelSize * 0.04)

    readonly property string hh: {
        const h = root.now.getHours();
        return h < 10 ? "0" + h : String(h);
    }
    readonly property string mm: {
        const m = root.now.getMinutes();
        return m < 10 ? "0" + m : String(m);
    }

    implicitWidth: row.implicitWidth
    implicitHeight: row.implicitHeight

    Row {
        id: row

        anchors.centerIn: parent
        spacing: root.pairSpacing

        Row {
            spacing: root.digitSpacing

            M3RollingDigit {
                ch: root.hh.charAt(0)
                pixelSize: root.pixelSize
                fontWeight: root.fontWeight
                fontFamily: root.fontFamily
                color: root.hourColor
                animate: root.animate
            }
            M3RollingDigit {
                ch: root.hh.charAt(1)
                pixelSize: root.pixelSize
                fontWeight: root.fontWeight
                fontFamily: root.fontFamily
                color: root.hourColor
                animate: root.animate
            }
        }

        Row {
            spacing: root.digitSpacing

            M3RollingDigit {
                ch: root.mm.charAt(0)
                pixelSize: root.pixelSize
                fontWeight: root.fontWeight
                fontFamily: root.fontFamily
                color: root.minuteColor
                animate: root.animate
            }
            M3RollingDigit {
                ch: root.mm.charAt(1)
                pixelSize: root.pixelSize
                fontWeight: root.fontWeight
                fontFamily: root.fontFamily
                color: root.minuteColor
                animate: root.animate
            }
        }
    }
}
