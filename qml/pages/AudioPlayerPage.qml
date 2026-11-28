import QtQuick 2.2
import Sailfish.Silica 1.0
import "../components"

// View onto the global audio session (jf.audio*): playback continues when
// this page is closed or the app is covered.
Page {
    id: page
    objectName: "audioPlayer"
    allowedOrientations: Orientation.All
    backgroundColor: solidBackground ? Theme.backgroundColor : Theme.rgba(Theme.backgroundColor, 0)

    property string errorText: ""

    function formatTime(ms) {
        if (!(ms > 0))
            ms = 0
        var seconds = Math.floor(ms / 1000)
        var minutes = Math.floor(seconds / 60)
        var secs = seconds % 60
        return minutes + ":" + (secs < 10 ? "0" : "") + secs
    }

    Connections {
        target: jf
        onAudioError: page.errorText = message
        onAudioMetaChanged: page.errorText = ""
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
                sourceUrl: jf.imageUrl(jf.audioAlbumId || jf.audioItemId, "Primary", 480, "")
                fallbackText: "♪"
            }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                text: jf.audioTitle
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeLarge
                color: Theme.highlightColor
            }

            Label {
                x: Theme.horizontalPageMargin
                width: parent.width - 2 * x
                visible: text.length > 0
                text: jf.audioArtist
                wrapMode: Text.Wrap
                font.pixelSize: Theme.fontSizeSmall
                color: Theme.secondaryColor
            }

            Slider {
                id: seekSlider
                width: parent.width - 2 * Theme.horizontalPageMargin
                anchors.horizontalCenter: parent.horizontalCenter
                minimumValue: 0
                maximumValue: jf.audioDuration > 0 ? jf.audioDuration : 1
                value: jf.audioPosition
                enabled: jf.audioDuration > 0
                onReleased: {
                    jf.seekAudio(value)
                    value = Qt.binding(function() { return jf.audioPosition })
                }
            }

            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                text: page.formatTime(jf.audioPosition) + " / " + page.formatTime(jf.audioDuration)
                color: Theme.secondaryColor
                font.pixelSize: Theme.fontSizeSmall
            }

            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: Theme.paddingLarge

                IconButton {
                    visible: jf.audioQueueIndex > 0
                    icon.source: "image://theme/icon-m-previous"
                    icon.width: Theme.iconSizeMedium
                    icon.height: Theme.iconSizeMedium
                    onClicked: jf.previousAudio()
                }

                IconButton {
                    icon.source: "image://theme/icon-m-play"
                    icon.width: Theme.iconSizeMedium
                    icon.height: Theme.iconSizeMedium
                    visible: jf.audioState !== 1
                    onClicked: jf.toggleAudio()
                }

                IconButton {
                    icon.source: "image://theme/icon-m-pause"
                    icon.width: Theme.iconSizeMedium
                    icon.height: Theme.iconSizeMedium
                    visible: jf.audioState === 1
                    onClicked: jf.toggleAudio()
                }

                IconButton {
                    visible: jf.audioQueueIndex >= 0 && jf.audioQueueIndex + 1 < jf.audioQueue.length
                    icon.source: "image://theme/icon-m-next"
                    icon.width: Theme.iconSizeMedium
                    icon.height: Theme.iconSizeMedium
                    onClicked: jf.nextAudio()
                }

                IconButton {
                    icon.source: "image://theme/icon-m-remove"
                    icon.width: Theme.iconSizeMedium
                    icon.height: Theme.iconSizeMedium
                    onClicked: jf.stopAudio()
                }
            }

            BusyIndicator {
                anchors.horizontalCenter: parent.horizontalCenter
                running: jf.audioActive && jf.audioState === 0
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