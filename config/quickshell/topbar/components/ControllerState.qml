pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Shared game-controller state for every bar instance. Games read controllers
// directly through evdev/js and Steam Input, so this only watches for a joystick
// node and never grabs the device. The shell root drives the probe because
// timers inside singletons do not tick on Quickshell 0.3.2.
QtObject {
    id: root

    property bool connected: false

    function setConnected(value: bool): void {
        root.connected = value;
    }

    function refresh(): void {
        if (!probe.running)
            probe.running = true;
    }

    property Process probe: Process {
        command: ["sh", "-c",
            'for p in /dev/input/js[0-9]* /dev/input/by-id/*-joystick /dev/input/by-id/*-event-joystick; do '
            + 'if [ -e "$p" ]; then printf 1; exit 0; fi; '
            + 'done; printf 0']

        stdout: StdioCollector {
            onStreamFinished: root.setConnected(text.trim() === "1")
        }
    }
}
