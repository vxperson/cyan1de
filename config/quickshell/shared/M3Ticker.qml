pragma Singleton
import QtQuick

// One shared low-rate clock for decorative M3 Expressive motion (turning
// shapes, wave phase, beat pulses). With the software renderer every changed
// frame is a CPU repaint, and one animator per shape repaints at every vsync
// for motion far below a pixel. Sharing the tick lands all shapes in one frame.
QtObject {
    id: root

    property int slowUsers: 0
    // Waves and beat pulses move faster than turning shapes.
    property int fastUsers: 0

    signal slowTick(real dt)
    signal fastTick(real dt)
    property bool odd: false

    property Timer timer: Timer {
        interval: root.fastUsers > 0 ? 33 : 66
        repeat: true
        running: root.slowUsers + root.fastUsers > 0
        onTriggered: {
            if (root.fastUsers > 0) {
                root.fastTick(0.033);
                root.odd = !root.odd;
                if (root.odd)
                    return;
            }
            root.slowTick(0.066);
        }
    }
}
