import QtQuick 2.2
import Sailfish.Silica 1.0
import QtMultimedia 5.6
import "../playback"

// View onto the global video session (Playback): playback continues when
// this page is closed or the app is covered; the cover controls it.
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
    property bool controlsVisible: true
    property bool fullScreen: false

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
        Playback.toggle()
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

    function settleForShot() {
        Playback.settleForShot()
        controlsVisible = true
    }

    Component.onCompleted: {
        if (itemId !== "" && (Playback.itemId !== itemId || !Playback.active))
            Playback.playVideo(itemId, mediaSourceId, name, mediaStreams, startPositionTicks, true)
    }

    VideoOutput {
        id: videoOutput
        anchors.fill: parent
        source: Playback.videoPlayer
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
        running: page.controlsVisible && Playback.state === 1
        onTriggered: page.controlsVisible = false
    }

    BusyIndicator {
        anchors.centerIn: parent
        running: Playback.state !== 1
                 && (Playback.videoPlayer.status === MediaPlayer.Loading
                     || Playback.videoPlayer.status === MediaPlayer.Buffering
                     || Playback.videoPlayer.status === MediaPlayer.Stalled)
        visible: running
        size: BusyIndicatorSize.Large
    }

    Label {
        id: errorLabel
        anchors.centerIn: parent
        width: parent.width - 2 * Theme.horizontalPageMargin
        visible: Playback.errorText.length > 0
        text: Playback.errorText + "\n\n" + qsTr("If direct playback fails, enable forced transcoding in Settings.")
        color: Theme.errorColor
        wrapMode: Text.Wrap
        horizontalAlignment: Text.AlignHCenter
        font.pixelSize: Theme.fontSizeSmall
    }

    Button {
        anchors.top: errorLabel.bottom
        anchors.topMargin: Theme.paddingLarge
        anchors.horizontalCenter: parent.horizontalCenter
        visible: Playback.errorText.length > 0 && !jf.transcode
        text: qsTr("Retry with transcoding")
        onClicked: {
            jf.transcode = true
            Playback.reloadSource()
        }
    }

    // Subtitles overlay
    Label {
        anchors.bottom: parent.bottom
        anchors.bottomMargin: page.controlsVisible ? bottomBar.height + Theme.paddingLarge : Theme.paddingLarge * 2
        anchors.horizontalCenter: parent.horizontalCenter
        width: parent.width - 2 * Theme.horizontalPageMargin
        visible: Playback.subtitleText.length > 0
        text: Playback.subtitleText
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
                text: Playback.title
                truncationMode: TruncationMode.Fade
                font.pixelSize: Theme.fontSizeMedium
                color: "white"
            }

            IconButton {
                id: tracksButton
                visible: Playback.mediaStreams.length > 0
                icon.source: "image://theme/icon-m-settings"
                onClicked: {
                    tracksDialog.audioTracks = Playback.audioTracks()
                    tracksDialog.subTracks = Playback.subtitleTracks()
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
                maximumValue: Playback.durationMs > 0 ? Playback.durationMs : 1
                value: Playback.positionMs
                enabled: Playback.durationMs > 0
                onReleased: {
                    Playback.seekTo(value)
                    value = Qt.binding(function() { return Playback.positionMs })
                    controlsTimer.restart()
                }
            }

            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                text: page.formatTime(Playback.positionMs) + " / " + page.formatTime(Playback.durationMs)
                color: "white"
                font.pixelSize: Theme.fontSizeSmall
            }

            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: Theme.paddingLarge

                IconButton {
                    id: previousButton
                    visible: Playback.hasPrevious
                    icon.source: "image://theme/icon-m-previous"
                    onClicked: {
                        Playback.previous()
                        controlsTimer.restart()
                    }
                }

                IconButton {
                    id: playButton
                    icon.source: Playback.state === 1
                                 ? "image://theme/icon-m-pause" : "image://theme/icon-m-play"
                    onClicked: page.togglePlay()
                }

                IconButton {
                    id: nextButton
                    visible: Playback.hasNext
                    icon.source: "image://theme/icon-m-next"
                    onClicked: {
                        Playback.next()
                        controlsTimer.restart()
                    }
                }

                IconButton {
                    id: stopButton
                    icon.source: "image://theme/icon-m-remove"
                    onClicked: {
                        Playback.stopAndReport()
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
        property var audioTracks: []
        property var subTracks: []

        onOpened: {
            var ai = 0
            for (var i = 0; i < audioTracks.length; ++i)
                if (audioTracks[i].index === Playback.audioStreamIndex)
                    ai = i
            audioBox.currentIndex = ai
            var si = 0
            for (var j = 0; j < subTracks.length; ++j)
                if (subTracks[j].index === Playback.subtitleStreamIndex)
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
                Playback.audioStreamIndex = audioTracks[audioBox.currentIndex].index
            Playback.subtitleStreamIndex = subBox.currentIndex > 0 && subBox.currentIndex - 1 < subTracks.length
                    ? subTracks[subBox.currentIndex - 1].index : -1
            Playback.loadSubtitles()
            Playback.reloadSource()
        }
    }
}