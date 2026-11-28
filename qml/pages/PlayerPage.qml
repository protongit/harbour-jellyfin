import QtQuick 2.2
import Sailfish.Silica 1.0
import QtMultimedia 5.6

Page {
    id: page
    objectName: "player"
    allowedOrientations: fullScreen ? Orientation.Landscape : Orientation.All
    backgroundColor: "black"
    showNavigationIndicator: !fullScreen

    property string itemId: ""
    property string mediaSourceId: ""
    property string name: ""
    property var mediaStreams: []
    property real startPositionTicks: 0
    property real offsetTicks: startPositionTicks
    property real mediaDurationTicks: 0
    property int audioStreamIndex: -1
    property int subtitleStreamIndex: -1
    property var subtitleCues: []
    property string subtitleText: ""
    property bool controlsVisible: true
    property bool reportedStart: false
    property bool fullScreen: false
    property string errorText: ""
    property var queue: []
    property int queueIndex: -1
    property bool loadMedia: true
    property bool autoStart: true
    property bool forceStatic: false
    property string playSessionId: ""
    property string playingMethod: "DirectPlay"
    property string sourceUrl: ""
    property real pendingSeekMs: -1
    property bool didPendingSeek: false
    property bool retryTranscode: false
    property bool fallbackDone: false
    property bool forceTranscodeOnce: false
    property string debugInfo: ""
    property int mediaStatus: mp.status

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
        return mp.position
    }

    function durationMs() {
        if (mediaDurationTicks > 0)
            return mediaDurationTicks / 10000
        return mp.duration
    }

    function hasNext() {
        return queueIndex >= 0 && queueIndex + 1 < queue.length
    }

    function hasPrevious() {
        return queueIndex > 0
    }

    function mediaSourceOf(it) {
        return (it.MediaSources && it.MediaSources.length > 0 && it.MediaSources[0].Id) || ""
    }

    function streamsOf(it) {
        return (it.MediaSources && it.MediaSources.length > 0 && it.MediaSources[0].MediaStreams) || []
    }

    function playEntry(index, startTicks) {
        if (index < 0 || index >= queue.length)
            return
        queueIndex = index
        var it = queue[index]
        itemId = it.Id
        mediaSourceId = mediaSourceOf(it)
        name = it.Name || ""
        mediaStreams = streamsOf(it)
        audioStreamIndex = -1
        subtitleStreamIndex = -1
        subtitleCues = []
        subtitleText = ""
        offsetTicks = startTicks || 0
        mediaDurationTicks = it.RunTimeTicks || 0
        errorText = ""
        reportedStart = false
        loadSubtitles()
        preparePlayback(offsetTicks)
    }

    function next() {
        if (hasNext())
            playEntry(queueIndex + 1, 0)
    }

    function previous() {
        if (hasPrevious())
            playEntry(queueIndex - 1, 0)
    }

    // Ask the server how to play (PlaybackInfo), like the Android client:
    // it returns the play session, method support and, for transcoding, a
    // ready-made HLS URL. Then report the session and open the stream.
    function preparePlayback(startTicks) {
        if (!loadMedia || itemId === "")
            return
        if (!stallTimer.running && mp.position === 0)
            stallTimer.restart()
        if (forceStatic || jf.directPlay) {
            applyDirect(startTicks)
            return
        }
        var forceTranscode = jf.transcode || jf.preferHls || page.retryTranscode
                             || page.forceTranscodeOnce || audioStreamIndex >= 0
        page.debugInfo = "prepare ticks=" + Math.round(startTicks) + " force=" + forceTranscode
        jf.getPlaybackInfo(itemId, audioStreamIndex, subtitleStreamIndex,
                           Math.round(startTicks), forceTranscode, function(error, info) {
            if (error) {
                page.debugInfo += " pberr=" + error
                page.errorText = error
                applyDirect(startTicks)
                return
            }
            page.applyPlaybackInfo(info, startTicks)
        })
    }

    // Sailfish's hardware H.264 decoder (droidvdec) rejects High profile
    // transcodes; ask the server for Main instead.
    function compatibilityUrl(url) {
        return url.replace("h264-profile=high", "h264-profile=main")
    }

    function applyDirect(startTicks) {
        playingMethod = "DirectPlay"
        stallTimer.interval = 8000
        playSessionId = ""
        offsetTicks = 0
        jf.setPlaybackContext("", playingMethod)
        queueResumeSeek(startTicks)
        sourceUrl = jf.videoUrlStatic(itemId, mediaSourceId)
        publish()
    }

    function queueResumeSeek(startTicks) {
        offsetTicks = 0
        if (startTicks > 0) {
            pendingSeekMs = Math.round(startTicks / 10000)
            didPendingSeek = false
            pendingSeekTimer.restart()
        }
    }

    function applyPlaybackInfo(info, startTicks) {
        if (info.MediaSourceId)
            mediaSourceId = info.MediaSourceId
        if (info.MediaStreams && info.MediaStreams.length > 0)
            mediaStreams = info.MediaStreams
        if (info.RunTimeTicks)
            mediaDurationTicks = info.RunTimeTicks

        playSessionId = info.PlaySessionId || ""
        var method = "DirectPlay"
        var url = ""

        var wantTranscode = jf.transcode || page.retryTranscode || audioStreamIndex >= 0
        if (wantTranscode && info.TranscodingUrl) {
            method = "Transcode"
            url = compatibilityUrl(jf.absoluteUrl(info.TranscodingUrl))
        } else if (info.SupportsDirectPlay) {
            method = "DirectPlay"
            url = jf.videoUrlStatic(itemId, mediaSourceId)
        } else if (info.DirectStreamUrl) {
            method = "DirectStream"
            url = jf.absoluteUrl(info.DirectStreamUrl)
        } else if (info.TranscodingUrl) {
            method = "Transcode"
            url = compatibilityUrl(jf.absoluteUrl(info.TranscodingUrl))
        } else {
            method = "DirectStream"
            url = jf.videoUrl(itemId, mediaSourceId, -1, Math.round(startTicks))
        }

        playingMethod = method
        stallTimer.interval = method === "DirectPlay" ? 8000 : 20000
        page.debugInfo += " method=" + method + " hls=" + (url.indexOf(".m3u8") >= 0 ? 1 : 0)
        jf.setPlaybackContext(playSessionId, method)

        queueResumeSeek(startTicks)
        if (method !== "DirectPlay") {
            // Report the session before the transcoder starts serving HLS.
            jf.reportStart(itemId, mediaSourceId, 0)
            reportedStart = true
        }

        sourceUrl = url
        publish()
    }

    function reloadSource() {
        errorText = ""
        var pos = positionMs()
        reportedStart = false
        preparePlayback(pos * 10000)
    }

    function seekTo(ms) {
        var target = Math.max(0, ms)
        if (mp.seekable) {
            mp.seek(target)
            // Re-assert once in case the demuxer was not ready yet.
            pendingSeekMs = target
            didPendingSeek = false
            pendingSeekTimer.restart()
            controlsTimer.restart()
            return
        }
        jf.reportStopped(itemId, mediaSourceId, Math.round(positionMs()) * 10000)
        reportedStart = false
        offsetTicks = target * 10000
        preparePlayback(offsetTicks)
        controlsTimer.restart()
    }

    function togglePlay() {
        if (mp.playbackState === MediaPlayer.PlayingState)
            mp.pause()
        else
            mp.play()
        controlsTimer.restart()
    }

    function stopAndReport() {
        if (reportedStart && typeof jf !== "undefined" && jf)
            jf.reportStopped(itemId, mediaSourceId, Math.round(positionMs()) * 10000)
        reportedStart = false
        mp.stop()
        if (typeof jf !== "undefined" && jf) {
            jf.setDisplayBlanking(false)
            jf.setPlaybackContext("", "DirectPlay")
            jf.updateVideoSession("", "", false, 0, 0, 0, false, false)
        }
    }

    function toggleFullScreen() {
        fullScreen = !fullScreen
        controlsVisible = !fullScreen
        if (!fullScreen)
            controlsTimer.restart()
    }

    function publish() {
        var state = mp.playbackState === MediaPlayer.PlayingState ? 1
                  : (mp.playbackState === MediaPlayer.PausedState ? 2 : 0)
        jf.updateVideoSession(page.name,
                              page.itemId !== "" ? jf.imageUrl(page.itemId, "Primary", 400, "") : "",
                              loadMedia && page.itemId !== "", state,
                              Math.round(page.positionMs()), Math.round(page.durationMs()),
                              page.hasNext(), page.hasPrevious())
    }

    function settleForShot() {
        mp.stop()
        mp.source = ""
        controlsVisible = true
    }

    function openTracksDialog() {
        tracksDialog.audioTracks = page.audioTracks()
        tracksDialog.subTracks = page.subtitleTracks()
        tracksDialog.open()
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

    Component.onCompleted: {
        if (loadMedia && itemId !== "") {
            loadSubtitles()
            preparePlayback(offsetTicks)
        }
        publish()
    }

    Component.onDestruction: {
        if (loadMedia && typeof jf !== "undefined" && jf)
            stopAndReport()
    }

    Connections {
        target: jf
        onVideoToggleRequested: page.togglePlay()
        onVideoNextRequested: page.next()
        onVideoPreviousRequested: page.previous()
        onVideoStopRequested: page.stopAndReport()
    }

    onStatusChanged: {
        if (status === PageStatus.Deactivating)
            publish()
    }

    MediaPlayer {
        id: mp
        source: page.sourceUrl
        autoPlay: false

        onPlaybackStateChanged: {
            if (playbackState === MediaPlayer.PlayingState) {
                page.errorText = ""
                jf.setDisplayBlanking(true)
                if (!page.reportedStart && page.itemId !== "") {
                    page.reportedStart = true
                    jf.reportStart(page.itemId, page.mediaSourceId,
                                   Math.round(page.positionMs()) * 10000)
                }
            } else {
                jf.setDisplayBlanking(false)
            }
            page.publish()
        }

        onPositionChanged: {
            if (position > 0) {
                stallTimer.stop()
                if (page.errorText.length > 0)
                    page.errorText = ""
                if (page.pendingSeekMs >= 0 && Math.abs(position - page.pendingSeekMs) < 2000) {
                    page.pendingSeekMs = -1
                    pendingSeekTimer.stop()
                }
            }
            page.updateSubtitle()
            page.publish()
        }

        onStatusChanged: {
            if (status === MediaPlayer.Loaded) {
                if (page.pendingSeekMs >= 0 && !page.didPendingSeek) {
                    page.didPendingSeek = true
                    mp.seek(page.pendingSeekMs)
                }
                mp.play()
            }
            if (status === MediaPlayer.EndOfMedia && page.reportedStart) {
                jf.reportStopped(page.itemId, page.mediaSourceId,
                                 Math.round(page.durationMs()) * 10000)
                page.reportedStart = false
                if (jf.autoAdvance && page.hasNext())
                    page.next()
            }
        }

        onError: {
            if (page.fallbackToTranscode())
                return
            page.errorText = errorString
            jf.setDisplayBlanking(false)
            page.publish()
        }
    }

    // The demuxer may not be seekable at Loaded; re-assert the seek shortly
    // after (used for both resume and slider seeks).
    Timer {
        id: pendingSeekTimer
        interval: 1200
        onTriggered: {
            if (page.pendingSeekMs >= 0 && page.pendingSeekMs - mp.position > 1500)
                mp.seek(page.pendingSeekMs)
        }
    }

    Timer {
        interval: 10000
        repeat: true
        running: mp.playbackState === MediaPlayer.PlayingState && page.reportedStart
        onTriggered: jf.reportProgress(page.itemId, page.mediaSourceId,
                                       Math.round(page.positionMs()) * 10000, false)
    }

    // Like the Android client: if direct playback cannot start, retry once
    // through the server transcoder (HLS) before showing an error.
    function fallbackToTranscode() {
        if (page.fallbackDone || page.playingMethod !== "DirectPlay")
            return false
        page.fallbackDone = true
        page.retryTranscode = true
        // Remember for subsequent playback (the Android client also avoids
        // repeating a method that failed on this device).
        jf.preferHls = true
        page.errorText = ""
        page.debugInfo += " fallback"
        var pos = mp.position > 0 ? mp.position : Math.round(page.startPositionTicks / 10000)
        page.preparePlayback(pos * 10000)
        return true
    }

    Timer {
        id: stallTimer
        interval: 20000
        running: page.loadMedia && page.itemId !== "" && page.errorText === ""
                 && mp.playbackState !== MediaPlayer.StoppedState
        onTriggered: {
            if (mp.position === 0 && mp.status !== MediaPlayer.Buffered
                    && mp.status !== MediaPlayer.Loaded && page.errorText === "") {
                if (page.fallbackToTranscode())
                    return
                page.errorText = qsTr("The video is taking too long to start. The codec or format may not be supported by this device.")
            }
        }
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
                icon.source: "image://theme/icon-m-menu"
                onClicked: page.openTracksDialog()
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
                enabled: page.durationMs() > 0
                onReleased: {
                    page.seekTo(value)
                    value = Qt.binding(function() { return page.positionMs() })
                }
            }

            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                text: page.formatTime(page.positionMs()) + " / " + page.formatTime(page.durationMs())
                color: "white"
                font.pixelSize: Theme.fontSizeSmall
            }

            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: Theme.paddingLarge

                IconButton {
                    id: previousButton
                    visible: page.hasPrevious()
                    icon.source: "image://theme/icon-m-previous"
                    onClicked: {
                        page.previous()
                        controlsTimer.restart()
                    }
                }

                IconButton {
                    id: playButton
                    icon.source: mp.playbackState === MediaPlayer.PlayingState
                                 ? "image://theme/icon-m-pause" : "image://theme/icon-m-play"
                    onClicked: page.togglePlay()
                }

                IconButton {
                    id: nextButton
                    visible: page.hasNext()
                    icon.source: "image://theme/icon-m-next"
                    onClicked: {
                        page.next()
                        controlsTimer.restart()
                    }
                }

                IconButton {
                    id: stopButton
                    icon.source: "image://theme/icon-m-remove"
                    onClicked: {
                        page.stopAndReport()
                        pageStack.pop()
                    }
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
        objectName: "tracksDialog"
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

        DialogHeader {
            id: dialogHeader
            objectName: "tracksHeader"
            acceptText: qsTr("Apply")
        }

        SilicaFlickable {
            id: dialogContent
            objectName: "tracksContent"
            anchors.top: dialogHeader.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            contentHeight: dialogColumn.height + Theme.paddingLarge * 2

        Column {
            id: dialogColumn
            y: Theme.paddingLarge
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

            VerticalScrollDecorator {}
        }

        onAccepted: {
            var previousAudio = page.audioStreamIndex
            if (audioBox.currentIndex >= 0 && audioBox.currentIndex < audioTracks.length)
                page.audioStreamIndex = audioTracks[audioBox.currentIndex].index
            page.subtitleStreamIndex = subBox.currentIndex > 0 && subBox.currentIndex - 1 < subTracks.length
                    ? subTracks[subBox.currentIndex - 1].index : -1
            if (page.subtitleStreamIndex >= 0)
                page.loadSubtitles()
            else
                page.subtitleText = ""
            if (page.audioStreamIndex !== previousAudio)
                page.reloadSource()
        }
    }
}