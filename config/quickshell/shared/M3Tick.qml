import QtQuick

// Subscribes to the shared M3Ticker clock while `running`.
QtObject {
    id: root

    property bool running: false
    property bool fast: false
    property bool counted: false

    signal triggered(real dt)

    function sync() {
        if (root.running === root.counted)
            return;
        root.counted = root.running;
        const step = root.counted ? 1 : -1;
        if (root.fast)
            M3Ticker.fastUsers += step;
        else
            M3Ticker.slowUsers += step;
    }
    onRunningChanged: root.sync()
    Component.onCompleted: root.sync()
    Component.onDestruction: {
        root.running = false;
        root.sync();
    }

    property Connections clock: Connections {
        target: M3Ticker
        enabled: root.running
        function onSlowTick(dt) {
            if (!root.fast)
                root.triggered(dt);
        }
        function onFastTick(dt) {
            if (root.fast)
                root.triggered(dt);
        }
    }
}
