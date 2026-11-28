import QtQuick 2.2
import Sailfish.Silica 1.0
import QtMultimedia 5.6

Page {
    id: page
    objectName: "player"
    backgroundColor: "black"
    allowedOrientations: fullScreen ? Orientation.Landscape : Orientation.All

    property string itemId: ""
    property string mediaSourceId: ""
    property string name: ""
    property real startPositionTicks: 0
    property bool controlsVisible: true
    property bool reportedStart: false
    property bool didSeek: false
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
            jf.reportStopped(itemId, mediaSourceId, Math.round(mp.position) * 10000)
        reportedStart = false
        mp.stop()
        jf.setDisplayBlanking(false)
    }

    onStatusChanged: {
        if (status === PageStatus.Deactivating)
            stopAndReport()
    }

    MediaPlayer {
        id: mp
        source: page.loadMedia ? jf.videoUrl(page.itemId, page.mediaSourceId) : ""
        autoPlay: page.autoStart

        onStatusChanged: {
            if (status === MediaPlayer.Loaded && !page.didSeek && page.startPositionTicks > 0) {
                page.didSeek = true
                seek(Math.round(page.startPositionTicks / 10000))
            }
            if (status === MediaPlayer.EndOfMedia && page.reportedStart) {
                jf.reportStopped(page.itemId, page.mediaSourceId, Math.round(duration) * 10000)
                page.reportedStart = false
            }
        }

        onPlaybackStateChanged: {
            if (playbackState === MediaPlayer.PlayingState) {
                jf.setDisplayBlanking(true)
                if (!page.reportedStart) {
                    page.reportedStart = true
                    jf.reportStart(page.itemId, page.mediaSourceId, Math.round(position) * 10000)
                }
            } else {
                jf.setDisplayBlanking(false)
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
                                       Math.round(mp.position) * 10000, false)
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
        running: mp.status === MediaPlayer.Loading || mp.status === MediaPlayer.Buffering || mp.status === MediaPlayer.Stalled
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
            page.errorText = ""
            page.didSeek = false
            mp.source = jf.videoUrl(page.itemId, page.mediaSourceId)
            mp.play()
        }
    }

    // Top bar
    Rectangle {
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
                width: parent.width - backButton.width - parent.spacing
                anchors.verticalCenter: parent.verticalCenter
                text: page.name
                truncationMode: TruncationMode.Fade
                font.pixelSize: Theme.fontSizeMedium
                color: "white"
            }
        }
    }

    // Bottom controls
    Rectangle {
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
                maximumValue: mp.duration > 0 ? mp.duration : 1
                value: mp.position
                enabled: mp.seekable
                onReleased: {
                    mp.seek(value)
                    value = Qt.binding(function() { return mp.position })
                    controlsTimer.restart()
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
                    text: page.formatTime(mp.position) + " / " + page.formatTime(mp.duration)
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
}