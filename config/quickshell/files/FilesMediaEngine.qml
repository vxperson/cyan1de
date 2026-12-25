import QtQuick
import QtMultimedia

// Lazily created media backend for cyan1de Files. Kept in its own component so
// the main Files window never imports QtMultimedia (and therefore never loads
// the FFmpeg/GPU stack) unless the user actually opens an audio or video file.
// VideoOutput needs Qt Quick's OpenGL scene graph, so qs-run.sh launches the
// Files config with OpenGL even when the rest of the desktop is software-rendered.
Item {
    id: root

    property string sourceUrl: ""
    property bool videoVisible: false

    readonly property real duration: player.duration
    readonly property real position: player.position
    readonly property bool playing:
        player.playbackState === MediaPlayer.PlayingState

    function play() { player.play(); }
    function pause() { player.pause(); }
    function stop() { player.stop(); }
    function seekTo(ms) { player.position = Math.max(0, Number(ms) || 0); }

    onSourceUrlChanged: {
        if (sourceUrl.length > 0 && String(player.source) !== sourceUrl) {
            if (typeof videoOut.clearOutput === "function")
                videoOut.clearOutput();
            player.source = sourceUrl;
        } else if (sourceUrl.length === 0 && String(player.source).length > 0) {
            player.stop();
            player.source = "";
        }
    }

    AudioOutput {
        id: audioOut
        volume: 0.8
        muted: false
    }

    MediaPlayer {
        id: player
        audioOutput: audioOut
        videoOutput: videoOut
        onErrorOccurred: function(error, errorString) {
            if (errorString && errorString.length > 0)
                console.warn("cyan1de Files viewer:", errorString);
        }
    }

    VideoOutput {
        id: videoOut
        visible: root.videoVisible
        anchors.fill: parent
        anchors.margins: 6
        fillMode: VideoOutput.PreserveAspectFit
        endOfStreamPolicy: VideoOutput.KeepLastFrame
    }
}
