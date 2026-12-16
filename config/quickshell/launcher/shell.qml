import QtQuick
import Quickshell

// The launcher is preloaded and hosted in the persistent topbar process
// (topbar/components/LauncherLayer.qml). This config remains as a thin manual
// entry point that instantiates the same warm hidden component if launched.
ShellRoot {
    LauncherLayer { id: launcher }
}
