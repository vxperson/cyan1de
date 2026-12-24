import QtQuick

// Compatibility wrapper: cyan1de Files draws its brand mark with FolderGlyph
// (or the M3 shape badge in Expressive mode).
Item {
    id: a
    property string app: "files"
    default property alias fallback: fb.data
    implicitWidth: 40
    implicitHeight: 40
    Item { id: fb; anchors.fill: parent }
}
