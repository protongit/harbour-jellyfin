pragma Singleton
import QtQuick 2.2
import QtMultimedia 5.6

// Global video session: keeps playing when the player page is closed or
// the app is covered, so the cover can show and control it.
QtObject {
    id: root

    property string itemId: ""
    property string mediaSourceId: ""
    property string title: ""
    property var mediaStreams: []
    property real offsetTicks: 0
    property int audioStreamIndex: -1
    property int subtitleStreamIndex: -1
    property var subtitleCues: []
    property string subtitleText: ""
    property string errorText: ""
    property bool reportedStart: false
    property bool loadMedia: true
    property bool autoStart: true
    property var queue: []
    property int queueIndex: -1
    readonly property bool active: itemId !== ""
    readonly property bool hasNext: queueIndex >= 0 && queueIndex + 1 < queue.length
    readonly property bool hasPrevious: queueIndex > 0

    readonly property int state: videoPlayer.playbackState === MediaPlayer.PlayingState ? 1
                                 : (videoPlayer.playbackState === MediaPlayer.PausedState ? 2 : 0)
    readonly property real positionMs: videoPlayer.position + offsetTicks / 10000
    readonly property real durationMs: videoPlayer.duration > 0 ? videoPlayer.duration + offsetTicks / 10000 : 0

    property MediaPlayer videoPlayer: MediaPlayer {
        id: videoPlayer
        source: root.loadMedia && root.active ? root.streamUrl() : ""
        autoPlay: root.autoStart

        onPlaybackStateChanged: {
            if (playbackState === MediaPlayer.PlayingState) {
                root.errorText = ""
                if (!root.reportedStart && root.active) {
                    root.reportedStart = true
                    jf.reportStart(root.itemId, root.mediaSourceId, Math.round(root.positionMs) * 10000)
                }
            }
            root.updateBlanking()
        }

        onPositionChanged: root.updateSubtitle()

        onStatusChanged: {
            if (status === MediaPlayer.EndOfMedia && root.reportedStart) {
                jf.reportStopped(root.itemId, root.mediaSourceId, Math.round(root.durationMs) * 10000)
                root.reportedStart = false
                if (jf.autoAdvance && root.hasNext)
                    root.next()
            }
        }

        onError: {
            root.errorText = errorString
            root.updateBlanking()
        }
    }

    property Timer progressTimer: Timer {
        interval: 10000
        repeat: true
        running: root.state === 1 && root.reportedStart
        onTriggered: jf.reportProgress(root.itemId, root.mediaSourceId,
                                       Math.round(root.positionMs) * 10000, false)
    }

    property Connections appConnections: Connections {
        target: Qt.application
        onStateChanged: root.updateBlanking()
        onAboutToQuit: root.stopAndReport()
    }

    function updateBlanking() {
        jf.setDisplayBlanking(root.state === 1 && Qt.application.state === Qt.ApplicationActive)
    }

    function streamUrl() {
        return jf.videoUrl(itemId, mediaSourceId, audioStreamIndex, Math.round(offsetTicks))
    }

    function mediaSourceOf(it) {
        return (it.MediaSources && it.MediaSources.length > 0 && it.MediaSources[0].Id) || ""
    }

    function streamsOf(it) {
        return (it.MediaSources && it.MediaSources.length > 0 && it.MediaSources[0].MediaStreams) || []
    }

    function playSingle(id, ms, name, streams, startTicks, load) {
        queue = []
        queueIndex = -1
        playVideo(id, ms, name, streams, startTicks, load)
    }

    function playVideoQueue(items, index, startTicks) {
        if (!items || items.length === 0)
            return
        queue = items
        queueIndex = Math.max(0, Math.min(index, items.length - 1))
        var it = items[queueIndex]
        playVideo(it.Id, mediaSourceOf(it), it.Name || "", streamsOf(it), startTicks || 0, true)
    }

    function next() {
        if (!hasNext)
            return
        queueIndex = queueIndex + 1
        var it = queue[queueIndex]
        playVideo(it.Id, mediaSourceOf(it), it.Name || "", streamsOf(it), 0, true)
    }

    function previous() {
        if (!hasPrevious)
            return
        queueIndex = queueIndex - 1
        var it = queue[queueIndex]
        playVideo(it.Id, mediaSourceOf(it), it.Name || "", streamsOf(it), 0, true)
    }

    function playVideo(id, ms, name, streams, startTicks, load) {
        if (active && itemId !== id)
            stopAndReport()
        itemId = id
        mediaSourceId = ms
        title = name
        mediaStreams = streams || []
        offsetTicks = startTicks || 0
        audioStreamIndex = -1
        subtitleStreamIndex = -1
        subtitleCues = []
        subtitleText = ""
        errorText = ""
        reportedStart = false
        loadMedia = load !== false
        autoStart = true
        loadSubtitles()
        if (loadMedia) {
            videoPlayer.source = streamUrl()
            videoPlayer.play()
        }
    }

    function reloadSource() {
        errorText = ""
        if (loadMedia)
            videoPlayer.source = streamUrl()
        videoPlayer.play()
    }

    // Server-side seek: remuxed/transcoded streams cannot be seeked client
    // side, so restart the stream at the requested StartTimeTicks.
    function seekTo(ms) {
        offsetTicks = Math.max(0, ms) * 10000
        reloadSource()
    }

    function toggle() {
        if (!active)
            return
        if (videoPlayer.playbackState === MediaPlayer.PlayingState)
            videoPlayer.pause()
        else
            videoPlayer.play()
    }

    function stopAndReport() {
        if (!active)
            return
        if (reportedStart)
            jf.reportStopped(itemId, mediaSourceId, Math.round(positionMs) * 10000)
        reportedStart = false
        videoPlayer.stop()
        videoPlayer.source = ""
        itemId = ""
        mediaSourceId = ""
        title = ""
        mediaStreams = []
        subtitleCues = []
        subtitleText = ""
        errorText = ""
        queue = []
        queueIndex = -1
        updateBlanking()
    }

    // grabWindow() returns null while the GStreamer video sink owns a
    // wayland subsurface; release the pipeline for headless captures.
    function settleForShot() {
        videoPlayer.stop()
        videoPlayer.source = ""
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
        var pos = positionMs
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
}