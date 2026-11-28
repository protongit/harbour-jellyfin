import QtQuick 2.2
import Sailfish.Silica 1.0
import QtMultimedia 5.6

Page {
    id: page
    objectName: "player"
    allowedOrientations: fullScreen ? Orientation.Landscape : Orientation.All
    backgroundColor: "black"

    property string itemId: ""
    property string mediaSourceId: ""
    property string name: ""
    property var mediaStreams: []
    property real startPositionTicks: 0
    property real offsetTicks: startPositionTicks
    property int audioStreamIndex: -1
    property int subtitleStreamIndex: -1
    property var subtitleCues: []
    property string subtitleText: ""
    property bool controlsVisible: true
    property bool reportedStart: false
    property bool fullScreen: false
    property bool autoStart: true
    property bool loadMedia: true
    property string errorText: ""

    function formatTime(ms) {
        if (!(ms > 0))
            ms = 0
        var seconds = Math.floor(ms / 1000)
        var hours = Math.floor(seconds / 3600)
        var minutes = Math.floor((seconds % 3600) / 60)
        var secs = seconds % 60
        var text = (minutes < 10 ? "0" : "") + minutes + ":" + (secs < 10 ? "0" : "") + secs
        if (hours > 0)
            text = hours + ":" + text
        return text
    }

    function positionMs() {
        return mp.position + offsetTicks / 10000
    }

    function durationMs() {
        return mp.duration > 0 ? mp.duration + offsetTicks / 10000 : 0
    }

    function streamUrl() {
        return jf.videoUrl(page.itemId, page.mediaSourceId,
                           page.audioStreamIndex, Math.round(page.offsetTicks))
    }

    function reloadSource() {
        page.errorText = ""
        if (page.loadMedia)
            mp.source = streamUrl()
        mp.play()
    }

    // Server-side seek: remuxed/transcoded streams cannot be seeked client
    // side, so restart the stream at the requested StartTimeTicks.
    function seekTo(ms) {
        page.offsetTicks = Math.max(0, ms) * 10000
        reloadSource()
        controlsTimer.restart()
    }

    function togglePlay() {
        if (mp.playbackState === MediaPlayer.PlayingState)
            mp.pause()
        else
            mp.play()
        controlsTimer.restart()
    }

    // Full screen: landscape lock + all chrome hidden. Tap to bring the
    // controls back (and leave full screen from the top bar button).
    function toggleFullScreen() {
        fullScreen = !fullScreen
        controlsVisible = !fullScreen
        if (!fullScreen)
            controlsTimer.restart()
    }

    // grabWindow() returns null while the GStreamer video sink owns a
    // wayland subsurface; release the pipeline for headless captures.
    function settleForShot() {
        mp.stop()
        mp.source = ""
        controlsVisible = true
    }

    function stopAndReport() {
        if (reportedStart)
            jf.reportStopped(itemId, mediaSourceId, Math.round(positionMs()) * 10000)
        reportedStart = false
        mp.stop()
        jf.setDisplayBlanking(false)
    }

    function audioTracks() {
        var list = []
        for (var i = 0; i < mediaStreams.length; ++i) {
            var s = mediaStreams[i]
            if (s.Type === "Audio")
                list.push({ index: s.Index,
                            label: s.DisplayTitle || (s.Language || "") + " " + (s.Codec || "") })
        }
        return list
    }

    function subtitleTracks() {
        var list = []
        for (var i = 0; i < mediaStreams.length; ++i) {
            var s = mediaStreams[i]
            if (s.Type === "Subtitle")
                list.push({ index: s.Index,
                            label: s.DisplayTitle || (s.Language || "") + " " + (s.Codec || "") })
        }
        return list
    }

    function parseSrt(text) {
        var cues = []
        var blocks = text.replace(/\r/g, "").split("\n\n")
        for (var i = 0; i < blocks.length; ++i) {
            var lines = blocks[i].split("\n")
            for (var j = 0; j < lines.length; ++j) {
                var m = lines[j].match(/(\d+):(\d+):(\d+)[,.](\d+)\s*-->\s*(\d+):(\d+):(\d+)[,.](\d+)/)
                if (m) {
                    cues.push({
                        start: (+m[1] * 3600 + +m[2] * 60 + +m[3]) * 1000 + +m[4],
                        end: (+m[5] * 3600 + +m[6] * 60 + +m[7]) * 1000 + +m[8],
                        text: lines.slice(j + 1).join("\n")
                    })
                    break
                }
            }
        }
        return cues
    }

    function loadSubtitles() {
        subtitleCues = []
        subtitleText = ""
        if (subtitleStreamIndex < 0 || !mediaSourceId)
            return
        jf.getText("/Videos/" + itemId + "/" + mediaSourceId + "/Subtitles/"
                   + subtitleStreamIndex + "/Stream.srt", function(error, text) {
            if (!error)
                subtitleCues = parseSrt(text)
        })
    }

    function updateSubtitle() {
        if (subtitleCues.length === 0) {
            subtitleText = ""
            return
        }
        var pos = positionMs()
        var text = ""
        for (var i = 0; i < subtitleCues.length; ++i) {
            var c = subtitleCues[i]
            if (pos >= c.start && pos <= c.end) {
                text = c.text
                break
            }
            if (c.start > pos)
                break
        }
        subtitleText = text
    }

    onStatusChanged: {
        if (status === PageStatus.Deactivating)
            stopAndReport()
    }

    Component.onCompleted: {
        loadSubtitles()
    }

    MediaPlayer {
        id: mp
        source: page.loadMedia ? page.streamUrl() : ""
        autoPlay: page.autoStart

        onPlaybackStateChanged: {
            if (playbackState === MediaPlayer.PlayingState) {
                page.errorText = ""
                jf.setDisplayBlanking(true)
                if (!page.reportedStart) {
                    page.reportedStart = true
                    jf.reportStart(page.itemId, page.mediaSourceId, Math.round(page.positionMs()) * 10000)
                }
            } else {
                jf.setDisplayBlanking(false)
            }
        }

        onPositionChanged: page.updateSubtitle()

        onStatusChanged: {
            if (status === MediaPlayer.EndOfMedia && page.reportedStart) {
                jf.reportStopped(page.itemId, page.mediaSourceId, Math.round(page.durationMs()) * 10000)
                page.reportedStart = false
            }
        }

        onError: {
            page.errorText = errorString
            jf.setDisplayBlanking(false)
        }
    }

    Timer {
        interval: 10000
        repeat: true
        running: mp.playbackState === MediaPlayer.PlayingState && page.reportedStart
        onTriggered: jf.reportProgress(page.itemId, page.mediaSourceId,
                                       Math.round(page.positionMs()) * 10000, false)
    }

    VideoOutput {
        id: videoOutput
        anchors.fill: parent
        source: mp
        fillMode: VideoOutput.PreserveAspectFit
    }

    MouseArea {
        anchors.fill: parent
        onClicked: {
            page.controlsVisible = !page.controlsVisible
            if (page.controlsVisible)
                controlsTimer.restart()
        }
    }

    Timer {
        id: controlsTimer
        interval: 4000
        running: page.controlsVisible && mp.playbackState === MediaPlayer.PlayingState
        onTriggered: page.controlsVisible = false
    }

    BusyIndicator {
        anchors.centerIn: parent
        running: mp.playbackState !== MediaPlayer.PlayingState
                 && (mp.status === MediaPlayer.Loading || mp.status === MediaPlayer.Buffering || mp.status === MediaPlayer.Stalled)
        visible: running
        size: BusyIndicatorSize.Large
    }

    Label {
        id: errorLabel
        anchors.centerIn: parent
        width: parent.width - 2 * Theme.horizontalPageMargin
        visible: page.errorText.length > 0
        text: page.errorText + "\n\n" + qsTr("If direct playback fails, enable forced transcoding in Settings.")
        color: Theme.errorColor
        wrapMode: Text.Wrap
        horizontalAlignment: Text.AlignHCenter
        font.pixelSize: Theme.fontSizeSmall
    }

    Button {
        anchors.top: errorLabel.bottom
        anchors.topMargin: Theme.paddingLarge
        anchors.horizontalCenter: parent.horizontalCenter
        visible: page.errorText.length > 0 && !jf.transcode
        text: qsTr("Retry with transcoding")
        onClicked: {
            jf.transcode = true
            page.reloadSource()
        }
    }

    // Subtitles overlay
    Label {
        anchors.bottom: parent.bottom
        anchors.bottomMargin: page.controlsVisible ? bottomBar.height + Theme.paddingLarge : Theme.paddingLarge * 2
        anchors.horizontalCenter: parent.horizontalCenter
        width: parent.width - 2 * Theme.horizontalPageMargin
        visible: page.subtitleText.length > 0
        text: page.subtitleText
        color: "white"
        style: Text.Outline
        styleColor: "black"
        wrapMode: Text.Wrap
        horizontalAlignment: Text.AlignHCenter
        font.pixelSize: Theme.fontSizeMedium
    }

    // Top bar
    Rectangle {
        id: topBar
        anchors.top: parent.top
        width: parent.width
        height: topRow.height + 2 * Theme.paddingMedium
        visible: page.controlsVisible
        gradient: Gradient {
            GradientStop { position: 0.0; color: Theme.rgba("black", 0.7) }
            GradientStop { position: 1.0; color: "transparent" }
        }

        Row {
            id: topRow
            x: Theme.paddingMedium
            y: Theme.paddingMedium
            width: parent.width - 2 * x
            spacing: Theme.paddingMedium

            IconButton {
                id: backButton
                icon.source: "image://theme/icon-m-back"
                onClicked: pageStack.pop()
            }

            Label {
                width: parent.width - backButton.width - tracksButton.width - 2 * parent.spacing
                anchors.verticalCenter: parent.verticalCenter
                text: page.name
                truncationMode: TruncationMode.Fade
                font.pixelSize: Theme.fontSizeMedium
                color: "white"
            }

            IconButton {
                id: tracksButton
                visible: page.mediaStreams.length > 0
                icon.source: "image://theme/icon-m-settings"
                onClicked: {
                    tracksDialog.audioTracks = page.audioTracks()
                    tracksDialog.subTracks = page.subtitleTracks()
                    tracksDialog.open()
                }
            }
        }
    }

    // Bottom controls
    Rectangle {
        id: bottomBar
        anchors.bottom: parent.bottom
        width: parent.width
        height: bottomColumn.height + 2 * Theme.paddingMedium
        visible: page.controlsVisible
        gradient: Gradient {
            GradientStop { position: 0.0; color: "transparent" }
            GradientStop { position: 1.0; color: Theme.rgba("black", 0.7) }
        }

        Column {
            id: bottomColumn
            x: Theme.horizontalPageMargin
            y: Theme.paddingMedium
            width: parent.width - 2 * x
            spacing: Theme.paddingSmall

            Slider {
                id: seekSlider
                width: parent.width
                minimumValue: 0
                maximumValue: page.durationMs() > 0 ? page.durationMs() : 1
                value: page.positionMs()
                enabled: mp.duration > 0
                onReleased: {
                    page.seekTo(value)
                    value = Qt.binding(function() { return page.positionMs() })
                }
            }

            Row {
                width: parent.width
                spacing: Theme.paddingLarge

                IconButton {
                    id: playButton
                    icon.source: mp.playbackState === MediaPlayer.PlayingState
                                 ? "image://theme/icon-m-pause" : "image://theme/icon-m-play"
                    onClicked: page.togglePlay()
                }

                Label {
                    width: parent.width - playButton.width - fullScreenButton.width - 2 * parent.spacing
                    anchors.verticalCenter: parent.verticalCenter
                    text: page.formatTime(page.positionMs()) + " / " + page.formatTime(page.durationMs())
                    color: "white"
                    font.pixelSize: Theme.fontSizeSmall
                    truncationMode: TruncationMode.Fade
                }

                IconButton {
                    id: fullScreenButton
                    icon.source: Qt.resolvedUrl(page.fullScreen
                                                ? "../images/fullscreen-exit.png"
                                                : "../images/fullscreen-enter.png")
                    icon.width: Theme.iconSizeMedium
                    icon.height: Theme.iconSizeMedium
                    onClicked: page.toggleFullScreen()
                }
            }
        }
    }

    Dialog {
        id: tracksDialog
        property var audioTracks: []
        property var subTracks: []

        onOpened: {
            var ai = 0
            for (var i = 0; i < audioTracks.length; ++i)
                if (audioTracks[i].index === page.audioStreamIndex)
                    ai = i
            audioBox.currentIndex = ai
            var si = 0
            for (var j = 0; j < subTracks.length; ++j)
                if (subTracks[j].index === page.subtitleStreamIndex)
                    si = j + 1
            subBox.currentIndex = si
        }

        DialogHeader { acceptText: qsTr("Apply") }

        Column {
            width: parent.width
            spacing: Theme.paddingLarge

            ComboBox {
                id: audioBox
                width: parent.width
                label: qsTr("Audio track")
                menu: ContextMenu {
                    Repeater {
                        model: tracksDialog.audioTracks
                        MenuItem { text: modelData.label }
                    }
                }
            }

            ComboBox {
                id: subBox
                width: parent.width
                label: qsTr("Subtitles")
                menu: ContextMenu {
                    MenuItem { text: qsTr("Off") }
                    Repeater {
                        model: tracksDialog.subTracks
                        MenuItem { text: modelData.label }
                    }
                }
            }
        }

        onAccepted: {
            if (audioBox.currentIndex >= 0 && audioBox.currentIndex < audioTracks.length)
                page.audioStreamIndex = audioTracks[audioBox.currentIndex].index
            page.subtitleStreamIndex = subBox.currentIndex > 0 && subBox.currentIndex - 1 < subTracks.length
                    ? subTracks[subBox.currentIndex - 1].index : -1
            page.loadSubtitles()
            page.reloadSource()
        }
    }
}