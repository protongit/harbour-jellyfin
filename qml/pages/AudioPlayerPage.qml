import QtQuick 2.2
import Sailfish.Silica 1.0
import QtMultimedia 5.6
import "../components"

Page {
    id: page
    objectName: "audioPlayer"
    // Native Sailfish look: transparent so lipstick paints the ambience.
    // Solid only for headless screenshot captures (solidBackground context prop).
    backgroundColor: solidBackground ? Theme.backgroundColor : Theme.rgba(Theme.backgroundColor, 0)
    allowedOrientations: Orientation.All

    property string itemId: ""
    property string mediaSourceId: ""
    property string name: ""
    property string subtitle: ""
    property string albumId: ""
    property real startPositionTicks: 0
    property bool reportedStart: false
    property bool didSeek: false
    property string errorText: ""

    function formatTime(ms) {
        if (!(ms > 0))
            ms = 0
        var seconds = Math.floor(ms / 1000)
        var minutes = Math.floor(seconds / 60)
        var secs = seconds % 60
        return minutes + ":" + (secs < 10 ? "0" : "") + secs
    }

    function togglePlay() {
        if (mp.playbackState === MediaPlayer.PlayingState)
            mp.pause()
        else
            mp.play()
    }

    function stopAndReport() {
        if (reportedStart)
            jf.reportStopped(itemId, mediaSourceId, Math.round(mp.position) * 10000)
        reportedStart = false
        mp.stop()
    }

    onStatusChanged: {
        if (status === PageStatus.Deactivating)
            stopAndReport()
    }

    MediaPlayer {
        id: mp
        source: jf.audioUrl(page.itemId, page.mediaSourceId)
        autoPlay: true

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
            if (playbackState === MediaPlayer.PlayingState && !page.reportedStart) {
                page.reportedStart = true
                jf.reportStart(page.itemId, page.mediaSourceId, Math.round(position) * 10000)
            }
        }

        onError: page.errorText = errorString
    }

    Timer {
        interval: 10000
        repeat: true
        running: mp.playbackState === MediaPlayer.PlayingState && page.reportedStart
        onTriggered: jf.reportProgress(page.itemId, page.mediaSourceId,
                                       Math.round(mp.position) * 10000, false)
    }

    SilicaFlickable {
        anchors.fill: parent
        contentHeight: column.height + Theme.paddingLarge

        Column {
            id: column
            width: parent.width
            spacing: Theme.paddingLarge

            PageHeader { title: qsTr("Now playing") }

            PosterImage {
                anchors.horizontalCenter: parent.horizontalCenter
                width: parent.width - 2 * Theme.horizontalPageMargin
                height: width
                fillMode: Image.PreserveAspectFit
                sourceUrl: jf.imageUrl(page.albumId || page.itemId, "Primary", 480, "")
                fallbackText: "♪"
            }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                text: page.name
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeLarge
                color: Theme.highlightColor
            }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                visible: text.length > 0
                text: page.subtitle
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.secondaryColor
            }

            Slider {
                id: seekSlider
                width: parent.width - 2 * Theme.horizontalPageMargin
                anchors.horizontalCenter: parent.horizontalCenter
                minimumValue: 0
                maximumValue: mp.duration > 0 ? mp.duration : 1
                value: mp.position
                enabled: mp.seekable
                onReleased: {
                    mp.seek(value)
                    value = Qt.binding(function() { return mp.position })
                }
            }

            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                text: page.formatTime(mp.position) + " / " + page.formatTime(mp.duration)
                color: Theme.secondaryColor
                font.pixelSize: Theme.fontSizeSmall
            }

            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: Theme.paddingLarge

                IconButton {
                    icon.source: "image://theme/icon-m-play"
                    icon.width: Theme.iconSizeMedium
                    icon.height: Theme.iconSizeMedium
                    visible: mp.playbackState !== MediaPlayer.PlayingState
                    onClicked: page.togglePlay()
                }

                IconButton {
                    icon.source: "image://theme/icon-m-pause"
                    icon.width: Theme.iconSizeMedium
                    icon.height: Theme.iconSizeMedium
                    visible: mp.playbackState === MediaPlayer.PlayingState
                    onClicked: page.togglePlay()
                }
            }

            BusyIndicator {
                anchors.horizontalCenter: parent.horizontalCenter
                running: mp.status === MediaPlayer.Loading || mp.status === MediaPlayer.Buffering
                visible: running
                size: BusyIndicatorSize.Medium
            }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                visible: page.errorText.length > 0
                text: page.errorText
                color: Theme.errorColor
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeSmall
            }
        }

        VerticalScrollDecorator {}
    }
}